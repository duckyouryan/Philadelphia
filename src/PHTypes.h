#import <Foundation/Foundation.h>
#import <stdint.h>
#import <math.h>

typedef float real;

typedef struct {
	real x, y;
} vec2;

#define G_CONST 100.0f
#define SOFTENING 2.0f
#define PHYS_DT (1.0f/120.0f)
#define MAX_SUBSTEPS 12
#define PH_PHYSICS_BUDGET_MS 10.0f
#define MAX_BODIES 1024
#define KILL_RADIUS 1000000.0f
#define MAX_PREDICT_POINTS 160
#define TRACER_RATIO 0.00001f
#define BH_THETA 0.5f
#define BH_MIN_SOURCES 48

static inline vec2 vzero(void) {
	vec2 v = { 0.0f, 0.0f };
	return v;
}

static inline vec2 vmake(real x, real y) {
	vec2 v = { x, y };
	return v;
}

static inline vec2 vadd(vec2 a, vec2 b) {
	vec2 v = { a.x + b.x, a.y + b.y };
	return v;
}

static inline vec2 vsub(vec2 a, vec2 b) {
	vec2 v = { a.x - b.x, a.y - b.y };
	return v;
}

static inline vec2 vscale(vec2 a, real s) {
	vec2 v = { a.x * s, a.y * s };
	return v;
}

static inline real vdot(vec2 a, vec2 b) {
	return a.x * b.x + a.y * b.y;
}

static inline real vlen2(vec2 a) {
	return a.x * a.x + a.y * a.y;
}

static inline real vlen(vec2 a) {
	return sqrtf(vlen2(a));
}
