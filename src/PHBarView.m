#import "PHBarView.h"
#import "PHDropdown.h"
#import "PHPresets.h"
#import "PHMaterial.h"
#import "PHIcons.h"

@interface PHBarView ()
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *reverseButton;
@property (nonatomic, strong) UIButton *beltButton;
@property (nonatomic, strong) UIButton *fitButton;
@property (nonatomic, strong) UIButton *labelsButton;
@property (nonatomic, strong) UILabel *beltHintLabel;
@property (nonatomic, strong) UILabel *orbitLabel;
@property (nonatomic, strong) UIButton *hudButton;
@property (nonatomic, strong) UIButton *trailsButton;
@property (nonatomic, strong) UIButton *undoButton;
@property (nonatomic, strong) UIButton *presetsButton;
@property (nonatomic, strong) UIButton *saveButton;
@property (nonatomic, strong) UIButton *loadButton;
@property (nonatomic, strong) UIButton *resetButton;
@property (nonatomic, strong) UISlider *speedSlider;
@property (nonatomic, strong) UILabel *speedLabel;
@property (nonatomic, strong) UIButton *materialButton;
@property (nonatomic, strong) UISlider *sizeSlider;
@property (nonatomic, strong) UILabel *massLabel;
@property (nonatomic, strong) UIButton *zeroButton;
@property (nonatomic, strong) UIButton *checkButton;
@property (nonatomic, strong) UIButton *crossButton;
@property (nonatomic, strong) UIButton *orbitButton;
@property (nonatomic, strong) UILabel *aroundLabel;
@property (nonatomic, strong) UIButton *resetCenterButton;
@property (nonatomic, strong) UIButton *flipButton;
@property (nonatomic, strong) UIButton *deleteButton;
@property (nonatomic, strong) UIButton *fixedButton;
@property (nonatomic, strong) UISlider *predictSlider;
@property (nonatomic, strong) UILabel *predictLabel;
@property (nonatomic, strong) UIButton *zoomOutButton;
@property (nonatomic, strong) UIButton *zoomLabelButton;
@property (nonatomic, strong) UIButton *zoomInButton;
@property (nonatomic, strong) UIButton *cameraButton;
@property (nonatomic, strong) UIButton *cameraSelectedButton;
@property (nonatomic, strong) PHDropdown *dropdown;
@property (nonatomic, assign) BOOL paused;
@property (nonatomic, assign) PHBarMode mode;
@property (nonatomic, assign) int beltCount;
- (UIButton *)styledButtonWithTitle:(NSString *)title;
- (void)setIcon:(UIImage *)icon onButton:(UIButton *)button;
- (void)showDropdownFromButton:(UIButton *)button items:(NSArray *)items kind:(int)kind;
@end

@implementation PHBarView

- (UIButton *)styledButtonWithTitle:(NSString *)title {
	UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
	[button setTitle:title forState:UIControlStateNormal];
	[button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
	button.titleLabel.font = [UIFont boldSystemFontOfSize:12.0f];
	button.backgroundColor = [UIColor colorWithRed:0.18f green:0.18f blue:0.23f alpha:1.0f];
	button.layer.cornerRadius = 4.0f;
	return button;
}

- (void)setIcon:(UIImage *)icon onButton:(UIButton *)button {
	[button setTitle:nil forState:UIControlStateNormal];
	[button setImage:icon forState:UIControlStateNormal];
}

- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.opaque = YES;
		self.backgroundColor = [UIColor colorWithRed:0.1f green:0.1f blue:0.12f alpha:1.0f];

		_playButton = [self styledButtonWithTitle:NSLocalizedString(@"Pause", nil)];
		[_playButton addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_playButton];

		_reverseButton = [self styledButtonWithTitle:NSLocalizedString(@"Reverse", nil)];
		[_reverseButton addTarget:self action:@selector(reverseTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_reverseButton];

		_beltButton = [self styledButtonWithTitle:NSLocalizedString(@"Belt", nil)];
		[_beltButton addTarget:self action:@selector(beltTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_beltButton];

		_fitButton = [self styledButtonWithTitle:NSLocalizedString(@"Fit", nil)];
		[_fitButton addTarget:self action:@selector(fitTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_fitButton];

		_labelsButton = [self styledButtonWithTitle:NSLocalizedString(@"Labels: small", nil)];
		[_labelsButton addTarget:self action:@selector(labelsTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_labelsButton];

		_beltHintLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_beltHintLabel.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		_beltHintLabel.textColor = [UIColor whiteColor];
		_beltHintLabel.backgroundColor = [UIColor clearColor];
		_beltHintLabel.hidden = YES;
		[self addSubview:_beltHintLabel];

		_orbitLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_orbitLabel.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		_orbitLabel.textColor = [UIColor whiteColor];
		_orbitLabel.backgroundColor = [UIColor clearColor];
		[self addSubview:_orbitLabel];

		_speedSlider = [[UISlider alloc] initWithFrame:CGRectZero];
		_speedSlider.minimumValue = 0.1f;
		_speedSlider.maximumValue = 4.0f;
		_speedSlider.value = 1.0f;
		[_speedSlider addTarget:self action:@selector(speedChanged) forControlEvents:UIControlEventValueChanged];
		[self addSubview:_speedSlider];

		_speedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		UIFont *speedFont = [UIFont fontWithName:@"Menlo-Bold" size:11.0f];
		_speedLabel.font = speedFont ? speedFont : [UIFont boldSystemFontOfSize:11.0f];
		_speedLabel.textColor = [UIColor whiteColor];
		_speedLabel.backgroundColor = [UIColor clearColor];
		_speedLabel.text = @"1.0x";
		[self addSubview:_speedLabel];

		_hudButton = [self styledButtonWithTitle:NSLocalizedString(@"HUD", nil)];
		[_hudButton addTarget:self action:@selector(hudTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_hudButton];

		_trailsButton = [self styledButtonWithTitle:NSLocalizedString(@"Trails", nil)];
		[_trailsButton addTarget:self action:@selector(trailsTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_trailsButton];

		_undoButton = [self styledButtonWithTitle:NSLocalizedString(@"Undo", nil)];
		[_undoButton addTarget:self action:@selector(undoTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_undoButton];

		_presetsButton = [self styledButtonWithTitle:NSLocalizedString(@"Presets", nil)];
		[_presetsButton addTarget:self action:@selector(presetsTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_presetsButton];

		_saveButton = [self styledButtonWithTitle:NSLocalizedString(@"Save", nil)];
		[_saveButton addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_saveButton];

		_loadButton = [self styledButtonWithTitle:NSLocalizedString(@"Load", nil)];
		[_loadButton addTarget:self action:@selector(loadTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_loadButton];

		_resetButton = [self styledButtonWithTitle:NSLocalizedString(@"Reset", nil)];
		[_resetButton addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_resetButton];

		_materialButton = [self styledButtonWithTitle:NSLocalizedString(@"Rock", nil)];
		[_materialButton addTarget:self action:@selector(materialTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_materialButton];

		_sizeSlider = [[UISlider alloc] initWithFrame:CGRectZero];
		_sizeSlider.minimumValue = 3.0f;
		_sizeSlider.maximumValue = 14.0f;
		_sizeSlider.value = 6.0f;
		[_sizeSlider addTarget:self action:@selector(sizeChanged) forControlEvents:UIControlEventValueChanged];
		[self addSubview:_sizeSlider];

		_massLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_massLabel.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		_massLabel.textColor = [UIColor whiteColor];
		_massLabel.backgroundColor = [UIColor clearColor];
		_massLabel.text = NSLocalizedString(@"Mass: 1.8", nil);
		[self addSubview:_massLabel];

		_zeroButton = [self styledButtonWithTitle:NSLocalizedString(@"Zero vector", nil)];
		[_zeroButton addTarget:self action:@selector(zeroTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_zeroButton];

		_checkButton = [self styledButtonWithTitle:nil];
		[self setIcon:PHIconCheck(22.0f, [UIColor whiteColor]) onButton:_checkButton];
		[_checkButton addTarget:self action:@selector(checkTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_checkButton];

		_crossButton = [self styledButtonWithTitle:nil];
		[self setIcon:PHIconCross(22.0f, [UIColor whiteColor]) onButton:_crossButton];
		[_crossButton addTarget:self action:@selector(crossTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_crossButton];

		_orbitButton = [self styledButtonWithTitle:NSLocalizedString(@"Orbit off", nil)];
		[_orbitButton addTarget:self action:@selector(orbitTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_orbitButton];

		_aroundLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_aroundLabel.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		_aroundLabel.textColor = [UIColor whiteColor];
		_aroundLabel.backgroundColor = [UIColor clearColor];
		_aroundLabel.text = NSLocalizedString(@"Around: Auto", nil);
		[self addSubview:_aroundLabel];

		_resetCenterButton = [self styledButtonWithTitle:NSLocalizedString(@"Reset center", nil)];
		[_resetCenterButton addTarget:self action:@selector(resetCenterTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_resetCenterButton];

		_flipButton = [self styledButtonWithTitle:NSLocalizedString(@"Flip", nil)];
		[_flipButton addTarget:self action:@selector(flipTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_flipButton];

		_deleteButton = [self styledButtonWithTitle:NSLocalizedString(@"Delete", nil)];
		[_deleteButton addTarget:self action:@selector(deleteTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_deleteButton];

		_fixedButton = [self styledButtonWithTitle:NSLocalizedString(@"Fixed: off", nil)];
		[_fixedButton addTarget:self action:@selector(fixedTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_fixedButton];

		_predictLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_predictLabel.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		_predictLabel.textColor = [UIColor whiteColor];
		_predictLabel.backgroundColor = [UIColor clearColor];
		_predictLabel.text = NSLocalizedString(@"Predict 4.0 s", nil);
		[self addSubview:_predictLabel];

		_predictSlider = [[UISlider alloc] initWithFrame:CGRectZero];
		_predictSlider.minimumValue = 1.0f;
		_predictSlider.maximumValue = 30.0f;
		_predictSlider.value = 4.0f;
		[_predictSlider addTarget:self action:@selector(predictChanged) forControlEvents:UIControlEventValueChanged];
		[self addSubview:_predictSlider];

		_zoomOutButton = [self styledButtonWithTitle:@"-"];
		[_zoomOutButton addTarget:self action:@selector(zoomOutTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_zoomOutButton];

		_zoomLabelButton = [self styledButtonWithTitle:@"1.00x"];
		[_zoomLabelButton addTarget:self action:@selector(resetZoomTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_zoomLabelButton];

		_zoomInButton = [self styledButtonWithTitle:@"+"];
		[_zoomInButton addTarget:self action:@selector(zoomInTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_zoomInButton];

		_cameraButton = [self styledButtonWithTitle:NSLocalizedString(@"Cam: Origin", nil)];
		[_cameraButton addTarget:self action:@selector(resetCameraTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_cameraButton];

		_cameraSelectedButton = [self styledButtonWithTitle:NSLocalizedString(@"Camera", nil)];
		[_cameraSelectedButton addTarget:self action:@selector(cameraSelectedTapped) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:_cameraSelectedButton];

		_mode = PHBarModeNormal;
		[self applyModeVisibility];
	}
	return self;
}

- (void)applyModeVisibility {
	BOOL normal = _mode == PHBarModeNormal;
	_playButton.hidden = !normal;
	_reverseButton.hidden = !normal;
	_beltButton.hidden = !normal;
	_fitButton.hidden = !normal;
	_labelsButton.hidden = !normal;
	_beltHintLabel.hidden = !normal || _beltHintLabel.text.length == 0;
	_speedSlider.hidden = !normal;
	_speedLabel.hidden = !normal;
	_hudButton.hidden = !normal;
	_trailsButton.hidden = !normal;
	_undoButton.hidden = !normal;
	_presetsButton.hidden = !normal;
	_saveButton.hidden = !normal;
	_loadButton.hidden = !normal;
	_resetButton.hidden = !normal;

	BOOL editing = !normal;
	_materialButton.hidden = !editing;
	_sizeSlider.hidden = !editing;
	_massLabel.hidden = !editing;
	_checkButton.hidden = !editing;
	_crossButton.hidden = !editing;
	_zeroButton.hidden = (_mode != PHBarModeNew);
	_orbitButton.hidden = !(_mode == PHBarModeNew);
	_aroundLabel.hidden = !(_mode == PHBarModeNew);
	_resetCenterButton.hidden = !(_mode == PHBarModeNew);
	_flipButton.hidden = !(_mode == PHBarModeNew);
	_deleteButton.hidden = !(_mode == PHBarModeExisting);
	_fixedButton.hidden = !editing;
	_orbitLabel.hidden = !editing;
	_predictSlider.hidden = !(_mode == PHBarModeNew);
	_predictLabel.hidden = !(_mode == PHBarModeNew);
	_zoomOutButton.hidden = !normal;
	_zoomLabelButton.hidden = !normal;
	_zoomInButton.hidden = !normal;
	_cameraButton.hidden = !normal;
	_cameraSelectedButton.hidden = !(_mode == PHBarModeExisting);
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat width = CGRectGetWidth(self.bounds);
	CGFloat padding = 8.0f;
	CGFloat gap = 8.0f;
	CGFloat buttonWidth = 64.0f;
	CGFloat height = 34.0f;
	CGFloat firstRow = 6.0f;
	CGFloat secondRow = 48.0f;

	_playButton.frame = CGRectMake(padding, firstRow, buttonWidth, height);
	_reverseButton.frame = CGRectMake(padding + buttonWidth + gap, firstRow, buttonWidth, height);
	CGFloat rightStart = width - padding - 4.0f * buttonWidth - 3.0f * gap;
	_labelsButton.frame = CGRectMake(rightStart, firstRow, buttonWidth, height);
	_hudButton.frame = CGRectMake(rightStart + buttonWidth + gap, firstRow, buttonWidth, height);
	_trailsButton.frame = CGRectMake(rightStart + 2.0f * (buttonWidth + gap), firstRow, buttonWidth, height);
	_undoButton.frame = CGRectMake(rightStart + 3.0f * (buttonWidth + gap), firstRow, buttonWidth, height);

	CGFloat sliderX = padding + 2.0f * buttonWidth + 2.0f * gap;
	CGFloat labelWidth = 64.0f;
	CGFloat sliderWidth = rightStart - gap - sliderX - labelWidth - gap;
	if (sliderWidth < 40.0f) {
		sliderWidth = 40.0f;
	}
	_speedSlider.frame = CGRectMake(sliderX, firstRow, sliderWidth, height);
	_speedLabel.frame = CGRectMake(sliderX + sliderWidth + gap, firstRow, labelWidth, height);

	CGFloat presetWidth = 120.0f;
	_presetsButton.frame = CGRectMake(padding, secondRow, presetWidth, height);
	CGFloat x = padding + presetWidth + gap;
	_saveButton.frame = CGRectMake(x, secondRow, buttonWidth, height);
	x += buttonWidth + gap;
	_loadButton.frame = CGRectMake(x, secondRow, buttonWidth, height);
	x += buttonWidth + gap;
	_resetButton.frame = CGRectMake(x, secondRow, buttonWidth, height);
	_beltButton.frame = CGRectMake(x + buttonWidth + gap, secondRow, buttonWidth, height);
	_beltHintLabel.frame = CGRectMake(x + 2.0f * (buttonWidth + gap), secondRow, 210.0f, height);
	_fitButton.frame = CGRectMake(width - padding - 280.0f - gap - buttonWidth, secondRow, buttonWidth, height);

	CGFloat materialWidth = 120.0f;
	_materialButton.frame = CGRectMake(padding, firstRow, materialWidth, height);
	CGFloat editSliderX = padding + materialWidth + gap;
	CGFloat massWidth = 96.0f;
	CGFloat zeroWidth = 100.0f;
	CGFloat fixedWidth = 80.0f;
	_fixedButton.frame = CGRectMake(width - padding - zeroWidth - gap - fixedWidth, firstRow, fixedWidth, height);
	_zeroButton.frame = CGRectMake(width - padding - zeroWidth, firstRow, zeroWidth, height);
	CGFloat editSliderWidth = width - padding - zeroWidth - gap - fixedWidth - gap - editSliderX - massWidth - gap;
	if (editSliderWidth < 40.0f) {
		editSliderWidth = 40.0f;
	}
	_sizeSlider.frame = CGRectMake(editSliderX, firstRow, editSliderWidth, height);
	_massLabel.frame = CGRectMake(editSliderX + editSliderWidth + gap, firstRow, massWidth, height);

	_crossButton.frame = CGRectMake(width - padding - buttonWidth, secondRow, buttonWidth, height);
	_checkButton.frame = CGRectMake(width - padding - 2.0f * buttonWidth - gap, secondRow, buttonWidth, height);

	CGFloat orbitWidth = 80.0f;
	CGFloat resetWidth = 100.0f;
	CGFloat flipWidth = 64.0f;
	CGFloat aroundWidth = 180.0f;
	_orbitButton.frame = CGRectMake(padding, secondRow, orbitWidth, height);
	_aroundLabel.frame = CGRectMake(padding + orbitWidth + gap, secondRow, aroundWidth, height);
	_resetCenterButton.frame = CGRectMake(padding + orbitWidth + gap + aroundWidth + gap, secondRow, resetWidth, height);
	_flipButton.frame = CGRectMake(padding + orbitWidth + gap + aroundWidth + gap + resetWidth + gap, secondRow, flipWidth, height);
	_deleteButton.frame = CGRectMake(width - padding - zeroWidth, firstRow, zeroWidth, height);

	CGFloat thirdRow = 90.0f;
	CGFloat predictWidth = 120.0f;
	_predictLabel.frame = CGRectMake(padding, thirdRow, predictWidth, height);
	_predictSlider.frame = CGRectMake(padding + predictWidth + gap, thirdRow, width - padding - padding - predictWidth - gap, height);

	CGFloat zoomStart = width - padding - 280.0f;
	_zoomOutButton.frame = CGRectMake(zoomStart, secondRow, 32.0f, height);
	_zoomLabelButton.frame = CGRectMake(zoomStart + 40.0f, secondRow, 72.0f, height);
	_zoomInButton.frame = CGRectMake(zoomStart + 120.0f, secondRow, 32.0f, height);
	_cameraButton.frame = CGRectMake(zoomStart + 160.0f, secondRow, 120.0f, height);
	_cameraSelectedButton.frame = CGRectMake(padding, secondRow, 100.0f, height);
	if (_mode == PHBarModeExisting) {
		_orbitLabel.frame = CGRectMake(padding + 108.0f, secondRow, width - padding - 108.0f - 2.0f * buttonWidth - 2.0f * gap, height);
	} else {
		_orbitLabel.frame = CGRectMake(padding + orbitWidth + gap + aroundWidth + gap + resetWidth + gap + flipWidth + gap, secondRow, width - padding - 2.0f * buttonWidth - 2.0f * gap - 464.0f, height);
	}
}

- (CGFloat)preferredHeight {
	return _mode == PHBarModeNormal ? 88.0f : 132.0f;
}

- (void)setMode:(PHBarMode)mode {
	_mode = mode;
	[self applyModeVisibility];
}

- (void)setPaused:(BOOL)paused {
	_paused = paused;
	[_playButton setTitle:(paused ? NSLocalizedString(@"Play", nil) : NSLocalizedString(@"Pause", nil)) forState:UIControlStateNormal];
}

- (void)setTrailsVisible:(BOOL)visible {
	[_trailsButton setTitleColor:(visible ? [UIColor whiteColor] : [UIColor grayColor]) forState:UIControlStateNormal];
}

- (void)setSpeed:(float)speed {
	_speedSlider.value = speed;
	_speedLabel.text = [NSString stringWithFormat:@"%.1fx", speed];
}

- (void)setMaterialIndex:(int)index {
	NSArray *titles = PHMaterialTitles();
	if (index < 0 || index >= (NSInteger)[titles count]) {
		return;
	}
	[_materialButton setTitle:[titles objectAtIndex:index] forState:UIControlStateNormal];
}

- (void)setSizeMin:(float)min max:(float)max value:(float)value {
	_sizeSlider.minimumValue = min;
	_sizeSlider.maximumValue = max;
	_sizeSlider.value = value;
}

- (void)setMass:(float)mass {
	_massLabel.text = [NSString stringWithFormat:NSLocalizedString(@"Mass: %.1f", nil), mass];
}

- (void)setOrbit:(BOOL)on {
	[_orbitButton setTitle:(on ? NSLocalizedString(@"Orbit on", nil) : NSLocalizedString(@"Orbit off", nil)) forState:UIControlStateNormal];
}

- (void)setCenterName:(NSString *)name {
	_aroundLabel.text = [NSString stringWithFormat:NSLocalizedString(@"Around: %@", nil), name];
}

- (int)beltCount {
	return _beltCount;
}

- (void)setOrbitText:(NSString *)text {
	_orbitLabel.text = text;
}

- (void)setBeltHint:(NSString *)text {
	_beltHintLabel.text = text;
	_beltHintLabel.hidden = text.length == 0 || _mode != PHBarModeNormal;
}

- (void)setReversed:(BOOL)reversed {
	_reverseButton.backgroundColor = reversed ? [UIColor colorWithRed:0.6f green:0.15f blue:0.15f alpha:1.0f] : [UIColor colorWithRed:0.18f green:0.18f blue:0.23f alpha:1.0f];
}

- (void)setZoom:(float)zoom {
	[_zoomLabelButton setTitle:[NSString stringWithFormat:@"%.2fx", zoom] forState:UIControlStateNormal];
}

- (void)setCameraName:(NSString *)name {
	[_cameraButton setTitle:[NSString stringWithFormat:NSLocalizedString(@"Cam: %@", nil), name] forState:UIControlStateNormal];
}

- (void)setPredictSeconds:(float)seconds {
	_predictSlider.value = seconds;
	_predictLabel.text = [NSString stringWithFormat:NSLocalizedString(@"Predict %.1f s", nil), seconds];
}

- (void)setFixed:(BOOL)fixed {
	[_fixedButton setTitle:(fixed ? NSLocalizedString(@"Fixed: on", nil) : NSLocalizedString(@"Fixed: off", nil)) forState:UIControlStateNormal];
	_zeroButton.enabled = !fixed;
	_orbitButton.enabled = !fixed;
	_flipButton.enabled = !fixed;
}

- (void)flashSaved:(BOOL)ok {
	[_saveButton setTitle:(ok ? NSLocalizedString(@"Saved", nil) : NSLocalizedString(@"Failed", nil)) forState:UIControlStateNormal];
	__weak PHBarView *weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
		PHBarView *strongSelf = weakSelf;
		if (strongSelf) {
			[strongSelf.saveButton setTitle:NSLocalizedString(@"Save", nil) forState:UIControlStateNormal];
		}
	});
}

- (void)showDropdownFromButton:(UIButton *)button items:(NSArray *)items kind:(int)kind {
	if (!self.containerView || [items count] == 0) {
		return;
	}
	[_dropdown close];
	PHDropdown *dropdown = [[PHDropdown alloc] initWithAnchor:button items:items inView:self.containerView];
	self.dropdown = dropdown;
	__weak PHBarView *weakSelf = self;
	dropdown.selection = ^(NSInteger index) {
		PHBarView *strongSelf = weakSelf;
		if (!strongSelf) {
			return;
		}
		strongSelf.dropdown = nil;
		if (kind == 0) {
			[strongSelf.delegate barView:strongSelf didSelectPresetAtIndex:index];
		} else if (kind == 1) {
			[strongSelf.delegate barView:strongSelf didSelectSaveAtIndex:index];
		} else if (kind == 3) {
			strongSelf.beltCount = index == 0 ? 25 : (index == 1 ? 50 : 90);
			[strongSelf setBeltHint:NSLocalizedString(@"Tap the field: sets belt radius", nil)];
			[strongSelf.delegate barViewDidToggleBelt:strongSelf enabled:YES];
		} else {
			[strongSelf.delegate barView:strongSelf didSelectMaterialAtIndex:index];
		}
	};
}

- (void)playTapped {
	[_delegate barViewDidTogglePlayPause:self];
}

- (void)reverseTapped {
	[_delegate barViewDidToggleReverse:self];
}

- (void)setLabelTitle:(NSString *)title {
	[_labelsButton setTitle:title forState:UIControlStateNormal];
}

- (void)fitTapped {
	[_delegate barViewDidFit:self];
}

- (void)labelsTapped {
	[_delegate barViewDidCycleLabels:self];
}

- (void)beltTapped {
	if (_beltHintLabel.text.length > 0) {
		[self setBeltHint:nil];
		[_delegate barViewDidToggleBelt:self enabled:NO];
		return;
	}
	NSArray *counts = [NSArray arrayWithObjects:@"25", @"50", @"90", nil];
	[self showDropdownFromButton:_beltButton items:counts kind:3];
}

- (void)speedChanged {
	[_delegate barViewDidChangeSpeed:self toSpeed:_speedSlider.value];
}

- (void)hudTapped {
	[_delegate barViewDidToggleHUD:self];
}

- (void)trailsTapped {
	[_delegate barViewDidToggleTrails:self];
}

- (void)undoTapped {
	[_delegate barViewDidUndo:self];
}

- (void)presetsTapped {
	[self showDropdownFromButton:_presetsButton items:PHBundlePresetNames() kind:0];
}

- (void)saveTapped {
	[_delegate barViewDidSave:self];
}

- (void)loadTapped {
	[self showDropdownFromButton:_loadButton items:PHSaveNames() kind:1];
}

- (void)resetTapped {
	[_delegate barViewDidReset:self];
}

- (void)materialTapped {
	[self showDropdownFromButton:_materialButton items:PHMaterialTitles() kind:2];
}

- (void)sizeChanged {
	[_delegate barView:self didChangeSize:_sizeSlider.value];
}

- (void)zeroTapped {
	[_delegate barViewDidZeroVector:self];
}

- (void)checkTapped {
	[_delegate barViewDidCheck:self];
}

- (void)crossTapped {
	[_delegate barViewDidCross:self];
}

- (void)orbitTapped {
	[_delegate barViewDidToggleOrbit:self];
}

- (void)resetCenterTapped {
	[_delegate barViewDidResetCenter:self];
}

- (void)flipTapped {
	[_delegate barViewDidFlipDirection:self];
}

- (void)deleteTapped {
	[_delegate barViewDidDelete:self];
}

- (void)fixedTapped {
	[_delegate barViewDidToggleFixed:self];
}

- (void)predictChanged {
	[_delegate barViewDidChangePredictSeconds:self toSeconds:_predictSlider.value];
}

- (void)zoomInTapped {
	[_delegate barViewDidZoomIn:self];
}

- (void)zoomOutTapped {
	[_delegate barViewDidZoomOut:self];
}

- (void)resetZoomTapped {
	[_delegate barViewDidResetZoom:self];
}

- (void)resetCameraTapped {
	[_delegate barViewDidResetCamera:self];
}

- (void)cameraSelectedTapped {
	[_delegate barViewDidSetCameraSelected:self];
}

- (void)dealloc {
	[_dropdown close];
}

@end
