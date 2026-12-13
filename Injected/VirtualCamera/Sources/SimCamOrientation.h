#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// How the app is showing, or unknown before a scene is active. Off the main
/// thread, where scenes can't be read, the answer last given on it.
UIInterfaceOrientation SimCamInterfaceOrientation(void);

/// How a phone showing `interface` is being held. `reported` wins when it names
/// one of the four ways up. A simulator nobody has rotated reports unknown,
/// which an upright phone never does.
UIDeviceOrientation SimCamHeldOrientation(UIDeviceOrientation reported,
                                          UIInterfaceOrientation interface);

/// A real iPhone camera hands back "sensor" pixels: always landscape, with the
/// rotation needed to display them upright carried in EXIF (portrait = 6/"Right",
/// upside-down = 8/"Left", landscape-left = 1/"Up", landscape-right = 3/"Down").
/// Apps honour that EXIF, crop the pixels as landscape before applying it
/// (expo-camera), or ignore it and re-derive the same rotation from
/// `UIDevice.orientation` (NativeScript's ui-cameraview). baguette's frame is
/// already upright, so rotate the pixels *away* by the amount the app will
/// rotate them back and stamp the matching EXIF: all three end up upright.
UIImage *SimCamSensorImage(UIImage *upright, UIDeviceOrientation held, int *exifOut);

NS_ASSUME_NONNULL_END
