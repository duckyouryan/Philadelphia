#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHNames.h"
#import <string.h>

int main(void) {
	@autoreleasepool {
		World w;
		world_init(&w);
		world_add(&w, vmake(0, 0), vzero(), 22, PHMaterialStar, 14000, 1);
		world_add(&w, vmake(200, 0), vmake(0, 83.67f), 6, PHMaterialRock, 0, 0);
		world_add(&w, vmake(-120, 0), vmake(0, -108), 6, PHMaterialRock, 0, 0);
		world_compute_acc(&w);

		Body g;
		memset(&g, 0, sizeof(g));
		g.pos = vmake(0, -150);
		g.vel = vmake(100, 0);
		g.radius = 6;
		g.material = PHMaterialRock;
		g.mass = PHMaterialMass(PHMaterialRock, 6);
		g.alive = 1;

		vec2 points[MAX_PREDICT_POINTS];
		int count = 0;
		int hit = 0;
		world_predict(&w, g, points, &count, &hit, 4.0f);

		World r = w;
		int index = world_add(&r, g.pos, g.vel, g.radius, g.material, g.mass, 0);
		int uid = r.b[index].uid;
		world_compute_acc(&r);
		for (int i = 0; i < 8; i++) {
			world_update(&r, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		int now = world_index_of_uid(&r, uid);
		vec2 actual = r.b[now].pos;
		vec2 predicted = points[24];
		real error = vlen(vsub(actual, predicted));
		printf("prediction error after 0.8 s: %.2f px (%s)\n", error, error < 3.0f ? "PASS" : "FAIL");

		World s = w;
		srand(1);
		double simulated = 0.0;
		double elapsedTotal = 0.0;
		for (int f = 0; f < 3600; f++) {
			real elapsed = (16.0f + (real)(rand() % 140) / 100.0f) / 1000.0f;
			int steps = world_update(&s, elapsed, 1.0f, 0, 0, MAX_SUBSTEPS);
			simulated += steps * PHYS_DT;
			elapsedTotal += elapsed;
		}
		double ratio = simulated / elapsedTotal;
		printf("sim speed ratio: %.3f (%s)\n", ratio, fabs(ratio - 1.0) < 0.02 ? "PASS" : "FAIL");

		World collision;
		world_init(&collision);
		real rockMass = PHMaterialMass(PHMaterialRock, 3.0f);
		world_add(&collision, vmake(0, 0), vmake(80, 0), 6, PHMaterialRock, 8, 0);
		world_add(&collision, vmake(20, 0), vmake(-20, 0), 3, PHMaterialRock, rockMass, 0);
		world_compute_acc(&collision);
		real momentumBefore = 8.0f * 80.0f + rockMass * -20.0f;
		for (int i = 0; i < 1200 && collision.count > 1; i++) {
			world_update(&collision, PHYS_DT, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		real momentumAfter = collision.count == 1 ? collision.b[0].mass * collision.b[0].vel.x : 0.0f;
		real momentumError = fabsf((momentumAfter - momentumBefore) / momentumBefore);
		printf("momentum conservation: %.4f (%s)\n", momentumError, momentumError < 0.01f ? "PASS" : "FAIL");

		World impact;
		world_init(&impact);
		world_add(&impact, vmake(0, 0), vmake(80, 0), 6, PHMaterialRock, 8, 0);
		world_add(&impact, vmake(20, 0), vmake(-70, 0), 3, PHMaterialRock, rockMass, 0);
		world_compute_acc(&impact);
		for (int i = 0; i < 1200 && impact.count > 1; i++) {
			world_update(&impact, PHYS_DT, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		real impactSpeed = impact.count == 1 ? impact.b[0].vel.x : 0.0f;
		real impactChange = fabsf((impactSpeed - 80.0f) / 80.0f);
		printf("impact speed change: %.4f (%s)\n", impactChange, impactChange < 0.05f ? "PASS" : "FAIL");

		World rev;
		world_init(&rev);
		world_add(&rev, vmake(0, 0), vzero(), 22, PHMaterialStar, 14000, 1);
		int p1 = world_add(&rev, vmake(200, 0), vmake(0, 83.67f), 6, PHMaterialRock, 0, 0);
		int p2 = world_add(&rev, vmake(-120, 0), vmake(0, -108), 6, PHMaterialRock, 0, 0);
		world_compute_acc(&rev);
		vec2 start1 = rev.b[p1].pos;
		vec2 start2 = rev.b[p2].pos;
		for (int i = 0; i < 50; i++) {
			world_update(&rev, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
		}
		for (int i = 0; i < 50; i++) {
			world_update(&rev, 0.1f, 1.0f, 0, 1, MAX_SUBSTEPS);
		}
		real reverseError = vlen(vsub(rev.b[p1].pos, start1));
		real reverseError2 = vlen(vsub(rev.b[p2].pos, start2));
		if (reverseError2 > reverseError) {
			reverseError = reverseError2;
		}
		printf("reverse error: %.2f px (%s)\n", reverseError, reverseError < 1.0f ? "PASS" : "FAIL");

		World orbits;
		world_init(&orbits);
		int sunUid = world_add(&orbits, vzero(), vzero(), 22, PHMaterialStar, 14000, 1);
		real circularSpeed = sqrtf(G_CONST * 14000.0f / 200.0f);
		int planetUid = world_add(&orbits, vmake(200, 0), vmake(0, circularSpeed), 6, PHMaterialRock, 0, 0);
		OrbitInfo info;
		world_orbit_info(&orbits, orbits.b[planetUid], sunUid, &info);
		real expectedPeriod = 2.0f * (real)M_PI * 200.0f / circularSpeed;
		int circularOk = info.valid && info.bound && info.e < 0.01f && fabsf(info.a - 200.0f) / 200.0f < 0.01f && fabsf(info.period - expectedPeriod) / expectedPeriod < 0.01f;
		printf("orbit circular: e %.4f a %.2f T %.2f (%s)\n", info.e, info.a, info.period, circularOk ? "PASS" : "FAIL");

		orbits.b[planetUid].vel = vmake(0, circularSpeed * 1.3f);
		world_orbit_info(&orbits, orbits.b[planetUid], sunUid, &info);
		int escapeishOk = info.valid && info.bound == 1 && info.e > 0.4f;
		printf("orbit elliptical: bound %d e %.2f (%s)\n", info.bound, info.e, escapeishOk ? "PASS" : "FAIL");

		orbits.b[planetUid].vel = vmake(0, circularSpeed * 2.0f);
		world_orbit_info(&orbits, orbits.b[planetUid], sunUid, &info);
		int unboundOk = info.valid && info.bound == 0;
		printf("orbit unbound: bound %d (%s)\n", info.bound, unboundOk ? "PASS" : "FAIL");

		int namesOk = 1;
		for (int material = 0; material < PHMaterialCount; material++) {
			char first[16];
			char second[16];
			for (int i = 0; i < 1000; i++) {
				unsigned int seed = (unsigned int)i * 2654435761u + (unsigned int)material;
				PHGenerateName(material, seed, first, sizeof(first));
				PHGenerateName(material, seed, second, sizeof(second));
				if (first[0] == 0 || strlen(first) > 15 || strcmp(first, second) != 0) {
					namesOk = 0;
					break;
				}
			}
		}
		printf("generated names: %s\n", namesOk ? "PASS" : "FAIL");
	}
	return 0;
}
