#import <UIKit/UIKit.h>

typedef struct {
	float physicsMs, collisionsMs, treeMs;
	float submitMs, gpuMs;
	float trailsRecordMs, trailsBuildMs, uploadKb;
	int bodies, vertices, substeps, drawCount, renderDivider;
	int limited;
} PHHudFrame;

@interface PHHud : UILabel

- (void)recordFrame:(PHHudFrame)frame;

@end
