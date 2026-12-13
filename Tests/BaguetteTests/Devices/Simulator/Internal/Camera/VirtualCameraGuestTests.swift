import Foundation
import Testing

/// The session and the photo the virtual camera hands an app, compiled for Mac
/// Catalyst from `Injected/VirtualCamera/Sources`: Catalyst has the same
/// AVFoundation as a simulator, and crashes on the same unanswered calls.
@Suite("Virtual camera in the guest")
struct VirtualCameraGuestTests {
    private static let sources = RepoRoot.url.appending(path: "Injected/VirtualCamera/Sources")

    @Test func `should tell an app the size and the request of the photo it took`() async throws {
        try await Self.check("request")
    }

    @Test func `should let an app read everything else about the photo it took`() async throws {
        try await Self.check("photo")
    }

    @Test func `should let an app read everything else about the settings of the photo it took`() async throws {
        try await Self.check("settings")
    }

    @Test func `should save the photo with the metadata an app replaces`() async throws {
        try await Self.check("metadata")
    }

    @Test func `should take a portrait photo as an upright phone does when the simulator can't say how it is held`() async throws {
        try await Self.check("upright")
    }

    @Test func `should take a photo as a phone on its side does when only the app's layout says so`() async throws {
        try await Self.check("side")
    }

    @Test func `should take a photo the way the simulator is held when it can say`() async throws {
        try await Self.check("held")
    }

    @Test func `should connect an app's outputs to the camera one by one, as VisionCamera does`() async throws {
        try await Self.check("connect")
    }

    @Test func `should let an app take out what it connected`() async throws {
        try await Self.check("disconnect")
    }

    @Test func `should show a photo output as connected only once the app adds it`() async throws {
        try await Self.check("unconnected")
    }

    @Test func `should let an app read everything about the virtual camera`() async throws {
        try await Self.check("readable")
    }

    @Test func `should offer an app one photo size it can ask the virtual camera for`() async throws {
        try await Self.check("format")
    }

    @Test func `should not tell an app its session failed while the virtual camera feeds it`() async throws {
        try await Self.check("failure")
    }

    @Test func `should tell an app its session failed when it isn't for want of a camera`() async throws {
        try await Self.check("otherfailure")
    }

    @Test func `should connect an output to a real input, as an app recording sound does`() async throws {
        try await Self.check("microphone")
    }

    @Test func `should drop a preview's connection when its layer moves to another session or goes away`() async throws {
        try await Self.check("preview")
    }

    @Test func `should show an output as unconnected when the app takes it out`() async throws {
        try await Self.check("removed")
    }

    @Test func `should offer no camera port when an app asks for one on the front`() async throws {
        try await Self.check("front")
    }

    @Test func `should not bring a preview's old connection back when its layer returns to the session`() async throws {
        try await Self.check("returned")
    }

    @Test func `should not take a microphone's connection for the video one`() async throws {
        try await Self.check("mediatype")
    }

    /// Runs the case `name` of `program`.
    private static func check(_ name: String) async throws {
        let run = Process()
        run.executableURL = try await Built.once.binary()
        run.arguments = [name]
        #expect(try await exitStatus(of: run) == 0)
    }

    /// Every case, on a 64 × 48 `photo` taken for request 42.
    private static let program = """
    #import "SimCamFakePhoto.h"
    #import "SimCamOrientation.h"
    #import "SimCamVirtualCamera.h"
    #import <ImageIO/ImageIO.h>
    #import <objc/message.h>
    #import <objc/runtime.h>
    #include <assert.h>

    @interface Customizer : NSObject <AVCapturePhotoFileDataRepresentationCustomizer>
    @end
    @implementation Customizer
    - (NSDictionary<NSString *, id> *)replacementMetadataForPhoto:(AVCapturePhoto *)photo {
      return @{(id)kCGImagePropertyOrientation: @3};
    }
    @end

    typedef struct { size_t width, height; int exif; } TakenPhoto;
    static TakenPhoto take(CGFloat width, CGFloat height, UIDeviceOrientation reported, UIInterfaceOrientation interface) {
      UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
      format.scale = 1;
      UIImage *upright = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(width, height) format:format]
          imageWithActions:^(UIGraphicsImageRendererContext *context) {}];
      TakenPhoto taken;
      UIImage *sensor = SimCamSensorImage(upright, SimCamHeldOrientation(reported, interface), &taken.exif);
      taken.width = CGImageGetWidth(sensor.CGImage);
      taken.height = CGImageGetHeight(sensor.CGImage);
      return taken;
    }

    // The Mac running this may have a camera; a simulator has none.
    static id noDevice(id self, SEL _cmd, NSString *mediaType) { return nil; }

    static AVCaptureDeviceInput *virtualInput(void) {
      method_setImplementation(class_getClassMethod(AVCaptureDevice.class, @selector(defaultDeviceWithMediaType:)), (IMP)noDevice);
      SimCamInstallVirtualCamera();
      AVCaptureDevice *device = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
      return [[AVCaptureDeviceInput alloc] initWithDevice:device error:NULL];
    }

    // Whether an app hears of a session that failed because of `reason`.
    static BOOL tellsApp(NSError *reason) {
      virtualInput();
      AVCaptureSession *session = [AVCaptureSession new];
      __block BOOL told = NO;
      [NSNotificationCenter.defaultCenter addObserverForName:AVCaptureSessionRuntimeErrorNotification object:nil queue:nil
                                                  usingBlock:^(NSNotification *note) { told = YES; }];
      ((void (*)(id, SEL, id))objc_msgSend)(session, NSSelectorFromString(@"_postRuntimeError:"),
          [NSError errorWithDomain:AVFoundationErrorDomain code:AVErrorUnknown userInfo:@{NSUnderlyingErrorKey: reason}]);
      [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
      return told;
    }

    // Reads every property `object` has; one it can't answer crashes the program.
    static void readAll(id object) {
      for (Class cls = class_getSuperclass(object_getClass(object)); cls != NSObject.class; cls = class_getSuperclass(cls)) {
        unsigned count = 0;
        objc_property_t *properties = class_copyPropertyList(cls, &count);
        for (unsigned i = 0; i < count; i++) {
          char *getter = property_copyAttributeValue(properties[i], "G");
          SEL name = sel_registerName(getter ?: property_getName(properties[i]));
          NSMethodSignature *signature = [object respondsToSelector:name] ? [object methodSignatureForSelector:name] : nil;
          if (!signature) continue;
          fprintf(stderr, "%s.%s\\n", class_getName(cls), sel_getName(name));
          NSInvocation *read = [NSInvocation invocationWithMethodSignature:signature];
          read.selector = name;
          [read invokeWithTarget:object];
        }
      }
      assert([object description].length > 0 && [object debugDescription].length > 0);
      assert([object isEqual:object] && [[NSSet setWithObject:object] containsObject:object]);
    }

    int main(int argc, char **argv) {
      @autoreleasepool {
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(NULL, 64, 48, 8, 0, rgb,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGImageRef image = CGBitmapContextCreateImage(context);
        SimCamFakePhoto *photo = [[SimCamFakePhoto alloc] initWithCGImage:image exifOrientation:6 uniqueID:42];
        if (strcmp(argv[1], "request") == 0) {
          AVCaptureResolvedPhotoSettings *resolved = photo.resolvedSettings;
          assert([resolved isKindOfClass:[AVCaptureResolvedPhotoSettings class]]);
          assert(resolved.uniqueID == 42);
          assert(resolved.photoDimensions.width == 64 && resolved.photoDimensions.height == 48);
          assert(resolved.rawPhotoDimensions.width == 0 && resolved.rawPhotoDimensions.height == 0);
          assert(resolved.expectedPhotoCount == 1);
          return 0;
        }
        if (strcmp(argv[1], "photo") == 0) {
          assert(photo.sourceDeviceType == AVCaptureDeviceTypeBuiltInWideAngleCamera);
          assert(photo.previewCGImageRepresentation == NULL);
          assert(photo.lensStabilizationStatus == AVCaptureLensStabilizationStatusUnsupported);
          assert(photo.constantColorConfidenceMap == NULL);
          assert(photo.constantColorCenterWeightedMeanConfidenceLevel == 0);
          assert(!photo.constantColorFallbackPhoto);
          assert(photo.description.length > 0 && photo.debugDescription.length > 0);
          return 0;
        }
        if (strcmp(argv[1], "settings") == 0) {
          AVCaptureResolvedPhotoSettings *resolved = photo.resolvedSettings;
          assert(resolved.previewDimensions.width == 0);
          assert(resolved.embeddedThumbnailDimensions.width == 0);
          assert(resolved.rawEmbeddedThumbnailDimensions.width == 0);
          assert(resolved.portraitEffectsMatteDimensions.width == 0);
          assert([resolved dimensionsForSemanticSegmentationMatteOfType:AVSemanticSegmentationMatteTypeHair].width == 0);
          assert(resolved.livePhotoMovieDimensions.width == 0);
          assert(((CMVideoDimensions (*)(id, SEL))objc_msgSend)(resolved, NSSelectorFromString(@"deferredPhotoProxyDimensions")).width == 0);
          assert(!resolved.flashEnabled && !resolved.redEyeReductionEnabled);
          assert(!resolved.stillImageStabilizationEnabled && !resolved.virtualDeviceFusionEnabled);
          assert(!((BOOL (*)(id, SEL))objc_msgSend)(resolved, NSSelectorFromString(@"isDualCameraFusionEnabled")));
          assert(!resolved.contentAwareDistortionCorrectionEnabled && !resolved.fastCapturePrioritizationEnabled);
          assert(CMTIMERANGE_IS_VALID(resolved.photoProcessingTimeRange));
          assert(resolved.description.length > 0 && resolved.debugDescription.length > 0);
          return 0;
        }
        if (strcmp(argv[1], "metadata") == 0) {
          NSData *data = [photo fileDataRepresentationWithCustomizer:[Customizer new]];
          assert(data.length > 0);
          CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
          NSDictionary *saved = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
          CFRelease(source);
          assert([saved[(id)kCGImagePropertyOrientation] isEqual:@3]);
          return 0;
        }
        if (strcmp(argv[1], "upright") == 0) {
          // Landscape pixels that EXIF 6 stands up: expo-camera crops them as landscape.
          TakenPhoto taken = take(589, 1280, UIDeviceOrientationUnknown, UIInterfaceOrientationPortrait);
          assert(taken.width == 1280 && taken.height == 589 && taken.exif == 6);
          taken = take(589, 1280, UIDeviceOrientationFaceUp, UIInterfaceOrientationPortrait);
          assert(taken.width == 1280 && taken.height == 589 && taken.exif == 6);
          return 0;
        }
        if (strcmp(argv[1], "side") == 0) {
          TakenPhoto taken = take(1280, 589, UIDeviceOrientationUnknown, UIInterfaceOrientationLandscapeRight);
          assert(taken.width == 1280 && taken.height == 589 && taken.exif == 1);
          taken = take(1280, 589, UIDeviceOrientationUnknown, UIInterfaceOrientationLandscapeLeft);
          assert(taken.width == 1280 && taken.height == 589 && taken.exif == 3);
          return 0;
        }
        if (strcmp(argv[1], "held") == 0) {
          TakenPhoto taken = take(1280, 589, UIDeviceOrientationLandscapeLeft, UIInterfaceOrientationPortrait);
          assert(taken.width == 1280 && taken.height == 589 && taken.exif == 1);
          return 0;
        }
        if (strcmp(argv[1], "connect") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          [session beginConfiguration];
          [session addInputWithNoConnections:input];
          assert([session.inputs isEqualToArray:@[input]]);
          assert(input.ports.count == 1 && [input.ports[0].mediaType isEqualToString:AVMediaTypeVideo]);
          assert(input.ports[0].input == input);
          assert([[input portsWithMediaType:AVMediaTypeVideo sourceDeviceType:nil sourceDevicePosition:AVCaptureDevicePositionUnspecified]
              isEqualToArray:input.ports]);
          for (AVCaptureOutput *output in @[[AVCapturePhotoOutput new], [AVCaptureVideoDataOutput new]]) {
            [session addOutputWithNoConnections:output];
            assert([session.outputs containsObject:output] && output.connections.count == 0);
            AVCaptureConnection *connection = [[AVCaptureConnection alloc] initWithInputPorts:input.ports output:output];
            assert([session canAddConnection:connection]);
            [session addConnection:connection];
            assert([session.connections containsObject:connection]);
            assert([output connectionWithMediaType:AVMediaTypeVideo] == connection);
            assert(connection.output == output && connection.inputPorts[0].input == input);
          }
          AVCaptureVideoPreviewLayer *layer = [AVCaptureVideoPreviewLayer layer];
          [layer setSessionWithNoConnection:session];
          AVCaptureConnection *preview = [[AVCaptureConnection alloc] initWithInputPort:input.ports[0] videoPreviewLayer:layer];
          assert([session canAddConnection:preview]);
          [session addConnection:preview];
          assert(preview.videoPreviewLayer == layer && preview.output == nil);
          assert(session.connections.count == 3);
          [session commitConfiguration];
          [session startRunning];
          assert(session.running);
          return 0;
        }
        if (strcmp(argv[1], "disconnect") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          AVCapturePhotoOutput *output = [AVCapturePhotoOutput new];
          [session addInputWithNoConnections:input];
          [session addOutputWithNoConnections:output];
          AVCaptureConnection *connection = [[AVCaptureConnection alloc] initWithInputPorts:input.ports output:output];
          [session addConnection:connection];
          [session removeConnection:connection];
          assert(session.connections.count == 0 && output.connections.count == 0);
          [session addConnection:connection];
          [session removeOutput:output];
          assert(session.outputs.count == 0 && session.connections.count == 0 && output.connections.count == 0);
          [session removeInput:input];
          assert(session.inputs.count == 0);
          return 0;
        }
        if (strcmp(argv[1], "readable") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          readAll(input.device);
          readAll(input.device.activeFormat);
          readAll(input);
          readAll(input.ports[0]);
          readAll([[AVCaptureConnection alloc] initWithInputPorts:input.ports output:[AVCapturePhotoOutput new]]);
          return 0;
        }
        if (strcmp(argv[1], "format") == 0) {
          AVCaptureDeviceFormat *format = virtualInput().device.activeFormat;
          CMVideoDimensions video = CMVideoFormatDescriptionGetDimensions(format.formatDescription);
          assert(video.width > 0 && video.height > 0);
          assert([format.mediaType isEqualToString:AVMediaTypeVideo]);
          assert(format.supportedMaxPhotoDimensions.count == 1);
          CMVideoDimensions photo = format.supportedMaxPhotoDimensions[0].CMVideoDimensionsValue;
          assert(photo.width == video.width && photo.height == video.height);
          return 0;
        }
        if (strcmp(argv[1], "failure") == 0) {
          // What a simulator's session does on its own, having no camera.
          assert(!tellsApp([NSError errorWithDomain:NSOSStatusErrorDomain code:-12782 userInfo:nil]));
          return 0;
        }
        if (strcmp(argv[1], "otherfailure") == 0) {
          assert(tellsApp([NSError errorWithDomain:NSOSStatusErrorDomain code:-1 userInfo:nil]));
          return 0;
        }
        if (strcmp(argv[1], "front") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureDeviceType wide = AVCaptureDeviceTypeBuiltInWideAngleCamera, tele = AVCaptureDeviceTypeBuiltInTelephotoCamera;
          assert([input portsWithMediaType:AVMediaTypeVideo sourceDeviceType:wide sourceDevicePosition:AVCaptureDevicePositionBack].count == 1);
          assert([input portsWithMediaType:AVMediaTypeVideo sourceDeviceType:wide sourceDevicePosition:AVCaptureDevicePositionFront].count == 0);
          assert([input portsWithMediaType:AVMediaTypeVideo sourceDeviceType:tele sourceDevicePosition:AVCaptureDevicePositionBack].count == 0);
          return 0;
        }
        if (strcmp(argv[1], "microphone") == 0) {
          virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          AVCaptureAudioDataOutput *output = [AVCaptureAudioDataOutput new];
          [session addOutputWithNoConnections:output];
          // No ports: a real connection, on a Mac that may have no microphone.
          AVCaptureConnection *connection = [[AVCaptureConnection alloc] initWithInputPorts:@[] output:output];
          assert([session canAddConnection:connection]);
          [session addConnection:connection];
          assert([session.connections containsObject:connection]);
          [session removeConnection:connection];
          assert(session.connections.count == 0);
          return 0;
        }
        if (strcmp(argv[1], "preview") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new], *other = [AVCaptureSession new];
          [session addInputWithNoConnections:input];
          AVCaptureVideoPreviewLayer *moved = [AVCaptureVideoPreviewLayer layer];
          [moved setSessionWithNoConnection:session];
          [session addConnection:[[AVCaptureConnection alloc] initWithInputPort:input.ports[0] videoPreviewLayer:moved]];
          assert(session.connections.count == 1);
          [moved setSessionWithNoConnection:other];
          assert(session.connections.count == 0);
          @autoreleasepool {
            AVCaptureVideoPreviewLayer *gone = [AVCaptureVideoPreviewLayer layer];
            [gone setSessionWithNoConnection:session];
            [session addConnection:[[AVCaptureConnection alloc] initWithInputPort:input.ports[0] videoPreviewLayer:gone]];
            assert(session.connections.count == 1);
          }
          assert(session.connections.count == 0);
          return 0;
        }
        if (strcmp(argv[1], "returned") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          [session addInputWithNoConnections:input];
          AVCaptureVideoPreviewLayer *layer = [AVCaptureVideoPreviewLayer layer];
          for (int plain = 0; plain < 2; plain++) {
            [layer setSessionWithNoConnection:session];
            [session addConnection:[[AVCaptureConnection alloc] initWithInputPort:input.ports[0] videoPreviewLayer:layer]];
            plain ? [layer setSession:nil] : [layer setSessionWithNoConnection:nil];
            [layer setSessionWithNoConnection:session];
            assert(session.connections.count == 0);
          }
          return 0;
        }
        if (strcmp(argv[1], "mediatype") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          AVCaptureMovieFileOutput *output = [AVCaptureMovieFileOutput new];
          [session addOutputWithNoConnections:output];
          [session addConnection:[[AVCaptureConnection alloc] initWithInputPorts:@[] output:output]];
          assert(output.connections.count == 1 && [output connectionWithMediaType:AVMediaTypeVideo] == nil);
          AVCaptureConnection *video = [[AVCaptureConnection alloc] initWithInputPorts:input.ports output:output];
          [session addConnection:video];
          assert([output connectionWithMediaType:AVMediaTypeVideo] == video);
          assert([output connectionWithMediaType:AVMediaTypeAudio] == nil);
          return 0;
        }
        if (strcmp(argv[1], "removed") == 0) {
          AVCaptureDeviceInput *input = virtualInput();
          AVCaptureSession *session = [AVCaptureSession new];
          AVCapturePhotoOutput *output = [AVCapturePhotoOutput new];
          [session addOutput:output];
          [session addConnection:[[AVCaptureConnection alloc] initWithInputPorts:input.ports output:output]];
          [session removeOutput:output];
          assert(session.connections.count == 0 && output.connections.count == 0);
          return 0;
        }
        if (strcmp(argv[1], "unconnected") == 0) {
          virtualInput();
          AVCapturePhotoOutput *output = [AVCapturePhotoOutput new];
          assert(output.connections.count == 0 && [output connectionWithMediaType:AVMediaTypeVideo] == nil);
          [[AVCaptureSession new] addOutput:output];
          assert(output.connections.count == 1 && [output connectionWithMediaType:AVMediaTypeVideo] != nil);
          return 0;
        }
      }
      return 64;
    }
    """

    /// The program, compiled once for the suite: a compile per test starves
    /// other suites' timed tests on a CI runner.
    private actor Built {
        static let once = Built()
        private var build: Task<URL, any Error>?

        func binary() async throws -> URL {
            if let build { return try await build.value }
            let build = Task { try await VirtualCameraGuestTests.compile() }
            self.build = build
            return try await build.value
        }
    }

    private static func compile() async throws -> URL {
        let scratch = FileManager.default.temporaryDirectory.appending(path: "baguette-photo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let file = scratch.appending(path: "VirtualCameraPhotoTest.m")
        try program.write(to: file, atomically: true, encoding: .utf8)
        let binary = scratch.appending(path: "VirtualCameraPhotoTest")
        let compile = Process()
        compile.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        compile.arguments = ["--sdk", "macosx", "clang", "-fobjc-arc", "-w", "-target", "\(architecture)-apple-ios18.0-macabi"]
            + ["Foundation", "AVFoundation", "CoreMedia", "CoreVideo", "CoreGraphics", "ImageIO", "UIKit"].flatMap { ["-framework", $0] }
            + ["-iframeworkwithsysroot", uiKit, "-Wl,-F\(uiKit)", "-I", sources.path, file.path]
            + ["SimCamFakePhoto.m", "SimCamOrientation.m", "SimCamVirtualCamera.m"].map { sources.appending(path: $0).path } + ["-o", binary.path]
        try #require(try await exitStatus(of: compile) == 0)

        return binary
    }

    /// Where the macOS SDK keeps Catalyst's UIKit.
    private static let uiKit = "/System/iOSSupport/System/Library/Frameworks"

    #if arch(x86_64)
    private static let architecture = "x86_64"
    #else
    private static let architecture = "arm64"
    #endif

    /// Awaits the exit without holding a thread of the cooperative pool (#179).
    private static func exitStatus(of process: Process) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}
