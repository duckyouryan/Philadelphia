#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <math.h>
#import <string.h>
#import "testutil.h"

typedef struct {
	const char *name;
	const char *parent;
	int retrograde;
} TestMoon;

static const TestMoon kMoons[] = {
	{ "Moon", "Earth", 0 },
	{ "Phobos", "Mars", 0 },
	{ "Deimos", "Mars", 0 },
	{ "Io", "Jupiter", 0 },
	{ "Europa", "Jupiter", 0 },
	{ "Ganymede", "Jupiter", 0 },
	{ "Callisto", "Jupiter", 0 },
	{ "Enceladus", "Saturn", 0 },
	{ "Rhea", "Saturn", 0 },
	{ "Titan", "Saturn", 0 },
	{ "Titania", "Uranus", 0 },
	{ "Oberon", "Uranus", 0 },
	{ "Triton", "Neptune", 1 }
};

static int indexOfName(const World *w, const char *name) {
	for (int i = 0; i < w->count; i++) {
		if (strcmp(w->b[i].name, name) == 0) {
			return i;
		}
	}
	return -1;
}

int main(int argc, const char **argv) {
	@autoreleasepool {
		NSString *path = PHResolveTestPath(argc > 1 ? argv[1] : NULL);
		real seconds = PHResolveTestSeconds(argc > 2 ? argv[2] : NULL, 1000.0f);
		World w;
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL %s\n", [path UTF8String]);
			return 1;
		}
		int count = (int)(sizeof(kMoons) / sizeof(kMoons[0]));
		real worst[32];
		for (int k = 0; k < count; k++) worst[k] = 0.0f;
		int signsOk = 1;
		int steps = (int)(seconds / 0.1f);
		for (int step = 0; step < steps; step++) {
			world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			for (int k = 0; k < count; k++) {
				int moon = indexOfName(&w, kMoons[k].name);
				int parent = indexOfName(&w, kMoons[k].parent);
				if (moon < 0 || parent < 0) {
					signsOk = 0;
					continue;
				}
				vec2 offset = vsub(w.b[moon].pos, w.b[parent].pos);
				vec2 relative = vsub(w.b[moon].vel, w.b[parent].vel);
				real distance = vlen(offset);
				real aPx = vlen(w.b[parent].pos);
				real mass = w.b[parent].mass;
				real hill = aPx * cbrtf(mass / (3.0f * 14000.0f));
				if (hill > 0.0f) {
					real ratio = distance / (0.5f * hill);
					if (ratio > worst[k]) worst[k] = ratio;
				}
				real sign = offset.x * relative.y - offset.y * relative.x;
				if ((kMoons[k].retrograde && sign <= 0.0f) || (!kMoons[k].retrograde && sign >= 0.0f)) {
					signsOk = 0;
				}
			}
		}
		int boundsOk = 1;
		for (int k = 0; k < count; k++) {
			if (worst[k] > 1.0f) boundsOk = 0;
			printf("  %-12s worst hill ratio %.3f (%s)\n", kMoons[k].name, worst[k], worst[k] <= 1.0f ? "PASS" : "FAIL");
		}
		printf("moon bounds: %s  signs: %s\n", boundsOk ? "PASS" : "FAIL", signsOk ? "PASS" : "FAIL");
	}
	return 0;
}
