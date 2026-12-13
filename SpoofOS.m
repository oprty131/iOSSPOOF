#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#import "fishhook.h"

// --- 1. Hook C-level sysctl (kern.osversion) ---
static int (*orig_sysctl)(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen);
static int hooked_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    int ret = orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    if (namelen == 2 && name[0] == CTL_KERN && name[1] == KERN_OSVERSION && oldp != NULL) {
        char *version = (char *)oldp;
        if (strstr(version, "18.")) {
            snprintf(version, *oldlenp, "%s", "27.2.1");
        }
    }
    return ret;
}

// --- 2. Hook C-level uname (release version) ---
static int (*orig_uname)(struct utsname *);
static int hooked_uname(struct utsname *buf) {
    int ret = orig_uname(buf);
    if (strstr(buf->release, "24.")) {
        snprintf(buf->release, sizeof(buf->release), "%s", "Darwin Kernel Version 27.2.1: Mon Dec 13 18:51:00 PST 2027; root:xnu-11215.1.12~1/RELEASE_ARM64_T8103");
    }
    return ret;
}

// --- 3. Objective-C API Spoofing (UIDevice, NSProcessInfo) ---
static NSString *fakeSystemVersion(id self, SEL _cmd) {
    return @"27.2.1";
}

static NSOperatingSystemVersion fakeOperatingSystemVersion(id self, SEL _cmd) {
    return (NSOperatingSystemVersion){27, 2, 1};
}

static BOOL fakeIsOperatingSystemAtLeastVersion(id self, SEL _cmd, NSOperatingSystemVersion version) {
    if (version.majorVersion > 27) return NO;
    if (version.majorVersion == 27 && version.minorVersion > 2) return NO;
    if (version.majorVersion == 27 && version.minorVersion == 2 && version.patchVersion > 1) return NO;
    return YES;
}

static NSString *fakeOperatingSystemVersionString(id self, SEL _cmd) {
    return @"Version 27.2.1 (Build 24D71)";
}

// --- 4. Hook SystemVersion.plist reads ---
static id (*orig_dictWithContentsOfFile)(id, SEL, NSString *);
static id hooked_dictWithContentsOfFile(id self, SEL _cmd, NSString *path) {
    id dict = orig_dictWithContentsOfFile(self, _cmd, path);
    if ([path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [dict isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [dict mutableCopy];
        mut[@"ProductVersion"] = @"27.2.1";
        mut[@"ProductBuildVersion"] = @"24D71";
        return mut;
    }
    return dict;
}

// --- 5. Hook User-Agent headers ---
static void (*orig_setValueForHTTPHeaderField)(id, SEL, NSString *, NSString *);
static void hooked_setValueForHTTPHeaderField(id self, SEL _cmd, NSString *value, NSString *field) {
    if (value && field && ([field caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame)) {
        value = [value stringByReplacingOccurrencesOfString:@"18_0" withString:@"27_2_1"];
        value = [value stringByReplacingOccurrencesOfString:@"18.0" withString:@"27.2.1"];
    }
    orig_setValueForHTTPHeaderField(self, _cmd, value, field);
}

// --- Constructor: Apply all hooks ---
__attribute__((constructor))
static void initSpoof(void) {
    // Use fishhook to hook C functions
    struct rebinding sysctl_rebind = {"sysctl", hooked_sysctl, (void **)&orig_sysctl};
    struct rebinding uname_rebind = {"uname", hooked_uname, (void **)&orig_uname};
    struct rebinding rebindings[] = {sysctl_rebind, uname_rebind};
    rebind_symbols(rebindings, 2);

    // Hook Objective-C APIs
    Method sysVer = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    if (sysVer) method_setImplementation(sysVer, (IMP)fakeSystemVersion);

    Method osVer = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersion));
    if (osVer) method_setImplementation(osVer, (IMP)fakeOperatingSystemVersion);

    Method isAtLeast = class_getInstanceMethod([NSProcessInfo class], @selector(isOperatingSystemAtLeastVersion:));
    if (isAtLeast) method_setImplementation(isAtLeast, (IMP)fakeIsOperatingSystemAtLeastVersion);

    Method osVerStr = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersionString));
    if (osVerStr) method_setImplementation(osVerStr, (IMP)fakeOperatingSystemVersionString);

    Method dictFile = class_getClassMethod([NSDictionary class], @selector(dictionaryWithContentsOfFile:));
    if (dictFile) {
        orig_dictWithContentsOfFile = (void *)method_getImplementation(dictFile);
        method_setImplementation(dictFile, (IMP)hooked_dictWithContentsOfFile);
    }

    Method setHeader = class_getInstanceMethod([NSMutableURLRequest class], @selector(setValue:forHTTPHeaderField:));
    if (setHeader) {
        orig_setValueForHTTPHeaderField = (void *)method_getImplementation(setHeader);
        method_setImplementation(setHeader, (IMP)hooked_setValueForHTTPHeaderField);
    }
}
