#import "CarDotsView.h"

@interface CALayer (CarDotsBackdrop)
@property (copy) NSString *groupName;
@property BOOL captureOnly;
@end

@interface NSObject (CarDotsFilter)
+ (id)filterWithType:(NSString *)type;
@end

static CALayer *CarDotsBackdrop(void) {
    CALayer *layer = [NSClassFromString(@"CABackdropLayer") layer];
    layer.groupName = @"CarDots";
    NSMutableArray *filters = [NSMutableArray array];
    for (NSString *type in @[@"colorInvert", @"gaussianBlur", @"colorContrast", @"luminanceCurveMap"]) {
        id filter = [(id)NSClassFromString(@"CAFilter") filterWithType:type];
        if (filter) [filters addObject:filter];
    }
    layer.filters = filters;
    [layer setValue:@0 forKeyPath:@"filters.gaussianBlur.inputRadius"];
    [layer setValue:@NO forKeyPath:@"filters.gaussianBlur.inputNormalizedEdges"];
    [layer setValue:@4 forKeyPath:@"filters.colorContrast.inputAmount"];
    [layer setValue:@[@0, @0.497653, @0.915493, @1] forKeyPath:@"filters.luminanceCurveMap.inputValues"];
    [layer setValue:@1 forKeyPath:@"filters.luminanceCurveMap.inputAmount"];
    layer.allowsEdgeAntialiasing = YES;
    NSNull *none = NSNull.null;
    layer.actions = @{ @"bounds": none, @"position": none, @"cornerRadius": none, @"filters": none, @"onOrderIn": none, @"onOrderOut": none };
    return layer;
}

@implementation CarDotsView {
    CDModel *_model;
    CDScreen _screen;
    CDDot _dots[CDMaxDots];
    NSArray<UIView *> *_views;
    NSArray<CALayer *> *_backdrops;
    NSTimeInterval _last;
    BOOL _fresh; // not drawn yet
}

- (instancetype)initWithSize:(CGSize)size orientation:(UIInterfaceOrientation)orientation pad:(BOOL)pad {
    if (!(self = [super initWithFrame:(CGRect){CGPointZero, size}])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    _model = calloc(1, sizeof(CDModel));
    _screen.pad = pad;
    _largest = CDDotSize;
    CDModelInit(_model, CACurrentMediaTime());
    [self turnToSize:size orientation:orientation];
    return self;
}

- (void)dealloc { free(_model); }

- (void)startOver {
    CDModelReset(_model);
    _last = 0;
}

- (void)turnToSize:(CGSize)size orientation:(UIInterfaceOrientation)orientation {
    _orientation = orientation;
    _screen.width = size.width;
    _screen.height = size.height;
    _screen.landscape = UIInterfaceOrientationIsLandscape(orientation);
    self.bounds = (CGRect){{-0.5, -0.5}, size}; // ios lays them out half a point in
    for (CALayer *layer in self.layer.sublayers.copy) [layer removeFromSuperlayer];

    CALayer *capture = CarDotsBackdrop();
    capture.frame = self.bounds;
    capture.captureOnly = YES;
    [self.layer addSublayer:capture];

    NSMutableArray *views = [NSMutableArray array], *backdrops = [NSMutableArray array];
    int count = CDLayout(_screen, _dots);
    for (int i = 0; i < count; i++) {
        UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CDDotSize, CDDotSize)];
        view.layer.opacity = CDDotOpacity;
        CALayer *backdrop = CarDotsBackdrop();
        backdrop.position = CGPointMake(CDDotSize / 2, CDDotSize / 2);
        [view.layer addSublayer:backdrop];
        view.center = CGPointMake(_dots[i].x, _dots[i].y);
        [self addSubview:view];
        [views addObject:view];
        [backdrops addObject:backdrop];
    }
    _views = views;
    _backdrops = backdrops;
    _fresh = YES;
    [self setScale:0.01];
}

- (void)step:(CDSample)sample at:(NSTimeInterval)now {
    [self draw:CDModelStep(_model, sample, (int)_orientation, [self since:now], now) in:[self since:now]];
    _last = now;
}

- (void)move:(CDMotion)motion at:(NSTimeInterval)now {
    [self draw:motion in:[self since:now]];
    _last = now;
}

- (double)since:(NSTimeInterval)now { return _last ? MIN(MAX(now - _last, 1 / 120.0), 1) : 1 / 60.0; }

- (void)draw:(CDMotion)motion in:(double)dt {
    [CATransaction begin];
    CATransaction.disableActions = YES;
    for (NSUInteger i = 0; i < _views.count; i++) {
        CDDot *dot = &_dots[i], before = *dot;
        CDDotResize(dot, CDDotTarget(dot, _screen, motion, dot->x + 0.5), dt);
        CDDotMove(dot, _screen, motion, dt);
        if (!_fresh && dot->x == before.x && dot->y == before.y && dot->size == before.size) continue; // nothing to draw while the car stands still
        _views[i].hidden = dot->size < 0.05;
        CGFloat size = MIN(dot->size, _largest);
        _backdrops[i].bounds = CGRectMake(0, 0, size, size);
        _backdrops[i].cornerRadius = size / 2;
        _views[i].center = CGPointMake(dot->x, dot->y);
    }
    _fresh = NO;
    [CATransaction commit];
}

- (void)setScale:(CGFloat)scale {
    for (UIView *view in _views) view.transform = CGAffineTransformMakeScale(scale, scale);
}

- (void)appearIn:(NSTimeInterval)duration {
    [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self setScale:1]; } completion:nil];
}

- (void)disappear:(void (^)(void))completion {
    [UIView animateWithDuration:0.5 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ [self setScale:0.01]; } completion:^(BOOL finished) { if (completion) completion(); }];
}

@end
