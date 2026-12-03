#import "PHTypes.h"
#import <dispatch/dispatch.h>

#define PAR_MIN_BODIES 200
#define PH_MAX_THREADS 64

typedef struct {
	int uid;
	char name[16];
	vec2 pos, vel, acc;
	real mass;
	real radius;          /* point-sprite size, never used for contact tests */
	real physicalRadius;  /* collision cross-section */
	real cr, cg, cb;
	int material;
	int fixed;
	int alive;
} Body;

typedef struct {
	Body b[MAX_BODIES];
	int count;
	int nextUid;
	int revision;
	unsigned int nameSeed;
	real accum;
	/* Visual LOD only. Never used to decide who sources gravity. */
	real tracerRatio;
	real maxMass;
	int sourceCount;
	int tracerCount;
	real collisionMs;
	real treeMs;
} World;

void PHSetThreadCount(int count);
int PHGetThreadCount(void);
void PHParallelRange(int count, void (^block)(int start, int end));
void world_init(World *w);
void world_set_name(World *w, int index, const char *name);
void world_set_physical_radius(World *w, int index, real radius);
void world_assign_name(World *w, int index);
int world_add(World *w, vec2 pos, vec2 vel, real radius, int material, real mass, int fixed);
void world_remove_at(World *w, int index);
int world_index_of_uid(const World *w, int uid);
void world_compute_acc(World *w);
void world_step(World *w);
/* Visual LOD hint (short trails, fewer labels in crowded scenes).
   Every body still sources and feels gravity regardless of this result. */
int world_is_tracer(const World *w, int index);
void world_compute_acc_direct(World *w);
void world_compute_acc_gather_scalar(World *w);
void world_compute_acc_gather_neon(World *w);
int world_update(World *w, real elapsed, real speed, int paused, int reversed, int maxSteps);
int world_update_timed(World *w, real elapsed, real speed, int paused, int reversed, int maxSteps, real budgetMs);
real world_energy(const World *w);
void world_predict(const World *w, Body ghost, vec2 *outPoints, int *outCount, int *outHitCollision, real seconds);
int world_add_belt(World *w, vec2 centerPos, vec2 centerVel, real centerMass, int count, real radius, int deterministic);

typedef struct {
	int valid, bound;
	real distance, speed, a, e, period, periapsis, apoapsis;
	int centerUid;
} OrbitInfo;

void world_orbit_info(const World *w, Body body, int centerUid, OrbitInfo *out);
