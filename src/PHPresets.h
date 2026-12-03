#import <Foundation/Foundation.h>
#import "PHTypes.h"
#import "PHWorld.h"

NSArray *PHBundlePresetPaths(void);
NSArray *PHBundlePresetNames(void);
NSArray *PHSavePaths(void);
NSArray *PHSaveNames(void);
NSString *PHFindPresetPathWithName(NSString *name);
int PHPresetCenterIndex(NSString *path);
real PHPresetZoom(NSString *path);
BOOL PHLoadWorldFromPlist(NSString *path, World *world);
NSString *PHSaveWorldToFile(World *world, int centerIndex);
