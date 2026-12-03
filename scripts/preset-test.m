#import <Foundation/Foundation.h>
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import "PHNames.h"
#import <math.h>
#import <string.h>

static int HasFixed(const World *w) {
	for (int i = 0; i < w->count; i++) {
		if (w->b[i].fixed) return 1;
	}
	return 0;
}

static real MomentumMagnitude(const World *w) {
	real px = 0.0f, py = 0.0f, scale = 0.0f;
	for (int i = 0; i < w->count; i++) {
		px += w->b[i].mass * w->b[i].vel.x;
		py += w->b[i].mass * w->b[i].vel.y;
		scale += w->b[i].mass * vlen(w->b[i].vel);
	}
	real drift = vlen(vmake(px, py));
	return scale > 0.0f ? drift / scale : 0.0f;
}

int main(void) {
	@autoreleasepool {
		NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@"Resources/Presets" error:NULL];
		NSArray *sorted = [files sortedArrayUsingSelector:@selector(compare:)];
		int allOk = 1;
		for (NSString *file in sorted) {
			if (![[file pathExtension] isEqualToString:@"plist"]) continue;
			NSString *path = [@"Resources/Presets" stringByAppendingPathComponent:file];
			World w;
			if (!PHLoadWorldFromPlist(path, &w)) {
				printf("%s load FAIL\n", [file UTF8String]);
				allOk = 0;
				continue;
			}
			NSString *presetName = [[NSDictionary dictionaryWithContentsOfFile:path] objectForKey:@"name"];
			BOOL strict = [presetName isEqualToString:@"Figure eight"] || [presetName isEqualToString:@"Tatooine"] ||
				[presetName isEqualToString:@"Pluto and Charon"] || [presetName isEqualToString:@"Trojans"] ||
				[presetName isEqualToString:@"Laplace resonance"] || [presetName isEqualToString:@"Hot Jupiter"] ||
				[presetName isEqualToString:@"Binary planets"];
			int hasFixed = HasFixed(&w);
			int startCount = w.count;
			real startDrift = MomentumMagnitude(&w);
			real extent = 0.0f;
			for (int i = 0; i < w.count; i++) {
				real d = vlen(w.b[i].pos);
				if (d > extent) extent = d;
			}
			real limit = extent * 5.0f;
			if (limit < 100.0f) limit = 100.0f;
			int uids[3];
			vec2 starts[3];
			for (int i = 0; i < w.count && i < 3; i++) {
				uids[i] = w.b[i].uid;
				starts[i] = w.b[i].pos;
			}
			int ok = 1;
			real figureError = 0.0f;
			real period = 6.3259f * sqrtf(150.0f * 150.0f * 150.0f / (G_CONST * 1500.0f));
			for (int f = 0; f < 1200; f++) {
				world_update(&w, 0.1f, 1.0f, 0, 0, MAX_SUBSTEPS);
				for (int i = 0; i < w.count; i++) {
					if (!isfinite(w.b[i].pos.x) || !isfinite(w.b[i].pos.y) || !isfinite(w.b[i].vel.x) || !isfinite(w.b[i].vel.y)) {
						ok = 0;
						break;
					}
					if (strict && vlen(w.b[i].pos) > limit) ok = 0;
				}
				if (fabsf((real)(f + 1) * 0.1f - period) < 0.05f && [presetName isEqualToString:@"Figure eight"]) {
					for (int i = 0; i < 3; i++) {
						int index = world_index_of_uid(&w, uids[i]);
						if (index >= 0) {
							real error = vlen(vsub(w.b[index].pos, starts[i]));
							if (error > figureError) figureError = error;
						}
					}
				}
				if (!ok) break;
			}
			real endDrift = MomentumMagnitude(&w);
			real driftChange = fabsf(endDrift - startDrift);
			if (strict && !hasFixed && driftChange > 0.01f) ok = 0;
			if (strict && w.count != startCount) ok = 0;
			if ([presetName isEqualToString:@"Figure eight"] && figureError > 10.0f) ok = 0;
			if (!ok) allOk = 0;
			printf("%-22s %s start=%d end=%d drift=%.4f fig=%.1f\n", [file UTF8String], ok ? "PASS" : "FAIL", startCount, w.count, driftChange, figureError);
		}
		printf("presets: %s\n", allOk ? "PASS" : "FAIL");
	}
	return 0;
}
