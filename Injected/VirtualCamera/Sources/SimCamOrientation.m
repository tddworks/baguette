#import "SimCamOrientation.h"

UIInterfaceOrientation SimCamInterfaceOrientation(void) {
    static _Atomic UIInterfaceOrientation last = UIInterfaceOrientationUnknown;
    if (!NSThread.isMainThread) return last;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        last = ((UIWindowScene *)scene).interfaceOrientation;
        break;
    }
    return last;
}

UIDeviceOrientation SimCamHeldOrientation(UIDeviceOrientation reported,
                                          UIInterfaceOrientation interface) {
    if (UIDeviceOrientationIsValidInterfaceOrientation(reported)) return reported;
    switch (interface) {
        case UIInterfaceOrientationPortraitUpsideDown: return UIDeviceOrientationPortraitUpsideDown;
        // Interface and device landscape are mirror images of each other.
        case UIInterfaceOrientationLandscapeLeft:      return UIDeviceOrientationLandscapeRight;
        case UIInterfaceOrientationLandscapeRight:     return UIDeviceOrientationLandscapeLeft;
        default:                                       return UIDeviceOrientationPortrait;
    }
}

UIImage *SimCamSensorImage(UIImage *upright, UIDeviceOrientation held, int *exifOut) {
    UIImageOrientation drawAs = UIImageOrientationUp;  // inverse of what the app applies
    int exif = 1;
    switch (held) {
        case UIDeviceOrientationPortrait:           exif = 6; drawAs = UIImageOrientationLeft;  break;
        case UIDeviceOrientationPortraitUpsideDown: exif = 8; drawAs = UIImageOrientationRight; break;
        case UIDeviceOrientationLandscapeRight:     exif = 3; drawAs = UIImageOrientationDown;  break;
        default: break;  // landscape-left: sensor orientation, EXIF 1
    }
    *exifOut = exif;
    if (drawAs == UIImageOrientationUp || upright.CGImage == NULL) return upright;

    UIImage *oriented = [UIImage imageWithCGImage:upright.CGImage scale:1 orientation:drawAs];
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    format.opaque = YES;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    CGSize size = oriented.size;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [oriented drawInRect:CGRectMake(0, 0, size.width, size.height)];
    }];
}
