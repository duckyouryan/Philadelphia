#import <UIKit/UIKit.h>
#import <GLKit/GLKit.h>
#import "PHTypes.h"
#import "PHWorld.h"

@class PHSimView;

typedef NS_ENUM(int, PHLabelMode) {
	PHLabelModeSmall = 0,
	PHLabelModeAll,
	PHLabelModeOff
};

typedef NS_ENUM(int, PHSimMode) {
	PHSimModeIdle = 0,
	PHSimModeEditNew,
	PHSimModeEditExisting
};

@protocol PHSimViewDelegate <NSObject>
- (void)simView:(PHSimView *)simView didTickPhysicsMs:(real)physicsMs renderMs:(real)renderMs revision:(int)revision;
- (void)simViewDidChangeMode:(PHSimView *)simView;
- (void)simViewDidChangeOrbit:(PHSimView *)simView;
- (void)simViewDidChangeCenter:(PHSimView *)simView;
- (void)simView:(PHSimView *)simView didRequestBeltWithCenter:(vec2)center velocity:(vec2)velocity mass:(real)mass radius:(real)radius;
@end

@interface PHSimView : GLKView

@property (nonatomic, weak) id<PHSimViewDelegate> simDelegate;
@property (nonatomic, assign) World *world;
@property (nonatomic, assign) real speed;
@property (nonatomic, assign) real zoom;
@property (nonatomic, assign) int cameraUid;
@property (nonatomic, assign) vec2 cameraPoint;
@property (nonatomic, assign) BOOL paused;
@property (nonatomic, assign) BOOL reversed;
@property (nonatomic, assign) BOOL beltPending;
@property (nonatomic, assign) PHLabelMode labelMode;
@property (nonatomic, assign) BOOL trailsVisible;
@property (nonatomic, assign) BOOL hudVisible;
@property (nonatomic, assign) PHSimMode mode;
@property (nonatomic, assign) Body ghost;
@property (nonatomic, assign) int ghostMaterial;
@property (nonatomic, assign) real ghostRadius;
@property (nonatomic, assign) BOOL circular;
@property (nonatomic, assign) int centerUid;
@property (nonatomic, assign) int orbitDirection;
@property (nonatomic, assign) real predictSeconds;
@property (nonatomic, readonly) int predictSteps;
@property (nonatomic, readonly) real predictMs;
@property (nonatomic, readonly) int substeps;
@property (nonatomic, readonly) BOOL limited;
@property (nonatomic, readonly) int renderDivider;
@property (nonatomic, readonly) real tickMs;
@property (nonatomic, readonly) real worldMs;
@property (nonatomic, readonly) real trailsRecordMs;
@property (nonatomic, readonly) real trailsBuildMs;
@property (nonatomic, readonly) int drawCount;
@property (nonatomic, readonly) real labelsMs;
@property (nonatomic, readonly) real submitMs;
@property (nonatomic, readonly) real gpuMs;
@property (nonatomic, readonly) int vertices;
@property (nonatomic, readonly) real uploadKb;
@property (nonatomic, assign) int selectedUid;
@property (nonatomic, assign) Body selectedOriginal;

- (int)currentCenterUid;
- (int)indexForUid:(int)uid;
- (void)updateSelectedMaterial:(int)material radius:(real)radius;
- (void)restoreSelectedBody;
- (void)finishExisting;
- (void)beginGhostAt:(vec2)point material:(int)material radius:(real)radius;
- (void)discardGhost;
- (void)updateGhostMaterial:(int)material radius:(real)radius;
- (void)invalidatePrediction;
- (void)fitToBodies;
- (void)resetTrails;

@end
