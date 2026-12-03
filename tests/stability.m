#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <math.h>
#import <string.h>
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
		int initial = w.count;
		real escapeRadius = 40.0f * PHResolveTestAU(path);
		real energy0 = world_energy(&w);
		int named[MAX_BODIES];
		char names[MAX_BODIES][16];
		int namedCount = 0;
		for (int i = 0; i < w.count; i++) {
			if (w.b[i].name[0] != 0) {
				named[namedCount] = w.b[i].uid;
				memcpy(names[namedCount], w.b[i].name, 16);
				namedCount++;
			}
		}
		real lo[MAX_BODIES];
		real hi[MAX_BODIES];
		for (int k = 0; k < namedCount; k++) {
			lo[k] = 1e9f;
			hi[k] = 0.0f;
		}
		int badValues = 0;
		int escaped = 0;
		real maxDrift = 0.0f;
		int steps = (int)(seconds / 0.1f);
		for (int step = 0; step < steps; step++) {
			world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			for (int i = 0; i < w.count; i++) {
				Body *body = &w.b[i];
				if (!isfinite(body->pos.x) || !isfinite(body->pos.y) || !isfinite(body->vel.x) || !isfinite(body->vel.y) || !isfinite(body->mass)) {
					badValues = 1;
				}
				if (vlen(body->pos) > escapeRadius) {
					escaped = 1;
				}
			}
			for (int k = 0; k < namedCount; k++) {
				int index = world_index_of_uid(&w, named[k]);
				if (index >= 0) {
					real radius = vlen(w.b[index].pos);
					if (radius < lo[k]) lo[k] = radius;
					if (radius > hi[k]) hi[k] = radius;
				}
			}
			if ((step + 1) % 100 == 0) {
				real drift = fabsf((world_energy(&w) - energy0) / energy0);
				if (drift > maxDrift) maxDrift = drift;
			}
		}
		printf("stability %s: bodies %d -> %d (%s)\n", [path UTF8String], initial, w.count, w.count == initial ? "PASS" : "FAIL");
		printf("values: %s  escape: %s  drift %.4f%%\n", badValues ? "FAIL" : "PASS", escaped ? "FAIL" : "PASS", maxDrift * 100.0f);
		for (int k = 0; k < namedCount; k++) {
			printf("  %-12s r %8.1f .. %8.1f\n", names[k], lo[k], hi[k]);
		}
	}
	return 0;
}
