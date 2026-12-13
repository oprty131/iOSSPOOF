#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSString *fakeSystemVersion(id self, SEL _cmd) {
    return @"27.2.1";
}

static NSOperatingSystemVersion fakeOperatingSystemVersion(id self, SEL _cmd) {
    NSOperatingSystemVersion ver = {27, 2, 1};
    return ver;
}

static NSString *fakeOperatingSystemVersionString(id self, SEL _cmd) {
    return @"Version 27.2.1 (Build 24D71)";
}

__attribute__((constructor))
static void initSpoof(void) {
    Method sysVer = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    if (sysVer) {
        method_setImplementation(sysVer, (IMP)fakeSystemVersion);
    }

    Method osVer = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersion));
    if (osVer) {
        method_setImplementation(osVer, (IMP)fakeOperatingSystemVersion);
    }

    Method osVerStr = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersionString));
    if (osVerStr) {
        method_setImplementation(osVerStr, (IMP)fakeOperatingSystemVersionString);
    }
}
