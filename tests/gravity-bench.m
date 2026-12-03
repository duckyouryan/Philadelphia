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

int main(int argc, const char **argv) {
	@autoreleasepool {
		NSString *path = PHResolveTestPath(argc > 1 ? argv[1] : NULL);
		World w;
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL %s\n", [path UTF8String]);
			return 1;
		}
		world_compute_acc_direct(&w);
		vec2 reference[MAX_BODIES];
		for (int i = 0; i < w.count; i++) reference[i] = w.b[i].acc;

		world_compute_acc(&w);
		real worst = 0.0f;
		real worstNorm = 0.0f;
		for (int i = 0; i < w.count; i++) {
			if (w.b[i].fixed) continue;
			real difference = vlen(vsub(w.b[i].acc, reference[i]));
			real magnitude = vlen(reference[i]);
			real relative = magnitude > 1e-9f ? difference / magnitude : difference;
			if (relative > worst) {
				worst = relative;
				worstNorm = magnitude;
			}
		}
		const int iterations = 100;
		double start = PHNowMs();
		for (int i = 0; i < iterations; i++) world_compute_acc(&w);
		double per = (PHNowMs() - start) / iterations;
		printf("%s: %d bodies, BH max relative force error %.4f%% (|a|=%.3f), %5.3f ms/iter\n",
		       [path UTF8String], w.count, worst * 100.0f, worstNorm, per);
	}
	return 0;
}
