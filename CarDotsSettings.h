#pragma once
#import <Foundation/Foundation.h>
#if !TARGET_OS_SIMULATOR
#import <rootless.h>
#endif

#define CARDOTS_SETTINGS @"com.shalamand3r.cardots"
#define CARDOTS_CHANGED "com.shalamand3r.cardots.changed"

static inline BOOL CarDotsSetting(NSUserDefaults *settings, NSString *key, BOOL fallback) {
    return [settings objectForKey:key] ? [settings boolForKey:key] : fallback;
}

static inline NSString *CarDotsFile(NSString *name) {
    NSString *path = [@"/Library/Application Support/CarDots" stringByAppendingPathComponent:name];
#if TARGET_OS_SIMULATOR
    return [NSProcessInfo.processInfo.environment[@"CARDOTS_FILES"] stringByAppendingPathComponent:name] ?: path;
#else
    return ROOT_PATH_NS(path);
#endif
}

static inline NSDictionary *CarDotsWords(void) { // apples own from ios 18
    static NSDictionary *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *all = [NSDictionary dictionaryWithContentsOfFile:CarDotsFile(@"Languages.plist")];
        NSArray *languages = [@[@"en"] arrayByAddingObjectsFromArray:all.allKeys ?: @[]];
        words = all[[NSBundle preferredLocalizationsFromArray:languages forPreferences:NSLocale.preferredLanguages].firstObject];
    });
    return words;
}

static inline NSString *CarDotsText(NSString *english) { return CarDotsWords()[english] ?: english; }
