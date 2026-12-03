#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <string.h>
#import "testutil.h"

int main(int argc, const char **argv) {
	@autoreleasepool {
		NSString *path = PHResolveTestPath(argc > 1 ? argv[1] : NULL);
		real seconds = PHResolveTestSeconds(argc > 2 ? argv[2] : NULL, 1200.0f);
		World w;
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL %s\n", [path UTF8String]);
			return 1;
		}
		int initial = w.count;
		char names[MAX_BODIES][16];
		int uids[MAX_BODIES];
		real masses[MAX_BODIES];
		for (int i = 0; i < initial; i++) {
			memcpy(names[i], w.b[i].name, 16);
			uids[i] = w.b[i].uid;
			masses[i] = w.b[i].mass;
		}
		int merges = 0;
		int steps = (int)(seconds / 0.1f);
		for (int step = 0; step < steps; step++) {
			world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			if (w.count == initial) {
				continue;
			}
			int alive[8192];
			memset(alive, 0, sizeof(alive));
			for (int i = 0; i < w.count; i++) {
				if (w.b[i].uid > 0 && w.b[i].uid < 8192) alive[w.b[i].uid] = 1;
			}
			printf("t=%7.1f bodies %d -> %d lost:", (step + 1) * 0.1f, initial, w.count);
			for (int i = 0; i < initial; i++) {
				if (uids[i] > 0 && uids[i] < 8192 && !alive[uids[i]]) {
					printf(" %s(uid %d)", names[i][0] ? names[i] : "unnamed", uids[i]);
				}
			}
			for (int i = 0; i < w.count; i++) {
				for (int k = 0; k < initial; k++) {
					if (uids[k] == w.b[i].uid && w.b[i].mass > masses[k] * 1.0001f) {
						printf(" -> %s(uid %d) %.6f -> %.6f", w.b[i].name[0] ? w.b[i].name : "unnamed", w.b[i].uid, masses[k], w.b[i].mass);
					}
				}
			}
			printf("\n");
			merges++;
			initial = w.count;
		}
		printf("merges: %d (%s)\n", merges, merges == 0 ? "PASS" : "FAIL");
	}
	return 0;
}
