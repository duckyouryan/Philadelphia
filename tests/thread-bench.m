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
		int available = (int)[[NSProcessInfo processInfo] activeProcessorCount];
		if (available < 1) available = 1;
		if (available > PH_MAX_THREADS) available = PH_MAX_THREADS;
		printf("%s: %d bodies, %d logical processors\n", [path UTF8String], w.count, available);
		double baseline = 0.0;
		const int iterations = 120;
		for (int threads = 1; threads <= available; threads++) {
			PHSetThreadCount(threads);
			for (int i = 0; i < 10; i++) world_compute_acc(&w);
			double start = PHNowMs();
			for (int i = 0; i < iterations; i++) world_compute_acc(&w);
			double per = (PHNowMs() - start) / iterations;
			if (threads == 1) baseline = per;
			printf("  %2dT  %7.3f ms/iter  %5.2fx\n", threads, per, baseline / per);
		}
	}
	return 0;
}
