#import "PHMaterial.h"

const PHMaterialInfo PHMaterials[PHMaterialCount] = {
	{ "rock", "Rock", 0.05f / 14.0f, 1.5f, 14.0f, 0.62f, 0.55f, 0.48f, 0 },
	{ "ice", "Ice", 0.03f / 14.0f, 1.5f, 14.0f, 0.70f, 0.88f, 0.95f, 0 },
	{ "gas", "Gas giant", 0.5f / 24.0f, 8.0f, 24.0f, 0.85f, 0.65f, 0.40f, 0 },
	{ "star", "Star", 5.0f / 30.0f, 14.0f, 30.0f, 1.0f, 0.85f, 0.40f, 0 },
	{ "blackhole", "Black hole", 1000.0f / 8.0f, 3.0f, 8.0f, 0.0f, 0.0f, 0.0f, 1 },
	{ "sun", "Sun", 28.9f / 40.0f, 12.0f, 40.0f, 1.0f, 0.85f, 0.4f, 0 },
	{ "debris", "Debris", 0.001f, 1.0f, 2.5f, 0.55f, 0.52f, 0.5f, 0 }
};

const PHMaterialInfo *PHMaterialGet(int index) {
	if (index < 0 || index >= PHMaterialCount) {
		return NULL;
	}
	return &PHMaterials[index];
}

real PHMaterialMass(int index, real radius) {
	const PHMaterialInfo *material = PHMaterialGet(index);
	if (!material) {
		return 0.0f;
	}
	return material->density * radius * radius * radius;
}

int PHMaterialIndexForKey(NSString *key) {
	if (!key) {
		return -1;
	}
	for (int i = 0; i < PHMaterialCount; i++) {
		if ([key isEqualToString:[NSString stringWithUTF8String:PHMaterials[i].key]]) {
			return i;
		}
	}
	return -1;
}

NSString *PHMaterialKeyForIndex(int index) {
	const PHMaterialInfo *material = PHMaterialGet(index);
	if (!material) {
		return nil;
	}
	return [NSString stringWithUTF8String:material->key];
}

NSString *PHMaterialTitle(int index) {
	const PHMaterialInfo *material = PHMaterialGet(index);
	if (!material) {
		return nil;
	}
	return NSLocalizedString([NSString stringWithUTF8String:material->title], nil);
}

NSArray *PHMaterialTitles(void) {
	NSMutableArray *titles = [NSMutableArray arrayWithCapacity:PHMaterialCount];
	for (int i = 0; i < PHMaterialCount; i++) {
		[titles addObject:PHMaterialTitle(i)];
	}
	return titles;
}
