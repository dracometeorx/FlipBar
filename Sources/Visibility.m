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

static void FBInvalidateQuietly(id<FBLease> lease) {
    if (!lease) return;
    @try {
        [lease invalidate];
    } @catch (NSException *exception) {
    }
}

@implementation FBVisibility {
    id<FBLease> _activeLease;
    id<FBLease> _pendingLease;
    NSUInteger _generation;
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
    if (![FBVisibility available] || ![allowed containsObject:NSBundle.mainBundle.bundleIdentifier]) return NO;
    // Overlap new-before-old: keep _activeLease alive until the replacement activates
    // so hidden menu bar icons never briefly flash back during allowlist refreshes.
    id<FBLease> stalePending = _pendingLease;
    _pendingLease = nil;
    FBInvalidateQuietly(stalePending);

    id<FBLease> next = nil;
    @try {
        id options = [FBVisibility options:allowed];
        if (!options) return NO;
        next = [[leaseClass alloc] init];
        if (!next) return NO;
        NSUInteger gen = ++_generation;
        _pendingLease = next;
        __weak typeof(self) weakSelf = self;
        [next activateWithConfiguration:options completionHandler:^(NSError *error) {
            BOOL ok = error == nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(self) strongSelf = weakSelf;
                if (!strongSelf || gen != strongSelf->_generation) {
                    FBInvalidateQuietly(next);
                    return;
                }
                strongSelf->_pendingLease = nil;
                if (ok) {
                    id<FBLease> old = strongSelf->_activeLease;
                    strongSelf->_activeLease = next;
                    FBInvalidateQuietly(old);
                    reply(YES);
                } else {
                    FBInvalidateQuietly(next);
                    reply(NO);
                }
            });
        }];
        return YES;
    } @catch (NSException *exception) {
        FBInvalidateQuietly(next);
        _pendingLease = nil;
        return NO;
    }
}
- (void)stop {
    _generation += 1;
    id<FBLease> pending = _pendingLease;
    id<FBLease> active = _activeLease;
    _pendingLease = nil;
    _activeLease = nil;
    FBInvalidateQuietly(pending);
    FBInvalidateQuietly(active);
}
- (void)dealloc { [self stop]; }
@end
