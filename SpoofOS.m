#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <sys/sysctl.h>
#import <dlfcn.h>

// Pointer to CydiaSubstrate's MSHookFunction bundled in LiveContainer
static void (*MSHookFunctionPtr)(void *symbol, void *replace, void **result);

// 1. Hook sysctlbyname via MSHookFunction
static int (*orig_sysctlbyname)(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int hooked_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (name != NULL) {
        if (strcmp(name, "kern.osversion") == 0) {
            const char *fakeBuild = "24D71";
            size_t len = strlen(fakeBuild) + 1;
            if (oldlenp) *oldlenp = len;
            if (oldp) memcpy(oldp, fakeBuild, len);
            return 0;
        }
        if (strcmp(name, "kern.osrelease") == 0) {
            const char *fakeKernel = "26.2.0";
            size_t len = strlen(fakeKernel) + 1;
            if (oldlenp) *oldlenp = len;
            if (oldp) memcpy(oldp, fakeKernel, len);
            return 0;
        }
    }
    return orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
}

// 2. Hook SystemVersion.plist reads
static NSDictionary *(*orig_dictWithContentsOfFile)(id, SEL, NSString *);
static NSDictionary *hooked_dictWithContentsOfFile(id self, SEL _cmd, NSString *path) {
    NSDictionary *dict = orig_dictWithContentsOfFile(self, _cmd, path);
    if ([path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && dict) {
        NSMutableDictionary *mut = [dict mutableCopy];
        mut[@"ProductVersion"] = @"27.2.1";
        mut[@"ProductBuildVersion"] = @"24D71";
        return mut;
    }
    return dict;
}

// 3. Spoof UIDevice & NSProcessInfo
static NSString *fakeSystemVersion(id self, SEL _cmd) { return @"27.2.1"; }
static NSOperatingSystemVersion fakeOperatingSystemVersion(id self, SEL _cmd) {
    return (NSOperatingSystemVersion){27, 2, 1};
}
static NSString *fakeOperatingSystemVersionString(id self, SEL _cmd) {
    return @"Version 27.2.1 (Build 24D71)";
}

__attribute__((constructor))
static void initSpoof(void) {
    // Load MSHookFunction dynamically from LiveContainer's CydiaSubstrate
    void *sub = dlopen("@rpath/CydiaSubstrate.framework/CydiaSubstrate", RTLD_NOW);
    if (!sub) sub = dlopen("/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate", RTLD_NOW);
    if (sub) {
        MSHookFunctionPtr = dlsym(sub, "MSHookFunction");
        if (MSHookFunctionPtr) {
            void *sym = dlsym(RTLD_DEFAULT, "sysctlbyname");
            if (sym) MSHookFunctionPtr(sym, (void *)hooked_sysctlbyname, (void **)&orig_sysctlbyname);
        }
    }

    Method sysVer = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    if (sysVer) method_setImplementation(sysVer, (IMP)fakeSystemVersion);

    Method osVer = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersion));
    if (osVer) method_setImplementation(osVer, (IMP)fakeOperatingSystemVersion);

    Method osVerStr = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersionString));
    if (osVerStr) method_setImplementation(osVerStr, (IMP)fakeOperatingSystemVersionString);

    Method dictFile = class_getClassMethod([NSDictionary class], @selector(dictionaryWithContentsOfFile:));
    if (dictFile) {
        orig_dictWithContentsOfFile = (void *)method_getImplementation(dictFile);
        method_setImplementation(dictFile, (IMP)hooked_dictWithContentsOfFile);
    }
}
