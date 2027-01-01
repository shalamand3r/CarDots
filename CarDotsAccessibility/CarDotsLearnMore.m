#import "CarDotsLearnMore.h"
#import <dlfcn.h>
#import "../CarDotsSettings.h"
#import "../CarDotsView.h"

@interface OBButtonTray : UIView
- (void)addButton:(UIButton *)button;
@end

@interface OBBoldTrayButton : UIButton
+ (instancetype)boldButton;
@end

@interface OBWelcomeController : UIViewController
- (instancetype)initWithTitle:(NSString *)title detailText:(NSString *)detail icon:(UIImage *)icon contentLayout:(NSInteger)layout;
- (void)addBulletedListItemWithTitle:(NSString *)title description:(NSString *)description image:(UIImage *)image;
@property (readonly) UIView *contentView;
@property (readonly) OBButtonTray *buttonTray;
@end

#pragma mark - The drawing

static const CGSize CarDotsPicture = { 886, 1000 };
static const CGFloat CarDotsPoint = 886 / 393.0;

typedef struct { double there, back, takes, ease, speed, length; } CarDotsClip;
static const CarDotsClip CarDotsTurning = { 8, 82, 64, 20, 8.86, 159 };
static const CarDotsClip CarDotsSpeeding = { -2.5, 59, 47, 16, 11.2, 135 };

@interface CarDotsDrive : UIView
- (instancetype)initWithPage:(int)page;
@end

@implementation CarDotsDrive {
    BOOL _turning;
    NSTimeInterval _began;
    UIView *_phone;
    CarDotsView *_dots;
    CADisplayLink *_link;
}

- (instancetype)initWithPage:(int)page {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _turning = page == 1;
    self.userInteractionEnabled = NO;
    UIColor *back = [UIColor colorWithDynamicProvider:^(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:111 / 255.0 green:182 / 255.0 blue:1 alpha:1] : [UIColor colorWithRed:186 / 255.0 green:221 / 255.0 blue:1 alpha:1];
    }];
    UIColor *front = [UIColor colorWithDynamicProvider:^(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:57 / 255.0 green:126 / 255.0 blue:208 / 255.0 alpha:1] : [UIColor colorWithRed:98 / 255.0 green:151 / 255.0 blue:208 / 255.0 alpha:1];
    }];

    _phone = [UIView new];
    _phone.bounds = CGRectMake(0, 6, CarDotsPicture.width, CarDotsPicture.height - 6);
    _phone.backgroundColor = back;
    _phone.layer.cornerRadius = 150;
    _phone.layer.cornerCurve = kCACornerCurveContinuous;
    _phone.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner; // the rest of the phone is below the picture
    _phone.clipsToBounds = YES;
    [self addSubview:_phone];

    UIView *frame = [[UIView alloc] initWithFrame:CGRectMake(131, 134, 636, 496)];
    frame.layer.cornerRadius = 80;
    frame.layer.cornerCurve = kCACornerCurveContinuous;
    frame.backgroundColor = front;
    [_phone addSubview:frame];
    UIView *sky = [[UIView alloc] initWithFrame:CGRectMake(42, 42, 552, 412)];
    sky.layer.cornerRadius = 40;
    sky.layer.cornerCurve = kCACornerCurveContinuous;
    sky.backgroundColor = back;
    sky.clipsToBounds = YES;
    [frame addSubview:sky];
    UIView *sun = [[UIView alloc] initWithFrame:CGRectMake(95, 81, 126, 126)];
    sun.layer.cornerRadius = 63;
    sun.backgroundColor = front;
    [sky addSubview:sun];
    UIBezierPath *hills = [UIBezierPath bezierPath];
    [hills moveToPoint:CGPointMake(0, 338)];
    [hills addLineToPoint:CGPointMake(84, 263)];
    [hills addQuadCurveToPoint:CGPointMake(148, 263) controlPoint:CGPointMake(116, 240)];
    [hills addLineToPoint:CGPointMake(203, 312)];
    [hills addLineToPoint:CGPointMake(328, 201)];
    [hills addQuadCurveToPoint:CGPointMake(408, 201) controlPoint:CGPointMake(367, 170)];
    [hills addLineToPoint:CGPointMake(552, 338)];
    [hills addLineToPoint:CGPointMake(552, 412)];
    [hills addLineToPoint:CGPointMake(0, 412)];
    [hills closePath];
    UIView *land = [[UIView alloc] initWithFrame:sky.bounds];
    land.backgroundColor = front;
    CAShapeLayer *shape = [CAShapeLayer layer];
    shape.path = hills.CGPath;
    land.layer.mask = shape;
    [sky addSubview:land];
    const CGFloat lines[][2] = { { 707, 443 }, { 803, 602 }, { 899, 273 } };
    for (int i = 0; i < 3; i++) {
        UIView *line = [[UIView alloc] initWithFrame:CGRectMake(135, lines[i][0], lines[i][1], 40)];
        line.layer.cornerRadius = 20;
        line.backgroundColor = front;
        [_phone addSubview:line];
    }

    CGSize screen = { 393, 852 };
    _dots = [[CarDotsView alloc] initWithSize:screen orientation:UIInterfaceOrientationPortrait pad:NO];
    _dots.largest = 24 / CarDotsPoint;
    _dots.transform = CGAffineTransformMakeScale(CarDotsPoint, CarDotsPoint);
    _dots.center = CGPointMake(screen.width / 2 * CarDotsPoint, screen.height / 2 * CarDotsPoint + 96); // where they start in the videos
    [_phone addSubview:_dots];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat scale = MIN(size.width / CarDotsPicture.width, size.height / CarDotsPicture.height);
    _phone.transform = CGAffineTransformMakeScale(scale, scale);
    _phone.center = CGPointMake(size.width / 2, size.height / 2 + 3 * scale);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate]; // it holds on to this view so only while it is on screen
    _link = nil;
    if (!self.window) return;
    [_dots startOver];
    [_dots appearIn:0];
    _began = CACurrentMediaTime();
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link {
    NSTimeInterval now = CACurrentMediaTime();
    CarDotsClip clip = _turning ? CarDotsTurning : CarDotsSpeeding;
    double frame = fmod((now - _began) * 24, clip.length);
    double speed = [self push:frame - clip.there of:clip] - [self push:frame - clip.back of:clip]; // of the picture per frame
    double push = speed * 24 / CarDotsPoint / (13 * 60); // the dots do 13 points per 1/60 s at full speed
    CDMotion motion = { .valid = true };
    if (_turning) motion.vx = motion.sx = push;
    else motion.vy = -push, motion.sy = -push * 2; // down first
    [_dots move:motion at:now];
}

- (double)push:(double)frame of:(CarDotsClip)clip {
    if (frame <= 0 || frame >= clip.takes) return 0;
    double ease = MIN(1, MIN(frame, clip.takes - frame) / clip.ease);
    return clip.speed * ease * ease * (3 - 2 * ease);
}

@end

#pragma mark - The pages

@implementation CarDotsLearnMore

+ (void)showOnce {
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:CARDOTS_SETTINGS];
    if ([settings boolForKey:@"learned"]) return;
    [settings setBool:YES forKey:@"learned"];
    [self show];
}

+ (void)show {
    dlopen("/System/Library/PrivateFrameworks/OnBoardingKit.framework/OnBoardingKit", RTLD_LAZY);
    if (![NSClassFromString(@"OBWelcomeController") instancesRespondToSelector:@selector(initWithTitle:detailText:icon:contentLayout:)]) return;
    UIWindow *window;
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] && scene.activationState == UISceneActivationStateForegroundActive) window = scene.keyWindow ?: window;
    }
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    UINavigationController *sheet = [[NSClassFromString(@"OBNavigationController") ?: UINavigationController.class alloc] initWithRootViewController:[self page:0]];
    [top presentViewController:sheet animated:YES completion:nil];
}

+ (OBWelcomeController *)page:(int)number {
    NSString *title = CarDotsText(@[@"Vehicle Motion Cues", @"When the vehicle turns, dots move side to side.", @"When the vehicle changes speed, dots move forward and backward."][number]);
    UIImage *icon = number ? nil : [self icon];
    OBWelcomeController *page = [[NSClassFromString(@"OBWelcomeController") alloc] initWithTitle:title detailText:nil icon:icon contentLayout:number ? 1 : 2];
    __weak OBWelcomeController *weakPage = page;
    UIAction *close = [UIAction actionWithHandler:^(UIAction *action) { [weakPage dismissViewControllerAnimated:YES completion:nil]; }];
    page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel primaryAction:close];

    BOOL pad = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    if (!number) {
        page.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeGeneric;
        UIImageSymbolConfiguration *look = [UIImageSymbolConfiguration configurationWithPointSize:pad ? 60 : 40 weight:UIImageSymbolWeightMedium scale:UIImageSymbolScaleMedium];
        UIImage *waves = [UIImage systemImageNamed:@"water.waves" withConfiguration:look];
        if (!waves) { // not in ios 15
            UIImage *file = [UIImage imageWithContentsOfFile:CarDotsFile(@"MotionCuesWaves.png")];
            if (file) waves = [[UIImage imageWithCGImage:file.CGImage scale:pad ? 3 : 4.5 orientation:UIImageOrientationUp] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
        NSString *text = [NSString stringWithFormat:@"Dots appearing near %@ screen edges move with vehicle motion and may help reduce motion sickness.", pad ? @"iPad" : @"iPhone"];
        [page addBulletedListItemWithTitle:CarDotsText(@"May Help Reduce Motion Sickness") description:CarDotsText(text) image:waves];
    } else {
        CarDotsDrive *drive = [[CarDotsDrive alloc] initWithPage:number];
        drive.translatesAutoresizingMaskIntoConstraints = NO;
        UIView *content = page.contentView;
        content.backgroundColor = UIColor.systemGroupedBackgroundColor;
        content.clipsToBounds = YES;
        [content addSubview:drive];
        [NSLayoutConstraint activateConstraints:@[
            [drive.topAnchor constraintEqualToAnchor:content.topAnchor constant:pad ? 10 : 0],
            [drive.heightAnchor constraintEqualToAnchor:content.heightAnchor],
            [drive.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],
            [drive.widthAnchor constraintEqualToAnchor:content.widthAnchor multiplier:pad ? 0.8 : 1],
        ]];
    }

    OBBoldTrayButton *button = [NSClassFromString(@"OBBoldTrayButton") boldButton];
    [button setTitle:CarDotsText(number == 2 ? @"Done" : @"Continue") forState:UIControlStateNormal];
    [button addAction:[UIAction actionWithHandler:^(UIAction *action) {
        if (number == 2) [weakPage dismissViewControllerAnimated:YES completion:nil];
        else [weakPage.navigationController pushViewController:[CarDotsLearnMore page:number + 1] animated:YES];
    }] forControlEvents:UIControlEventTouchUpInside];
    [page.buttonTray addButton:button];
    return page;
}

+ (UIImage *)icon {
    UIImage *dots = [UIImage imageWithContentsOfFile:CarDotsFile(@"MotionCuesDots.png")];
    if (!dots) return nil;
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(80, 80)] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [dots drawInRect:CGRectMake(8, 8, 64, 64)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@end
