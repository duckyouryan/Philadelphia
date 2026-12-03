#import <UIKit/UIKit.h>

@class PHBarView;

typedef NS_ENUM(int, PHBarMode) {
	PHBarModeNormal = 0,
	PHBarModeNew,
	PHBarModeExisting
};

@protocol PHBarViewDelegate <NSObject>
- (void)barViewDidTogglePlayPause:(PHBarView *)barView;
- (void)barViewDidChangeSpeed:(PHBarView *)barView toSpeed:(float)speed;
- (void)barViewDidToggleHUD:(PHBarView *)barView;
- (void)barViewDidToggleTrails:(PHBarView *)barView;
- (void)barViewDidUndo:(PHBarView *)barView;
- (void)barView:(PHBarView *)barView didSelectPresetAtIndex:(NSInteger)index;
- (void)barViewDidSave:(PHBarView *)barView;
- (void)barView:(PHBarView *)barView didSelectSaveAtIndex:(NSInteger)index;
- (void)barViewDidReset:(PHBarView *)barView;
- (void)barView:(PHBarView *)barView didSelectMaterialAtIndex:(NSInteger)index;
- (void)barView:(PHBarView *)barView didChangeSize:(float)size;
- (void)barViewDidZeroVector:(PHBarView *)barView;
- (void)barViewDidCheck:(PHBarView *)barView;
- (void)barViewDidCross:(PHBarView *)barView;
- (void)barViewDidToggleOrbit:(PHBarView *)barView;
- (void)barViewDidResetCenter:(PHBarView *)barView;
- (void)barViewDidFlipDirection:(PHBarView *)barView;
- (void)barViewDidDelete:(PHBarView *)barView;
- (void)barViewDidToggleFixed:(PHBarView *)barView;
- (void)barViewDidChangePredictSeconds:(PHBarView *)barView toSeconds:(float)seconds;
- (void)barViewDidZoomIn:(PHBarView *)barView;
- (void)barViewDidZoomOut:(PHBarView *)barView;
- (void)barViewDidResetZoom:(PHBarView *)barView;
- (void)barViewDidResetCamera:(PHBarView *)barView;
- (void)barViewDidSetCameraSelected:(PHBarView *)barView;
- (void)barViewDidToggleReverse:(PHBarView *)barView;
- (void)barViewDidToggleBelt:(PHBarView *)barView enabled:(BOOL)enabled;
- (void)barViewDidFit:(PHBarView *)barView;
- (void)barViewDidCycleLabels:(PHBarView *)barView;
@end

@interface PHBarView : UIView

@property (nonatomic, weak) id<PHBarViewDelegate> delegate;
@property (nonatomic, weak) UIView *containerView;

- (void)setMode:(PHBarMode)mode;
- (void)setPaused:(BOOL)paused;
- (void)setTrailsVisible:(BOOL)visible;
- (void)setSpeed:(float)speed;
- (void)setMaterialIndex:(int)index;
- (void)setSizeMin:(float)min max:(float)max value:(float)value;
- (void)setMass:(float)mass;
- (void)setOrbit:(BOOL)on;
- (void)setCenterName:(NSString *)name;
- (void)flashSaved:(BOOL)ok;
- (void)setFixed:(BOOL)fixed;
- (void)setPredictSeconds:(float)seconds;
- (CGFloat)preferredHeight;
- (void)setZoom:(float)zoom;
- (void)setCameraName:(NSString *)name;
- (void)setReversed:(BOOL)reversed;
- (void)setBeltHint:(NSString *)text;
- (int)beltCount;
- (void)setOrbitText:(NSString *)text;
- (void)setLabelTitle:(NSString *)title;

@end
