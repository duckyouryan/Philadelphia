#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <math.h>
#import <stdlib.h>
#import "testutil.h"

int main(int argc, const char **argv) {
	@autoreleasepool {
		NSString *path = PHResolveTestPath(argc > 1 ? argv[1] : NULL);
		real seconds = PHResolveTestSeconds(argc > 2 ? argv[2] : NULL, 1000.0f);
		World w;
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL %s\n", [path UTF8String]);
			return 1;
		}
		real au = PHResolveTestAU(path);
		srand(1);
		int before = w.count;
		int added = world_add_belt(&w, vzero(), vzero(), 14000.0f, 50, 2.8f * au, 1);
		int escaped = 0;
		real escapeRadius = 40.0f * au;
		int steps = (int)(seconds / 0.1f);
		for (int step = 0; step < steps; step++) {
			world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			for (int i = 0; i < w.count; i++) {
				if (vlen(w.b[i].pos) > escapeRadius) {
					escaped = 1;
				}
			}
			if (before - w.count > 5) {
				break;
			}
		}
		int lost = before - w.count;
		printf("belt %s: added %d, bodies %d -> %d, lost %d (%s), escape %s\n",
		       [path UTF8String], added, before, w.count, lost, lost <= 5 ? "PASS" : "FAIL", escaped ? "FAIL" : "PASS");
	}
	return 0;
}
