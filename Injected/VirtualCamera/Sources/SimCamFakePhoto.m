#import "SimCamFakePhoto.h"
#import <ImageIO/ImageIO.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

/// AVFoundation marks -init NS_UNAVAILABLE on these classes, so route through
/// objc_msgSendSuper to bypass the static check. The actual NSObject init
/// chain still runs at runtime.
static id SimCamSuperInit(id self, Class cls) {
    struct objc_super superInfo = {
        .receiver = self,
        .super_class = class_getSuperclass(cls),
    };
    return ((id (*)(struct objc_super *, SEL))objc_msgSendSuper)(
        &superInfo, @selector(init));
}

@implementation SimCamFakeResolvedPhotoSettings {
    int64_t _uniqueID;
    CMVideoDimensions _photoDimensions;
}

- (instancetype)initWithUniqueID:(int64_t)uniqueID
                 photoDimensions:(CMVideoDimensions)photoDimensions {
    self = SimCamSuperInit(self, [SimCamFakeResolvedPhotoSettings class]);
    if (self) {
        _uniqueID = uniqueID;
        _photoDimensions = photoDimensions;
    }
    return self;
}

- (int64_t)uniqueID { return _uniqueID; }
- (CMVideoDimensions)photoDimensions { return _photoDimensions; }
- (NSUInteger)expectedPhotoCount { return 1; }
- (CMTimeRange)photoProcessingTimeRange { return kCMTimeRangeZero; }

// As on SimCamFakePhoto below, anything not answered here crashes. Zero
// dimensions are AVFoundation's own "not delivered".
- (CMVideoDimensions)rawPhotoDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)previewDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)embeddedThumbnailDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)rawEmbeddedThumbnailDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)portraitEffectsMatteDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)dimensionsForSemanticSegmentationMatteOfType:(AVSemanticSegmentationMatteType)type {
    return (CMVideoDimensions){0, 0};
}
- (CMVideoDimensions)livePhotoMovieDimensions { return (CMVideoDimensions){0, 0}; }
- (CMVideoDimensions)deferredPhotoProxyDimensions { return (CMVideoDimensions){0, 0}; }
- (BOOL)isFlashEnabled { return NO; }
- (BOOL)isRedEyeReductionEnabled { return NO; }
- (BOOL)isStillImageStabilizationEnabled { return NO; }
- (BOOL)isVirtualDeviceFusionEnabled { return NO; }
- (BOOL)isDualCameraFusionEnabled { return NO; }
- (BOOL)isContentAwareDistortionCorrectionEnabled { return NO; }
- (BOOL)isFastCapturePrioritizationEnabled { return NO; }

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p uniqueID:%lld photo:%dx%d>", [self class], self,
            _uniqueID, _photoDimensions.width, _photoDimensions.height];
}
- (NSString *)debugDescription { return self.description; }

@end

@implementation SimCamFakePhoto {
    CGImageRef _cgImage;
    SimCamFakeResolvedPhotoSettings *_resolvedSettings;
    int _exifOrientation;
    CMTime _timestamp;
}

- (instancetype)initWithCGImage:(CGImageRef)cgImage
                exifOrientation:(int)exifOrientation
                       uniqueID:(int64_t)uniqueID {
    self = SimCamSuperInit(self, [SimCamFakePhoto class]);
    if (self) {
        if (cgImage) _cgImage = CGImageRetain(cgImage);
        _timestamp = CMClockGetTime(CMClockGetHostTimeClock());
        _exifOrientation = (exifOrientation >= 1 && exifOrientation <= 8) ? exifOrientation : 1;
        CMVideoDimensions size = {
            (int32_t)CGImageGetWidth(cgImage), (int32_t)CGImageGetHeight(cgImage),
        };
        _resolvedSettings = [[SimCamFakeResolvedPhotoSettings alloc] initWithUniqueID:uniqueID
                                                                      photoDimensions:size];
    }
    return self;
}

- (void)dealloc {
    if (_cgImage) CGImageRelease(_cgImage);
}

- (CGImageRef)CGImageRepresentation {
    return _cgImage;
}

- (NSDictionary<NSString *, id> *)metadata {
    if (_cgImage == NULL) return @{};
    NSNumber *width = @(CGImageGetWidth(_cgImage));
    NSNumber *height = @(CGImageGetHeight(_cgImage));
    return @{
        (__bridge NSString *)kCGImagePropertyOrientation: @(_exifOrientation),
        (__bridge NSString *)kCGImagePropertyPixelWidth: width,
        (__bridge NSString *)kCGImagePropertyPixelHeight: height,
        (__bridge NSString *)kCGImagePropertyExifDictionary: @{
            (__bridge NSString *)kCGImagePropertyExifPixelXDimension: width,
            (__bridge NSString *)kCGImagePropertyExifPixelYDimension: height,
        },
    };
}

- (NSData *)fileDataRepresentation {
    return [self jpegWithMetadata:@{
        (__bridge NSString *)kCGImagePropertyOrientation: @(_exifOrientation),
    }];
}

// As on a device, nil replacement metadata saves the photo without any.
- (NSData *)fileDataRepresentationWithCustomizer:(id<AVCapturePhotoFileDataRepresentationCustomizer>)customizer {
    if (![customizer respondsToSelector:@selector(replacementMetadataForPhoto:)]) {
        return [self fileDataRepresentation];
    }
    return [self jpegWithMetadata:[customizer replacementMetadataForPhoto:self]];
}

- (NSData *)fileDataRepresentationWithReplacementMetadata:(NSDictionary<NSString *, id> *)replacementMetadata
                      replacementEmbeddedThumbnailPhotoFormat:(NSDictionary<NSString *, id> *)thumbnailFormat
                      replacementEmbeddedThumbnailPixelBuffer:(CVPixelBufferRef)thumbnail
                                         replacementDepthData:(AVDepthData *)depthData {
    return [self jpegWithMetadata:replacementMetadata];
}

- (NSData *)jpegWithMetadata:(NSDictionary<NSString *, id> *)metadata {
    if (_cgImage == NULL) return nil;
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData(
        (__bridge CFMutableDataRef)data, (CFStringRef)@"public.jpeg", 1, NULL);
    if (dest == NULL) return nil;
    NSMutableDictionary *props = [NSMutableDictionary dictionaryWithDictionary:metadata ?: @{}];
    props[(__bridge NSString *)kCGImageDestinationLossyCompressionQuality] = @(0.9);
    CGImageDestinationAddImage(dest, _cgImage, (__bridge CFDictionaryRef)props);
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    return ok ? data : nil;
}

// The fake is a bare AVCapturePhoto subclass with no backing capture state, so
// every property it does not override reads uninitialised internals and
// crashes (NextLevel's didFinishProcessingPhoto reads `portraitEffectsMatte`
// unconditionally and died with EXC_BAD_ACCESS inside `-[AVCapturePhoto
// portraitEffectsMatte]`). Answer the optional ones with "not present".

- (AVPortraitEffectsMatte *)portraitEffectsMatte { return nil; }
- (AVDepthData *)depthData { return nil; }
- (AVCameraCalibrationData *)cameraCalibrationData { return nil; }
- (AVSemanticSegmentationMatte *)semanticSegmentationMatteForType:(AVSemanticSegmentationMatteType)type { return nil; }
- (CVPixelBufferRef)pixelBuffer { return NULL; }
- (CVPixelBufferRef)previewPixelBuffer { return NULL; }
- (CGImageRef)previewCGImageRepresentation { return NULL; }
- (NSDictionary<NSString *, id> *)embeddedThumbnailPhotoFormat { return nil; }
- (BOOL)isRawPhoto { return NO; }
- (NSInteger)photoCount { return 1; }
- (NSInteger)sequenceCount { return 1; }
- (AVCaptureBracketedStillImageSettings *)bracketSettings { return nil; }
- (AVCaptureLensStabilizationStatus)lensStabilizationStatus { return AVCaptureLensStabilizationStatusUnsupported; }
- (CVPixelBufferRef)constantColorConfidenceMap { return NULL; }
- (float)constantColorCenterWeightedMeanConfidenceLevel { return 0; }
- (BOOL)isConstantColorFallbackPhoto { return NO; }
// The fake device's own type (SimCamVirtualCamera.m).
- (AVCaptureDeviceType)sourceDeviceType { return AVCaptureDeviceTypeBuiltInWideAngleCamera; }
- (AVCaptureResolvedPhotoSettings *)resolvedSettings { return _resolvedSettings; }
// Stamped once at capture so repeated reads describe the same moment.
- (CMTime)timestamp { return _timestamp; }

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p %@>", [self class], self, _resolvedSettings];
}
- (NSString *)debugDescription { return self.description; }

@end
