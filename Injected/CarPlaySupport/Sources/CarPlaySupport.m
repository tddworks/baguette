// CarPlaySupport — loaded into the simulator's CarPlay processes through
// the device's launchd DYLD_INSERT_LIBRARIES (see SimulatorCarConnection).
//
// The simulator runtime's CarKit and CarPlaySupport lack two methods that
// a real CarPlay session answers. DashBoard asks the first while drawing the
// wallpaper (-[DBEnvironmentConfiguration effectiveVehicleAppearancePreference]
// → -[CARSession appearancePreference]) and the CarPlay app dies on the
// unrecognized selector; CarPlayTemplateUIHost asks the second. Each is
// added only where the class exists and lacks it, so every other process
// that loads this dylib is untouched.
//
// Research: docs/features/carplay/design.md.
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>

/// The vehicle has no appearance preference of its own: follow the phone.
static NSInteger CPSAppearancePreference(id self, SEL _cmd) { return 0; }

/// A simulated car can't share destinations.
static BOOL CPSVehicleSupportsDestinationSharing(id self, SEL _cmd) { return NO; }

static void CPSAdd(const char *className, const char *selector, IMP imp, const char *types) {
    Class cls = objc_getClass(className);
    SEL sel = sel_registerName(selector);
    if (cls && !class_getInstanceMethod(cls, sel)) class_addMethod(cls, sel, imp, types);
}

/// Called for every image as it loads, so a class that arrives after this
/// dylib is patched too.
static void CPSPatch(const struct mach_header *header, intptr_t slide) {
    CPSAdd("CARSession", "appearancePreference", (IMP)CPSAppearancePreference, "q16@0:8");
    CPSAdd("CPSTemplateInstance", "vehicleSupportsDestinationSharing",
           (IMP)CPSVehicleSupportsDestinationSharing, "B16@0:8");
}

/// Exported so the build can tell a compiled dylib from an empty stub.
__attribute__((visibility("default"))) const char *CarPlaySupportVersion = "1";

__attribute__((constructor)) static void CPSLoad(void) {
    _dyld_register_func_for_add_image(CPSPatch);
}
