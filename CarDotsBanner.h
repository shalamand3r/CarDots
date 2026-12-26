#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, CarDotsBannerIcon) { CarDotsBannerCar, CarDotsBannerDots, CarDotsBannerSlash };

@interface CarDotsBanner : NSObject
+ (void)show:(CarDotsBannerIcon)icon on:(BOOL)on turnOff:(void (^)(void))turnOff; // no button without turnoff
+ (void)hide;
@end
