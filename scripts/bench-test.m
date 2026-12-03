#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <string.h>
#import <stdlib.h>
#import <mach/mach_time.h>

static mach_timebase_info_data_t gTimebase;

static real Milliseconds(uint64_t start, uint64_t end) {
	uint64_t nanoseconds = (end - start) * gTimebase.numer / gTimebase.denom;
	return (real)nanoseconds / 1000000.0f;
}

static unsigned int NextState(unsigned int *state) {
	unsigned int x = *state;
	x ^= x << 13;
	x ^= x >> 17;
	x ^= x << 5;
	*state = x;
	return x;
}

static real Unit(unsigned int *state) {
	return (real)(NextState(state) % 100000) / 100000.0f;
}

static World BuildTracerWorld(int tracers, unsigned int *state) {
	World w;
	world_init(&w);
	world_add(&w, vzero(), vzero(), 22, PHMaterialSun, 14000, 1);
	for (int i = 0; i < tracers; i++) {
		real angle = 2.0f * (real)M_PI * Unit(state);
		real radius = 100.0f + 900.0f * Unit(state);
		real speed = sqrtf(G_CONST * 14000.0f / radius);
		vec2 position = vmake(cosf(angle) * radius, sinf(angle) * radius);
		vec2 velocity = vmake(sinf(angle) * speed, -cosf(angle) * speed);
		world_add(&w, position, velocity, 0.1f, PHMaterialDebris, 0.0001f, 0);
	}
	return w;
}

static World BuildEqualWorld(int count, unsigned int *state) {
	World w;
	world_init(&w);
	for (int i = 0; i < count; i++) {
		real angle = 2.0f * (real)M_PI * Unit(state);
		real radius = 400.0f * sqrtf(Unit(state));
		world_add(&w, vmake(cosf(angle) * radius, sinf(angle) * radius), vzero(), 1.0f, PHMaterialRock, 1.0f, 0);
	}
	return w;
}

static void RunNeonBench(void) {
#if defined(__ARM_NEON__) || defined(__ARM_NEON)
	unsigned int state = 4242;
	World scalarWorld = BuildEqualWorld(300, &state);
	World neonWorld = scalarWorld;
	world_compute_acc_gather_scalar(&scalarWorld);
	world_compute_acc_gather_neon(&neonWorld);
	real average = 0.0f;
	for (int i = 0; i < neonWorld.count; i++) {
		average += vlen(neonWorld.b[i].acc);
	}
	average /= (real)neonWorld.count;
	real worst = 0.0f;
	for (int i = 0; i < neonWorld.count; i++) {
		real reference = fmaxf(vlen(scalarWorld.b[i].acc), average);
		if (reference < 0.000001f) reference = 0.000001f;
		real error = vlen(vsub(scalarWorld.b[i].acc, neonWorld.b[i].acc)) / reference;
		if (error > worst) worst = error;
	}
	printf("NEON accuracy: %.6f (%s)\n", worst, worst < 0.0001f ? "PASS" : "FAIL");
	World sourcesScalar = BuildEqualWorld(300, &state);
	World sourcesNeon = sourcesScalar;
	uint64_t start = mach_absolute_time();
	for (int i = 0; i < 100; i++) world_compute_acc_gather_scalar(&sourcesScalar);
	real scalarMs = Milliseconds(start, mach_absolute_time()) / 100.0f;
	start = mach_absolute_time();
	for (int i = 0; i < 100; i++) world_compute_acc_gather_neon(&sourcesNeon);
	real neonMs = Milliseconds(start, mach_absolute_time()) / 100.0f;
	printf("NEON timing 300 sources: scalar %.3f ms neon %.3f ms\n", scalarMs, neonMs);
	World tracersScalar = BuildTracerWorld(1000, &state);
	World tracersNeon = tracersScalar;
	start = mach_absolute_time();
	for (int i = 0; i < 100; i++) world_compute_acc_gather_scalar(&tracersScalar);
	scalarMs = Milliseconds(start, mach_absolute_time()) / 100.0f;
	start = mach_absolute_time();
	for (int i = 0; i < 100; i++) world_compute_acc_gather_neon(&tracersNeon);
	neonMs = Milliseconds(start, mach_absolute_time()) / 100.0f;
	printf("NEON timing 1000 tracers: scalar %.3f ms neon %.3f ms\n", scalarMs, neonMs);
#else
	printf("NEON accuracy: SKIPPED\n");
	printf("NEON timing 300 sources: SKIPPED\n");
	printf("NEON timing 1000 tracers: SKIPPED\n");
#endif
}

static void RunThreadBench(int tracers) {
	unsigned int state = 9876;
	World one = BuildTracerWorld(tracers, &state);
	World two = one;
	PHSetThreadCount(1);
	uint64_t start = mach_absolute_time();
	for (int i = 0; i < 50; i++) {
		world_step(&one);
	}
	real oneMs = Milliseconds(start, mach_absolute_time()) / 50.0f;
	PHSetThreadCount(2);
	start = mach_absolute_time();
	for (int i = 0; i < 50; i++) {
		world_step(&two);
	}
	real twoMs = Milliseconds(start, mach_absolute_time()) / 50.0f;
	int positionsOk = one.count == two.count;
	for (int i = 0; i < one.count && positionsOk; i++) {
		real scale = fmaxf(1.0f, vlen(one.b[i].pos));
		if (world_is_tracer(&one, i)) {
			if (memcmp(&one.b[i].pos, &two.b[i].pos, sizeof(vec2)) != 0) {
				positionsOk = 0;
			}
		} else if (vlen(vsub(one.b[i].pos, two.b[i].pos)) / scale > 0.00001f) {
			positionsOk = 0;
		}
	}
	printf("thread %d tracers: 1T %.3f ms 2T %.3f ms speedup %.2fx positions %s\n", tracers, oneMs, twoMs, twoMs > 0.0f ? oneMs / twoMs : 0.0f, positionsOk ? "PASS" : "FAIL");
}

int main(void) {
	@autoreleasepool {
		mach_timebase_info(&gTimebase);
		unsigned int state = 12345;

		World bh;
		world_init(&bh);
		for (int i = 0; i < 300; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 400.0f * sqrtf(Unit(&state));
			world_add(&bh, vmake(cosf(angle) * radius, sinf(angle) * radius), vzero(), 1.0f, PHMaterialRock, 1.0f, 0);
		}
		world_compute_acc(&bh);
		vec2 accelerations[300];
		for (int i = 0; i < 300; i++) accelerations[i] = bh.b[i].acc;
		world_compute_acc_direct(&bh);
		real average = 0.0f;
		for (int i = 0; i < 300; i++) {
			average += vlen(bh.b[i].acc);
		}
		average /= 300.0f;
		real worst = 0.0f;
		for (int i = 0; i < 300; i++) {
			real reference = vlen(bh.b[i].acc);
			if (reference < average) reference = average;
			if (reference < 0.000001f) reference = 0.000001f;
			real error = vlen(vsub(accelerations[i], bh.b[i].acc)) / reference;
			if (error > worst) worst = error;
		}
		printf("BH accuracy: %.4f (%s)\n", worst, worst < 0.01f ? "PASS" : "FAIL");

		World direct;
		NSString *path = @"Resources/Presets/03-SolarSystem.plist";
		PHLoadWorldFromPlist(path, &direct);
		World optimized = direct;
		for (int i = 0; i < 50; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 100.0f + 300.0f * Unit(&state);
			real speed = sqrtf(G_CONST * 14000.0f / radius);
			vec2 position = vmake(cosf(angle) * radius, sinf(angle) * radius);
			vec2 velocity = vmake(sinf(angle) * speed, -cosf(angle) * speed);
			world_add(&direct, position, velocity, 1.0f, PHMaterialDebris, 0.0001f, 0);
			world_add(&optimized, position, velocity, 1.0f, PHMaterialDebris, 0.0001f, 0);
		}
		for (int f = 0; f < 1000; f++) {
			world_update(&direct, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			world_update(&optimized, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		real tracerError = 0.0f;
		for (int i = 0; i < direct.count && i < optimized.count; i++) {
			real error = vlen(vsub(direct.b[i].pos, optimized.b[i].pos));
			if (world_is_tracer(&direct, i)) {
				if (error > tracerError) tracerError = error;
			} else if (error > 1.0f) {
				tracerError = 100.0f;
			}
		}
		printf("tracer accuracy: %.2f px (%s)\n", tracerError, tracerError < 5.0f ? "PASS" : "FAIL");

		World sweep;
		world_init(&sweep);
		for (int i = 0; i < 500; i++) {
			real x = 800.0f * Unit(&state) - 400.0f;
			real y = 800.0f * Unit(&state) - 400.0f;
			world_add(&sweep, vmake(x, y), vzero(), 2.0f, PHMaterialRock, 1.0f, 0);
		}
		world_compute_acc(&sweep);
		for (int i = 0; i < 20; i++) {
			world_update(&sweep, PHYS_DT, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		printf("collision sweep: %s (bodies %d)\n", sweep.count > 0 ? "PASS" : "FAIL", sweep.count);

		RunThreadBench(600);
		RunThreadBench(1000);
		PHSetThreadCount(2);
		RunNeonBench();

		World timings;
		world_init(&timings);
		world_add(&timings, vzero(), vzero(), 22, PHMaterialStar, 14000, 1);
		for (int i = 0; i < 20; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 100.0f + 400.0f * Unit(&state);
			real speed = sqrtf(G_CONST * 14000.0f / radius);
			world_add(&timings, vmake(cosf(angle) * radius, sinf(angle) * radius), vmake(sinf(angle) * speed, -cosf(angle) * speed), 4, PHMaterialRock, 10, 0);
		}
		for (int i = 0; i < 1000; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 200.0f + 800.0f * Unit(&state);
			real speed = sqrtf(G_CONST * 14000.0f / radius);
			world_add(&timings, vmake(cosf(angle) * radius, sinf(angle) * radius), vmake(sinf(angle) * speed, -cosf(angle) * speed), 1, PHMaterialDebris, 0.0001f, 0);
		}
		world_compute_acc(&timings);
		uint64_t start = mach_absolute_time();
		for (int i = 0; i < 100; i++) world_step(&timings);
		printf("timing 1+20+1000: %.3f ms/step\n", Milliseconds(start, mach_absolute_time()) / 100.0f);

		World sources300;
		world_init(&sources300);
		for (int i = 0; i < 300; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 400.0f * sqrtf(Unit(&state));
			world_add(&sources300, vmake(cosf(angle) * radius, sinf(angle) * radius), vzero(), 1, PHMaterialRock, 1, 0);
		}
		world_compute_acc(&sources300);
		start = mach_absolute_time();
		for (int i = 0; i < 100; i++) world_step(&sources300);
		printf("timing 300 sources: %.3f ms/step\n", Milliseconds(start, mach_absolute_time()) / 100.0f);

		World sources1024;
		world_init(&sources1024);
		for (int i = 0; i < 1024; i++) {
			real angle = 2.0f * (real)M_PI * Unit(&state);
			real radius = 600.0f * sqrtf(Unit(&state));
			world_add(&sources1024, vmake(cosf(angle) * radius, sinf(angle) * radius), vzero(), 1, PHMaterialRock, 1, 0);
		}
		world_compute_acc(&sources1024);
		start = mach_absolute_time();
		for (int i = 0; i < 20; i++) world_step(&sources1024);
		printf("timing 1024 sources: %.3f ms/step\n", Milliseconds(start, mach_absolute_time()) / 20.0f);
	}
	return 0;
}
