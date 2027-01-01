#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <notify.h>
#import <objc/runtime.h>
#import "../CarDotsSettings.h"
#import "CarDotsLearnMore.h"

static NSString *const CarDotsRow = @"MotionCues"; // ios 18s names so its links into settings work too

typedef NS_ENUM(NSInteger, CarDotsMode) { CarDotsOn, CarDotsAutomatic, CarDotsOff };

static CarDotsMode CarDotsCurrentMode(void) {
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:CARDOTS_SETTINGS];
    if (!CarDotsSetting(settings, @"enabled", YES)) return CarDotsOff;
    return CarDotsSetting(settings, @"always", NO) ? CarDotsOn : CarDotsAutomatic;
}

static void CarDotsSetMode(CarDotsMode mode) {
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:CARDOTS_SETTINGS];
    [settings setBool:mode != CarDotsOff forKey:@"enabled"];
    if (mode != CarDotsOff) [settings setBool:mode == CarDotsOn forKey:@"always"];
    [settings synchronize];
    notify_post(CARDOTS_CHANGED);
}

static NSString *CarDotsModeName(CarDotsMode mode) {
    NSBundle *accessibility = [NSBundle bundleForClass:NSClassFromString(@"AXMotionController")];
    NSString *key = @[@"ON", @"AUTOMATIC", @"OFF"][mode], *name = @[@"On", @"Automatic", @"Off"][mode];
    NSString *local = [accessibility localizedStringForKey:key value:name table:@"Accessibility"];
    return [local isEqualToString:key] ? name : local;
}

static NSString *CarDotsDevice(void) { return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"iPad" : @"iPhone"; }

#pragma mark - On, Automatic, Off

@interface CarDotsMotionCuesController : PSListController
@end

@implementation CarDotsMotionCuesController

- (NSArray *)specifiers {
    if (!_specifiers) {
        PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
        [group setProperty:CarDotsText(@"When turned On, the dots will display until you turn them Off. Select Automatic to show the dots when vehicle motion is detected.") forKey:@"footerText"];
        NSMutableArray *rows = [NSMutableArray arrayWithObject:group];
        for (CarDotsMode mode = CarDotsOn; mode <= CarDotsOff; mode++) {
            PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:CarDotsModeName(mode) target:self set:NULL get:NULL detail:nil cell:PSListItemCell edit:nil];
            [row setProperty:@(mode) forKey:@"MotionCueKey"];
            [row setProperty:@[@"MotionCuesOn", @"MotionCuesOnInCar", @"MotionCuesOff"][mode] forKey:@"id"];
            [rows addObject:row];
        }
        _specifiers = rows;
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CarDotsText(@"Show Vehicle Motion Cues");
}

- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    NSNumber *mode = [[self specifierAtIndexPath:path] propertyForKey:@"MotionCueKey"];
    if (mode) ((PSTableCell *)cell).accessoryType = mode.integerValue == CarDotsCurrentMode() ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    NSNumber *mode = [[self specifierAtIndexPath:path] propertyForKey:@"MotionCueKey"];
    if (!mode) return;
    CarDotsSetMode(mode.integerValue);
    if (mode.integerValue != CarDotsOff) [CarDotsLearnMore showOnce];
    for (NSIndexPath *visible in table.indexPathsForVisibleRows) [self tableView:table willDisplayCell:[table cellForRowAtIndexPath:visible] forRowAtIndexPath:visible];
}

@end

#pragma mark - The row on the Motion page

@interface CarDotsMotionRow : NSObject
@end

@implementation CarDotsMotionRow

+ (id)value:(PSSpecifier *)row { return CarDotsModeName(CarDotsCurrentMode()); }

+ (void)learnMore { [CarDotsLearnMore show]; }

+ (NSArray *)rows {
    NSString *link = CarDotsText(@"Learn more…");
    NSString *text = [NSString stringWithFormat:@"Dots appear near the edges of your %@ screen. They follow the movement of the vehicle and may help reduce motion sickness. %%@", CarDotsDevice()];
    text = [CarDotsText(text) stringByReplacingOccurrencesOfString:@"%@" withString:link];
    PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
    [group setProperty:@"MotionCuesFooterTextGroup" forKey:@"id"];
    [group setProperty:@"PSFooterHyperlinkView" forKey:@"footerCellClass"];
    [group setProperty:text forKey:@"headerFooterHyperlinkButtonTitle"];
    [group setProperty:NSStringFromRange([text rangeOfString:link options:NSBackwardsSearch]) forKey:@"footerHyperlinkRange"];
    [group setProperty:[NSValue valueWithNonretainedObject:self] forKey:@"footerHyperlinkTarget"];
    [group setProperty:NSStringFromSelector(@selector(learnMore)) forKey:@"footerHyperlinkAction"];
    PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:CarDotsText(@"Show Vehicle Motion Cues") target:self set:NULL get:@selector(value:) detail:CarDotsMotionCuesController.class cell:PSLinkListCell edit:nil];
    [row setProperty:CarDotsRow forKey:@"id"];
    return @[group, row];
}

@end

static NSArray *(*CarDotsMotionSpecifiers)(PSListController *, SEL);

static NSArray *CarDotsAddRow(PSListController *self, SEL _cmd) {
    NSArray *rows = CarDotsMotionSpecifiers(self, _cmd);
    NSUInteger place = NSNotFound;
    for (NSUInteger i = 0; i < rows.count; i++) {
        PSSpecifier *row = rows[i];
        if ([row.identifier isEqualToString:CarDotsRow]) return rows; // ios 18 has its own
        if (place == NSNotFound && i && row.cellType == PSGroupCell && ![row.identifier isEqualToString:@"ReduceMotionReduceSlideAnimationsFooter"]) place = i;
    }
    if (!rows.count) return rows;
    if (place == NSNotFound) place = rows.count;
    NSMutableArray *all = [rows mutableCopy];
    [all insertObjects:CarDotsMotionRow.rows atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(place, 2)]];
    object_setIvar(self, class_getInstanceVariable(PSListController.class, "_specifiers"), all);
    CFRetain((__bridge CFTypeRef)all); // the list expects to own it
    return all;
}

static void CarDotsHook(void) {
    static BOOL done;
    Class motion = NSClassFromString(@"AXMotionController");
    Method method = done || !motion ? NULL : class_getInstanceMethod(motion, @selector(specifiers));
    if (!method) return;
    done = YES;
    CarDotsMotionSpecifiers = (void *)method_getImplementation(method);
    if (!class_addMethod(motion, @selector(specifiers), (IMP)CarDotsAddRow, method_getTypeEncoding(method))) method_setImplementation(method, (IMP)CarDotsAddRow);
}

__attribute__((constructor)) static void CarDotsLoad(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Preferences"]) return;
    CarDotsHook();
    [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:nil usingBlock:^(NSNotification *note) { CarDotsHook(); }];
}
