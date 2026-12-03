#import <Foundation/Foundation.h>
#import <stdlib.h>

static inline NSString *PHResolveTestPath(const char *argument) {
	NSString *path = argument ? [NSString stringWithUTF8String:argument] : @"../Resources/Presets/03-SolarSystem.plist";
	NSFileManager *manager = [NSFileManager defaultManager];
	if ([manager fileExistsAtPath:path]) {
		return path;
	}
	NSString *fromRoot = [@"Resources/Presets" stringByAppendingPathComponent:[path lastPathComponent]];
	if ([manager fileExistsAtPath:fromRoot]) {
		return fromRoot;
	}
	NSString *fromTests = [@"../Resources/Presets" stringByAppendingPathComponent:[path lastPathComponent]];
	if ([manager fileExistsAtPath:fromTests]) {
		return fromTests;
	}
	return path;
}

static inline real PHResolveTestSeconds(const char *argument, real fallback) {
	return argument ? (real)atof(argument) : fallback;
}

static inline real PHResolveTestAU(NSString *path) {
	NSNumber *au = [[NSDictionary dictionaryWithContentsOfFile:path] objectForKey:@"au"];
	return au ? [au floatValue] : 150.0f;
}
