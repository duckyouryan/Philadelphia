#import "XXRootViewController.h"
#import "PHSimView.h"
#import "PHHud.h"
#import "PHBarView.h"
#import "PHWorld.h"
#import "PHMaterial.h"
#import "PHPresets.h"
#import <string.h>

#define PH_UNDO_DEPTH 10

@interface XXRootViewController () <PHSimViewDelegate, PHBarViewDelegate> {
	World _world;
	World _undoStack[PH_UNDO_DEPTH];
	int _undoCount;
	int _tickCounter;
	BOOL _cameraBodySelected;
	NSString *_lastPresetPath;
	NSString *_lastWorldPath;
}
@property (nonatomic, strong) PHSimView *simView;
@property (nonatomic, strong) PHHud *hud;
@property (nonatomic, strong) PHBarView *barView;
@end

@implementation XXRootViewController

- (void)syncBarForGhost {
	int material = _simView.ghostMaterial;
	real radius = _simView.ghostRadius;
	real mass = _simView.ghost.mass;
	if (_simView.mode == PHSimModeEditExisting) {
		int index = world_index_of_uid(&_world, _simView.selectedUid);
		if (index < 0) {
			return;
		}
		material = _world.b[index].material;
		radius = _world.b[index].radius;
		mass = _world.b[index].mass;
		_simView.ghostMaterial = material;
		_simView.ghostRadius = radius;
	}
	const PHMaterialInfo *info = PHMaterialGet(material);
	if (!info) {
		return;
	}
	[_barView setMaterialIndex:material];
	[_barView setSizeMin:info->minR max:info->maxR value:radius];
	[_barView setMass:mass];
	BOOL fixed = NO;
	if (_simView.mode == PHSimModeEditExisting) {
		int index = world_index_of_uid(&_world, _simView.selectedUid);
		if (index >= 0) {
			fixed = _world.b[index].fixed;
		}
	} else {
		fixed = _simView.ghost.fixed;
	}
	[_barView setFixed:fixed];
}

- (void)syncOrbitUI {
	[_barView setOrbit:_simView.circular];
	NSString *name = NSLocalizedString(@"Auto", nil);
	int uid = [_simView currentCenterUid];
	if (uid != 0) {
		int index = world_index_of_uid(&_world, uid);
		if (index >= 0) {
			if (_world.b[index].name[0] != 0) {
				name = [NSString stringWithUTF8String:_world.b[index].name];
			} else {
				const PHMaterialInfo *info = PHMaterialGet(_world.b[index].material);
				if (info) {
					name = [NSString stringWithUTF8String:info->title];
				}
			}
		}
	}
	[_barView setCenterName:name];
}

- (void)updateOrbitReadout {
	Body subject;
	NSString *subjectTitle = NSLocalizedString(@"Body", nil);
	if (_simView.mode == PHSimModeEditExisting) {
		int index = world_index_of_uid(&_world, _simView.selectedUid);
		if (index < 0) {
			[_barView setOrbitText:@""];
			return;
		}
		subject = _world.b[index];
		if (subject.name[0] == 0) {
			subjectTitle = PHMaterialTitle(subject.material);
		}
	} else if (_simView.mode == PHSimModeEditNew) {
		subject = _simView.ghost;
		subjectTitle = PHMaterialTitle(subject.material);
	} else {
		return;
	}
	OrbitInfo orbit;
	world_orbit_info(&_world, subject, [_simView currentCenterUid], &orbit);
	if (!orbit.valid) {
		[_barView setOrbitText:@""];
		return;
	}
	NSString *centerTitle = NSLocalizedString(@"Origin", nil);
	int index = world_index_of_uid(&_world, orbit.centerUid);
	if (index >= 0) {
		if (_world.b[index].name[0] == 0) {
			centerTitle = PHMaterialTitle(_world.b[index].material);
		}
	}
	NSString *subjectName = subject.name[0] != 0 ? [NSString stringWithUTF8String:subject.name] : subjectTitle;
	NSString *centerName = index >= 0 && _world.b[index].name[0] != 0 ? [NSString stringWithUTF8String:_world.b[index].name] : centerTitle;
	NSString *text;
	if (orbit.bound) {
		text = [NSString stringWithFormat:NSLocalizedString(@"ORBIT_BOUND", nil), subjectName, centerName, orbit.a, orbit.e, orbit.period, orbit.periapsis, orbit.apoapsis];
	} else {
		text = [NSString stringWithFormat:NSLocalizedString(@"ORBIT_ESCAPE", nil), subjectName, centerName, orbit.e, orbit.speed];
	}
	[_barView setOrbitText:text];
}

- (void)pushUndo:(const World *)world {
	if (_undoCount >= PH_UNDO_DEPTH) {
		for (int i = 0; i < PH_UNDO_DEPTH - 1; i++) {
			_undoStack[i] = _undoStack[i + 1];
		}
		_undoCount = PH_UNDO_DEPTH - 1;
	}
	_undoStack[_undoCount++] = *world;
}

- (void)worldDidChange {
	world_compute_acc(&_world);
}

- (void)syncCameraName {
	NSString *name = NSLocalizedString(@"Origin", nil);
	if (_simView.cameraUid != 0) {
		int index = world_index_of_uid(&_world, _simView.cameraUid);
		if (index >= 0 && _world.b[index].name[0] != 0) {
			name = [NSString stringWithUTF8String:_world.b[index].name];
		}
	}
	[_barView setCameraName:name];
}

- (void)applyDefaultCenter {
	int index = PHPresetCenterIndex(_lastWorldPath);
	if (index >= 0 && index < _world.count) {
		_simView.cameraUid = _world.b[index].uid;
		_cameraBodySelected = YES;
	} else {
		_simView.cameraUid = 0;
		_cameraBodySelected = NO;
	}
	real zoom = PHPresetZoom(_lastWorldPath);
	if (zoom > 0.0f) {
		if (zoom < 0.002f) zoom = 0.002f;
		if (zoom > 8.0f) zoom = 8.0f;
		_simView.zoom = zoom;
		[_barView setZoom:zoom];
	}
	[self syncCameraName];
}

- (void)worldDidReplace {
	[self worldDidChange];
	[self applyDefaultCenter];
	[_simView resetTrails];
}

- (void)leaveEditMode {
	if (_simView.mode == PHSimModeEditNew) {
		[_simView discardGhost];
	} else if (_simView.mode == PHSimModeEditExisting) {
		[_simView finishExisting];
	}
}

- (void)loadPath:(NSString *)path {
	if (!path) {
		return;
	}
	[self leaveEditMode];
	World backup = _world;
	if (PHLoadWorldFromPlist(path, &_world)) {
		_lastWorldPath = [path copy];
		[self pushUndo:&backup];
		[self worldDidReplace];
	} else {
		_world = backup;
	}
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[UIApplication sharedApplication].idleTimerDisabled = YES;
	self.view.backgroundColor = [UIColor blackColor];

	world_init(&_world);
	NSString *launchPath = PHFindPresetPathWithName(@"Solar system");
	if (!launchPath) {
		NSArray *paths = PHBundlePresetPaths();
		if ([paths count] > 0) {
			launchPath = [paths objectAtIndex:0];
		}
	}
	if (launchPath && PHLoadWorldFromPlist(launchPath, &_world)) {
		_lastPresetPath = [launchPath copy];
		_lastWorldPath = [launchPath copy];
	}
	world_compute_acc(&_world);

	_simView = [[PHSimView alloc] initWithFrame:CGRectZero];
	_simView.simDelegate = self;
	_simView.world = &_world;
	_simView.ghostMaterial = PHMaterialRock;
	_simView.ghostRadius = 6.0f;
	[self.view addSubview:_simView];

	_hud = [[PHHud alloc] initWithFrame:CGRectMake(8.0f, 8.0f, 260.0f, 100.0f)];
	[self.view addSubview:_hud];

	_barView = [[PHBarView alloc] initWithFrame:CGRectZero];
	_barView.delegate = self;
	_barView.containerView = self.view;
	[_barView setPaused:NO];
	[_barView setTrailsVisible:YES];
	[_barView setSpeed:1.0f];
	[self syncBarForGhost];
	[self syncOrbitUI];
	[_barView setZoom:_simView.zoom];
	[self applyDefaultCenter];
	[self.view addSubview:_barView];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	CGRect bounds = self.view.bounds;
	CGFloat barHeight = [_barView preferredHeight];
	_barView.frame = CGRectMake(0.0f, CGRectGetHeight(bounds) - barHeight, CGRectGetWidth(bounds), barHeight);
	_simView.frame = CGRectMake(0.0f, 0.0f, CGRectGetWidth(bounds), CGRectGetHeight(bounds) - barHeight);
}

- (BOOL)prefersStatusBarHidden {
	return YES;
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation {
	return toInterfaceOrientation == UIInterfaceOrientationLandscapeLeft || toInterfaceOrientation == UIInterfaceOrientationLandscapeRight;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
	return UIInterfaceOrientationMaskLandscape;
}

- (void)simView:(PHSimView *)simView didTickPhysicsMs:(real)physicsMs renderMs:(real)renderMs revision:(int)revision {
	if (_cameraBodySelected && simView.cameraUid == 0) {
		_cameraBodySelected = NO;
		[self syncCameraName];
	}
	_tickCounter++;
	if (_tickCounter % 4 == 0) {
		[self updateOrbitReadout];
	}
	PHHudFrame frame;
	frame.physicsMs = physicsMs;
	frame.collisionsMs = _world.collisionMs;
	frame.treeMs = _world.treeMs;
	frame.submitMs = simView.submitMs;
	frame.gpuMs = simView.gpuMs;
	frame.trailsRecordMs = simView.trailsRecordMs;
	frame.trailsBuildMs = simView.trailsBuildMs;
	frame.bodies = _world.count;
	frame.vertices = simView.vertices;
	frame.uploadKb = simView.uploadKb;
	frame.substeps = simView.substeps;
	frame.limited = simView.limited;
	frame.drawCount = simView.drawCount;
	frame.renderDivider = simView.renderDivider;
	[_hud recordFrame:frame];
}

- (void)barViewDidTogglePlayPause:(PHBarView *)barView {
	_simView.paused = !_simView.paused;
	[barView setPaused:_simView.paused];
}

- (void)barViewDidChangeSpeed:(PHBarView *)barView toSpeed:(float)speed {
	_simView.speed = speed;
	[barView setSpeed:speed];
}

- (void)barViewDidToggleHUD:(PHBarView *)barView {
	_hud.hidden = !_hud.hidden;
	_simView.hudVisible = !_hud.hidden;
}

- (void)barViewDidToggleTrails:(PHBarView *)barView {
	_simView.trailsVisible = !_simView.trailsVisible;
	[barView setTrailsVisible:_simView.trailsVisible];
}

- (void)barViewDidUndo:(PHBarView *)barView {
	if (_undoCount == 0) {
		return;
	}
	[self leaveEditMode];
	_world = _undoStack[--_undoCount];
	[self worldDidReplace];
}

- (void)barView:(PHBarView *)barView didSelectPresetAtIndex:(NSInteger)index {
	NSArray *paths = PHBundlePresetPaths();
	if (index < 0 || index >= (NSInteger)[paths count]) {
		return;
	}
	NSString *path = [paths objectAtIndex:index];
	[self loadPath:path];
	_lastPresetPath = [path copy];
}

- (void)barViewDidSave:(PHBarView *)barView {
	int centerIndex = -1;
	if (_simView.cameraUid != 0) {
		int index = world_index_of_uid(&_world, _simView.cameraUid);
		if (index >= 0) {
			centerIndex = index;
		}
	}
	[barView flashSaved:PHSaveWorldToFile(&_world, centerIndex) != nil];
}

- (void)barView:(PHBarView *)barView didSelectSaveAtIndex:(NSInteger)index {
	NSArray *paths = PHSavePaths();
	if (index < 0 || index >= (NSInteger)[paths count]) {
		return;
	}
	[self loadPath:[paths objectAtIndex:index]];
}

- (void)barViewDidReset:(PHBarView *)barView {
	[self leaveEditMode];
	[self loadPath:_lastPresetPath];
}

- (void)simViewDidChangeMode:(PHSimView *)simView {
	if (simView.mode == PHSimModeEditNew) {
		[_barView setMode:PHBarModeNew];
		[_barView setPredictSeconds:simView.predictSeconds];
		[self syncBarForGhost];
		[self syncOrbitUI];
	} else if (simView.mode == PHSimModeEditExisting) {
		[self pushUndo:&_world];
		[_barView setMode:PHBarModeExisting];
		[self syncBarForGhost];
	} else {
		[_barView setMode:PHBarModeNormal];
	}
	[self.view setNeedsLayout];
}

- (void)barView:(PHBarView *)barView didSelectMaterialAtIndex:(NSInteger)index {
	if ((_simView.mode != PHSimModeEditNew && _simView.mode != PHSimModeEditExisting) || index < 0 || index >= PHMaterialCount) {
		return;
	}
	const PHMaterialInfo *info = PHMaterialGet((int)index);
	real radius = _simView.ghostRadius;
	if (radius < info->minR) {
		radius = info->minR;
	}
	if (radius > info->maxR) {
		radius = info->maxR;
	}
	if (_simView.mode == PHSimModeEditExisting) {
		[_simView updateSelectedMaterial:(int)index radius:radius];
	} else {
		[_simView updateGhostMaterial:(int)index radius:radius];
	}
	[self syncBarForGhost];
}

- (void)barView:(PHBarView *)barView didChangeSize:(float)size {
	if (_simView.mode == PHSimModeEditNew) {
		[_simView updateGhostMaterial:_simView.ghostMaterial radius:size];
		[_barView setMass:_simView.ghost.mass];
	} else if (_simView.mode == PHSimModeEditExisting) {
		[_simView updateSelectedMaterial:_simView.ghostMaterial radius:size];
		int index = world_index_of_uid(&_world, _simView.selectedUid);
		if (index >= 0) {
			[barView setMass:_world.b[index].mass];
		}
	}
}

- (void)barViewDidZeroVector:(PHBarView *)barView {
	if (_simView.mode != PHSimModeEditNew) {
		return;
	}
	Body ghost = _simView.ghost;
	ghost.vel = vzero();
	_simView.ghost = ghost;
	_simView.circular = NO;
	[barView setOrbit:NO];
}

- (void)barViewDidCheck:(PHBarView *)barView {
	if (_simView.mode == PHSimModeEditExisting) {
		[_simView finishExisting];
		return;
	}
	if (_simView.mode != PHSimModeEditNew) {
		return;
	}
	[self pushUndo:&_world];
	Body ghost = _simView.ghost;
	int index = world_add(&_world, ghost.pos, ghost.vel, ghost.radius, ghost.material, ghost.mass, ghost.fixed);
	if (index >= 0) {
		world_set_physical_radius(&_world, index, ghost.physicalRadius);
		_world.b[index].cr = ghost.cr;
		_world.b[index].cg = ghost.cg;
		_world.b[index].cb = ghost.cb;
		world_assign_name(&_world, index);
		if (_simView.circular) {
			int centerUid = [_simView currentCenterUid];
			int centerIndex = world_index_of_uid(&_world, centerUid);
			if (centerIndex >= 0) {
				real heaviest = 0.0f;
				for (int i = 0; i < _world.count; i++) {
					if (_world.b[i].mass > heaviest) heaviest = _world.b[i].mass;
				}
				if (_world.b[centerIndex].mass < 0.01f * heaviest) {
					char centerName[16];
					if (_world.b[centerIndex].name[0] != 0) {
						snprintf(centerName, sizeof(centerName), "%s", _world.b[centerIndex].name);
					} else {
						const PHMaterialInfo *info = PHMaterialGet(_world.b[centerIndex].material);
						snprintf(centerName, sizeof(centerName), "%s", info ? info->title : "Body");
					}
					size_t prefixLength = strlen(centerName);
					int moons = 0;
					for (int i = 0; i < _world.count; i++) {
						if (i != index && strncmp(_world.b[i].name, centerName, prefixLength) == 0 && _world.b[i].name[prefixLength] == ' ') {
							moons++;
						}
					}
					static const char *roman[] = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX" };
					if (moons >= 20) moons = 19;
					char moonName[16];
					snprintf(moonName, sizeof(moonName), "%s %s", centerName, roman[moons]);
					world_set_name(&_world, index, moonName);
				}
			}
		}
	}
	world_compute_acc(&_world);
	[self worldDidChange];
	[_simView discardGhost];
}

- (void)barViewDidCross:(PHBarView *)barView {
	if (_simView.mode == PHSimModeEditExisting) {
		[_simView restoreSelectedBody];
		if (_undoCount > 0) {
			_undoCount--;
		}
		[_simView finishExisting];
		return;
	}
	[_simView discardGhost];
}

- (void)barViewDidDelete:(PHBarView *)barView {
	if (_simView.mode != PHSimModeEditExisting) {
		return;
	}
	int index = world_index_of_uid(&_world, _simView.selectedUid);
	if (index < 0) {
		return;
	}
	world_remove_at(&_world, index);
	world_compute_acc(&_world);
	[self worldDidChange];
	[_simView finishExisting];
}

- (void)simViewDidChangeOrbit:(PHSimView *)simView {
	[self syncOrbitUI];
}

- (void)simViewDidChangeCenter:(PHSimView *)simView {
	[self syncOrbitUI];
}

- (void)barViewDidToggleOrbit:(PHBarView *)barView {
	_simView.circular = !_simView.circular;
	[self syncOrbitUI];
}

- (void)barViewDidResetCenter:(PHBarView *)barView {
	_simView.centerUid = 0;
	[self syncOrbitUI];
}

- (void)barViewDidFlipDirection:(PHBarView *)barView {
	_simView.orbitDirection = -_simView.orbitDirection;
	[self syncOrbitUI];
}

- (void)barViewDidCycleLabels:(PHBarView *)barView {
	int mode = (int)_simView.labelMode + 1;
	if (mode > PHLabelModeOff) {
		mode = PHLabelModeSmall;
	}
	_simView.labelMode = mode;
	NSString *title = NSLocalizedString(mode == PHLabelModeSmall ? @"Labels: small" : (mode == PHLabelModeAll ? @"Labels: all" : @"Labels: off"), nil);
	[barView setLabelTitle:title];
}

- (void)barViewDidFit:(PHBarView *)barView {
	[_simView fitToBodies];
	[barView setZoom:_simView.zoom];
	[self syncCameraName];
}

- (void)barViewDidToggleBelt:(PHBarView *)barView enabled:(BOOL)enabled {
	_simView.beltPending = enabled;
	if (!enabled) {
		[barView setBeltHint:nil];
	}
}

- (void)simView:(PHSimView *)simView didRequestBeltWithCenter:(vec2)center velocity:(vec2)velocity mass:(real)mass radius:(real)radius {
	int requested = [_barView beltCount];
	[self pushUndo:&_world];
	int added = world_add_belt(&_world, center, velocity, mass, requested, radius, 0);
	[self worldDidChange];
	if (added < requested) {
		[_barView setBeltHint:NSLocalizedString(@"world full", nil)];
	} else {
		[_barView setBeltHint:nil];
	}
}

- (void)barViewDidToggleReverse:(PHBarView *)barView {
	_simView.reversed = !_simView.reversed;
	[barView setReversed:_simView.reversed];
}

- (void)applyZoom:(float)zoom {
	if (zoom < 0.002f) {
		zoom = 0.002f;
	}
	if (zoom > 8.0f) {
		zoom = 8.0f;
	}
	_simView.zoom = zoom;
	[_barView setZoom:zoom];
}

- (void)barViewDidZoomIn:(PHBarView *)barView {
	[self applyZoom:_simView.zoom * 1.25f];
}

- (void)barViewDidZoomOut:(PHBarView *)barView {
	[self applyZoom:_simView.zoom / 1.25f];
}

- (void)barViewDidResetZoom:(PHBarView *)barView {
	[self applyZoom:1.0f];
}

- (void)barViewDidResetCamera:(PHBarView *)barView {
	_simView.cameraUid = 0;
	_cameraBodySelected = NO;
	[self syncCameraName];
}

- (void)barViewDidSetCameraSelected:(PHBarView *)barView {
	_simView.cameraUid = _simView.selectedUid;
	_cameraBodySelected = _simView.selectedUid != 0 && world_index_of_uid(&_world, _simView.selectedUid) >= 0;
	[self syncCameraName];
}

- (void)barViewDidChangePredictSeconds:(PHBarView *)barView toSeconds:(float)seconds {
	_simView.predictSeconds = seconds;
	[barView setPredictSeconds:seconds];
}

- (void)barViewDidToggleFixed:(PHBarView *)barView {
	if (_simView.mode == PHSimModeEditNew) {
		Body ghost = _simView.ghost;
		ghost.fixed = !ghost.fixed;
		if (ghost.fixed) {
			ghost.vel = vzero();
			_simView.circular = NO;
			[barView setOrbit:NO];
		}
		_simView.ghost = ghost;
		[_simView invalidatePrediction];
		[self syncBarForGhost];
	} else if (_simView.mode == PHSimModeEditExisting) {
		int index = world_index_of_uid(&_world, _simView.selectedUid);
		if (index < 0) {
			return;
		}
		_world.b[index].fixed = !_world.b[index].fixed;
		if (_world.b[index].fixed) {
			_world.b[index].vel = vzero();
		}
		[self syncBarForGhost];
	}
}

@end
