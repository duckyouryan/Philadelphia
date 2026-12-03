#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <string.h>

typedef struct {
	const char *name;
	real a;
	real e;
	real mass;
	real radius;
} PlanetSpec;

static const PlanetSpec kPlanets[] = {
	{ "Mercury", 0.38709893f, 0.20563069f, 0.002324f, 0.5f },
	{ "Venus", 0.72333199f, 0.00677323f, 0.034268f, 0.5f },
	{ "Earth", 1.00000011f, 0.01671022f, 0.042047f, 0.5f },
	{ "Mars", 1.52366231f, 0.09341233f, 0.004518f, 0.5f },
	{ "Jupiter", 5.20336301f, 0.04839266f, 13.363752f, 1.0f },
	{ "Saturn", 9.53707032f, 0.05415060f, 4.001247f, 1.0f },
	{ "Uranus", 19.19126393f, 0.04716771f, 0.611191f, 1.0f },
	{ "Neptune", 30.06896348f, 0.00858587f, 0.721009f, 1.0f }
};

typedef struct {
	const char *name;
	const char *parent;
	real retrograde;
} MoonSpec;

static const MoonSpec kMoons[] = {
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

static int find_uid(const World *w, const char *name) {
	for (int i = 0; i < w->count; i++) {
		if (strcmp(w->b[i].name, name) == 0) {
			return w->b[i].uid;
		}
	}
	return 0;
}

static vec2 position_of(const World *w, int uid) {
	int index = world_index_of_uid(w, uid);
	return index >= 0 ? w->b[index].pos : vzero();
}

static vec2 velocity_of(const World *w, int uid) {
	int index = world_index_of_uid(w, uid);
	return index >= 0 ? w->b[index].vel : vzero();
}

int main(void) {
	@autoreleasepool {
		World w;
		NSString *path = [[NSBundle mainBundle] pathForResource:@"03-SolarSystem" ofType:@"plist"];
		if (!path) {
			path = @"Resources/Presets/03-SolarSystem.plist";
		}
		if (!PHLoadWorldFromPlist(path, &w)) {
			printf("load FAIL\n");
			return 1;
		}
		int initialCount = w.count;
		NSNumber *auNumber = [[NSDictionary dictionaryWithContentsOfFile:path] objectForKey:@"au"];
		real au = auNumber ? [auNumber floatValue] : 150.0f;
		real energy0 = world_energy(&w);
		real year = 2.0f * (real)M_PI * sqrtf(au * au * au / (G_CONST * (14000.0f + 20.0f)));
		real total = 100.0f * year;
		real simulated = 0.0f;
		int countOk = 1;
		int planetsOk = 1;
		int moonsOk = 1;
		int signsOk = 1;
		real maxDrift = 0.0f;

		for (int i = 0; i < (int)(sizeof(kPlanets) / sizeof(kPlanets[0])); i++) {
			int uid = find_uid(&w, kPlanets[i].name);
			vec2 p = position_of(&w, uid);
			vec2 v = velocity_of(&w, uid);
			real momentum = p.x * v.y - p.y * v.x;
			if (momentum >= 0.0f) {
				signsOk = 0;
			}
		}
		for (int i = 0; i < (int)(sizeof(kMoons) / sizeof(kMoons[0])); i++) {
			int uid = find_uid(&w, kMoons[i].name);
			int parent = find_uid(&w, kMoons[i].parent);
			vec2 p = vsub(position_of(&w, uid), position_of(&w, parent));
			vec2 v = vsub(velocity_of(&w, uid), velocity_of(&w, parent));
			real momentum = p.x * v.y - p.y * v.x;
			if ((kMoons[i].retrograde && momentum <= 0.0f) || (!kMoons[i].retrograde && momentum >= 0.0f)) {
				signsOk = 0;
			}
		}

		int tick = 0;
		while (simulated < total) {
			world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			simulated += 0.1f;
			if (w.count != initialCount) {
				countOk = 0;
				break;
			}
			for (int i = 0; i < (int)(sizeof(kPlanets) / sizeof(kPlanets[0])); i++) {
				int uid = find_uid(&w, kPlanets[i].name);
				real distance = vlen(position_of(&w, uid));
				real low = 0.9f * kPlanets[i].a * au * (1.0f - kPlanets[i].e);
				real high = 1.1f * kPlanets[i].a * au * (1.0f + kPlanets[i].e);
				if (distance < low || distance > high) {
					planetsOk = 0;
				}
			}
			for (int i = 0; i < (int)(sizeof(kMoons) / sizeof(kMoons[0])); i++) {
				int uid = find_uid(&w, kMoons[i].name);
				int parentUid = find_uid(&w, kMoons[i].parent);
				real distance = vlen(vsub(position_of(&w, uid), position_of(&w, parentUid)));
				real aPx = au;
				for (int j = 0; j < (int)(sizeof(kPlanets) / sizeof(kPlanets[0])); j++) {
					if (strcmp(kPlanets[j].name, kMoons[i].parent) == 0) {
						aPx = kPlanets[j].a * au;
						break;
					}
				}
				real parentMass = 150.0f;
				for (int j = 0; j < (int)(sizeof(kPlanets) / sizeof(kPlanets[0])); j++) {
					if (strcmp(kPlanets[j].name, kMoons[i].parent) == 0) {
						parentMass = kPlanets[j].mass;
						break;
					}
				}
				real hill = aPx * cbrtf(parentMass / (3.0f * 14000.0f));
				if (distance > 0.5f * hill) {
					moonsOk = 0;
				}
			}
			if (++tick % 100 == 0) {
				real drift = fabsf((world_energy(&w) - energy0) / energy0);
				if (drift > maxDrift) {
					maxDrift = drift;
				}
			}
		}

		World beltWorld;
		PHLoadWorldFromPlist(path, &beltWorld);
		srand(1);
		int beforeBelt = beltWorld.count;
		int beltAdded = world_add_belt(&beltWorld, vzero(), vzero(), 14000.0f, 50, 2.8f * au, 1);
		int beltOk = beltAdded == 50;
		for (int f = 0; f < 10000 && beltOk; f++) {
			world_update(&beltWorld, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
			if (beforeBelt - beltWorld.count > 5) {
				beltOk = 0;
				break;
			}
			for (int i = 0; i < beltWorld.count; i++) {
				if (vlen(beltWorld.b[i].pos) > 40.0f * au) {
					beltOk = 0;
					break;
				}
			}
		}
		printf("belt stable: %s (added %d)\n", beltOk ? "PASS" : "FAIL", beltAdded);

		printf("body count stable: %s\n", countOk ? "PASS" : "FAIL");
		printf("planet bounds: %s\n", planetsOk ? "PASS" : "FAIL");
		printf("moon bounds: %s\n", moonsOk ? "PASS" : "FAIL");
		printf("angular momentum signs: %s\n", signsOk ? "PASS" : "FAIL");
		printf("max relative energy drift: %.4f%%\n", maxDrift * 100.0f);
	}
	return 0;
}
