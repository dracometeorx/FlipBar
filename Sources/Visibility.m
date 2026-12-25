#import "Visibility.h"
#import <dlfcn.h>
#import <objc/runtime.h>

// Declaring the runtime messages on protocols keeps ARC's init ownership rules intact.
// No private framework is linked at build time.
@protocol FBOptions
- (instancetype)initWithAllowedSystemItems:(NSArray<NSNumber *> *)items
                 allowedBundleIdentifiers:(NSArray<NSString *> *)bundles;
@end
@protocol FBLease
- (void)activateWithConfiguration:(id)options completionHandler:(void (^)(NSError *))done;
- (void)invalidate;
@end
static Class configClass, leaseClass;

@implementation FBVisibility {
    id<FBLease> _lease;
}
+ (BOOL)available {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore",
                   RTLD_LAZY | RTLD_LOCAL)) {
            configClass = NSClassFromString(@"MBAssessmentModeConfiguration");
            leaseClass = NSClassFromString(@"MBAssessmentModeAssertion");
        }
    });
    return [configClass instancesRespondToSelector:@selector(initWithAllowedSystemItems:allowedBundleIdentifiers:)]
        && [leaseClass instancesRespondToSelector:@selector(activateWithConfiguration:completionHandler:)]
        && [leaseClass instancesRespondToSelector:@selector(invalidate)];
}
+ (id)options:(NSArray<NSString *> *)ids {
    // Keep all known system categories. macOS still decides which can remain.
    NSMutableArray *system = [NSMutableArray array];
    for (NSInteger i=0; i<32; ++i) [system addObject:@(i)];
    id<FBOptions> object = [configClass alloc];
    return [object initWithAllowedSystemItems:system.copy allowedBundleIdentifiers:ids];
}
+ (BOOL)checkConfiguration {
    @try {
        return [self available] && [self options:@[@"org.foldbar.FoldBar"]] != nil;
    } @catch (NSException *exception) { return NO; }
}
- (BOOL)begin:(NSArray<NSString *> *)allowed reply:(void (^)(BOOL))reply {
    [self stop];
    if (![FBVisibility available] || ![allowed containsObject:NSBundle.mainBundle.bundleIdentifier]) return NO;
    @try {
        id options = [FBVisibility options:allowed];
        if (!options) return NO;
        _lease = [[leaseClass alloc] init];
        if (!_lease) return NO;
        [_lease activateWithConfiguration:options completionHandler:^(NSError *error){
            BOOL ok = error == nil;
            dispatch_async(dispatch_get_main_queue(), ^{ reply(ok); });
        }];
        return YES;
    } @catch (NSException *exception) {
        [self stop];
        return NO;
    }
}
- (void)stop {
    id<FBLease> old = _lease;
    _lease = nil;
    @try { [old invalidate]; } @catch (NSException *exception) {}
}
- (void)dealloc { [self stop]; }
@end
