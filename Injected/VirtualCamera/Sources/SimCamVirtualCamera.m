// SimCamVirtualCamera — full capture-graph mock for the iOS simulator.
//
// The simulator has no camera, so AVFoundation exposes no AVCaptureDevice and
// the real capture pipeline (AVCaptureDeviceInput → FigCaptureSource) crashes
// if handed a fabricated device. This module instead substitutes the *entire*
// graph at the public AVFoundation boundary — the real Fig layer is never
// touched — and feeds frames from baguette's shared /tmp/SimCam.bgra buffer,
// so unmodified apps (expo-camera, VisionCamera, AVFoundation directly) see a
// working camera. Same idea as swmansion/SimCam; frames come from the shared
// buffer instead of a socket.

#import "SimCamVirtualCamera.h"
#import "SimCamOrientation.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <sys/mman.h>
#import <fcntl.h>
#import <unistd.h>

static NSString *const kSharedPath = @"/tmp/SimCam.bgra";
static const size_t kHeaderSize = 24;
static const size_t kMaxCanvas = 1280;

// MARK: - Fabricated objects

static AVCaptureDevice *gFakeDevice = nil;
static AVCaptureDeviceFormat *gFakeFormat = nil;
static AVCaptureDeviceInput *gDummyInput = nil;
static AVCaptureInputPort *gFakePort = nil;
static Class gFakeConnectionClass = Nil;

static void SimCamBuildObjectsOnce(void);

// MARK: - Answering what a fake doesn't define

static NSInteger fill_zero(id s, SEL c) { return 0; }
static double fill_zeroDouble(id s, SEL c) { return 0; }
static float fill_zeroFloat(id s, SEL c) { return 0; }
static CMTime fill_noTime(id s, SEL c) { return kCMTimeInvalid; }
static NSArray *fill_empty(id s, SEL c) { return @[]; }
static NSString *fill_description(id s, SEL c) {
    return [NSString stringWithFormat:@"<%@: %p>", NSStringFromClass([s class]), s];
}

// Gives `fake` a "nothing" answer for every method of `real` it doesn't define:
// the real ones read Fig state a fake doesn't have, and crash. Methods that
// return a struct other than a CMTime are left to the fake.
static void SimCamFillIn(Class fake, Class real) {
    for (NSString *name in @[@"description", @"debugDescription"]) {
        class_addMethod(fake, NSSelectorFromString(name), (IMP)fill_description, "@@:");
    }
    for (NSString *name in @[@"isEqual:", @"hash"]) {
        Method method = class_getInstanceMethod(NSObject.class, NSSelectorFromString(name));
        class_addMethod(fake, method_getName(method), method_getImplementation(method), method_getTypeEncoding(method));
    }
    unsigned count = 0;
    objc_property_t *properties = class_copyPropertyList(real, &count);
    for (unsigned i = 0; i < count; i++) {
        char *type = property_copyAttributeValue(properties[i], "T");
        char *getter = property_copyAttributeValue(properties[i], "G");
        if (type && strcmp(type, "@\"NSArray\"") == 0) {
            class_addMethod(fake, sel_registerName(getter ?: property_getName(properties[i])), (IMP)fill_empty, "@@:");
        }
        free(type);
        free(getter);
    }
    free(properties);

    Method *methods = class_copyMethodList(real, &count);
    for (unsigned i = 0; i < count; i++) {
        SEL name = method_getName(methods[i]);
        if ([NSObject instancesRespondToSelector:name] || sel_getName(name)[0] == '.' ||
            strncmp(sel_getName(name), "init", 4) == 0) continue;
        const char *types = method_getTypeEncoding(methods[i]);
        IMP answer = (IMP)fill_zero;
        if (types[0] == 'd') answer = (IMP)fill_zeroDouble;
        if (types[0] == 'f') answer = (IMP)fill_zeroFloat;
        if (types[0] == '{') answer = strncmp(types, @encode(CMTime), strlen(@encode(CMTime))) == 0 ? (IMP)fill_noTime : NULL;
        if (answer) class_addMethod(fake, name, answer, types);
    }
    free(methods);
}

// Fake format. `figCaptureSourceVideoFormat` is a private accessor that
// several AVFoundation entry points (AVCaptureDeviceInput, AVCapturePhotoOutput)
// call and which dereferences a real FigCaptureSource ivar we don't have —
// override it to return NULL so those paths don't crash on the fake.
static CGFloat ffmt_videoMaxZoomFactor(id s, SEL c) { return 1.0; }
static float   ffmt_videoFieldOfView(id s, SEL c) { return 60.0f; }
static void   *ffmt_figNull(id s, SEL c) { return NULL; }
static NSArray *ffmt_emptyArray(id s, SEL c) { return @[]; }
static NSString *fake_mediaType(id s, SEL c) { return AVMediaTypeVideo; }

// An app sizes its photos and frames from the format before the first frame
// arrives, so it can't follow the source: the size a 16:9 one is sent at.
static const CMVideoDimensions kFormatSize = { 1280, 720 };
static CMVideoDimensions ffmt_size(id s, SEL c) { return kFormatSize; }
static CMTime ffmt_noTime(id s, SEL c) { return kCMTimeZero; }
static NSArray *ffmt_photoSizes(id s, SEL c) { return @[[NSValue valueWithCMVideoDimensions:kFormatSize]]; }
static CMFormatDescriptionRef ffmt_description(id s, SEL c) {
    static CMFormatDescriptionRef description;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CMVideoFormatDescriptionCreate(kCFAllocatorDefault, kCVPixelFormatType_32BGRA,
                                       kFormatSize.width, kFormatSize.height, NULL, &description);
    });
    return description;
}

// Fake device.
static NSString *fdev_uniqueID(id s, SEL c) { return @"com.baguette.virtualcam"; }
static NSString *fdev_modelID(id s, SEL c) { return @"BaguetteVirtualCamera"; }
static NSString *fdev_localizedName(id s, SEL c) { return @"Baguette Virtual Camera"; }
static NSString *fdev_manufacturer(id s, SEL c) { return @"baguette"; }
static BOOL fdev_isConnected(id s, SEL c) { return YES; }
static BOOL fdev_hasMediaType(id s, SEL c, NSString *t) { return [t isEqualToString:AVMediaTypeVideo]; }
static NSInteger fdev_position(id s, SEL c) { return AVCaptureDevicePositionBack; }
static NSString *fdev_deviceType(id s, SEL c) { return AVCaptureDeviceTypeBuiltInWideAngleCamera; }
static AVCaptureDeviceFormat *fdev_activeFormat(id s, SEL c) { return gFakeFormat; }
static NSArray *fdev_formats(id s, SEL c) { return gFakeFormat ? @[gFakeFormat] : @[]; }
static BOOL fdev_no(id s, SEL c) { return NO; }
static BOOL fdev_modeSupported(id s, SEL c, NSInteger m) { return NO; }
static BOOL fdev_lockForConfiguration(id s, SEL c, NSError **e) { if (e) *e = nil; return YES; }
static void fdev_unlock(id s, SEL c) {}
static CGFloat fdev_zoomOne(id s, SEL c) { return 1.0; }
static void fdev_setZoom(id s, SEL c, CGFloat z) {}

// Capability / state getters apps probe while configuring a device (NextLevel
// reads these in `configureDevice` and KVO-observes several). The fake device
// has no backing Fig source, so answer them deterministically instead of
// letting the real getters read uninitialised state.
static BOOL fdev_modeSupported2(id s, SEL c, NSInteger m) { return NO; }

// Fake connection. Real AVCaptureOutputs hand back an AVCaptureConnection once
// they are wired into a session with a live input. The virtual camera never
// wires outputs (see h_addOutput), so `connection(with: .video)` would be nil —
// and apps such as NextLevel bail out silently on that (its capturePhoto()
// starts with `guard photoOutput.connection(with: .video) != nil`). Hand back a
// connection that reports every optional capability as unsupported, so callers
// skip their orientation / mirroring / stabilisation tweaks.
static BOOL fconn_yes(id s, SEL c) { return YES; }
static BOOL fconn_no(id s, SEL c) { return NO; }
static BOOL fconn_noDouble(id s, SEL c, double a) { return NO; }
static NSInteger fconn_zero(id s, SEL c) { return 0; }
static NSInteger fconn_portrait(id s, SEL c) { return AVCaptureVideoOrientationPortrait; }
static double fconn_zeroDouble(id s, SEL c) { return 0.0; }
static double fconn_oneDouble(id s, SEL c) { return 1.0; }
static void fconn_setInt(id s, SEL c, NSInteger v) {}
static void fconn_setBool(id s, SEL c, BOOL v) {}
static void fconn_setDouble(id s, SEL c, double v) {}

@interface SimCamVCWeakRef : NSObject
@property (nonatomic, weak) id obj;
@end
@implementation SimCamVCWeakRef
@end

static const void *kSimCamConnectionKey = &kSimCamConnectionKey;
static const void *kSimCamConnectionOutputKey = &kSimCamConnectionOutputKey;
static const void *kSimCamConnectionLayerKey = &kSimCamConnectionLayerKey;
static const void *kSimCamConnectionPortsKey = &kSimCamConnectionPortsKey;

// The real -[AVCaptureConnection dealloc] tears down internals the fabricated
// object never had (EXC_BAD_ACCESS when the owning photo output is released,
// e.g. on NextLevel.stop()). Skip it: the object leaks, one small allocation
// per photo output, which is fine for a simulator-only shim.
static void fconn_dealloc(id s, SEL c) {}

static id fconn_output(id s, SEL c) {
    SimCamVCWeakRef *ref = objc_getAssociatedObject(s, kSimCamConnectionOutputKey);
    return ref.obj;
}

static id fconn_layer(id s, SEL c) {
    SimCamVCWeakRef *ref = objc_getAssociatedObject(s, kSimCamConnectionLayerKey);
    return ref.obj;
}

static NSArray *fconn_ports(id s, SEL c) {
    return objc_getAssociatedObject(s, kSimCamConnectionPortsKey) ?: @[];
}

// Dummy input — returned in place of a real AVCaptureDeviceInput so the fake
// device is never handed to the crashing initializer.
static AVCaptureDevice *dinput_device(id s, SEL c) { return gFakeDevice; }
static NSArray *dinput_ports(id s, SEL c) { return gFakePort ? @[gFakePort] : @[]; }
static NSArray *dinput_portsWith(id s, SEL c, NSString *type, NSString *deviceType, NSInteger position) {
    if (type && ![type isEqualToString:AVMediaTypeVideo]) return @[];
    if (deviceType && ![deviceType isEqualToString:fdev_deviceType(s, c)]) return @[];
    if (position != AVCaptureDevicePositionUnspecified && position != fdev_position(s, c)) return @[];
    return dinput_ports(s, c);
}

// The input's one port, which an app that connects its outputs itself picks by
// media type (VisionCamera).
static AVCaptureInput *fport_input(id s, SEL c) { return gDummyInput; }
static BOOL fport_yes(id s, SEL c) { return YES; }
static CMClockRef fport_clock(id s, SEL c) { return CMClockGetHostTimeClock(); }

// `dispatch_once` because both entry points that build the fakes
// (`defaultDeviceWithMediaType:` and DiscoverySession `devices`) can be
// called from any thread, and apps do hit them concurrently at startup.
// A plain `if (gFakeDevice) return;` lets two threads in at once, and
// the second `objc_allocateClassPair` for an already-registered name
// returns Nil — which `objc_registerClassPair` then dereferences.
static void SimCamBuildObjects(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SimCamBuildObjectsOnce();
    });
}

static void SimCamBuildObjectsOnce(void) {
    Class devCls = NSClassFromString(@"AVCaptureDevice");
    Class fmtCls = NSClassFromString(@"AVCaptureDeviceFormat");
    Class inCls  = NSClassFromString(@"AVCaptureDeviceInput");
    if (!devCls || !fmtCls || !inCls) return;

    Class fFmt = objc_allocateClassPair(fmtCls, "SimCamVCFormat", 0);
    class_addMethod(fFmt, NSSelectorFromString(@"videoMaxZoomFactor"), (IMP)ffmt_videoMaxZoomFactor, "d@:");
    class_addMethod(fFmt, NSSelectorFromString(@"videoFieldOfView"), (IMP)ffmt_videoFieldOfView, "f@:");
    class_addMethod(fFmt, NSSelectorFromString(@"figCaptureSourceVideoFormat"), (IMP)ffmt_figNull, "^v@:");
    class_addMethod(fFmt, NSSelectorFromString(@"videoSupportedFrameRateRanges"), (IMP)ffmt_emptyArray, "@@:");
    class_addMethod(fFmt, @selector(mediaType), (IMP)fake_mediaType, "@@:");
    class_addMethod(fFmt, @selector(formatDescription), (IMP)ffmt_description, "^v@:");
    class_addMethod(fFmt, NSSelectorFromString(@"supportedMaxPhotoDimensions"), (IMP)ffmt_photoSizes, "@@:");
    class_addMethod(fFmt, @selector(highResolutionStillImageDimensions), (IMP)ffmt_size, "{?=ii}@:");
    class_addMethod(fFmt, @selector(minExposureDuration), (IMP)ffmt_noTime, "{?=qiIq}@:");
    class_addMethod(fFmt, @selector(maxExposureDuration), (IMP)ffmt_noTime, "{?=qiIq}@:");
    SimCamFillIn(fFmt, fmtCls);
    objc_registerClassPair(fFmt);
    gFakeFormat = [fFmt alloc];

    Class fDev = objc_allocateClassPair(devCls, "SimCamVCDevice", 0);
    class_addMethod(fDev, @selector(uniqueID), (IMP)fdev_uniqueID, "@@:");
    class_addMethod(fDev, NSSelectorFromString(@"modelID"), (IMP)fdev_modelID, "@@:");
    class_addMethod(fDev, @selector(localizedName), (IMP)fdev_localizedName, "@@:");
    class_addMethod(fDev, NSSelectorFromString(@"manufacturer"), (IMP)fdev_manufacturer, "@@:");
    class_addMethod(fDev, @selector(isConnected), (IMP)fdev_isConnected, "B@:");
    class_addMethod(fDev, @selector(hasMediaType:), (IMP)fdev_hasMediaType, "B@:@");
    class_addMethod(fDev, NSSelectorFromString(@"position"), (IMP)fdev_position, "q@:");
    class_addMethod(fDev, NSSelectorFromString(@"deviceType"), (IMP)fdev_deviceType, "@@:");
    class_addMethod(fDev, NSSelectorFromString(@"activeFormat"), (IMP)fdev_activeFormat, "@@:");
    class_addMethod(fDev, NSSelectorFromString(@"formats"), (IMP)fdev_formats, "@@:");
    class_addMethod(fDev, @selector(hasTorch), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(hasFlash), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isTorchModeSupported:), (IMP)fdev_modeSupported, "B@:q");
    class_addMethod(fDev, @selector(isFocusModeSupported:), (IMP)fdev_modeSupported, "B@:q");
    class_addMethod(fDev, @selector(isExposureModeSupported:), (IMP)fdev_modeSupported, "B@:q");
    class_addMethod(fDev, @selector(lockForConfiguration:), (IMP)fdev_lockForConfiguration, "B@:^@");
    class_addMethod(fDev, @selector(unlockForConfiguration), (IMP)fdev_unlock, "v@:");
    class_addMethod(fDev, NSSelectorFromString(@"videoZoomFactor"), (IMP)fdev_zoomOne, "d@:");
    class_addMethod(fDev, NSSelectorFromString(@"setVideoZoomFactor:"), (IMP)fdev_setZoom, "v@:d");
    class_addMethod(fDev, NSSelectorFromString(@"minAvailableVideoZoomFactor"), (IMP)fdev_zoomOne, "d@:");
    class_addMethod(fDev, NSSelectorFromString(@"maxAvailableVideoZoomFactor"), (IMP)fdev_zoomOne, "d@:");
    class_addMethod(fDev, @selector(isWhiteBalanceModeSupported:), (IMP)fdev_modeSupported2, "B@:q");
    class_addMethod(fDev, @selector(isLowLightBoostSupported), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isFlashAvailable), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isTorchAvailable), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isAdjustingFocus), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isAdjustingExposure), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, @selector(isAdjustingWhiteBalance), (IMP)fdev_no, "B@:");
    class_addMethod(fDev, NSSelectorFromString(@"activeInputSource"), (IMP)fill_zero, "@@:");
    objc_registerClassPair(fDev);
    gFakeDevice = [fDev alloc];

    Class connCls = NSClassFromString(@"AVCaptureConnection");
    if (connCls) {
        Class fConn = objc_allocateClassPair(connCls, "SimCamVCConnection", 0);
        class_addMethod(fConn, @selector(isActive), (IMP)fconn_yes, "B@:");
        class_addMethod(fConn, @selector(isEnabled), (IMP)fconn_yes, "B@:");
        class_addMethod(fConn, @selector(setEnabled:), (IMP)fconn_setBool, "v@:B");
        class_addMethod(fConn, @selector(isVideoOrientationSupported), (IMP)fconn_no, "B@:");
        class_addMethod(fConn, @selector(isVideoMirroringSupported), (IMP)fconn_no, "B@:");
        class_addMethod(fConn, @selector(isVideoStabilizationSupported), (IMP)fconn_no, "B@:");
        class_addMethod(fConn, @selector(isVideoMirrored), (IMP)fconn_no, "B@:");
        class_addMethod(fConn, @selector(setVideoMirrored:), (IMP)fconn_setBool, "v@:B");
        class_addMethod(fConn, @selector(automaticallyAdjustsVideoMirroring), (IMP)fconn_no, "B@:");
        class_addMethod(fConn, @selector(setAutomaticallyAdjustsVideoMirroring:), (IMP)fconn_setBool, "v@:B");
        class_addMethod(fConn, @selector(videoOrientation), (IMP)fconn_portrait, "q@:");
        class_addMethod(fConn, @selector(setVideoOrientation:), (IMP)fconn_setInt, "v@:q");
        class_addMethod(fConn, NSSelectorFromString(@"isVideoRotationAngleSupported:"), (IMP)fconn_noDouble, "B@:d");
        class_addMethod(fConn, NSSelectorFromString(@"videoRotationAngle"), (IMP)fconn_zeroDouble, "d@:");
        class_addMethod(fConn, NSSelectorFromString(@"setVideoRotationAngle:"), (IMP)fconn_setDouble, "v@:d");
        class_addMethod(fConn, @selector(activeVideoStabilizationMode), (IMP)fconn_zero, "q@:");
        class_addMethod(fConn, @selector(preferredVideoStabilizationMode), (IMP)fconn_zero, "q@:");
        class_addMethod(fConn, @selector(setPreferredVideoStabilizationMode:), (IMP)fconn_setInt, "v@:q");
        class_addMethod(fConn, @selector(inputPorts), (IMP)fconn_ports, "@@:");
        class_addMethod(fConn, @selector(output), (IMP)fconn_output, "@@:");
        class_addMethod(fConn, @selector(videoPreviewLayer), (IMP)fconn_layer, "@@:");
        class_addMethod(fConn, @selector(videoMaxScaleAndCropFactor), (IMP)fconn_oneDouble, "d@:");
        class_addMethod(fConn, @selector(videoScaleAndCropFactor), (IMP)fconn_oneDouble, "d@:");
        class_addMethod(fConn, NSSelectorFromString(@"mediaType"), (IMP)fake_mediaType, "@@:");
        class_addMethod(fConn, NSSelectorFromString(@"dealloc"), (IMP)fconn_dealloc, "v@:");
        SimCamFillIn(fConn, connCls);
        objc_registerClassPair(fConn);
        gFakeConnectionClass = fConn;
    }

    Class fIn = objc_allocateClassPair(inCls, "SimCamVCInput", 0);
    class_addMethod(fIn, @selector(device), (IMP)dinput_device, "@@:");
    class_addMethod(fIn, NSSelectorFromString(@"ports"), (IMP)dinput_ports, "@@:");
    class_addMethod(fIn, @selector(portsWithMediaType:sourceDeviceType:sourceDevicePosition:), (IMP)dinput_portsWith, "@@:@@q");
    SimCamFillIn(fIn, inCls);
    SimCamFillIn(fIn, class_getSuperclass(inCls));
    objc_registerClassPair(fIn);
    gDummyInput = [fIn alloc];

    Class portCls = NSClassFromString(@"AVCaptureInputPort");
    if (portCls) {
        Class fPort = objc_allocateClassPair(portCls, "SimCamVCPort", 0);
        class_addMethod(fPort, @selector(mediaType), (IMP)fake_mediaType, "@@:");
        class_addMethod(fPort, @selector(input), (IMP)fport_input, "@@:");
        class_addMethod(fPort, @selector(isEnabled), (IMP)fport_yes, "B@:");
        class_addMethod(fPort, @selector(clock), (IMP)fport_clock, "^v@:");
        class_addMethod(fPort, @selector(sourceDeviceType), (IMP)fdev_deviceType, "@@:");
        class_addMethod(fPort, @selector(sourceDevicePosition), (IMP)fdev_position, "q@:");
        SimCamFillIn(fPort, portCls);
        objc_registerClassPair(fPort);
        gFakePort = [fPort alloc];
    }

    NSLog(@"[SimCamVC] built fake device/format/input");
}

// MARK: - Shared-buffer → CVPixelBuffer

static int gFd = -1;
static void *gMap = NULL;
static size_t gMapSize = 0;
static CVPixelBufferPoolRef gPool = NULL;
static size_t gPoolW = 0, gPoolH = 0;

static CVPixelBufferRef SimCamCopyPixelBuffer(void) {
    if (gMap == NULL) {
        gMapSize = kHeaderSize + kMaxCanvas * kMaxCanvas * 4;
        int fd = open(kSharedPath.UTF8String, O_RDONLY);
        if (fd < 0) return NULL;
        void *m = mmap(NULL, gMapSize, PROT_READ, MAP_SHARED, fd, 0);
        if (m == MAP_FAILED) { close(fd); return NULL; }
        gFd = fd; gMap = m;
    }
    uint32_t seq, width, height;
    memcpy(&seq, gMap, 4);
    memcpy(&width, (uint8_t *)gMap + 8, 4);
    memcpy(&height, (uint8_t *)gMap + 12, 4);
    if (seq == 0 || width == 0 || height == 0 || width > kMaxCanvas || height > kMaxCanvas) return NULL;

    if (gPool == NULL || gPoolW != width || gPoolH != height) {
        if (gPool) { CVPixelBufferPoolRelease(gPool); gPool = NULL; }
        NSDictionary *attrs = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey: @(width),
            (id)kCVPixelBufferHeightKey: @(height),
            (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
        };
        CVPixelBufferPoolCreate(kCFAllocatorDefault, NULL, (__bridge CFDictionaryRef)attrs, &gPool);
        gPoolW = width; gPoolH = height;
    }
    if (!gPool) return NULL;

    CVPixelBufferRef pb = NULL;
    if (CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, gPool, &pb) != kCVReturnSuccess || !pb) return NULL;

    CVPixelBufferLockBaseAddress(pb, 0);
    uint8_t *dst = CVPixelBufferGetBaseAddress(pb);
    size_t dstStride = CVPixelBufferGetBytesPerRow(pb);
    size_t srcStride = (size_t)width * 4;
    uint8_t *src = (uint8_t *)gMap + kHeaderSize;
    for (size_t row = 0; row < height; row++) {
        memcpy(dst + row * dstStride, src + row * srcStride, srcStride);
    }
    CVPixelBufferUnlockBaseAddress(pb, 0);
    return pb;
}

// MARK: - Video-data-output delivery

@interface SimCamVCOutputReg : NSObject
@property (nonatomic, weak) AVCaptureVideoDataOutput *output;
@property (nonatomic, weak) id<AVCaptureVideoDataOutputSampleBufferDelegate> delegate;
@property (nonatomic, strong) dispatch_queue_t queue;
@end
@implementation SimCamVCOutputReg
@end

static NSMutableArray<SimCamVCOutputReg *> *gOutputs = nil;
static dispatch_source_t gTimer = NULL;

// `gOutputs` is written from whatever thread the app configures its
// capture graph on and read from the delivery timer's queue, so every
// touch goes through this lock. `gRunningSessions` tracks the sessions
// the app has actually started (by pointer, unretained — we only ever
// compare identity), so delivery follows the session lifecycle instead
// of running forever from the first delegate registration.
static NSLock *gStateLock = nil;
static NSMutableSet<NSValue *> *gRunningSessions = nil;

static void SimCamStateInit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gStateLock = [NSLock new];
        gOutputs = [NSMutableArray array];
        gRunningSessions = [NSMutableSet set];
    });
}

static void SimCamDeliverTick(void) {
    @autoreleasepool {
        SimCamStateInit();
        [gStateLock lock];
        BOOL idle = (gOutputs.count == 0 || gRunningSessions.count == 0);
        NSArray<SimCamVCOutputReg *> *regs = idle ? nil : [gOutputs copy];
        [gStateLock unlock];
        if (idle) return;

        CVPixelBufferRef pb = SimCamCopyPixelBuffer();
        if (!pb) return;

        CMVideoFormatDescriptionRef fmt = NULL;
        if (CMVideoFormatDescriptionCreateForImageBuffer(kCFAllocatorDefault, pb, &fmt) != noErr || !fmt) {
            CVPixelBufferRelease(pb); return;
        }
        CMTime now = CMClockGetTime(CMClockGetHostTimeClock());
        CMSampleTimingInfo timing = { .duration = kCMTimeInvalid, .presentationTimeStamp = now, .decodeTimeStamp = kCMTimeInvalid };
        CMSampleBufferRef sbuf = NULL;
        OSStatus st = CMSampleBufferCreateReadyWithImageBuffer(kCFAllocatorDefault, pb, fmt, &timing, &sbuf);
        CFRelease(fmt);
        CVPixelBufferRelease(pb);
        if (st != noErr || !sbuf) return;

        for (SimCamVCOutputReg *reg in regs) {
            AVCaptureVideoDataOutput *out = reg.output;
            id<AVCaptureVideoDataOutputSampleBufferDelegate> del = reg.delegate;
            if (!out || !del || !reg.queue) continue;
            if (![del respondsToSelector:@selector(captureOutput:didOutputSampleBuffer:fromConnection:)]) continue;
            AVCaptureConnection *conn = out.connections.firstObject;
            CMSampleBufferRef retained = (CMSampleBufferRef)CFRetain(sbuf);
            dispatch_async(reg.queue, ^{
                @try {
                    [del captureOutput:out didOutputSampleBuffer:retained fromConnection:conn];
                } @catch (NSException *e) {
                    NSLog(@"[SimCamVC] delegate threw: %@", e);
                }
                CFRelease(retained);
            });
        }
        CFRelease(sbuf);
    }
}

// The timer runs for the life of the process once armed; `SimCamDeliverTick`
// gates on there being a running session with a registered output, so an
// idle tick costs a lock and a compare. `dispatch_once` because the two
// callers (startRunning, delegate registration) race — an unguarded
// `if (gTimer)` can leave two timers delivering every frame twice.
static void SimCamStartDelivery(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_queue_t q = dispatch_queue_create("com.baguette.simcam.delivery", DISPATCH_QUEUE_SERIAL);
        gTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
        dispatch_source_set_timer(gTimer, DISPATCH_TIME_NOW, (uint64_t)(NSEC_PER_SEC / 30), NSEC_PER_SEC / 60);
        dispatch_source_set_event_handler(gTimer, ^{ SimCamDeliverTick(); });
        dispatch_resume(gTimer);
        NSLog(@"[SimCamVC] frame delivery started (~30fps)");
    });
}

// MARK: - Hooks

static IMP gOrigDefaultForType = NULL;
static IMP gOrigDiscoveryDevices = NULL;
static IMP gOrigInitWithDevice = NULL;
static IMP gOrigCanAddInput = NULL;
static IMP gOrigAddInput = NULL;
static IMP gOrigCanAddOutput = NULL;
static IMP gOrigAddOutput = NULL;
static IMP gOrigSetSBDelegate = NULL;
static IMP gOrigPhotoSettings = NULL;

// `+[AVCapturePhotoSettings photoSettings]` (used by AVCapturePhotoOutput init)
// builds default settings from the current device format, dereferencing the
// fake format's Fig internals. Return codec-only settings that read no device
// format. Sim-only; still-capture is separately faked by SimCamFakePhoto.
static id h_photoSettings(id self, SEL _cmd) {
    return [NSClassFromString(@"AVCapturePhotoSettings")
            performSelector:@selector(photoSettingsWithFormat:)
                 withObject:@{ AVVideoCodecKey: AVVideoCodecTypeJPEG }];
}

static id h_defaultForType(id self, SEL _cmd, NSString *mediaType) {
    id real = ((id (*)(id, SEL, id))gOrigDefaultForType)(self, _cmd, mediaType);
    if (real == nil && [mediaType isEqualToString:AVMediaTypeVideo]) {
        SimCamBuildObjects();
        return gFakeDevice;
    }
    return real;
}

static NSArray *h_discoveryDevices(id self, SEL _cmd) {
    NSArray *real = ((NSArray *(*)(id, SEL))gOrigDiscoveryDevices)(self, _cmd);
    if (real.count == 0) {
        SimCamBuildObjects();
        return gFakeDevice ? @[gFakeDevice] : real;
    }
    return real;
}

typedef id (*InitWithDeviceIMP)(__attribute__((ns_consumed)) id, SEL, AVCaptureDevice *, NSError **)
    __attribute__((ns_returns_retained));

static id h_initWithDevice(__attribute__((ns_consumed)) id self, SEL _cmd, AVCaptureDevice *device, NSError **err)
    __attribute__((ns_returns_retained)) {
    if (device == gFakeDevice) {
        if (err) *err = nil;
        return gDummyInput;  // never run the real (crashing) initializer
    }
    return ((InitWithDeviceIMP)gOrigInitWithDevice)(self, _cmd, device, err);
}

static BOOL h_canAddInput(id self, SEL _cmd, id input) {
    if (input == gDummyInput) return YES;
    return ((BOOL (*)(id, SEL, id))gOrigCanAddInput)(self, _cmd, input);
}

static void h_addInput(id self, SEL _cmd, id input) {
    if (input == gDummyInput) return;  // accept but don't wire the real graph
    ((void (*)(id, SEL, id))gOrigAddInput)(self, _cmd, input);
}

static BOOL h_canAddOutput(id self, SEL _cmd, id output) {
    return YES;  // accept every output; we deliver frames ourselves
}

static const void *kSimCamOutputAddedKey = &kSimCamOutputAddedKey;

static void h_addOutput(id self, SEL _cmd, id output) {
    objc_setAssociatedObject(output, kSimCamOutputAddedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Never add a real output to the session. If we did, the session's
    // internal `_buildAndRunGraph` tries to start a real capture graph
    // with no source and blocks ~9s ("Timed out waiting for session to
    // start"), stalling the app before it becomes ready. We deliver
    // frames to the video-data-output delegate ourselves, so the output
    // doesn't need to be wired into the (source-less) session.
}

// MARK: - Manual connections

// What an app wired with the ...WithNoConnections calls. The app compares it
// against what it wants on every change, so the session has to answer it back.
// Plain addInput: / addOutput: stay unrecorded, as before.
@interface SimCamVCGraph : NSObject
@property (nonatomic, readonly) NSMutableArray *inputs, *outputs, *connections;
@end
@implementation SimCamVCGraph
- (instancetype)init {
    if ((self = [super init])) {
        _inputs = [NSMutableArray array];
        _outputs = [NSMutableArray array];
        _connections = [NSMutableArray array];
    }
    return self;
}
@end

static const void *kSimCamGraphKey = &kSimCamGraphKey;
static const void *kSimCamOutputConnectionsKey = &kSimCamOutputConnectionsKey;

// Every read and write of any graph, and of the outputs' own connection lists.
static NSObject *SimCamGraphLock(void) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static SimCamVCGraph *SimCamGraphOf(id session) {
    SimCamVCGraph *graph = objc_getAssociatedObject(session, kSimCamGraphKey);
    if (!graph) {
        graph = [SimCamVCGraph new];
        objc_setAssociatedObject(session, kSimCamGraphKey, graph, OBJC_ASSOCIATION_RETAIN);
    }
    return graph;
}

static BOOL SimCamIsFakeConnection(id connection) {
    return gFakeConnectionClass && [connection isKindOfClass:gFakeConnectionClass];
}

static NSArray *SimCamManualConnectionsOf(id output) {
    @synchronized (SimCamGraphLock()) {
        return [objc_getAssociatedObject(output, kSimCamOutputConnectionsKey) copy] ?: @[];
    }
}

// Under the graph lock.
static void SimCamDropConnections(SimCamVCGraph *graph, BOOL (^matches)(AVCaptureConnection *)) {
    for (AVCaptureConnection *connection in [graph.connections copy]) {
        if (!matches(connection)) continue;
        [graph.connections removeObjectIdenticalTo:connection];
        AVCaptureOutput *output = connection.output;
        if (output) {
            [objc_getAssociatedObject(output, kSimCamOutputConnectionsKey) removeObjectIdenticalTo:connection];
        }
    }
}

// Turn the allocated connection into a fake in place: the real initializers
// and the real dealloc both read Fig state the fake port doesn't have.
static id SimCamBecomeFakeConnection(id connection, NSArray *ports, id output, id layer) {
    object_setClass(connection, gFakeConnectionClass);
    SimCamVCWeakRef *outputRef = [SimCamVCWeakRef new], *layerRef = [SimCamVCWeakRef new];
    outputRef.obj = output;
    layerRef.obj = layer;
    objc_setAssociatedObject(connection, kSimCamConnectionPortsKey, ports, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(connection, kSimCamConnectionOutputKey, outputRef, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(connection, kSimCamConnectionLayerKey, layerRef, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return connection;
}

typedef id (*InitConnectionIMP)(__attribute__((ns_consumed)) id, SEL, id, id)
    __attribute__((ns_returns_retained));
static IMP gOrigInitPortsOutput = NULL;
static IMP gOrigInitPortLayer = NULL;

static id h_initPortsOutput(__attribute__((ns_consumed)) id self, SEL _cmd, NSArray *ports, id output)
    __attribute__((ns_returns_retained)) {
    if (gFakePort && [ports containsObject:gFakePort]) return SimCamBecomeFakeConnection(self, ports, output, nil);
    return ((InitConnectionIMP)gOrigInitPortsOutput)(self, _cmd, ports, output);
}

static id h_initPortLayer(__attribute__((ns_consumed)) id self, SEL _cmd, id port, id layer)
    __attribute__((ns_returns_retained)) {
    if (gFakePort && port == gFakePort) return SimCamBecomeFakeConnection(self, @[port], nil, layer);
    return ((InitConnectionIMP)gOrigInitPortLayer)(self, _cmd, port, layer);
}

static IMP gOrigAddInputNC = NULL;
static void h_addInputNC(id self, SEL _cmd, id input) {
    if (input != gDummyInput) { ((void (*)(id, SEL, id))gOrigAddInputNC)(self, _cmd, input); return; }
    @synchronized (SimCamGraphLock()) {
        NSMutableArray *inputs = SimCamGraphOf(self).inputs;
        if (![inputs containsObject:input]) [inputs addObject:input];
    }
}

// Whether `connection` belongs in our graph: a fake one, or a real one (a
// microphone's) on an output the real session was never told about.
static BOOL SimCamTakesConnection(id session, AVCaptureConnection *connection) {
    if (SimCamIsFakeConnection(connection)) return YES;
    AVCaptureOutput *output = connection.output;
    if (!output) return NO;
    @synchronized (SimCamGraphLock()) {
        return [SimCamGraphOf(session).outputs containsObject:output];
    }
}

// Never wired for real, for the same reason as h_addOutput.
static void h_addOutputNC(id self, SEL _cmd, id output) {
    @synchronized (SimCamGraphLock()) {
        NSMutableArray *outputs = SimCamGraphOf(self).outputs;
        if (![outputs containsObject:output]) [outputs addObject:output];
    }
}

static IMP gOrigCanAddConnection = NULL;
static BOOL h_canAddConnection(id self, SEL _cmd, id connection) {
    if (SimCamTakesConnection(self, connection)) return YES;
    return ((BOOL (*)(id, SEL, id))gOrigCanAddConnection)(self, _cmd, connection);
}

static IMP gOrigAddConnection = NULL;
static void h_addConnection(id self, SEL _cmd, AVCaptureConnection *connection) {
    if (!SimCamTakesConnection(self, connection)) {
        ((void (*)(id, SEL, id))gOrigAddConnection)(self, _cmd, connection);
        return;
    }
    @synchronized (SimCamGraphLock()) {
        NSMutableArray *connections = SimCamGraphOf(self).connections;
        if ([connections containsObject:connection]) return;
        [connections addObject:connection];
        AVCaptureOutput *output = connection.output;
        if (!output) return;
        NSMutableArray *own = objc_getAssociatedObject(output, kSimCamOutputConnectionsKey);
        if (!own) {
            own = [NSMutableArray array];
            objc_setAssociatedObject(output, kSimCamOutputConnectionsKey, own, OBJC_ASSOCIATION_RETAIN);
        }
        [own addObject:connection];
    }
}

static IMP gOrigRemoveConnection = NULL;
static void h_removeConnection(id self, SEL _cmd, id connection) {
    if (!SimCamTakesConnection(self, connection)) {
        ((void (*)(id, SEL, id))gOrigRemoveConnection)(self, _cmd, connection);
        return;
    }
    @synchronized (SimCamGraphLock()) {
        SimCamDropConnections(SimCamGraphOf(self), ^BOOL(AVCaptureConnection *c) { return c == connection; });
    }
}

static IMP gOrigRemoveInput = NULL;
static void h_removeInput(id self, SEL _cmd, id input) {
    @synchronized (SimCamGraphLock()) {
        SimCamVCGraph *graph = SimCamGraphOf(self);
        [graph.inputs removeObjectIdenticalTo:input];
        SimCamDropConnections(graph, ^BOOL(AVCaptureConnection *c) {
            return c.inputPorts.count > 0 && c.inputPorts[0].input == input;
        });
    }
    if (input != gDummyInput) ((void (*)(id, SEL, id))gOrigRemoveInput)(self, _cmd, input);
}

static IMP gOrigRemoveOutput = NULL;
static void h_removeOutput(id self, SEL _cmd, id output) {
    BOOL ours;
    @synchronized (SimCamGraphLock()) {
        SimCamVCGraph *graph = SimCamGraphOf(self);
        ours = [graph.outputs containsObject:output];
        [graph.outputs removeObjectIdenticalTo:output];
        SimCamDropConnections(graph, ^BOOL(AVCaptureConnection *c) { return c.output == output; });
    }
    if (output) objc_setAssociatedObject(output, kSimCamOutputAddedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!ours) ((void (*)(id, SEL, id))gOrigRemoveOutput)(self, _cmd, output);
}

// Takes `layer`'s connection out of the session it leaves for `next`.
static void SimCamLeaveSession(AVCaptureVideoPreviewLayer *layer, id next) {
    AVCaptureSession *session = layer.session;
    if (!session || session == next) return;
    @synchronized (SimCamGraphLock()) {
        SimCamDropConnections(SimCamGraphOf(session), ^BOOL(AVCaptureConnection *c) {
            return SimCamIsFakeConnection(c) && c.videoPreviewLayer == layer;
        });
    }
}

static IMP gOrigLayerSetSession = NULL;
static void h_layerSetSession(id self, SEL _cmd, id session) {
    SimCamLeaveSession(self, session);
    ((void (*)(id, SEL, id))gOrigLayerSetSession)(self, _cmd, session);
}

static IMP gOrigLayerSetSessionNC = NULL;
static void h_layerSetSessionNC(id self, SEL _cmd, id session) {
    SimCamLeaveSession(self, session);
    ((void (*)(id, SEL, id))gOrigLayerSetSessionNC)(self, _cmd, session);
}

// A released layer leaves without a call we see, so check where each one is.
static void SimCamDropStalePreviews(id session) {
    NSMutableArray *stale = [NSMutableArray array];
    NSArray *connections;
    @synchronized (SimCamGraphLock()) {
        connections = [((SimCamVCGraph *)objc_getAssociatedObject(session, kSimCamGraphKey)).connections copy];
    }
    for (AVCaptureConnection *connection in connections) {
        if (SimCamIsFakeConnection(connection) && !connection.output &&
            connection.videoPreviewLayer.session != session) [stale addObject:connection];
    }
    if (stale.count == 0) return;
    @synchronized (SimCamGraphLock()) {
        SimCamDropConnections(SimCamGraphOf(session), ^BOOL(AVCaptureConnection *c) { return [stale containsObject:c]; });
    }
}

// The real session fails on its own for want of a camera, and apps show the error.
static const NSInteger kNoCameraStatus = -12782;
static IMP gOrigPostRuntimeError = NULL;
static void h_postRuntimeError(id self, SEL _cmd, NSError *error) {
    NSError *reason = error.userInfo[NSUnderlyingErrorKey];
    if (gFakeDevice && reason.code == kNoCameraStatus) return;
    ((void (*)(id, SEL, id))gOrigPostRuntimeError)(self, _cmd, error);
}

#define SIMCAM_SESSION_LIST(NAME)                                                    \
    static IMP gOrigSession_##NAME = NULL;                                           \
    static NSArray *h_session_##NAME(id self, SEL _cmd) {                            \
        SimCamDropStalePreviews(self);                                               \
        NSArray *real = ((NSArray *(*)(id, SEL))gOrigSession_##NAME)(self, _cmd);    \
        @synchronized (SimCamGraphLock()) {                                          \
            SimCamVCGraph *graph = objc_getAssociatedObject(self, kSimCamGraphKey);  \
            return graph.NAME.count ? [real arrayByAddingObjectsFromArray:graph.NAME] : real; \
        }                                                                            \
    }
SIMCAM_SESSION_LIST(inputs)
SIMCAM_SESSION_LIST(outputs)
SIMCAM_SESSION_LIST(connections)
#undef SIMCAM_SESSION_LIST

// Never run the real graph — just track the session as running and let
// the delivery timer feed its outputs. Overrides the
// (device-availability-gated) startRunning hook in SimCamInject.m, which
// is why that one never gets a chance to block on a source-less graph.
static IMP gOrigStartRunning2 = NULL;
static IMP gOrigIsRunning = NULL;
static IMP gOrigConnectionWithMediaType = NULL;
static IMP gOrigConnections = NULL;

static BOOL SimCamIsVirtuallyRunning(id session) {
    SimCamStateInit();
    [gStateLock lock];
    BOOL running = [gRunningSessions containsObject:[NSValue valueWithPointer:(__bridge void *)session]];
    [gStateLock unlock];
    return running;
}

// `-[AVCaptureSession isRunning]` is the source of truth apps gate on (NextLevel's
// `canCapturePhoto`, expo-camera's ready check, KVO observers). The real getter
// reports NO because we never run the real graph, so answer from our own state.
static BOOL h_isRunning(id self, SEL _cmd) {
    if (SimCamIsVirtuallyRunning(self)) return YES;
    return ((BOOL (*)(id, SEL))gOrigIsRunning)(self, _cmd);
}

// `gRunningSessions` holds raw session pointers (no retain). A client may
// release a running session without calling stopRunning, and a new session
// allocated at the same address would then read as already running and never
// get its DidStart notification. Hang a sentinel off each started session so
// its dealloc drops the entry.
@interface SimCamSessionSentinel : NSObject
@property (nonatomic, strong) NSValue *key;
@end
@implementation SimCamSessionSentinel
- (void)dealloc {
    if (_key && gStateLock) {
        [gStateLock lock];
        [gRunningSessions removeObject:_key];
        [gStateLock unlock];
    }
}
@end

static const void *kSimCamSessionSentinelKey = &kSimCamSessionSentinelKey;

static void SimCamTrackSessionLifetime(id session) {
    if (objc_getAssociatedObject(session, kSimCamSessionSentinelKey)) return;
    SimCamSessionSentinel *sentinel = [SimCamSessionSentinel new];
    sentinel.key = [NSValue valueWithPointer:(__bridge void *)session];
    objc_setAssociatedObject(session, kSimCamSessionSentinelKey, sentinel,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Flip our running state and tell the app the way AVFoundation would: a KVO
// change on `running` (the KVC key behind `isRunning`) and the
// AVCaptureSession{DidStart,DidStop}RunningNotification. Apps like NextLevel
// only report "session started" from that notification, not from startRunning
// returning. The notification goes out asynchronously, as the real one does.
static void SimCamSetRunning(id session, BOOL running) {
    SimCamStateInit();
    NSValue *key = [NSValue valueWithPointer:(__bridge void *)session];
    [gStateLock lock];
    BOOL was = [gRunningSessions containsObject:key];
    [gStateLock unlock];
    if (was == running) return;

    if (running) SimCamTrackSessionLifetime(session);

    [session willChangeValueForKey:@"running"];
    [gStateLock lock];
    if (running) [gRunningSessions addObject:key]; else [gRunningSessions removeObject:key];
    [gStateLock unlock];

    // Queue the notification right after the mutation and before the KVO
    // post-change call: a `running` observer that reenters startRunning /
    // stopRunning queues its own notification from inside didChangeValueForKey:,
    // and ours must already be ahead of it on the main queue.
    NSNotificationName name = running ? AVCaptureSessionDidStartRunningNotification
                                      : AVCaptureSessionDidStopRunningNotification;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:name object:session];
    });
    [session didChangeValueForKey:@"running"];
}

// Never run the real graph — just track the session as running and let
// the delivery timer feed its outputs. Overrides the
// (device-availability-gated) startRunning hook in SimCamInject.m, which
// is why that one never gets a chance to block on a source-less graph.
static void h_startRunning(id self, SEL _cmd) {
    SimCamSetRunning(self, YES);
    SimCamStartDelivery();
}

// The app stopping its session has to stop the frames: leaving the timer
// feeding a stopped session's delegate burns CPU and hands the app
// buffers it has said it doesn't want.
static void h_stopRunning(id self, SEL _cmd) {
    SimCamSetRunning(self, NO);
}

// Only the photo output gets a fabricated connection. `capturePhoto()`-style
// guards need one, and AVCapturePhotoOutput's own paths tolerate it. A
// AVCaptureVideoDataOutput must keep returning nil: setting its
// `videoSettings` makes AVFoundation call the private
// `-[AVCaptureConnection sourceDevice]` on whatever connection it finds, and
// on a fabricated one that dereferences a Fig source that does not exist
// (EXC_BAD_ACCESS, seen via NextLevel's addVideoOutput). With nil it skips.
//
// And only once a session has it: VisionCamera takes a connection on an
// output it hasn't added yet for another session's.
static BOOL SimCamOutputWantsFakeConnection(id output) {
    Class photo = NSClassFromString(@"AVCapturePhotoOutput");
    return photo && [output isKindOfClass:photo] &&
        objc_getAssociatedObject(output, kSimCamOutputAddedKey) != nil;
}

static id SimCamFakeConnectionFor(id output) {
    if (!gFakeConnectionClass) return nil;
    @synchronized (output) {
        id conn = objc_getAssociatedObject(output, kSimCamConnectionKey);
        if (!conn) {
            conn = [gFakeConnectionClass alloc];
            SimCamVCWeakRef *ref = [SimCamVCWeakRef new];
            ref.obj = output;
            objc_setAssociatedObject(conn, kSimCamConnectionOutputKey, ref, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(output, kSimCamConnectionKey, conn, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return conn;
    }
}

// Outputs are never wired into the session (h_addOutput), so the real lookup
// finds no connection. Fall back to a fabricated video connection once the
// virtual camera is in play (gFakeDevice exists), so a photo output's
// `connection(with: .video)` — the first thing NextLevel's capturePhoto()
// checks — is non-nil.
static id h_connectionWithMediaType(id self, SEL _cmd, NSString *mediaType) {
    id real = ((id (*)(id, SEL, id))gOrigConnectionWithMediaType)(self, _cmd, mediaType);
    if (real == nil && mediaType) {
        for (AVCaptureConnection *connection in SimCamManualConnectionsOf(self)) {
            if ([connection.inputPorts.firstObject.mediaType isEqualToString:mediaType]) { real = connection; break; }
        }
    }
    if (real == nil && gFakeDevice != nil && [mediaType isEqualToString:AVMediaTypeVideo] &&
        SimCamOutputWantsFakeConnection(self)) {
        return SimCamFakeConnectionFor(self);
    }
    return real;
}


// Photo-output configuration setters. AVCapturePhotoOutput validates these
// against its connection's source device (`-[AVCaptureConnection sourceDevice]`,
// private) — on the fabricated connection that dereferences a Fig source that
// does not exist (EXC_BAD_ACCESS from `setHighResolutionCaptureEnabled:`, which
// NextLevel calls on every capturePhoto() when high-res is on). The virtual
// camera has no hardware to configure, so once it is in play accept and ignore
// them; otherwise call through.
#define SIMCAM_PHOTO_SETTER(NAME, TYPE)                                              \
    static IMP gOrig_##NAME = NULL;                                                  \
    static void h_##NAME(id self, SEL _cmd, TYPE v) {                                \
        if (gFakeDevice != nil) return;                                              \
        ((void (*)(id, SEL, TYPE))gOrig_##NAME)(self, _cmd, v);                      \
    }
SIMCAM_PHOTO_SETTER(setHighResolutionCaptureEnabled, BOOL)
SIMCAM_PHOTO_SETTER(setMaxPhotoQualityPrioritization, NSInteger)
SIMCAM_PHOTO_SETTER(setMaxPhotoDimensions, CMVideoDimensions)
SIMCAM_PHOTO_SETTER(setLivePhotoCaptureEnabled, BOOL)
SIMCAM_PHOTO_SETTER(setDepthDataDeliveryEnabled, BOOL)
SIMCAM_PHOTO_SETTER(setPortraitEffectsMatteDeliveryEnabled, BOOL)
SIMCAM_PHOTO_SETTER(setResponsiveCaptureEnabled, BOOL)
SIMCAM_PHOTO_SETTER(setFastCapturePrioritizationEnabled, BOOL)

static void swizzleInstance(Class cls, NSString *sel, IMP newImp, IMP *orig);

static NSArray *h_connections(id self, SEL _cmd) {
    NSArray *real = ((NSArray *(*)(id, SEL))gOrigConnections)(self, _cmd);
    if (real.count == 0) real = SimCamManualConnectionsOf(self);
    if (real.count == 0 && gFakeDevice != nil && SimCamOutputWantsFakeConnection(self)) {
        id conn = SimCamFakeConnectionFor(self);
        return conn ? @[conn] : real;
    }
    return real;
}

static void h_setSBDelegate(id self, SEL _cmd, id delegate, dispatch_queue_t queue) {
    ((void (*)(id, SEL, id, dispatch_queue_t))gOrigSetSBDelegate)(self, _cmd, delegate, queue);
    SimCamStateInit();
    [gStateLock lock];
    // One registration per output: re-registering replaces, and
    // clearing the delegate (the documented way to detach) removes.
    // Appending blindly delivers every frame N times to an output that
    // re-set its delegate, and strands the old one.
    NSMutableArray<SimCamVCOutputReg *> *keep = [NSMutableArray array];
    for (SimCamVCOutputReg *reg in gOutputs) {
        if (reg.output != nil && reg.output != (AVCaptureVideoDataOutput *)self) {
            [keep addObject:reg];  // also drops registrations whose output died
        }
    }
    if (delegate && queue) {
        SimCamVCOutputReg *reg = [SimCamVCOutputReg new];
        reg.output = (AVCaptureVideoDataOutput *)self;
        reg.delegate = delegate;
        reg.queue = queue;
        [keep addObject:reg];
    }
    gOutputs = keep;
    [gStateLock unlock];

    if (delegate && queue) {
        NSLog(@"[SimCamVC] video-data-output delegate registered");
        SimCamStartDelivery();
    } else {
        NSLog(@"[SimCamVC] video-data-output delegate cleared");
    }
}

// The app has to read the same way up its photo was taken for: ui-cameraview
// rotates the photo by this and takes "unknown" for "already upright".
static IMP gOrigDeviceOrientation = NULL;
static UIDeviceOrientation h_deviceOrientation(id self, SEL _cmd) {
    UIDeviceOrientation real = ((UIDeviceOrientation (*)(id, SEL))gOrigDeviceOrientation)(self, _cmd);
    if (real != UIDeviceOrientationUnknown || gFakeDevice == nil) return real;
    UIInterfaceOrientation interface = SimCamInterfaceOrientation();
    return interface == UIInterfaceOrientationUnknown ? real : SimCamHeldOrientation(real, interface);
}

static void swizzleInstance(Class cls, NSString *sel, IMP newImp, IMP *orig) {
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, NSSelectorFromString(sel));
    if (m) *orig = method_setImplementation(m, newImp);
}

void SimCamInstallVirtualCamera(void) {
    Class devCls = NSClassFromString(@"AVCaptureDevice");
    Class discoveryCls = NSClassFromString(@"AVCaptureDeviceDiscoverySession");
    Class inputCls = NSClassFromString(@"AVCaptureDeviceInput");
    Class sessionCls = NSClassFromString(@"AVCaptureSession");
    Class vdoCls = NSClassFromString(@"AVCaptureVideoDataOutput");

    if (devCls) {
        Method m = class_getClassMethod(devCls, NSSelectorFromString(@"defaultDeviceWithMediaType:"));
        if (m) gOrigDefaultForType = method_setImplementation(m, (IMP)h_defaultForType);
    }
    swizzleInstance(discoveryCls, @"devices", (IMP)h_discoveryDevices, &gOrigDiscoveryDevices);
    swizzleInstance(inputCls, @"initWithDevice:error:", (IMP)h_initWithDevice, &gOrigInitWithDevice);
    swizzleInstance(sessionCls, @"canAddInput:", (IMP)h_canAddInput, &gOrigCanAddInput);
    swizzleInstance(sessionCls, @"addInput:", (IMP)h_addInput, &gOrigAddInput);
    swizzleInstance(sessionCls, @"canAddOutput:", (IMP)h_canAddOutput, &gOrigCanAddOutput);
    swizzleInstance(sessionCls, @"addOutput:", (IMP)h_addOutput, &gOrigAddOutput);
    swizzleInstance(sessionCls, @"addInputWithNoConnections:", (IMP)h_addInputNC, &gOrigAddInputNC);
    { IMP unused = NULL; swizzleInstance(sessionCls, @"addOutputWithNoConnections:", (IMP)h_addOutputNC, &unused); }
    swizzleInstance(sessionCls, @"canAddConnection:", (IMP)h_canAddConnection, &gOrigCanAddConnection);
    swizzleInstance(sessionCls, @"addConnection:", (IMP)h_addConnection, &gOrigAddConnection);
    swizzleInstance(sessionCls, @"removeConnection:", (IMP)h_removeConnection, &gOrigRemoveConnection);
    swizzleInstance(sessionCls, @"removeInput:", (IMP)h_removeInput, &gOrigRemoveInput);
    swizzleInstance(sessionCls, @"removeOutput:", (IMP)h_removeOutput, &gOrigRemoveOutput);
    swizzleInstance(sessionCls, @"_postRuntimeError:", (IMP)h_postRuntimeError, &gOrigPostRuntimeError);
    swizzleInstance(sessionCls, @"inputs", (IMP)h_session_inputs, &gOrigSession_inputs);
    swizzleInstance(sessionCls, @"outputs", (IMP)h_session_outputs, &gOrigSession_outputs);
    swizzleInstance(sessionCls, @"connections", (IMP)h_session_connections, &gOrigSession_connections);
    Class layerCls = AVCaptureVideoPreviewLayer.class;
    swizzleInstance(layerCls, @"setSession:", (IMP)h_layerSetSession, &gOrigLayerSetSession);
    swizzleInstance(layerCls, @"setSessionWithNoConnection:", (IMP)h_layerSetSessionNC, &gOrigLayerSetSessionNC);
    Class connectionCls = NSClassFromString(@"AVCaptureConnection");
    swizzleInstance(connectionCls, @"initWithInputPorts:output:", (IMP)h_initPortsOutput, &gOrigInitPortsOutput);
    swizzleInstance(connectionCls, @"initWithInputPort:videoPreviewLayer:", (IMP)h_initPortLayer, &gOrigInitPortLayer);
    swizzleInstance(sessionCls, @"startRunning", (IMP)h_startRunning, &gOrigStartRunning2);
    { IMP unused = NULL; swizzleInstance(sessionCls, @"stopRunning", (IMP)h_stopRunning, &unused); }
    swizzleInstance(sessionCls, @"isRunning", (IMP)h_isRunning, &gOrigIsRunning);
    {
        Class outputCls = NSClassFromString(@"AVCaptureOutput");
        swizzleInstance(outputCls, @"connectionWithMediaType:", (IMP)h_connectionWithMediaType, &gOrigConnectionWithMediaType);
        swizzleInstance(outputCls, @"connections", (IMP)h_connections, &gOrigConnections);

        Class photoOutCls = NSClassFromString(@"AVCapturePhotoOutput");
#define SIMCAM_HOOK_PHOTO(NAME) swizzleInstance(photoOutCls, @#NAME ":", (IMP)h_##NAME, &gOrig_##NAME)
        SIMCAM_HOOK_PHOTO(setHighResolutionCaptureEnabled);
        SIMCAM_HOOK_PHOTO(setMaxPhotoQualityPrioritization);
        SIMCAM_HOOK_PHOTO(setMaxPhotoDimensions);
        SIMCAM_HOOK_PHOTO(setLivePhotoCaptureEnabled);
        SIMCAM_HOOK_PHOTO(setDepthDataDeliveryEnabled);
        SIMCAM_HOOK_PHOTO(setPortraitEffectsMatteDeliveryEnabled);
        SIMCAM_HOOK_PHOTO(setResponsiveCaptureEnabled);
        SIMCAM_HOOK_PHOTO(setFastCapturePrioritizationEnabled);
#undef SIMCAM_HOOK_PHOTO
    }
    swizzleInstance(vdoCls, @"setSampleBufferDelegate:queue:", (IMP)h_setSBDelegate, &gOrigSetSBDelegate);

    swizzleInstance(UIDevice.class, @"orientation", (IMP)h_deviceOrientation, &gOrigDeviceOrientation);

    Class photoSettingsCls = NSClassFromString(@"AVCapturePhotoSettings");
    if (photoSettingsCls) {
        Method m = class_getClassMethod(photoSettingsCls, NSSelectorFromString(@"photoSettings"));
        if (m) gOrigPhotoSettings = method_setImplementation(m, (IMP)h_photoSettings);
    }

    NSLog(@"[SimCamVC] virtual-camera capture graph installed");
}
