#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// The optional macOS 27 visibility mechanism is confined to this adapter.
@interface FBVisibility : NSObject
+ (BOOL)available;
+ (BOOL)checkConfiguration;
- (BOOL)begin:(NSArray<NSString *> *)allowed reply:(void (^)(BOOL success))reply;
- (void)stop;
@end
NS_ASSUME_NONNULL_END
