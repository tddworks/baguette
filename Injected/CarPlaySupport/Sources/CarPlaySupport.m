// CarPlaySupport — loaded into the simulator's CarPlay processes through
// the device's launchd DYLD_INSERT_LIBRARIES (see SimulatorCarConnection).
//
// The simulator runtime's CarKit and CarPlaySupport lack two methods that
// a real CarPlay session answers. DashBoard asks the first while drawing the
// wallpaper (-[DBEnvironmentConfiguration effectiveVehicleAppearancePreference]
// → -[CARSession appearancePreference]) and the CarPlay app dies on the
// unrecognized selector; CarPlayTemplateUIHost asks the second.
//
// Two rules, each learned from a broken simulator:
//
// - It is armed device-wide, so every process in the guest loads it. Outside
//   CarPlay's own processes it returns before touching the runtime. (Calling
//   objc_getClass from an objc_addLoadImageFunc callback — which holds the
//   runtime lock — once aborted every new process in the guest.)
// - Inside them it dlopens the frameworks that define the classes first:
//   dlopen returns only once the runtime has registered their classes, so
//   the lookup can't miss. dyld's add-image callback alone ran before that
//   for some launches, found no class, and patched nothing.
//
// Research: docs/features/carplay/design.md.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <stdlib.h>
#import <string.h>

/// The vehicle has no appearance preference of its own: follow the phone.
static NSInteger CPSAppearancePreference(id self, SEL _cmd) { return 0; }

/// A simulated car can't share destinations.
static BOOL CPSVehicleSupportsDestinationSharing(id self, SEL _cmd) { return NO; }

static os_log_t CPSLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("com.tddworks.baguette.carplay", "patch"); });
    return log;
}

static void CPSAdd(const char *className, const char *selector, IMP imp, const char *types) {
    Class cls = objc_getClass(className);
    SEL sel = sel_registerName(selector);
    if (!cls || class_getInstanceMethod(cls, sel)) return;
    if (class_addMethod(cls, sel, imp, types)) {
        os_log(CPSLog(), "added -[%{public}s %{public}s]", className, selector);
    }
}

static void CPSPatch(void) {
    CPSAdd("CARSession", "appearancePreference", (IMP)CPSAppearancePreference, "q16@0:8");
    CPSAdd("CPSTemplateInstance", "vehicleSupportsDestinationSharing",
           (IMP)CPSVehicleSupportsDestinationSharing, "B16@0:8");
}

/// Backup for a framework that arrives after launch.
static void CPSImageAdded(const struct mach_header *header, intptr_t slide) { CPSPatch(); }

static BOOL CPSIsCarPlayProcess(void) {
    const char *name = getprogname();
    return name && (strcmp(name, "CarPlay") == 0 || strcmp(name, "CarPlayTemplateUIHost") == 0);
}

/// Exported so the build can tell a compiled dylib from an empty stub.
__attribute__((visibility("default"))) const char *CarPlaySupportVersion = "3";

__attribute__((constructor)) static void CPSLoad(void) {
    if (!CPSIsCarPlayProcess()) return;
    dlopen("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/CarPlaySupport.framework/CarPlaySupport", RTLD_NOW);
    CPSPatch();
    _dyld_register_func_for_add_image(CPSImageAdded);
    os_log(CPSLog(), "CarPlaySupport loaded into %{public}s", getprogname());
}
