import Foundation
import Testing

/// The photo the virtual camera hands an app, compiled for Mac Catalyst from
/// `Injected/VirtualCamera/Sources`: Catalyst has the same `AVCapturePhoto`
/// as a simulator, and crashes on the same unanswered properties.
@Suite("Virtual camera photo in the guest")
struct VirtualCameraPhotoGuestTests {
    private static let sources = RepoRoot.url.appending(path: "Injected/VirtualCamera/Sources")

    @Test func `should tell an app the size and the request of the photo it took`() async throws {
        try await Self.run("""
        AVCaptureResolvedPhotoSettings *resolved = photo.resolvedSettings;
        assert([resolved isKindOfClass:[AVCaptureResolvedPhotoSettings class]]);
        assert(resolved.uniqueID == 42);
        assert(resolved.photoDimensions.width == 64 && resolved.photoDimensions.height == 48);
        assert(resolved.rawPhotoDimensions.width == 0 && resolved.rawPhotoDimensions.height == 0);
        assert(resolved.expectedPhotoCount == 1);
        """)
    }

    @Test func `should let an app read everything else about the photo it took`() async throws {
        try await Self.run("""
        assert(photo.sourceDeviceType == AVCaptureDeviceTypeBuiltInWideAngleCamera);
        assert(photo.previewCGImageRepresentation == NULL);
        assert(photo.lensStabilizationStatus == AVCaptureLensStabilizationStatusUnsupported);
        assert(photo.constantColorConfidenceMap == NULL);
        assert(photo.constantColorCenterWeightedMeanConfidenceLevel == 0);
        assert(!photo.constantColorFallbackPhoto);
        assert(photo.description.length > 0 && photo.debugDescription.length > 0);
        """)
    }

    @Test func `should let an app read everything else about the settings of the photo it took`() async throws {
        try await Self.run("""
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
        """)
    }

    @Test func `should save the photo with the metadata an app replaces`() async throws {
        try await Self.run("""
        NSData *data = [photo fileDataRepresentationWithCustomizer:[Customizer new]];
        assert(data.length > 0);
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
        NSDictionary *saved = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
        CFRelease(source);
        assert([saved[(id)kCGImagePropertyOrientation] isEqual:@3]);
        """)
    }

    @Test func `should take a portrait photo as an upright phone does when the simulator can't say how it is held`() async throws {
        try await Self.run("""
        // Landscape pixels that EXIF 6 stands up: expo-camera crops them as landscape.
        TakenPhoto taken = take(589, 1280, UIDeviceOrientationUnknown, UIInterfaceOrientationPortrait);
        assert(taken.width == 1280 && taken.height == 589 && taken.exif == 6);
        taken = take(589, 1280, UIDeviceOrientationFaceUp, UIInterfaceOrientationPortrait);
        assert(taken.width == 1280 && taken.height == 589 && taken.exif == 6);
        """)
    }

    @Test func `should take a photo as a phone on its side does when only the app's layout says so`() async throws {
        try await Self.run("""
        TakenPhoto taken = take(1280, 589, UIDeviceOrientationUnknown, UIInterfaceOrientationLandscapeRight);
        assert(taken.width == 1280 && taken.height == 589 && taken.exif == 1);
        taken = take(1280, 589, UIDeviceOrientationUnknown, UIInterfaceOrientationLandscapeLeft);
        assert(taken.width == 1280 && taken.height == 589 && taken.exif == 3);
        """)
    }

    @Test func `should take a photo the way the simulator is held when it can say`() async throws {
        try await Self.run("""
        TakenPhoto taken = take(1280, 589, UIDeviceOrientationLandscapeLeft, UIInterfaceOrientationPortrait);
        assert(taken.width == 1280 && taken.height == 589 && taken.exif == 1);
        """)
    }

    /// Runs `assertions` on a 64 × 48 `photo` taken for request 42.
    private static func run(_ assertions: String) async throws {
        let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let file = scratch.appending(path: "VirtualCameraPhotoTest.m")
        try """
        #import "SimCamFakePhoto.h"
        #import "SimCamOrientation.h"
        #import <ImageIO/ImageIO.h>
        #import <objc/message.h>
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

        int main(void) {
          @autoreleasepool {
            CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(NULL, 64, 48, 8, 0, rgb,
                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
            CGImageRef image = CGBitmapContextCreateImage(context);
            SimCamFakePhoto *photo = [[SimCamFakePhoto alloc] initWithCGImage:image exifOrientation:6 uniqueID:42];
            \(assertions)
          }
          return 0;
        }
        """.write(to: file, atomically: true, encoding: .utf8)

        let binary = scratch.appending(path: "VirtualCameraPhotoTest")
        let compile = Process()
        compile.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        compile.arguments = ["--sdk", "macosx", "clang", "-fobjc-arc", "-w", "-target", "\(architecture)-apple-ios18.0-macabi"]
            + ["Foundation", "AVFoundation", "CoreMedia", "CoreGraphics", "ImageIO", "UIKit"].flatMap { ["-framework", $0] }
            + ["-iframeworkwithsysroot", uiKit, "-Wl,-F\(uiKit)", "-I", sources.path, file.path]
            + ["SimCamFakePhoto.m", "SimCamOrientation.m"].map { sources.appending(path: $0).path } + ["-o", binary.path]
        try #require(try await exitStatus(of: compile) == 0)

        let run = Process()
        run.executableURL = binary
        #expect(try await exitStatus(of: run) == 0)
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
