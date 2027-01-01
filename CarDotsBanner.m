#import "CarDotsBanner.h"
#import "CarDotsSettings.h"
#import <dlfcn.h>
#import <objc/runtime.h>

static NSString *const CarDotsRequester = @"com.shalamand3r.cardots";
typedef NS_ENUM(NSInteger, CarDotsIslandSize) { CarDotsIslandMinimal = 1, CarDotsIslandCompact = 2, CarDotsIslandTall = 3 };
static const CGFloat CarDotsIslandHeight = 80, CarDotsIslandIcon = 32, CarDotsSymbolPoints = 17;

#pragma mark - What iOS has for this

@interface UIApplication (CarDotsBanner)
- (id)bannerManager;
- (id)systemApertureControllerForMainDisplay;
@end

@interface NSObject (CarDotsBanner)
- (BOOL)postPresentable:(id)presentable withOptions:(NSUInteger)options userInfo:(NSDictionary *)info error:(NSError **)error;
- (id)revokePresentablesWithIdentification:(id)identification reason:(NSString *)reason options:(NSUInteger)options userInfo:(NSDictionary *)info error:(NSError **)error;
+ (id)identificationWithRequesterIdentifier:(NSString *)requester;
- (id)registerElement:(id)element;
- (void)invalidateWithReason:(NSString *)reason;
- (id)alertAssertion;
- (void)setAutomaticallyInvalidatable:(BOOL)automatic lockingWithKey:(NSString *)key reason:(NSString *)reason;
- (id)_visualStylingForStyle:(NSInteger)style;
- (UIVisualEffect *)visualEffect;
- (void)mt_applyVisualStyling:(id)styling;
@end

@interface PLPillContentItem : NSObject
- (instancetype)initWithText:(NSString *)text style:(NSUInteger)style;
@end

@interface PLPillView : UIView
- (instancetype)initWithLeadingAccessoryView:(UIView *)leading trailingAccessoryView:(UIView *)trailing;
- (void)setCenterContentItems:(NSArray<PLPillContentItem *> *)items;
- (id)visualStylingProviderForCategory:(NSInteger)category;
- (UIEdgeInsets)shadowOutsets;
@end

@interface UIFont (CarDotsBanner)
+ (UIFont *)sbui_systemAperturePreferredFontForTextStyle:(NSInteger)style;
@end

@interface UIScreen (CarDotsBanner)
- (id)_exclusionArea; // the camera
@end

static BOOL CarDotsHasIsland(void) {
    BOOL (*enabled)(void) = dlsym(RTLD_DEFAULT, "SBUIIsSystemApertureEnabled");
    return enabled && enabled() && [UIApplication.sharedApplication respondsToSelector:@selector(systemApertureControllerForMainDisplay)];
}

static CGSize CarDotsCamera(void) {
    id area = [UIScreen.mainScreen respondsToSelector:@selector(_exclusionArea)] ? [UIScreen.mainScreen _exclusionArea] : nil;
    CGSize size = [area respondsToSelector:@selector(rect)] ? [[area valueForKey:@"rect"] CGRectValue].size : CGSizeZero;
    return size.height > 0 && size.height < CarDotsIslandHeight ? size : CGSizeMake(125, 36.67);
}

#pragma mark - What's in it

static NSString *CarDotsTitle(void) { return CarDotsWords()[@"Banner title"] ?: CarDotsText(@"Vehicle Motion Cues"); } // shorter in some languages

static UIImage *CarDotsSymbol(CarDotsBannerIcon icon) {
    NSString *name = @[@"MotionCuesCar.png", @"MotionCues.png", @"MotionCuesSlash.png"][icon];
    UIImage *file = [UIImage imageWithContentsOfFile:CarDotsFile(name)];
    if (!file) return [UIImage systemImageNamed:@"car.fill"];
    CGFloat scale = 96 / CarDotsSymbolPoints; // drawn at 96 points
    UIImage *symbol = [UIImage imageWithCGImage:file.CGImage scale:scale orientation:UIImageOrientationUp];
    UIEdgeInsets margins[] = { { -5.3, 0, 9.3, 24.5 }, { -5.8, 0, -5.2, 0 }, { 4.7, 0, 5.3, 0 } }, m = margins[icon]; // the symbols own the car hangs over the edge
    symbol = [symbol imageWithAlignmentRectInsets:UIEdgeInsetsMake(m.top / scale, m.left / scale, m.bottom / scale, m.right / scale)];
    return [symbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static UIImageView *CarDotsIconView(CarDotsBannerIcon icon, BOOL on) {
    UIImageView *view = [[UIImageView alloc] initWithImage:CarDotsSymbol(icon)];
    view.tintColor = on ? UIColor.systemBlueColor : UIColor.labelColor;
    return view;
}

static UILabel *CarDotsLabel(NSString *text, NSInteger style, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = color;
    label.font = [UIFont respondsToSelector:@selector(sbui_systemAperturePreferredFontForTextStyle:)] ? [UIFont sbui_systemAperturePreferredFontForTextStyle:style] : [UIFont systemFontOfSize:15];
    return label;
}

#pragma mark - Dynamic Island

@interface CarDotsIslandContent : UIView
@end

@implementation CarDotsIslandContent

- (instancetype)initWithIcon:(CarDotsBannerIcon)icon on:(BOOL)on turnOff:(void (^)(void))turnOff {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    UIImageView *image = CarDotsIconView(icon, on);
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[CarDotsLabel(CarDotsTitle(), 1, UIColor.labelColor), CarDotsLabel(CarDotsText(on ? @"On" : @"Off"), 3, UIColor.secondaryLabelColor)]];
    text.axis = UILayoutConstraintAxisVertical;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    [button addAction:[UIAction actionWithHandler:^(UIAction *action) { turnOff(); }] forControlEvents:UIControlEventTouchUpInside];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    button.contentEdgeInsets = UIEdgeInsetsMake(8, 8, 8, 8);
#pragma clang diagnostic pop
    button.layer.cornerRadius = 20;
    button.backgroundColor = [UIColor.systemBlueColor colorWithAlphaComponent:0.4];
    button.accessibilityLabel = CarDotsText(@"Turn off");

    for (UIView *view in @[image, text, button]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [image.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [image.centerXAnchor constraintEqualToAnchor:self.leadingAnchor constant:32],
        [image.widthAnchor constraintEqualToConstant:CarDotsIslandIcon],
        [image.heightAnchor constraintEqualToConstant:CarDotsIslandIcon],
        [text.topAnchor constraintEqualToAnchor:self.topAnchor constant:CarDotsCamera().height],
        [text.leadingAnchor constraintEqualToAnchor:image.centerXAnchor constant:32],
        [button.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [button.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-15],
        [button.leadingAnchor constraintEqualToAnchor:text.trailingAnchor constant:16],
    ]];
    return self;
}

@end

@interface CarDotsIsland : NSObject
@property (nonatomic, weak) id layoutHost, alertHost;
@property (nonatomic, readonly) NSInteger layoutMode;
@property (nonatomic, readonly) UIView *leadingView, *trailingView, *minimalView;
@end

@implementation CarDotsIsland {
    CarDotsIslandContent *_content;
    NSHashTable *_observers;
}

+ (void)initialize {
    if (self != CarDotsIsland.class) return;
    for (NSString *name in @[@"SAElement", @"SAUIElementViewProviding", @"SAUILayoutSpecifying", @"SAUILayoutObservable", @"SAAlertBehavior", @"SBSystemApertureSuppressible"]) {
        Protocol *protocol = NSProtocolFromString(name);
        if (protocol) class_addProtocol(self, protocol);
    }
}

- (instancetype)initWithIcon:(CarDotsBannerIcon)icon on:(BOOL)on turnOff:(void (^)(void))turnOff {
    if (!(self = [super init])) return nil;
    _observers = [NSHashTable weakObjectsHashTable];
    if (turnOff) {
        _content = [[CarDotsIslandContent alloc] initWithIcon:icon on:on turnOff:turnOff];
    } else {
        _leadingView = CarDotsIconView(icon, on);
        _minimalView = CarDotsIconView(icon, on);
        UILabel *state = CarDotsLabel(CarDotsText(on ? @"On" : @"Off"), 4, UIColor.secondaryLabelColor);
        state.textAlignment = NSTextAlignmentCenter;
        _trailingView = state;
    }
    return self;
}

- (NSString *)clientIdentifier { return CarDotsRequester; }
- (NSString *)elementIdentifier { return CarDotsRequester; }
- (NSString *)elementDescription { return CarDotsTitle(); }
- (id)viewProvider { return self; }
- (id)element { return self; }
- (BOOL)hasAlertBehavior { return YES; }
- (BOOL)_canShowWhileLocked { return YES; }
- (BOOL)shouldSuppressElementWhileOnCoversheet { return NO; }

- (void)setAlertHost:(id)host {
    _alertHost = host;
    if (!_content || ![host respondsToSelector:@selector(alertAssertion)]) return;
    id alert = [host alertAssertion];
    if ([alert respondsToSelector:@selector(setAutomaticallyInvalidatable:lockingWithKey:reason:)]) [alert setAutomaticallyInvalidatable:NO lockingWithKey:CarDotsRequester reason:CarDotsTitle()];
}

- (NSInteger)minimumSupportedLayoutMode { return CarDotsIslandMinimal; }
- (NSInteger)maximumSupportedLayoutMode { return _content ? CarDotsIslandTall : CarDotsIslandCompact; }
- (NSInteger)preferredLayoutMode { return self.maximumSupportedLayoutMode; }

- (void)addElementLayoutSpecifierObserver:(id)observer { [_observers addObject:observer]; }
- (void)removeElementLayoutSpecifierObserver:(id)observer { [_observers removeObject:observer]; }

- (void)setLayoutMode:(NSInteger)mode reason:(NSInteger)reason {
    if (_layoutMode == mode) return;
    _layoutMode = mode;
    for (id observer in _observers.allObjects) {
        SEL changed = NSSelectorFromString(@"elementLayoutSpecifier:layoutModeDidChange:reason:");
        if ([observer respondsToSelector:changed]) ((void (*)(id, SEL, id, NSInteger, NSInteger))[observer methodForSelector:changed])(observer, changed, self, mode, reason);
    }
}

- (NSDirectionalEdgeInsets)preferredEdgeOutsetsForLayoutMode:(NSInteger)mode suggestedOutsets:(NSDirectionalEdgeInsets)suggested maximumOutsets:(NSDirectionalEdgeInsets)maximum {
    if (mode != CarDotsIslandTall) return suggested;
    CGSize camera = CarDotsCamera();
    CGFloat width = [_content systemLayoutSizeFittingSize:UILayoutFittingCompressedSize].width, side = MIN((camera.width - width) / 2, 0); // around whats in it
    return NSDirectionalEdgeInsetsMake(suggested.top, MAX(side, maximum.leading), camera.height - CarDotsIslandHeight, MAX(side, maximum.trailing));
}

- (void)layoutHostContainerViewDidLayoutSubviews:(UIView *)container {
    if (!_content) return;
    if (_content.superview != container) [container addSubview:_content];
    _content.frame = container.bounds;
}

@end

#pragma mark - Pill

@interface CarDotsPillController : UIViewController
@end

@implementation CarDotsPillController {
    PLPillView *_pill;
    NSString *_identifier;
}

+ (void)initialize {
    Protocol *presentable = NSProtocolFromString(@"BNPresentable");
    if (self == CarDotsPillController.class && presentable) class_addProtocol(self, presentable);
}

- (instancetype)initWithIcon:(CarDotsBannerIcon)icon on:(BOOL)on turnOff:(void (^)(void))turnOff {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _identifier = NSUUID.UUID.UUIDString;
    UIControl *close;
    Class focusClose = NSClassFromString(@"_FCUIBannerDeactivateControl"); // the focus banners own on ios 15
    if (turnOff && focusClose) close = [[focusClose alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
    else if (turnOff) { // and how it looks since ios 16
        UIButtonConfiguration *look = UIButtonConfiguration.filledButtonConfiguration;
        look.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        UIImageSymbolConfiguration *blue = [UIImageSymbolConfiguration configurationWithHierarchicalColor:UIColor.systemBlueColor];
        look.image = [UIImage systemImageNamed:@"xmark" withConfiguration:[[UIImageSymbolConfiguration configurationWithPointSize:12] configurationByApplyingConfiguration:blue]];
        close = [UIButton buttonWithConfiguration:look primaryAction:nil];
        [close sizeToFit];
    }
    [close addAction:[UIAction actionWithHandler:^(UIAction *action) { turnOff(); }] forControlEvents:UIControlEventTouchUpInside];
    close.accessibilityLabel = CarDotsText(@"Turn off");

    _pill = [[NSClassFromString(@"PLPillView") alloc] initWithLeadingAccessoryView:CarDotsIconView(icon, on) trailingAccessoryView:close];
    Class item = NSClassFromString(@"PLPillContentItem");
    _pill.centerContentItems = @[[[item alloc] initWithText:CarDotsTitle() style:1], [[item alloc] initWithText:CarDotsText(on ? @"On" : @"Off") style:2]];
    Ivar material = class_getInstanceVariable(_pill.class, "_materialView"); // ios 15 keeps the styles in there
    id styles = [_pill visualStylingProviderForCategory:2] ?: (material ? [object_getIvar(_pill, material) visualStylingProviderForCategory:2] : nil);
    id fill = [styles _visualStylingForStyle:1]; // the quiet grey of the systems own buttons
    if (fill && focusClose) [close mt_applyVisualStyling:fill];
    else if (fill && close) {
        UIButtonConfiguration *look = ((UIButton *)close).configuration;
        look.background.visualEffect = [fill visualEffect];
        ((UIButton *)close).configuration = look;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.preferredContentSize = _pill.intrinsicContentSize;
    [self.view addSubview:_pill];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    _pill.frame = UIEdgeInsetsInsetRect(self.view.bounds, self.bannerContentOutsets);
}

- (UIEdgeInsets)bannerContentOutsets { return _pill.shadowOutsets; }
- (BOOL)_canShowWhileLocked { return YES; }
- (NSString *)requesterIdentifier { return CarDotsRequester; }
- (NSString *)requestIdentifier { return _identifier; }
- (NSInteger)presentableBehavior { return 1; }
- (NSString *)presentableDescription { return CarDotsTitle(); }
- (UIViewController *)viewController { return self; }

@end

#pragma mark -

static id CarDotsIslandPlace; // the banner stays in the island as long as this does

@implementation CarDotsBanner

+ (void)show:(CarDotsBannerIcon)icon on:(BOOL)on turnOff:(void (^)(void))turnOff {
    [self hide];
    UIApplication *app = UIApplication.sharedApplication;
    void (^tapped)(void) = turnOff ? ^{ [CarDotsBanner hide]; turnOff(); } : nil;
    if (CarDotsHasIsland()) {
        CarDotsIslandPlace = [[app systemApertureControllerForMainDisplay] registerElement:[[CarDotsIsland alloc] initWithIcon:icon on:on turnOff:tapped]];
    } else if ([app respondsToSelector:@selector(bannerManager)] && NSClassFromString(@"PLPillView")) {
        NSError *error;
        if (![[app bannerManager] postPresentable:[[CarDotsPillController alloc] initWithIcon:icon on:on turnOff:tapped] withOptions:1 userInfo:nil error:&error]) NSLog(@"[CarDots] No banner: %@", error);
    }
    [self performSelector:@selector(hide) withObject:nil afterDelay:turnOff ? 5 : 3];
}

+ (void)hide {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hide) object:nil];
    [CarDotsIslandPlace invalidateWithReason:@"CarDots is done"];
    CarDotsIslandPlace = nil;
    if (CarDotsHasIsland()) return;
    id all = [NSClassFromString(@"BNPresentableIdentification") identificationWithRequesterIdentifier:CarDotsRequester];
    if (all) [[UIApplication.sharedApplication bannerManager] revokePresentablesWithIdentification:all reason:@"CarDots is done" options:0 userInfo:nil error:nil];
}

@end
