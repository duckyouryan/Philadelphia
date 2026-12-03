#import <Foundation/Foundation.h>
#import <mach/mach_time.h>
#import "PHWorld.h"
#import "PHPresets.h"
#import "testutil.h"

static double PHNowMs(void) {
	static mach_timebase_info_data_t tb;
	if (tb.denom == 0) {
		mach_timebase_info(&tb);
	}
	uint64_t t = mach_absolute_time();
	return (double)t * tb.numer / tb.denom / 1e6;
}

/* Reference: evolve the untouched world as a test harness would. */
static void PHFullPredict(const World *w, Body ghost, vec2 *out, int *outCount, real seconds) {
	World temp = *w;
	temp.count = 0;
	for (int i = 0; i < w->count; i++) {
		temp.b[temp.count++] = w->b[i];
	}
	int added = world_add(&temp, ghost.pos, ghost.vel, ghost.radius, ghost.material, ghost.mass, ghost.fixed);
	if (added < 0) {
		*outCount = 0;
		return;
	}
	world_set_physical_radius(&temp, added, ghost.physicalRadius);
	int uid = temp.b[added].uid;
	world_compute_acc(&temp);
	int steps = (int)(seconds / PHYS_DT);
	int every = (steps + 149) / 150;
	*outCount = 0;
	out[(*outCount)++] = ghost.pos;
	for (int step = 0; step < steps; step++) {
		world_step(&temp);
		int index = world_index_of_uid(&temp, uid);
		if (index < 0 || temp.b[index].mass != ghost.mass) {
			break;
		}
		if ((step + 1) % every == 0 && *outCount < MAX_PREDICT_POINTS) {
			out[(*outCount)++] = temp.b[index].pos;
		}
	}
}

int main(int argc, const char **argv) {
	@autoreleasepool {
		NSString *path = PHResolveTestPath(argc > 1 ? argv[1] : NULL);
		World w;
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL %s\n", [path UTF8String]);
			return 1;
		}
		Body ghost = w.b[3];
		ghost.pos = vadd(ghost.pos, vmake(100.0f, 30.0f));
		ghost.mass = 0.5f;
		vec2 reduced[MAX_PREDICT_POINTS];
		vec2 full[MAX_PREDICT_POINTS];
		int reducedCount = 0;
		int fullCount = 0;
		int hit = 0;
		double start = PHNowMs();
		const int iterations = 20;
		for (int i = 0; i < iterations; i++) {
			world_predict(&w, ghost, reduced, &reducedCount, &hit, 4.0f);
		}
		double per = (PHNowMs() - start) / iterations;
		PHFullPredict(&w, ghost, full, &fullCount, 4.0f);
		int common = reducedCount < fullCount ? reducedCount : fullCount;
		real worst = 0.0f;
		for (int i = 0; i < common; i++) {
			real difference = vlen(vsub(reduced[i], full[i]));
			if (difference > worst) worst = difference;
		}
		int accurate = worst < 0.01f && reducedCount == fullCount;
		printf("predict %s: %d bodies, %5.3f ms/4s, points %d/%d, error %.5f px (%s)\n",
		       [path UTF8String], w.count, per, reducedCount, fullCount, worst, accurate ? "PASS" : "FAIL");
	}
	return 0;
}
