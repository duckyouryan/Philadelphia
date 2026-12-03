#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHNames.h"
#import <string.h>
#import <stdlib.h>
#import <mach/mach_time.h>

#if defined(__ARM_NEON__) || defined(__ARM_NEON)
#define PH_HAS_NEON 1
#include <arm_neon.h>
#else
#define PH_HAS_NEON 0
#endif

typedef struct {
	vec2 min, max;
	vec2 center;
	real half;
	vec2 com;
	real mass;
	int children[4];
	int bodyIndex;
	int isLeaf;
} BHNode;

#define PH_GRID_SIZE 2048

static BHNode _bhNodes[4 * MAX_BODIES];
static int _bhNodeCount;
static int _collisionBig[MAX_BODIES];
static int _collisionDead[MAX_BODIES];
static int _gridHead[PH_GRID_SIZE];
static int _gridNext[MAX_BODIES];
static int PHThreads = 1;
#define PH_SCRATCH_SIZE ((MAX_BODIES + 3) & ~3)
static float _scratchX[PH_SCRATCH_SIZE] __attribute__((aligned(16)));
static float _scratchY[PH_SCRATCH_SIZE] __attribute__((aligned(16)));
static float _scratchMass[PH_SCRATCH_SIZE] __attribute__((aligned(16)));
static float _scratchAccX[PH_SCRATCH_SIZE] __attribute__((aligned(16)));
static float _scratchAccY[PH_SCRATCH_SIZE] __attribute__((aligned(16)));
static int _gatherSources[MAX_BODIES];
static int _gatherSourceCount;
static int _gatherTargets[MAX_BODIES];
static int _gatherTargetCount;

void PHInitThreadsInternal(void);

void PHInitThreadsInternal(void) {
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		NSUInteger processors = [[NSProcessInfo processInfo] activeProcessorCount];
		if (processors < 1) processors = 1;
		if (processors > PH_MAX_THREADS) processors = PH_MAX_THREADS;
		/* PH_THREADS lets the console harnesses measure scaling deterministically. */
		const char *override = getenv("PH_THREADS");
		if (override) {
			int requested = atoi(override);
			if (requested >= 1 && requested <= PH_MAX_THREADS) {
				processors = (NSUInteger)requested;
			}
		}
		PHThreads = (int)processors;
	});
}

void PHSetThreadCount(int count) {
	PHInitThreadsInternal();
	if (count < 1) count = 1;
	if (count > PH_MAX_THREADS) count = PH_MAX_THREADS;
	PHThreads = count;
}

int PHGetThreadCount(void) {
	PHInitThreadsInternal();
	return PHThreads;
}

void PHParallelRange(int count, void (^block)(int start, int end)) {
	int threads = PHGetThreadCount();
	if (count < PAR_MIN_BODIES || threads <= 1) {
		block(0, count);
		return;
	}
	dispatch_queue_t queue = dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0);
	dispatch_apply((size_t)threads, queue, ^(size_t k) {
		int start = count * (int)k / threads;
		int end = count * (int)(k + 1) / threads;
		block(start, end);
	});
}

static void PHUpdateStats(World *w);

/* gatherAll = 1: PHGatherAll does every source->target pair itself.
   gatherAll = 0: the caller's source-source loop already covers every pair,
   so the target list must stay empty or forces get counted twice. */
static void PHPrepareScratch(World *w, int gatherAll) {
	for (int i = 0; i < PH_SCRATCH_SIZE; i++) {
		_scratchX[i] = 0.0f;
		_scratchY[i] = 0.0f;
		_scratchMass[i] = 0.0f;
		_scratchAccX[i] = 0.0f;
		_scratchAccY[i] = 0.0f;
	}
	_gatherSourceCount = 0;
	_gatherTargetCount = 0;
	for (int i = 0; i < w->count; i++) {
		_scratchX[i] = w->b[i].pos.x;
		_scratchY[i] = w->b[i].pos.y;
		_scratchMass[i] = w->b[i].mass;
		_gatherSources[_gatherSourceCount++] = i;
		if (gatherAll) {
			_gatherTargets[_gatherTargetCount++] = i;
		}
	}
}

static void PHGatherSourceToTargets(int sourceIndex, int start, int end, int useNeon) {
	real sx = _scratchX[sourceIndex];
	real sy = _scratchY[sourceIndex];
	real mass = _scratchMass[sourceIndex];
	if (mass <= 0.0f || start >= end) {
		return;
	}
#if PH_HAS_NEON
	if (useNeon) {
		float32x4_t sourceX = vdupq_n_f32(sx);
		float32x4_t sourceY = vdupq_n_f32(sy);
		float32x4_t softening = vdupq_n_f32(SOFTENING * SOFTENING);
		float32x4_t base = vdupq_n_f32(G_CONST * mass);
		for (int k = start; k < end; k += 4) {
			int indices[4];
			float targetX[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
			float targetY[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
			float mask[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
			for (int lane = 0; lane < 4; lane++) {
				if (k + lane >= end) {
					break;
				}
				indices[lane] = _gatherTargets[k + lane];
				targetX[lane] = _scratchX[indices[lane]];
				targetY[lane] = _scratchY[indices[lane]];
				mask[lane] = indices[lane] == sourceIndex ? 0.0f : 1.0f;
			}
			float32x4_t dx = vsubq_f32(sourceX, vld1q_f32(targetX));
			float32x4_t dy = vsubq_f32(sourceY, vld1q_f32(targetY));
			float32x4_t r2 = vaddq_f32(vaddq_f32(vmulq_f32(dx, dx), vmulq_f32(dy, dy)), softening);
			float32x4_t inverse = vrsqrteq_f32(r2);
			inverse = vmulq_f32(inverse, vrsqrtsq_f32(vmulq_f32(r2, inverse), inverse));
			inverse = vmulq_f32(inverse, vrsqrtsq_f32(vmulq_f32(r2, inverse), inverse));
			float32x4_t factor = vmulq_f32(vld1q_f32(mask), vmulq_f32(base, vmulq_f32(vmulq_f32(inverse, inverse), inverse)));
			float outputX[4];
			float outputY[4];
			vst1q_f32(outputX, vmulq_f32(factor, dx));
			vst1q_f32(outputY, vmulq_f32(factor, dy));
			for (int lane = 0; lane < 4; lane++) {
				if (k + lane < end && mask[lane] != 0.0f) {
					_scratchAccX[indices[lane]] += outputX[lane];
					_scratchAccY[indices[lane]] += outputY[lane];
				}
			}
		}
		return;
	}
#endif
	for (int k = start; k < end; k++) {
		int target = _gatherTargets[k];
		if (target == sourceIndex) {
			continue;
		}
		real dx = sx - _scratchX[target];
		real dy = sy - _scratchY[target];
		real r2 = dx * dx + dy * dy + SOFTENING * SOFTENING;
		real inverse = 1.0f / (r2 * sqrtf(r2));
		real factor = G_CONST * mass * inverse;
		_scratchAccX[target] += factor * dx;
		_scratchAccY[target] += factor * dy;
	}
}

static void PHCopyScratchAcc(World *w) {
	for (int i = 0; i < w->count; i++) {
		w->b[i].acc = w->b[i].fixed ? vzero() : vmake(_scratchAccX[i], _scratchAccY[i]);
	}
}

static void PHGatherAll(World *w, int useNeon) {
	PHUpdateStats(w);
	PHPrepareScratch(w, 1);
	for (int j = 0; j < _gatherSourceCount; j++) {
		PHGatherSourceToTargets(_gatherSources[j], 0, _gatherTargetCount, useNeon);
	}
	PHCopyScratchAcc(w);
}

void world_compute_acc_gather_scalar(World *w) {
	PHGatherAll(w, 0);
}

void world_compute_acc_gather_neon(World *w) {
	PHGatherAll(w, PH_HAS_NEON);
}

static uint64_t PHNow(void) {
	return mach_absolute_time();
}

void world_set_name(World *w, int index, const char *name) {
	if (index < 0 || index >= w->count) {
		return;
	}
	memset(w->b[index].name, 0, sizeof(w->b[index].name));
	if (name) {
		strncpy(w->b[index].name, name, sizeof(w->b[index].name) - 1);
	}
}

void world_assign_name(World *w, int index) {
	if (index < 0 || index >= w->count) {
		return;
	}
	unsigned int seed = w->nameSeed ^ ((unsigned int)w->b[index].uid * 2654435761u);
	char base[16];
	PHGenerateName(w->b[index].material, seed, base, sizeof(base));
	for (int attempt = 1; attempt < 1000; attempt++) {
		char candidate[16];
		if (attempt == 1) {
			snprintf(candidate, sizeof(candidate), "%s", base);
		} else {
			char number[8];
			snprintf(number, sizeof(number), " %d", attempt);
			int room = 15 - (int)strlen(number);
			char shortened[16];
			snprintf(shortened, (size_t)(room + 1), "%s", base);
			snprintf(candidate, sizeof(candidate), "%s%s", shortened, number);
		}
		int clash = 0;
		for (int i = 0; i < w->count; i++) {
			if (i != index && strcmp(w->b[i].name, candidate) == 0) {
				clash = 1;
				break;
			}
		}
		if (!clash) {
			world_set_name(w, index, candidate);
			return;
		}
	}
	world_set_name(w, index, base);
}

void world_init(World *w) {
	PHInitThreadsInternal();
	w->count = 0;
	w->nextUid = 1;
	w->revision = 0;
	w->nameSeed = arc4random();
	w->accum = 0.0f;
	w->tracerRatio = TRACER_RATIO;
	w->maxMass = 0.0f;
	w->sourceCount = 0;
	w->tracerCount = 0;
	w->collisionMs = 0.0f;
	w->treeMs = 0.0f;
}

int world_add(World *w, vec2 pos, vec2 vel, real radius, int material, real mass, int fixed) {
	if (w->count >= MAX_BODIES) {
		return -1;
	}
	Body *body = &w->b[w->count];
	body->uid = w->nextUid++;
	memset(body->name, 0, sizeof(body->name));
	body->pos = pos;
	body->vel = vel;
	body->acc = vzero();
	body->mass = mass > 0.0f ? mass : PHMaterialMass(material, radius);
	body->radius = radius;
	body->physicalRadius = radius;
	const PHMaterialInfo *materialInfo = PHMaterialGet(material);
	body->cr = materialInfo ? materialInfo->r : 1.0f;
	body->cg = materialInfo ? materialInfo->g : 1.0f;
	body->cb = materialInfo ? materialInfo->b : 1.0f;
	body->material = material;
	body->fixed = fixed;
	body->alive = 1;
	return w->count++;
}

void world_set_physical_radius(World *w, int index, real radius) {
	if (index < 0 || index >= w->count) {
		return;
	}
	w->b[index].physicalRadius = fmaxf(0.0f, radius);
}

void world_remove_at(World *w, int index) {
	if (index < 0 || index >= w->count) {
		return;
	}
	w->b[index].alive = 0;
	int last = w->count - 1;
	if (index != last) {
		w->b[index] = w->b[last];
	}
	w->count--;
}

int world_index_of_uid(const World *w, int uid) {
	for (int i = 0; i < w->count; i++) {
		if (w->b[i].uid == uid) {
			return i;
		}
	}
	return -1;
}

static real PHMilliseconds(uint64_t start, uint64_t end) {
	static mach_timebase_info_data_t timebase;
	if (timebase.denom == 0) {
		mach_timebase_info(&timebase);
	}
	uint64_t nanoseconds = (end - start) * timebase.numer / timebase.denom;
	return (real)nanoseconds / 1000000.0f;
}

static void PHUpdateStats(World *w) {
	w->maxMass = 0.0f;
	for (int i = 0; i < w->count; i++) {
		if (w->b[i].mass > w->maxMass) {
			w->maxMass = w->b[i].mass;
		}
	}
	/* Every body sources the gravitational field. The old tracer/test-particle
	   split let small bodies, including terrestrial planets, stop attracting
	   anything; that is a physics error, not an optimization. */
	w->sourceCount = w->count;
	w->tracerCount = 0;
}

int world_is_tracer(const World *w, int index) {
	if (index < 0 || index >= w->count || w->b[index].fixed) {
		return 0;
	}
	return w->maxMass > 0.0f && w->b[index].mass < w->tracerRatio * w->maxMass;
}

void world_compute_acc_direct(World *w) {
	for (int i = 0; i < w->count; i++) {
		w->b[i].acc = vzero();
	}
	for (int i = 0; i < w->count; i++) {
		for (int j = i + 1; j < w->count; j++) {
			vec2 d = vsub(w->b[j].pos, w->b[i].pos);
			real r2 = vdot(d, d) + SOFTENING * SOFTENING;
			real inv = 1.0f / (r2 * sqrtf(r2));
			if (!w->b[i].fixed) {
				w->b[i].acc = vadd(w->b[i].acc, vscale(d, G_CONST * w->b[j].mass * inv));
			}
			if (!w->b[j].fixed) {
				w->b[j].acc = vsub(w->b[j].acc, vscale(d, G_CONST * w->b[i].mass * inv));
			}
		}
	}
}

static int PHBHCreate(vec2 center, real half) {
	if (_bhNodeCount >= 4 * MAX_BODIES) {
		return -1;
	}
	BHNode *node = &_bhNodes[_bhNodeCount];
	node->center = center;
	node->half = half;
	node->min = vmake(center.x - half, center.y - half);
	node->max = vmake(center.x + half, center.y + half);
	node->mass = 0.0f;
	node->com = vzero();
	node->bodyIndex = -1;
	node->isLeaf = 1;
	for (int i = 0; i < 4; i++) {
		node->children[i] = -1;
	}
	return _bhNodeCount++;
}

static void PHBHInsert(World *w, int sourceIndex) {
	int current = 0;
	while (current >= 0) {
		BHNode *node = &_bhNodes[current];
		if (node->isLeaf) {
			if (node->bodyIndex >= 0) {
				int previous = node->bodyIndex;
				if (node->half < 0.01f) {
					node->bodyIndex = sourceIndex;
					return;
				}
				node->bodyIndex = -1;
				vec2 p = w->b[previous].pos;
				int quadrant = (p.x >= node->center.x ? 1 : 0) + (p.y >= node->center.y ? 2 : 0);
				real half = node->half * 0.5f;
				vec2 center = vmake(node->center.x + (quadrant & 1 ? half : -half), node->center.y + (quadrant & 2 ? half : -half));
				int child = PHBHCreate(center, half);
				if (child < 0) {
					return;
				}
				node->children[quadrant] = child;
				_bhNodes[child].bodyIndex = previous;
				node->isLeaf = 0;
			} else {
				node->bodyIndex = sourceIndex;
				return;
			}
		}
		vec2 p = w->b[sourceIndex].pos;
		int quadrant = (p.x >= node->center.x ? 1 : 0) + (p.y >= node->center.y ? 2 : 0);
		int child = node->children[quadrant];
		if (child < 0) {
			real half = node->half * 0.5f;
			vec2 center = vmake(node->center.x + (quadrant & 1 ? half : -half), node->center.y + (quadrant & 2 ? half : -half));
			child = PHBHCreate(center, half);
			if (child < 0) {
				return;
			}
			node->children[quadrant] = child;
		}
		current = child;
	}
}

static void PHBHCompute(World *w) {
	for (int nodeIndex = _bhNodeCount - 1; nodeIndex >= 0; nodeIndex--) {
		BHNode *node = &_bhNodes[nodeIndex];
		if (node->bodyIndex >= 0) {
			node->mass = w->b[node->bodyIndex].mass;
			node->com = w->b[node->bodyIndex].pos;
			continue;
		}
		real mass = 0.0f;
		vec2 weighted = vzero();
		for (int i = 0; i < 4; i++) {
			int child = node->children[i];
			if (child < 0) {
				continue;
			}
			mass += _bhNodes[child].mass;
			weighted = vadd(weighted, vscale(_bhNodes[child].com, _bhNodes[child].mass));
		}
		node->mass = mass;
		node->com = mass > 0.0f ? vscale(weighted, 1.0f / mass) : node->center;
	}
}

static void PHBHApplyMass(vec2 com, real mass, vec2 position, vec2 *acc) {
	vec2 d = vsub(com, position);
	real r2 = vdot(d, d) + SOFTENING * SOFTENING;
	real inv = 1.0f / (r2 * sqrtf(r2));
	*acc = vadd(*acc, vscale(d, G_CONST * mass * inv));
}

static void PHBHForce(World *w, int nodeIndex, Body *body, vec2 *acc) {
	BHNode *node = &_bhNodes[nodeIndex];
	if (node->mass <= 0.0f) {
		return;
	}
	if (node->bodyIndex >= 0) {
		if (w->b[node->bodyIndex].uid == body->uid) {
			return;
		}
		PHBHApplyMass(node->com, node->mass, body->pos, acc);
		return;
	}
	int contains = body->pos.x >= node->min.x && body->pos.x <= node->max.x && body->pos.y >= node->min.y && body->pos.y <= node->max.y;
	vec2 d = vsub(node->com, body->pos);
	real distance2 = vdot(d, d);
	real size = node->half * 2.0f;
	if (!contains && size * size < BH_THETA * BH_THETA * 0.25f * distance2) {
		PHBHApplyMass(node->com, node->mass, body->pos, acc);
		return;
	}
	for (int i = 0; i < 4; i++) {
		int child = node->children[i];
		if (child >= 0) {
			PHBHForce(w, child, body, acc);
		}
	}
}

void world_compute_acc(World *w) {
	PHUpdateStats(w);
	for (int i = 0; i < w->count; i++) {
		w->b[i].acc = vzero();
	}
	if (w->sourceCount >= BH_MIN_SOURCES) {
		uint64_t treeStart = PHNow();
		_bhNodeCount = 0;
		vec2 center = w->b[0].pos;
		real half = 2.0f;
		for (int i = 0; i < w->count; i++) {
			half = fmaxf(half, fabsf(w->b[i].pos.x - center.x) + 1.0f);
			half = fmaxf(half, fabsf(w->b[i].pos.y - center.y) + 1.0f);
		}
		if (PHBHCreate(center, half) >= 0) {
			for (int i = 0; i < w->count; i++) {
				PHBHInsert(w, i);
			}
			PHBHCompute(w);
			PHParallelRange(w->count, ^(int start, int end) {
				for (int i = start; i < end; i++) {
					if (!w->b[i].fixed) {
						PHBHForce(w, 0, &w->b[i], &w->b[i].acc);
					}
				}
			});
		}
		w->treeMs = PHMilliseconds(treeStart, PHNow());
	} else {
		w->treeMs = 0.0f;
		PHPrepareScratch(w, 0);
		for (int a = 0; a < _gatherSourceCount; a++) {
			int i = _gatherSources[a];
			for (int b = a + 1; b < _gatherSourceCount; b++) {
				int j = _gatherSources[b];
				real dx = _scratchX[j] - _scratchX[i];
				real dy = _scratchY[j] - _scratchY[i];
				real r2 = dx * dx + dy * dy + SOFTENING * SOFTENING;
				real inverse = 1.0f / (r2 * sqrtf(r2));
				real forceI = G_CONST * _scratchMass[j] * inverse;
				real forceJ = G_CONST * _scratchMass[i] * inverse;
				_scratchAccX[i] += forceI * dx;
				_scratchAccY[i] += forceI * dy;
				_scratchAccX[j] -= forceJ * dx;
				_scratchAccY[j] -= forceJ * dy;
			}
		}
		PHParallelRange(_gatherTargetCount, ^(int start, int end) {
			for (int j = 0; j < _gatherSourceCount; j++) {
				PHGatherSourceToTargets(_gatherSources[j], start, end, PH_HAS_NEON);
			}
		});
		PHCopyScratchAcc(w);
	}
}

static void merge_into(World *w, int i, int j) {
	if (w->b[i].fixed) {
		_collisionDead[j] = 1;
		return;
	}
	if (w->b[j].fixed) {
		_collisionDead[i] = 1;
		return;
	}
	real m1 = w->b[i].mass;
	real m2 = w->b[j].mass;
	real total = m1 + m2;
	Body survivor = w->b[i];
	survivor.pos = vscale(vadd(vscale(w->b[i].pos, m1), vscale(w->b[j].pos, m2)), 1.0f / total);
	survivor.vel = vscale(vadd(vscale(w->b[i].vel, m1), vscale(w->b[j].vel, m2)), 1.0f / total);
	survivor.mass = total;
	real vr1 = w->b[i].radius;
	real vr2 = w->b[j].radius;
	survivor.radius = cbrtf(vr1 * vr1 * vr1 + vr2 * vr2 * vr2);
	real pr1 = w->b[i].physicalRadius;
	real pr2 = w->b[j].physicalRadius;
	survivor.physicalRadius = cbrtf(pr1 * pr1 * pr1 + pr2 * pr2 * pr2);
	if (m2 > m1) {
		/* Keep the identity of the dominant body: camera, orbit info and
		   trajectory prediction all key off uid. */
		survivor.uid = w->b[j].uid;
		survivor.material = w->b[j].material;
		survivor.cr = w->b[j].cr;
		survivor.cg = w->b[j].cg;
		survivor.cb = w->b[j].cb;
		memcpy(survivor.name, w->b[j].name, sizeof(survivor.name));
	}
	w->b[i] = survivor;
	_collisionDead[j] = 1;
}

static int world_resolve_collisions(World *w) {
	uint64_t start = PHNow();
	int count = w->count;
	if (count < 2) {
		w->collisionMs = PHMilliseconds(start, PHNow());
		return 0;
	}
	int merged = 0;
	int pass = 0;
	while (pass < 4) {
		count = w->count;
		if (count < 2) {
			break;
		}
		pass++;
		int mergedPass = 0;
		real radiusSum = 0.0f;
		for (int i = 0; i < count; i++) {
			radiusSum += w->b[i].physicalRadius;
		}
		real meanRadius = radiusSum / (real)count;
		int bigCount = 0;
		for (int i = 0; i < count; i++) {
			_collisionBig[i] = w->b[i].physicalRadius > 3.0f * meanRadius ? 1 : 0;
			_collisionDead[i] = 0;
			if (_collisionBig[i]) {
				bigCount++;
			}
		}
		if (bigCount > 16) {
			for (int i = 0; i < count; i++) {
				_collisionBig[i] = 0;
			}
		}
		real smallMax = 0.0f;
		for (int i = 0; i < count; i++) {
			if (!_collisionBig[i] && w->b[i].physicalRadius > smallMax) {
				smallMax = w->b[i].physicalRadius;
			}
		}
		for (int i = 0; i < count; i++) {
			if (!_collisionBig[i] || _collisionDead[i]) {
				continue;
			}
			for (int j = 0; j < count; j++) {
				if (j == i || _collisionDead[j] || (_collisionBig[j] && j < i)) {
					continue;
				}
				vec2 d = vsub(w->b[j].pos, w->b[i].pos);
				real contact = w->b[i].physicalRadius + w->b[j].physicalRadius;
				if (vdot(d, d) < contact * contact) {
					merge_into(w, i, j);
					mergedPass = 1;
					if (_collisionDead[i]) {
						break;
					}
				}
			}
		}
		real cell = fmaxf(2.0f * smallMax, 1.0f);
		for (int slot = 0; slot < PH_GRID_SIZE; slot++) {
			_gridHead[slot] = -1;
		}
		for (int i = 0; i < count; i++) {
			if (_collisionBig[i] || _collisionDead[i]) {
				continue;
			}
			int gx = (int)fmaxf(-1000000.0f, fminf(1000000.0f, floorf(w->b[i].pos.x / cell)));
			int gy = (int)fmaxf(-1000000.0f, fminf(1000000.0f, floorf(w->b[i].pos.y / cell)));
			unsigned int h = (((unsigned)gx * 73856093u) ^ ((unsigned)gy * 19349663u)) & (PH_GRID_SIZE - 1);
			_gridNext[i] = _gridHead[h];
			_gridHead[h] = i;
		}
		for (int i = 0; i < count; i++) {
			if (_collisionBig[i] || _collisionDead[i]) {
				continue;
			}
			int gx = (int)fmaxf(-1000000.0f, fminf(1000000.0f, floorf(w->b[i].pos.x / cell)));
			int gy = (int)fmaxf(-1000000.0f, fminf(1000000.0f, floorf(w->b[i].pos.y / cell)));
			int stop = 0;
			for (int oy = -1; oy <= 1 && !stop; oy++) {
				for (int ox = -1; ox <= 1 && !stop; ox++) {
					unsigned int h = (((unsigned)(gx + ox) * 73856093u) ^ ((unsigned)(gy + oy) * 19349663u)) & (PH_GRID_SIZE - 1);
					for (int j = _gridHead[h]; j >= 0 && !stop; j = _gridNext[j]) {
						if (j <= i || _collisionDead[j] || _collisionBig[j]) {
							continue;
						}
						vec2 d = vsub(w->b[j].pos, w->b[i].pos);
						real contact = w->b[i].physicalRadius + w->b[j].physicalRadius;
						if (vdot(d, d) < contact * contact) {
							merge_into(w, i, j);
							mergedPass = 1;
							if (_collisionDead[i]) {
								stop = 1;
							}
						}
					}
				}
			}
		}
		for (int i = count - 1; i >= 0; i--) {
			if (_collisionDead[i]) {
				world_remove_at(w, i);
			}
		}
		if (!mergedPass) {
			break;
		}
		merged = 1;
	}
	w->collisionMs = PHMilliseconds(start, PHNow());
	return merged;
}

static void world_step_dt(World *w, real dt, int allowMerge) {
	PHParallelRange(w->count, ^(int start, int end) {
		for (int i = start; i < end; i++) {
			Body *body = &w->b[i];
			if (body->fixed) {
				body->vel = vzero();
				body->acc = vzero();
				continue;
			}
			body->vel = vadd(body->vel, vscale(body->acc, dt * 0.5f));
			body->pos = vadd(body->pos, vscale(body->vel, dt));
		}
	});
	world_compute_acc(w);
	PHParallelRange(w->count, ^(int start, int end) {
		for (int i = start; i < end; i++) {
			Body *body = &w->b[i];
			if (body->fixed) {
				continue;
			}
			body->vel = vadd(body->vel, vscale(body->acc, dt * 0.5f));
		}
	});
	if (allowMerge) {
		if (world_resolve_collisions(w)) {
			w->revision++;
			world_compute_acc(w);
		}
	}
}

void world_step(World *w) {
	world_step_dt(w, PHYS_DT, 1);
}

int world_update_timed(World *w, real elapsed, real speed, int paused, int reversed, int maxSteps, real budgetMs) {
	if (paused || maxSteps <= 0) {
		return 0;
	}
	uint64_t start = PHNow();
	w->accum += elapsed * speed;
	int steps = 0;
	int stoppedByBudget = 0;
	real dt = reversed ? -PHYS_DT : PHYS_DT;
	while (w->accum >= PHYS_DT && steps < maxSteps) {
		world_step_dt(w, dt, !reversed);
		w->accum -= PHYS_DT;
		steps++;
		if (PHMilliseconds(start, PHNow()) >= budgetMs) {
			stoppedByBudget = 1;
			break;
		}
	}
	if ((steps >= maxSteps || stoppedByBudget) && w->accum >= PHYS_DT) {
		/* Keep the fractional remainder and a small catch-up debt. Zeroing it
		   silently discards simulated time whenever the frame is over budget. */
		w->accum = fminf(w->accum, PHYS_DT * 4.0f);
	}
	return steps;
}

int world_update(World *w, real elapsed, real speed, int paused, int reversed, int maxSteps) {
	return world_update_timed(w, elapsed, speed, paused, reversed, maxSteps, 1.0e9f);
}

real world_energy(const World *w) {
	real energy = 0.0f;
	for (int i = 0; i < w->count; i++) {
		if (!w->b[i].fixed) {
			energy += 0.5f * w->b[i].mass * vdot(w->b[i].vel, w->b[i].vel);
		}
	}
	for (int i = 0; i < w->count; i++) {
		for (int j = i + 1; j < w->count; j++) {
			real d2 = vdot(vsub(w->b[j].pos, w->b[i].pos), vsub(w->b[j].pos, w->b[i].pos));
			energy -= G_CONST * w->b[i].mass * w->b[j].mass / sqrtf(d2 + SOFTENING * SOFTENING);
		}
	}
	return energy;
}

/* Prediction only needs bodies that can actually move the ghost. Asteroids in
   the belt have masses ~1e-8 of the Sun and sub-pixel contact radii, so
   evolving all 342 of them for every touch-drag frame is pure waste. */
#define PREDICT_MASS_RATIO 1e-7f
#define PREDICT_LOCAL_RADIUS 50.0f

void world_predict(const World *w, Body ghost, vec2 *outPoints, int *outCount, int *outHitCollision, real seconds) {
	*outCount = 0;
	*outHitCollision = 0;
	if (!w || !outPoints || seconds <= 0.0f) {
		return;
	}
	/* Predict with the same integrator step as the live simulation; a coarser
	   ghost world gives a trajectory the body will never follow. */
	real dt = PHYS_DT;
	int steps = (int)(seconds / dt);
	if (steps > 600) {
		steps = 600;
		dt = seconds / 600.0f;
	}
	int every = (int)ceilf((real)steps / 150.0f);
	if (every < 1) {
		every = 1;
	}
	World temp;
	temp = *w;
	temp.count = 0;
	real maxMass = 0.0f;
	for (int i = 0; i < w->count; i++) {
		if (w->b[i].mass > maxMass) maxMass = w->b[i].mass;
	}
	for (int i = 0; i < w->count; i++) {
		const Body *body = &w->b[i];
		real distance = vlen(vsub(body->pos, ghost.pos));
		if (body->fixed || body->mass >= PREDICT_MASS_RATIO * maxMass ||
		    distance < PREDICT_LOCAL_RADIUS + ghost.radius) {
			temp.b[temp.count++] = *body;
		}
	}
	temp.maxMass = maxMass;
	int added = world_add(&temp, ghost.pos, ghost.vel, ghost.radius, ghost.material, ghost.mass, ghost.fixed);
	if (added < 0) {
		return;
	}
	world_set_physical_radius(&temp, added, ghost.physicalRadius);
	int uid = temp.b[added].uid;
	real originalMass = temp.b[added].mass;
	world_compute_acc(&temp);
	outPoints[(*outCount)++] = ghost.pos;
	vec2 previous = ghost.pos;
	for (int step = 0; step < steps; step++) {
		world_step_dt(&temp, dt, 1);
		int index = world_index_of_uid(&temp, uid);
		if (index < 0 || temp.b[index].mass != originalMass) {
			if (*outCount < MAX_PREDICT_POINTS) {
				outPoints[(*outCount)++] = previous;
			}
			*outHitCollision = 1;
			break;
		}
		previous = temp.b[index].pos;
		if ((step + 1) % every == 0 && *outCount < MAX_PREDICT_POINTS) {
			outPoints[(*outCount)++] = previous;
		}
	}
}

static real PHRandomUnit(int deterministic) {
	if (deterministic) {
		return (real)(rand() % 10000) / 10000.0f;
	}
	return (real)arc4random_uniform(10000) / 10000.0f;
}

int world_add_belt(World *w, vec2 centerPos, vec2 centerVel, real centerMass, int count, real radius, int deterministic) {
	if (radius < 20.0f) {
		radius = 20.0f;
	}
	int added = 0;
	for (int i = 0; i < count; i++) {
		real angle = 2.0f * (real)M_PI * PHRandomUnit(deterministic);
		real distance = radius * (0.85f + 0.3f * PHRandomUnit(deterministic));
		real rockRadius = 0.1f + 0.1f * PHRandomUnit(deterministic);
		real rockMass = PHMaterialMass(PHMaterialDebris, rockRadius);
		vec2 offset = vmake(cosf(angle) * distance, sinf(angle) * distance);
		vec2 velocity = centerVel;
		if (centerMass > 0.0f) {
			real speed = sqrtf(G_CONST * (centerMass + rockMass) / distance) * (0.97f + 0.06f * PHRandomUnit(deterministic));
			vec2 tangent = vmake(sinf(angle), -cosf(angle));
			velocity = vadd(velocity, vscale(tangent, speed));
		}
		int index = world_add(w, vadd(centerPos, offset), velocity, rockRadius, PHMaterialDebris, rockMass, 0);
		if (index < 0) {
			break;
		}
		world_assign_name(w, index);
		added++;
	}
	return added;
}

void world_orbit_info(const World *w, Body body, int centerUid, OrbitInfo *out) {
	memset(out, 0, sizeof(OrbitInfo));
	if (!w || w->count == 0) {
		return;
	}
	int centerIndex = -1;
	if (centerUid != 0) {
		centerIndex = world_index_of_uid(w, centerUid);
	}
	if (centerIndex < 0) {
		real bestScore = -1.0f;
		for (int i = 0; i < w->count; i++) {
			if (w->b[i].uid == body.uid) {
				continue;
			}
			vec2 d = vsub(body.pos, w->b[i].pos);
			real distance2 = vdot(d, d);
			if (distance2 < 1.0f) {
				distance2 = 1.0f;
			}
			real score = w->b[i].mass / distance2;
			if (score > bestScore) {
				bestScore = score;
				centerIndex = i;
			}
		}
	}
	if (centerIndex < 0) {
		return;
	}
	const Body *center = &w->b[centerIndex];
	vec2 r = vsub(body.pos, center->pos);
	vec2 v = vsub(body.vel, center->vel);
	real distance = vlen(r);
	if (distance < 0.001f) {
		distance = 0.001f;
	}
	real speed = vlen(v);
	real mu = G_CONST * (center->mass + body.mass);
	if (mu <= 0.0f) {
		return;
	}
	real h = r.x * v.y - r.y * v.x;
	/* Two-body elements are only meaningful if they use the same softened
	   potential as the force law. muEff reproduces the local circular speed,
	   so a circular moon orbit reports e = 0 instead of e = 0.42. */
	real r2 = distance * distance;
	real soft2 = r2 + SOFTENING * SOFTENING;
	real muEff = mu * r2 * distance / (soft2 * sqrtf(soft2));
	real eps = 0.5f * speed * speed - muEff / distance;
	real eccentricity = 1.0f + 2.0f * eps * h * h / (muEff * muEff);
	if (eccentricity < 0.0f) {
		eccentricity = 0.0f;
	}
	out->valid = 1;
	out->centerUid = center->uid;
	out->distance = distance;
	out->speed = speed;
	out->e = sqrtf(eccentricity);
	if (eps < 0.0f) {
		out->bound = 1;
		out->a = -muEff / (2.0f * eps);
		out->period = 2.0f * (real)M_PI * sqrtf(out->a * out->a * out->a / muEff);
		out->periapsis = out->a * (1.0f - out->e);
		out->apoapsis = out->a * (1.0f + out->e);
	}
}
