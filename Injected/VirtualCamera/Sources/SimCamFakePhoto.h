#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What the virtual camera tells an app its capture resolved to: a plain still
/// of `photoDimensions`, with no raw, preview, matte, movie or flash.
@interface SimCamFakeResolvedPhotoSettings : AVCaptureResolvedPhotoSettings

/// `uniqueID` is the requesting `AVCapturePhotoSettings`' one: apps match a
/// capture to its request by it.
- (instancetype)initWithUniqueID:(int64_t)uniqueID
                 photoDimensions:(CMVideoDimensions)photoDimensions;

@end

/// `AVCapturePhoto` subclass we hand to `AVCapturePhotoCaptureDelegate` from
/// our swizzled `capturePhotoWithSettings:delegate:`. Wraps a `CGImage` (built
/// from the latest `/tmp/SimCam.bgra` frame) and answers every public property
/// itself: one left to `AVCapturePhoto` crashes the app that reads it.
@interface SimCamFakePhoto : AVCapturePhoto

/// `exifOrientation` is the EXIF / CGImagePropertyOrientation (1...8) to
/// report in `metadata` and write into the JPEG from `fileDataRepresentation`.
/// The pixels in `cgImage` are expected to already be in "sensor" layout for
/// that orientation, as on a real device (see `simcam_capturePhoto`).
/// `uniqueID` becomes `resolvedSettings`' own.
- (instancetype)initWithCGImage:(CGImageRef)cgImage
                exifOrientation:(int)exifOrientation
                       uniqueID:(int64_t)uniqueID;

@end

NS_ASSUME_NONNULL_END
