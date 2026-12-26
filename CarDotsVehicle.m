#import "CarDotsVehicle.h"
#import "CarDotsPush.h"
#import <CoreMotion/CoreMotion.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <notify.h>

static const char *const CarDotsHints[] = {
    "com.apple.locationd.motioncues.vehicular.enter", "com.apple.locationd.motioncues.vehicular.exit",
    "com.apple.locationd.vehicular.changed", "com.apple.locationd.vehicular.changed.toVehicular",
    "com.apple.locationd.vehicle.connected", "com.apple.locationd.vehicle.disconnected", "com.apple.locationd.vehicle.exit",
};
static const NSTimeInterval CarDotsRedLight = 120; // how long a drive may seem to be over before it is
static const NSTimeInterval CarDotsFeeling = 45; // how long to feel for a push after a vague sign of a car
static const NSTimeInterval CarDotsFirstLook = 5; // ios needs a moment to answer after the screen turns on

@interface CMVehicleState : NSObject
+ (NSInteger)vehicularState;
@end

@interface CMMotionActivity (CarDots)
- (BOOL)isVehicleConnected;
@end

@interface CARSessionStatus : NSObject
@property (readonly) id currentSession;
- (void)addSessionObserver:(id)observer;
@end

@implementation CarDotsVehicle {
    BOOL _running, _asking;
    BOOL _stateSaysSo, _activitySaysSo, _connected;
    NSTimeInterval _startedAt, _droveAt;
    CMMotionActivityManager *_activity;
    CMMotionManager *_sensors;
    CDPush _push;
    CARSessionStatus *_car;
    dispatch_queue_t _queue;
    dispatch_source_t _timer;
    NSMutableArray<NSNumber *> *_tokens;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _queue = dispatch_queue_create("com.shalamand3r.cardots.vehicle", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    _tokens = [NSMutableArray array];
    _droveAt = -INFINITY;
#if TARGET_OS_SIMULATOR // no car in there notifyutil -p com.shalamand3r.cardots.drive starts and ends one
    int token;
    __weak CarDotsVehicle *weakSelf = self;
    notify_register_dispatch("com.shalamand3r.cardots.drive", &token, dispatch_get_main_queue(), ^(int t) {
        CarDotsVehicle *vehicle = weakSelf;
        if (!vehicle) return;
        vehicle->_activitySaysSo = !vehicle->_inVehicle;
        vehicle->_droveAt = -INFINITY;
        [vehicle settle];
    });
#endif
    return self;
}

- (void)start {
    if (_running) return;
    _running = YES;
    _startedAt = CACurrentMediaTime();
    __weak CarDotsVehicle *weakSelf = self;

    if (!_car) {
        dlopen("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", RTLD_LAZY);
        _car = [NSClassFromString(@"CARSessionStatus") new];
        if ([_car respondsToSelector:@selector(addSessionObserver:)]) [_car addSessionObserver:self];
    }
    for (unsigned i = 0; i < sizeof CarDotsHints / sizeof *CarDotsHints; i++) {
        int token;
        if (notify_register_dispatch(CarDotsHints[i], &token, dispatch_get_main_queue(), ^(int t) { [weakSelf look]; }) == NOTIFY_STATUS_OK) [_tokens addObject:@(token)];
    }
    if (CMMotionActivityManager.isActivityAvailable && CMMotionActivityManager.authorizationStatus == CMAuthorizationStatusAuthorized) {
        _activity = [CMMotionActivityManager new];
        [_activity startActivityUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMMotionActivity *activity) { [weakSelf noticeActivity:activity]; }];
    }
    _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(_timer, dispatch_time(DISPATCH_TIME_NOW, (CarDotsFirstLook + 1) * NSEC_PER_SEC), 30 * NSEC_PER_SEC, 10 * NSEC_PER_SEC);
    dispatch_source_set_event_handler(_timer, ^{ [weakSelf look]; });
    dispatch_resume(_timer);
    [self look];
}

- (void)stop {
    if (!_running) return;
    _running = NO;
    for (NSNumber *token in _tokens) notify_cancel(token.intValue);
    [_tokens removeAllObjects];
    [_activity stopActivityUpdates];
    _activity = nil;
    [self stopFeeling];
    dispatch_source_cancel(_timer);
    _timer = nil;
}

- (void)forget {
    _inVehicle = _stateSaysSo = _activitySaysSo = NO;
    _droveAt = -INFINITY;
}

#pragma mark - Signs

- (void)look {
    if (!_running) return;
    _connected = [_car respondsToSelector:@selector(currentSession)] && _car.currentSession != nil;
    [self settle];
    Class state = NSClassFromString(@"CMVehicleState");
    if (_asking || ![state respondsToSelector:@selector(vehicularState)]) return;
    _asking = YES;
    dispatch_async(_queue, ^{ // it waits for locationd
        BOOL vehicle = [state vehicularState] == 2;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_asking = NO;
            if (self->_stateSaysSo && !vehicle) self->_droveAt = CACurrentMediaTime();
            self->_stateSaysSo = vehicle;
            [self settle];
        });
    });
}

- (void)noticeActivity:(CMMotionActivity *)activity {
    if (!_running) return;
    BOOL sure = activity.confidence != CMMotionActivityConfidenceLow;
    if (sure) {
        if (_activitySaysSo && !activity.automotive) _droveAt = CACurrentMediaTime();
        _activitySaysSo = activity.automotive;
        if (activity.walking || activity.running || activity.cycling) _droveAt = -INFINITY; // got out
    }
    BOOL car = [activity respondsToSelector:@selector(isVehicleConnected)] && activity.isVehicleConnected;
    if (!_inVehicle && (car || (activity.automotive && !sure))) [self feel];
    [self look];
}

- (void)feel {
    if (_sensors) return;
    CMMotionManager *sensors = [CMMotionManager new];
    if (!sensors.deviceMotionAvailable) return;
    _sensors = sensors;
    _push = (CDPush){ 0 };
    __weak CarDotsVehicle *weakSelf = self;
    sensors.deviceMotionUpdateInterval = 0.1;
    [sensors startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMDeviceMotion *reading, NSError *error) { [weakSelf noticeMotion:reading]; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, CarDotsFeeling * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        CarDotsVehicle *vehicle = weakSelf;
        if (vehicle && vehicle->_sensors == sensors) [vehicle stopFeeling];
    });
}

- (void)stopFeeling {
    [_sensors stopDeviceMotionUpdates];
    _sensors = nil;
}

- (void)noticeMotion:(CMDeviceMotion *)reading {
    if (!reading || !_sensors) return;
    CDSample sample = { reading.userAcceleration.x, reading.userAcceleration.y, reading.userAcceleration.z,
        reading.gravity.x, reading.gravity.y, reading.gravity.z, reading.rotationRate.x, reading.rotationRate.y, reading.rotationRate.z, 0, 0, 0 };
    if (!CDPushStep(&_push, sample, 0.1)) return;
    [self stopFeeling];
    _droveAt = CACurrentMediaTime(); // ios has two minutes to agree
    [self settle];
}

- (void)sessionDidConnect:(id)session { dispatch_async(dispatch_get_main_queue(), ^{ [self look]; }); }
- (void)sessionDidDisconnect:(id)session { dispatch_async(dispatch_get_main_queue(), ^{ [self look]; }); }

- (void)settle {
    NSTimeInterval now = CACurrentMediaTime();
    BOOL vehicle = _connected || _stateSaysSo || _activitySaysSo || now - _droveAt < CarDotsRedLight;
    if (vehicle == _inVehicle) return;
    if (!vehicle && now - _startedAt < CarDotsFirstLook) return; // still the same drive as before the screen went off probably
    _inVehicle = vehicle;
    if (vehicle) [self stopFeeling];
    if (self.onChange) self.onChange();
}

@end
