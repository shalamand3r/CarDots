#import <UIKit/UIKit.h>
#import "CarDotsModel.h"

@interface CarDotsView : UIView
- (instancetype)initWithSize:(CGSize)size orientation:(UIInterfaceOrientation)orientation pad:(BOOL)pad;
@property (nonatomic, readonly) UIInterfaceOrientation orientation;
@property (nonatomic) CGFloat largest; // points the full size of a dot by default
- (void)startOver; // forgets the drive so far
- (void)turnToSize:(CGSize)size orientation:(UIInterfaceOrientation)orientation; // keeps the drive
- (void)step:(CDSample)sample at:(NSTimeInterval)now;
- (void)move:(CDMotion)motion at:(NSTimeInterval)now; // without the sensors
- (void)appearIn:(NSTimeInterval)duration;
- (void)disappear:(void (^)(void))completion;
@end
