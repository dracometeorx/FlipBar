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
        return [self available] && [self options:@[@"org.flipbar.FlipBar"]] != nil;
    } @catch (NSException *exception) { return NO; }
}
- (BOOL)begin:(NSArray<NSString *> *)allowed reply:(void (^)(BOOL))reply {
    if (![FBVisibility available] || ![allowed containsObject:NSBundle.mainBundle.bundleIdentifier]) return NO;
    // Overlap new-before-old: keep _activeLease alive until the replacement activates
    // so hidden menu bar icons never briefly flash back during allowlist refreshes.
    // Swap and invalidate old directly on the completion callback thread (outside the lock)
    // to eliminate the multi-frame main-queue hop during overlap.
    id<FBLease> stalePending = nil;
    id<FBLease> next = nil;
    NSUInteger gen = 0;
    @try {
        id options = [FBVisibility options:allowed];
        if (!options) return NO;
        next = [[leaseClass alloc] init];
        if (!next) return NO;
        @synchronized(self) {
            stalePending = _pendingLease;
            gen = ++_generation;
            _pendingLease = next;
        }
        FBInvalidateQuietly(stalePending);
        __weak typeof(self) weakSelf = self;
        [next activateWithConfiguration:options completionHandler:^(NSError *error) {
            BOOL ok = error == nil;
            __strong typeof(self) strongSelf = weakSelf;
            if (!strongSelf) {
                FBInvalidateQuietly(next);
                return;
            }
            id<FBLease> toInvalidate = nil;
            BOOL isCurrent = NO;
            @synchronized(strongSelf) {
                if (gen != strongSelf->_generation) {
                    toInvalidate = next;
                } else {
                    isCurrent = YES;
                    strongSelf->_pendingLease = nil;
                    if (ok) {
                        toInvalidate = strongSelf->_activeLease;
                        strongSelf->_activeLease = next;
                    } else {
                        toInvalidate = next;
                    }
                }
            }
            FBInvalidateQuietly(toInvalidate);
            if (!isCurrent) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                reply(ok);
            });
        }];
        return YES;
    } @catch (NSException *exception) {
        id<FBLease> toDrop = nil;
        @synchronized(self) {
            if (_pendingLease == next) _pendingLease = nil;
            toDrop = next;
        }
        FBInvalidateQuietly(toDrop);
        return NO;
    }
}
- (void)stop {
    id<FBLease> pending = nil;
    id<FBLease> active = nil;
    @synchronized(self) {
        _generation += 1;
        pending = _pendingLease;
        active = _activeLease;
        _pendingLease = nil;
        _activeLease = nil;
    }
    FBInvalidateQuietly(pending);
    FBInvalidateQuietly(active);
}
- (void)dealloc { [self stop]; }
@end
