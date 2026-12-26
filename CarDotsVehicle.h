#import <Foundation/Foundation.h>

@interface CarDotsVehicle : NSObject
@property (nonatomic, copy) void (^onChange)(void);
@property (nonatomic, readonly) BOOL inVehicle;
- (void)start;
- (void)stop; // keeps the last answer until the next start has a better one
- (void)forget; // the next drive is a new one
@end
