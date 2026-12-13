#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <sys/sysctl.h>
#import <string.h>

#define DYLD_INTERPOSE(_replacement,_replacee) \
   __attribute__((used)) static struct{ const void* replacement; const void* replacee; } _interpose_##_replacee \
            __attribute__ ((section ("__DATA,__interpose"))) = { (const void*)(unsigned long)&_replacement, (const void*)(unsigned long)&_replacee };

int hooked_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (name != NULL) {
        if (strcmp(name, "kern.osversion") == 0) {
            const char *fakeBuild = "24D71"; // iOS 27.2.1 build
            size_t len = strlen(fakeBuild) + 1;
            if (oldlenp) *oldlenp = len;
            if (oldp && *oldlenp >= len) strcpy((char *)oldp, fakeBuild);
            return 0;
        }
        if (strcmp(name, "kern.osrelease") == 0) {
            const char *fakeKernel = "26.2.0";
            size_t len = strlen(fakeKernel) + 1;
            if (oldlenp) *oldlenp = len;
            if (oldp && *oldlenp >= len) strcpy((char *)oldp, fakeKernel);
            return 0;
        }
    }
    return sysctlbyname(name, oldp, oldlenp, newp, newlen);
}
DYLD_INTERPOSE(hooked_sysctlbyname, sysctlbyname)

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

static void (*orig_setValueForHTTPHeaderField)(id, SEL, NSString *, NSString *);
static void hooked_setValueForHTTPHeaderField(id self, SEL _cmd, NSString *value, NSString *field) {
    if (value && field && ([field caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame)) {
        NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"iOS [0-9]+\\.[0-9]+(\\.[0-9]+)?" options:0 error:nil];
        value = [regex stringByReplacingMatchesInString:value options:0 range:NSMakeRange(0, value.length) withTemplate:@"iOS 27.2.1"];
    }
    orig_setValueForHTTPHeaderField(self, _cmd, value, field);
}

__attribute__((constructor))
static void initSpoof(void) {
    Method sysVer = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    if (sysVer) method_setImplementation(sysVer, (IMP)fakeSystemVersion);

    Method osVer = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersion));
    if (osVer) method_setImplementation(osVer, (IMP)fakeOperatingSystemVersion);

    Method osVerStr = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersionString));
    if (osVerStr) method_setImplementation(osVerStr, (IMP)fakeOperatingSystemVersionString);

    Method setHeader = class_getInstanceMethod([NSMutableURLRequest class], @selector(setValue:forHTTPHeaderField:));
    if (setHeader) {
        orig_setValueForHTTPHeaderField = (void *)method_getImplementation(setHeader);
        method_setImplementation(setHeader, (IMP)hooked_setValueForHTTPHeaderField);
    }
}
