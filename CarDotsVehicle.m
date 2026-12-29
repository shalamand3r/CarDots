#import "CarDotsVehicle.h"
#import <CoreMotion/CoreMotion.h>
#import <notify.h>
#import <time.h>

static const char *const CarDotsHints[] = {
    "com.apple.locationd.motioncues.vehicular.enter", "com.apple.locationd.motioncues.vehicular.exit",
    "com.apple.locationd.vehicular.changed", "com.apple.locationd.vehicular.changed.toVehicular",
    "com.apple.locationd.vehicle.connected", "com.apple.locationd.vehicle.disconnected", "com.apple.locationd.vehicle.exit",
};
static const NSTimeInterval CarDotsRedLight = 90; // how long a drive may seem to be over before it is
static const NSTimeInterval CarDotsFirstLook = 5; // ios needs a moment to answer after the screen turns on

@interface CMVehicleState : NSObject
+ (NSInteger)vehicularState;
@end

static NSTimeInterval CarDotsNow(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e9; }

@implementation CarDotsVehicle {
    BOOL _running, _asking;
    BOOL _stateSaysSo, _activitySaysSo;
    BOOL _heard; // from the motion activity since the last start
    BOOL _old; // what we know is from before a long time with the screen off
    NSTimeInterval _startedAt, _stoppedAt, _droveAt, _doubtedAt;
    NSString *_lastActivity;
    CMMotionActivityManager *_activity;
    dispatch_queue_t _queue;
    dispatch_source_t _timer;
    NSMutableArray<NSNumber *> *_tokens;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _queue = dispatch_queue_create("com.shalamand3r.cardots.vehicle", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    _tokens = [NSMutableArray array];
    _droveAt = -INFINITY;
    _doubtedAt = INFINITY;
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
    _startedAt = CarDotsNow();
    _old = _startedAt - _stoppedAt > CarDotsRedLight;
    _heard = NO;
    __weak CarDotsVehicle *weakSelf = self;

    for (unsigned i = 0; i < sizeof CarDotsHints / sizeof *CarDotsHints; i++) {
        int token;
        if (notify_register_dispatch(CarDotsHints[i], &token, dispatch_get_main_queue(), ^(int t) { [weakSelf look]; }) == NOTIFY_STATUS_OK) [_tokens addObject:@(token)];
    }
    if (CMMotionActivityManager.isActivityAvailable && CMMotionActivityManager.authorizationStatus == CMAuthorizationStatusAuthorized) {
        _activity = [CMMotionActivityManager new];
        [_activity startActivityUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMMotionActivity *activity) { [weakSelf noticeActivity:activity]; }];
        NSDate *now = [NSDate date];
        [_activity queryActivityStartingFromDate:[now dateByAddingTimeInterval:-600] toDate:now toQueue:NSOperationQueue.mainQueue withHandler:^(NSArray<CMMotionActivity *> *activities, NSError *error) {
            CarDotsVehicle *vehicle = weakSelf;
            if (vehicle && !vehicle->_heard && activities.lastObject) [vehicle noticeActivity:activities.lastObject];
        }];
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
    _stoppedAt = CarDotsNow();
    dispatch_source_cancel(_timer);
    _timer = nil;
}

- (void)forget {
    _inVehicle = _stateSaysSo = _activitySaysSo = NO;
    _droveAt = -INFINITY;
    _doubtedAt = INFINITY;
}

#pragma mark - Signs

- (void)look {
    if (!_running) return;
    [self settle];
    Class state = NSClassFromString(@"CMVehicleState");
    if (_asking || ![state respondsToSelector:@selector(vehicularState)]) return;
    _asking = YES;
    dispatch_async(_queue, ^{ // it waits for locationd
        BOOL vehicle = [state vehicularState] == 2;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_asking = NO;
            if (self->_stateSaysSo && !vehicle) [self stopped];
            self->_stateSaysSo = vehicle;
            if (vehicle) self->_old = NO;
            [self settle];
        });
    });
}

- (void)noticeActivity:(CMMotionActivity *)activity {
    if (!_running) return;
    _heard = YES;
    BOOL high = activity.confidence == CMMotionActivityConfidenceHigh;
    _lastActivity = [NSString stringWithFormat:@"%@%@%@%@ %ld", activity.automotive ? @"car" : @"", activity.stationary ? @"still" : @"", activity.walking || activity.running || activity.cycling ? @"moving" : @"", activity.unknown ? @"unknown" : @"", (long)activity.confidence];
    if (activity.automotive) {
        if (high || (_inVehicle && !_old && activity.confidence == CMMotionActivityConfidenceMedium)) _activitySaysSo = YES, _old = NO, _doubtedAt = INFINITY;
        else if (_activitySaysSo && _doubtedAt == INFINITY) {
            _doubtedAt = CarDotsNow();
            [self lookAgain];
        }
    } else {
        if (_activitySaysSo) [self stopped];
        _activitySaysSo = NO;
        _doubtedAt = INFINITY;
        if (activity.confidence != CMMotionActivityConfidenceLow && (activity.walking || activity.running || activity.cycling)) _droveAt = -INFINITY; // got out
    }
    [self look];
}

- (void)stopped {
    if (!_old) _droveAt = CarDotsNow();
    _old = NO;
    [self lookAgain];
}

- (void)lookAgain {
    __weak CarDotsVehicle *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (CarDotsRedLight + 1) * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [weakSelf look]; });
}

- (void)settle {
    NSTimeInterval now = CarDotsNow();
    if (now - _doubtedAt > CarDotsRedLight) _activitySaysSo = NO, _doubtedAt = INFINITY;
    BOOL vehicle = _stateSaysSo || _activitySaysSo || now - _droveAt < CarDotsRedLight;
    if (vehicle == _inVehicle) return;
    if (!vehicle && now - _startedAt < CarDotsFirstLook) return; // still the same drive as before the screen went off probably
    _inVehicle = vehicle;
    [self note];
    if (self.onChange) self.onChange();
}

- (void)note {
    NSString *line = [NSString stringWithFormat:@"%@ %@ state %d activity %d last (%@)\n", [NSDate date], _inVehicle ? @"start" : @"end", _stateSaysSo, _activitySaysSo, _lastActivity ?: @"none"];
    dispatch_async(_queue, ^{
        NSString *path = @"/var/mobile/Library/Logs/CarDots.log";
        NSArray *lines = [([NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] ?: @"") componentsSeparatedByString:@"\n"];
        if (lines.count > 100) lines = [lines subarrayWithRange:NSMakeRange(lines.count - 100, 100)];
        [[[lines componentsJoinedByString:@"\n"] stringByAppendingString:line] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

@end
