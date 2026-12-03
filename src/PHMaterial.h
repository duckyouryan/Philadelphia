#import "PHTypes.h"

typedef NS_ENUM(int, PHMaterialId) {
	PHMaterialRock = 0,
	PHMaterialIce,
	PHMaterialGas,
	PHMaterialStar,
	PHMaterialBlackHole,
	PHMaterialSun,
	PHMaterialDebris,
	PHMaterialCount
};

typedef struct {
	const char *key;
	const char *title;
	real density;
	real minR;
	real maxR;
	real r, g, b;
	int whiteRing;
} PHMaterialInfo;

extern const PHMaterialInfo PHMaterials[PHMaterialCount];

const PHMaterialInfo *PHMaterialGet(int index);
real PHMaterialMass(int index, real radius);
int PHMaterialIndexForKey(NSString *key);
NSString *PHMaterialKeyForIndex(int index);
NSString *PHMaterialTitle(int index);
NSArray *PHMaterialTitles(void);
