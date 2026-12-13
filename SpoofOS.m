#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// 1. Spoof Objective-C UIDevice & NSProcessInfo APIs
static NSString *fakeSystemVersion(id self, SEL _cmd) {
    return @"26.2"; // A more current version number
}

static NSOperatingSystemVersion fakeOperatingSystemVersion(id self, SEL _cmd) {
    return (NSOperatingSystemVersion){26, 2, 0};
}

// --- THIS IS THE CRITICAL MISSING HOOK ---
static BOOL fakeIsOperatingSystemAtLeastVersion(id self, SEL _cmd, NSOperatingSystemVersion version) {
    // Always claim to be on or above the requested version
    if (version.majorVersion > 26) return NO;
    if (version.majorVersion == 26 && version.minorVersion > 2) return NO;
    return YES; 
}
// -----------------------------------------

static NSString *fakeOperatingSystemVersionString(id self, SEL _cmd) {
    return @"Version 26.2 (Build 24D71)";
}

// 2. Hook SystemVersion.plist reads safely
static id (*orig_dictWithContentsOfFile)(id, SEL, NSString *);
static id hooked_dictWithContentsOfFile(id self, SEL _cmd, NSString *path) {
    id dict = orig_dictWithContentsOfFile(self, _cmd, path);
    if ([path isEqualToString:@"/System/Library/CoreServices/SystemVersion.plist"] && [dict isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *mut = [dict mutableCopy];
        mut[@"ProductVersion"] = @"26.2";
        mut[@"ProductBuildVersion"] = @"24D71";
        return mut;
    }
    return dict;
}

// 3. Rewrite outgoing HTTP User-Agent headers
static void (*orig_setValueForHTTPHeaderField)(id, SEL, NSString *, NSString *);
static void hooked_setValueForHTTPHeaderField(id self, SEL _cmd, NSString *value, NSString *field) {
    if (value && field && ([field caseInsensitiveCompare:@"User-Agent"] == NSOrderedSame)) {
        value = [value stringByReplacingOccurrencesOfString:@"18_0" withString:@"26_2"];
        value = [value stringByReplacingOccurrencesOfString:@"18.0" withString:@"26.2"];
    }
    orig_setValueForHTTPHeaderField(self, _cmd, value, field);
}

__attribute__((constructor))
static void initSpoof(void) {
    Method sysVer = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    if (sysVer) method_setImplementation(sysVer, (IMP)fakeSystemVersion);

    Method osVer = class_getInstanceMethod([NSProcessInfo class], @selector(operatingSystemVersion));
    if (osVer) method_setImplementation(osVer, (IMP)fakeOperatingSystemVersion);

    // Hook the critical method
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
