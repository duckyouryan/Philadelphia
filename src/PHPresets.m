#import "PHPresets.h"
#import "PHMaterial.h"

static NSString *PHSavesDirectory(void) {
	NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
	if ([paths count] == 0) {
		return nil;
	}
	return [[paths objectAtIndex:0] stringByAppendingPathComponent:@"Saves"];
}

NSArray *PHBundlePresetPaths(void) {
	NSArray *paths = [[NSBundle mainBundle] pathsForResourcesOfType:@"plist" inDirectory:@"Presets"];
	if (!paths) {
		return [NSArray array];
	}
	return [paths sortedArrayUsingSelector:@selector(compare:)];
}

NSArray *PHBundlePresetNames(void) {
	NSMutableArray *names = [NSMutableArray array];
	for (NSString *path in PHBundlePresetPaths()) {
		NSDictionary *preset = [NSDictionary dictionaryWithContentsOfFile:path];
		NSString *name = [preset objectForKey:@"name"];
		[names addObject:(name ? name : [[path lastPathComponent] stringByDeletingPathExtension])];
	}
	return names;
}

NSArray *PHSavePaths(void) {
	NSString *directory = PHSavesDirectory();
	if (!directory) {
		return [NSArray array];
	}
	NSFileManager *manager = [NSFileManager defaultManager];
	if (![manager fileExistsAtPath:directory]) {
		[manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
	}
	NSArray *contents = [manager contentsOfDirectoryAtPath:directory error:NULL];
	NSMutableArray *filenames = [NSMutableArray array];
	for (NSString *filename in contents) {
		if ([[filename pathExtension] isEqualToString:@"plist"]) {
			[filenames addObject:filename];
		}
	}
	NSArray *sorted = [filenames sortedArrayUsingSelector:@selector(compare:)];
	NSMutableArray *paths = [NSMutableArray arrayWithCapacity:[sorted count]];
	for (NSInteger i = [sorted count] - 1; i >= 0; i--) {
		[paths addObject:[directory stringByAppendingPathComponent:[sorted objectAtIndex:i]]];
	}
	return paths;
}

NSArray *PHSaveNames(void) {
	NSMutableArray *names = [NSMutableArray array];
	for (NSString *path in PHSavePaths()) {
		[names addObject:[[path lastPathComponent] stringByDeletingPathExtension]];
	}
	return names;
}

NSString *PHFindPresetPathWithName(NSString *name) {
	for (NSString *path in PHBundlePresetPaths()) {
		NSDictionary *preset = [NSDictionary dictionaryWithContentsOfFile:path];
		if ([[preset objectForKey:@"name"] isEqualToString:name]) {
			return path;
		}
	}
	return nil;
}

int PHPresetCenterIndex(NSString *path) {
	if (!path) {
		return -1;
	}
	NSDictionary *preset = [NSDictionary dictionaryWithContentsOfFile:path];
	NSNumber *center = [preset objectForKey:@"center"];
	if (![center isKindOfClass:[NSNumber class]]) {
		return -1;
	}
	int index = [center intValue];
	return index >= 0 ? index : -1;
}

real PHPresetZoom(NSString *path) {
	if (!path) {
		return 0.0f;
	}
	NSDictionary *preset = [NSDictionary dictionaryWithContentsOfFile:path];
	NSNumber *zoom = [preset objectForKey:@"zoom"];
	return zoom ? (real)[zoom floatValue] : 0.0f;
}

BOOL PHLoadWorldFromPlist(NSString *path, World *world) {
	NSDictionary *preset = [NSDictionary dictionaryWithContentsOfFile:path];
	if (!preset) {
		return NO;
	}
	NSArray *bodies = [preset objectForKey:@"bodies"];
	if (!bodies) {
		return NO;
	}
	world_init(world);
	NSNumber *tracerNumber = [preset objectForKey:@"tracerRatio"];
	if (tracerNumber) {
		world->tracerRatio = [tracerNumber floatValue];
	}
	NSNumber *seedNumber = [preset objectForKey:@"nameSeed"];
	if (seedNumber) {
		world->nameSeed = [seedNumber unsignedIntValue];
	}
	for (NSDictionary *entry in bodies) {
		if (![entry isKindOfClass:[NSDictionary class]]) {
			continue;
		}
		vec2 position = vmake([[entry objectForKey:@"x"] floatValue], [[entry objectForKey:@"y"] floatValue]);
		vec2 velocity = vmake([[entry objectForKey:@"vx"] floatValue], [[entry objectForKey:@"vy"] floatValue]);
		real radius = [[entry objectForKey:@"radius"] floatValue];
		int material = PHMaterialIndexForKey([entry objectForKey:@"material"]);
		if (material < 0) {
			material = PHMaterialRock;
		}
		NSNumber *massNumber = [entry objectForKey:@"mass"];
		real mass = massNumber ? [massNumber floatValue] : 0.0f;
		int fixed = [[entry objectForKey:@"fixed"] boolValue] ? 1 : 0;
		int index = world->count;
		if (world_add(world, position, velocity, radius, material, mass, fixed) >= 0) {
			NSNumber *physical = [entry objectForKey:@"physicalRadius"];
			if (physical) {
				world_set_physical_radius(world, index, [physical floatValue]);
			}
			NSString *name = [entry objectForKey:@"name"];
			if ([name isKindOfClass:[NSString class]]) {
				world_set_name(world, index, [name UTF8String]);
			} else {
				world_assign_name(world, index);
			}
			NSArray *color = [entry objectForKey:@"color"];
			if ([color isKindOfClass:[NSArray class]] && [color count] >= 3) {
				world->b[index].cr = [[color objectAtIndex:0] floatValue];
				world->b[index].cg = [[color objectAtIndex:1] floatValue];
				world->b[index].cb = [[color objectAtIndex:2] floatValue];
			}
		}
	}
	world_compute_acc(world);
	return YES;
}

NSString *PHSaveWorldToFile(World *world, int centerIndex) {
	NSString *directory = PHSavesDirectory();
	if (!directory) {
		return nil;
	}
	NSFileManager *manager = [NSFileManager defaultManager];
	if (![manager fileExistsAtPath:directory]) {
		[manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
	}
	NSMutableArray *bodies = [NSMutableArray arrayWithCapacity:world->count];
	for (int i = 0; i < world->count; i++) {
		Body *body = &world->b[i];
		NSMutableDictionary *entry = [NSMutableDictionary dictionary];
		if (body->name[0] != 0) {
			[entry setObject:[NSString stringWithUTF8String:body->name] forKey:@"name"];
		}
		[entry setObject:[NSNumber numberWithFloat:body->pos.x] forKey:@"x"];
		[entry setObject:[NSNumber numberWithFloat:body->pos.y] forKey:@"y"];
		[entry setObject:[NSNumber numberWithFloat:body->vel.x] forKey:@"vx"];
		[entry setObject:[NSNumber numberWithFloat:body->vel.y] forKey:@"vy"];
		[entry setObject:[NSNumber numberWithFloat:body->radius] forKey:@"radius"];
		[entry setObject:[NSNumber numberWithFloat:body->physicalRadius] forKey:@"physicalRadius"];
		[entry setObject:PHMaterialKeyForIndex(body->material) forKey:@"material"];
		[entry setObject:[NSNumber numberWithFloat:body->mass] forKey:@"mass"];
		[entry setObject:[NSArray arrayWithObjects:[NSNumber numberWithFloat:body->cr], [NSNumber numberWithFloat:body->cg], [NSNumber numberWithFloat:body->cb], nil] forKey:@"color"];
		if (body->fixed) {
			[entry setObject:[NSNumber numberWithBool:YES] forKey:@"fixed"];
		}
		[bodies addObject:entry];
	}
	NSMutableDictionary *save = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"Saved scene", @"name", bodies, @"bodies", [NSNumber numberWithUnsignedInt:world->nameSeed], @"nameSeed", nil];
	if (centerIndex >= 0 && centerIndex < world->count) {
		[save setObject:[NSNumber numberWithInt:centerIndex] forKey:@"center"];
	}
	[save setObject:[NSNumber numberWithFloat:world->tracerRatio] forKey:@"tracerRatio"];
	NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
	[formatter setDateFormat:@"yyyy-MM-dd HH-mm-ss"];
	NSString *filename = [[formatter stringFromDate:[NSDate date]] stringByAppendingPathExtension:@"plist"];
	NSString *path = [directory stringByAppendingPathComponent:filename];
	if (![save writeToFile:path atomically:YES]) {
		return nil;
	}
	return [[filename lastPathComponent] stringByDeletingPathExtension];
}
