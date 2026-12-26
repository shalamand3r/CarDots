#import <CoreMotion/CoreMotion.h>
#import <UIKit/UIKit.h>
#import <notify.h>
#import "CarDotsBanner.h"
#import "CarDotsDemo.h"
#import "CarDotsSettings.h"
#import "CarDotsVehicle.h"
#import "CarDotsView.h"

static const UIWindowLevel CarDotsLevel = 10000018; // above everything the lock screen too the same as in ios 18

@interface UIApplication (CarDots)
- (UIInterfaceOrientation)activeInterfaceOrientation;
@end

@interface CALayer (CarDots)
@property unsigned disableUpdateMask;
@end

@interface FBSDisplayLayout : NSObject
@property (readonly) NSInteger backlightState;
@end

@interface FBSDisplayLayoutMonitorConfiguration : NSObject
+ (instancetype)configurationForDefaultMainDisplayMonitor;
@property (copy) void (^transitionHandler)(id monitor, FBSDisplayLayout *layout, id context);
@end

@interface FBSDisplayLayoutMonitor : NSObject
+ (instancetype)monitorWithConfiguration:(FBSDisplayLayoutMonitorConfiguration *)configuration;
@property (readonly) FBSDisplayLayout *currentLayout;
@end

@interface CarDotsWindow : UIWindow
@end

@implementation CarDotsWindow
- (BOOL)_ignoresHitTest { return YES; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_shouldCreateContextAsSecure { return YES; }
@end

@interface CarDotsScreen : UIViewController
@end

@implementation CarDotsScreen
- (BOOL)_canShowWhileLocked { return YES; }
- (BOOL)shouldAutorotate { return NO; } // the dots turn by themselves
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }
@end

@interface CarDots : NSObject
@end

@implementation CarDots {
    CarDotsVehicle *_vehicle;
    CMMotionManager *_sensors;
    CarDotsWindow *_window;
    CarDotsView *_dots;
    CADisplayLink *_link;
    FBSDisplayLayoutMonitor *_monitor;
    BOOL _enabled, _always, _screenOn;
    BOOL _running, _snoozed, _announce, _loaded;
}

+ (void)start {
    static CarDots *shared;
    if (!shared) shared = [CarDots new];
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _screenOn = YES;
    _vehicle = [CarDotsVehicle new];
    __weak CarDots *weakSelf = self;
    _vehicle.onChange = ^{ [weakSelf vehicleChanged]; };
    int token;
    notify_register_dispatch(CARDOTS_CHANGED, &token, dispatch_get_main_queue(), ^(int t) { [weakSelf reload]; });
    [self watchScreen];
    [self reload];
    return self;
}

#pragma mark - When

- (void)watchScreen {
    __weak CarDots *weakSelf = self;
    Class configurations = NSClassFromString(@"FBSDisplayLayoutMonitorConfiguration"), monitors = NSClassFromString(@"FBSDisplayLayoutMonitor");
    if ([NSClassFromString(@"FBSDisplayLayout") instancesRespondToSelector:@selector(backlightState)] && [configurations respondsToSelector:@selector(configurationForDefaultMainDisplayMonitor)] && [monitors respondsToSelector:@selector(monitorWithConfiguration:)]) {
        FBSDisplayLayoutMonitorConfiguration *configuration = [configurations configurationForDefaultMainDisplayMonitor];
        configuration.transitionHandler = ^(id monitor, FBSDisplayLayout *layout, id context) {
            NSInteger state = layout.backlightState;
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf setScreenOn:state == 2 || state == 3]; }); // not while always on is dimmed
        };
        _monitor = [monitors monitorWithConfiguration:configuration];
        NSInteger state = _monitor.currentLayout ? _monitor.currentLayout.backlightState : 3;
        _screenOn = state == 2 || state == 3;
        return;
    }
    int token;
    notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &token, dispatch_get_main_queue(), ^(int t) {
        uint64_t blank = 0;
        notify_get_state(t, &blank);
        [weakSelf setScreenOn:!blank];
    });
}

- (void)setScreenOn:(BOOL)on {
    if (_screenOn == on) return;
    _screenOn = on;
    [self watchVehicle];
    [self update];
}

- (void)reload {
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:CARDOTS_SETTINGS];
    BOOL enabled = CarDotsSetting(settings, @"enabled", YES), always = CarDotsSetting(settings, @"always", NO);
    BOOL changed = _loaded && (enabled != _enabled || (enabled && always != _always));
    _enabled = enabled;
    _always = always;
    _loaded = YES;
    _snoozed = NO;
    _announce = changed && (always || !enabled); // automatic only has something to say about a drive
    [self watchVehicle];
    [self update];
}

- (void)watchVehicle {
    if (_enabled && !_always && _screenOn) [_vehicle start];
    else [_vehicle stop];
    if (!_enabled) [_vehicle forget];
}

- (void)vehicleChanged {
    _snoozed = NO; // every drive starts fresh
    _announce = YES;
    [self update];
}

- (void)update {
    BOOL run = _enabled && _screenOn && (_always || (_vehicle.inVehicle && !_snoozed));
    if (run != _running) {
        _running = run;
        if (run) [self show];
        else [self hide];
    }
    if (_announce && _screenOn) [self announce];
}

- (void)announce {
    _announce = NO;
    __weak CarDots *weakSelf = self;
    if (!_enabled) [CarDotsBanner show:CarDotsBannerSlash on:NO turnOff:nil];
    else if (_always) [CarDotsBanner show:CarDotsBannerDots on:YES turnOff:nil];
    else [CarDotsBanner show:CarDotsBannerCar on:_vehicle.inVehicle turnOff:_vehicle.inVehicle ? ^{ [weakSelf snooze]; } : nil];
}

#pragma mark - Dots

- (UIWindowScene *)scene {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] && ((UIWindowScene *)scene).screen == UIScreen.mainScreen) return (UIWindowScene *)scene; // not carplays
    }
    return nil;
}

- (UIInterfaceOrientation)orientation {
    UIApplication *app = UIApplication.sharedApplication;
    UIInterfaceOrientation orientation = [app respondsToSelector:@selector(activeInterfaceOrientation)] ? app.activeInterfaceOrientation : UIInterfaceOrientationPortrait;
    return orientation == UIInterfaceOrientationUnknown ? UIInterfaceOrientationPortrait : orientation;
}

- (void)placeDots:(UIInterfaceOrientation)orientation {
    CGSize size = UIScreen.mainScreen.fixedCoordinateSpace.bounds.size;
    BOOL landscape = UIInterfaceOrientationIsLandscape(orientation);
    CGSize held = landscape ? CGSizeMake(size.height, size.width) : size;
    if (_dots) [_dots turnToSize:held orientation:orientation];
    else _dots = [[CarDotsView alloc] initWithSize:held orientation:orientation pad:UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad];
    CGFloat angle = orientation == UIInterfaceOrientationLandscapeRight ? M_PI_2 : orientation == UIInterfaceOrientationLandscapeLeft ? -M_PI_2 : orientation == UIInterfaceOrientationPortraitUpsideDown ? M_PI : 0;
    _dots.transform = CGAffineTransformMakeRotation(angle);
    _dots.center = CGPointMake(size.width / 2, size.height / 2);
}

- (void)show {
    UIWindowScene *scene = self.scene;
    if (!scene) { // too early after a respring
        _running = NO;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(update) object:nil];
        [self performSelector:@selector(update) withObject:nil afterDelay:1];
        return;
    }
    if (!_window) {
        _window = [[CarDotsWindow alloc] initWithWindowScene:scene];
        _window.windowLevel = CarDotsLevel;
        _window.userInteractionEnabled = NO;
        _window.rootViewController = [CarDotsScreen new];
        _window.rootViewController.view.backgroundColor = UIColor.clearColor;
        _window.accessibilityElementsHidden = YES;
        if ([_window.layer respondsToSelector:@selector(setDisableUpdateMask:)]) _window.layer.disableUpdateMask = 0x12; // not in screenshots and recordings
    }
    [self placeDots:self.orientation];
    [_dots startOver];
    [_window.rootViewController.view addSubview:_dots];
    _window.hidden = NO;

    if (!_sensors) _sensors = [CMMotionManager new];
    if (_sensors.deviceMotionAvailable) [_sensors startDeviceMotionUpdates];
    [_link invalidate];
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(1, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [_dots appearIn:1];
}

- (void)hide {
    [_link invalidate];
    _link = nil;
    [_sensors stopDeviceMotionUpdates];
    [_dots disappear:^{
        if (!self->_running) self->_window.hidden = YES;
    }];
}

- (void)snooze {
    _snoozed = YES;
    [self update];
}

- (void)tick:(CADisplayLink *)link {
    UIInterfaceOrientation orientation = self.orientation;
    if (orientation != _dots.orientation) {
        [self placeDots:orientation];
        [_dots appearIn:0.5];
    }
#if TARGET_OS_SIMULATOR
    [_dots step:CDDemoSample(CACurrentMediaTime()) at:CACurrentMediaTime()];
#else
    CMDeviceMotion *reading = _sensors.deviceMotion;
    if (!reading) return;
    CMAcceleration push = reading.userAcceleration, gravity = reading.gravity;
    CMRotationRate rate = reading.rotationRate;
    CMAttitude *attitude = reading.attitude;
    [_dots step:(CDSample){ push.x, push.y, push.z, gravity.x, gravity.y, gravity.z, rate.x, rate.y, rate.z, attitude.pitch, attitude.roll, attitude.yaw } at:CACurrentMediaTime()];
#endif
}

@end

__attribute__((constructor)) static void CarDotsLoad(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        dispatch_async(dispatch_get_main_queue(), ^{ [CarDots start]; });
    }];
}
