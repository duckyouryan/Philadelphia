#import "PHHud.h"
#import <mach/mach.h>
#import <mach/mach_time.h>

#define PH_HUD_SAMPLES 60
#define PH_HUD_INTERVAL_NS 250000000ULL

typedef struct {
	float samples[PH_HUD_SAMPLES];
	int count;
	int index;
	float sum;
} PHSeries;

static void PHSeriesAdd(PHSeries *series, float value) {
	if (value < 0.0f || value >= 1000.0f) {
		return;
	}
	series->sum -= series->samples[series->index];
	series->samples[series->index] = value;
	series->sum += value;
	series->index = (series->index + 1) % PH_HUD_SAMPLES;
	if (series->count < PH_HUD_SAMPLES) {
		series->count++;
	}
}

static float PHSeriesAverage(const PHSeries *series) {
	if (series->count == 0) {
		return 0.0f;
	}
	return series->sum / (float)series->count;
}

@interface PHHud () {
	mach_timebase_info_data_t _timebase;
	uint64_t _lastFrameTime;
	uint64_t _lastUpdateTime;
	int _lastDrawCount;
	PHSeries _frameSeries;
	PHSeries _physicsSeries;
	PHSeries _collisionsSeries;
	PHSeries _treeSeries;
	PHSeries _submitSeries;
	PHSeries _trailsRecordSeries;
	PHSeries _trailsBuildSeries;
	float _gpuMs;
}
@end

@implementation PHHud

- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		mach_timebase_info(&_timebase);
		self.font = [UIFont fontWithName:@"Menlo" size:11.0f];
		self.textColor = [UIColor whiteColor];
		self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.5f];
		self.numberOfLines = 0;
		self.userInteractionEnabled = NO;
		self.hidden = YES;
		_gpuMs = -1.0f;
	}
	return self;
}

- (void)recordFrame:(PHHudFrame)frame {
	uint64_t now = mach_absolute_time();
	if (frame.drawCount != _lastDrawCount) {
		if (_lastFrameTime != 0) {
			uint64_t nanoseconds = (now - _lastFrameTime) * _timebase.numer / _timebase.denom;
			PHSeriesAdd(&_frameSeries, (float)nanoseconds / 1000000.0f);
		}
		_lastFrameTime = now;
		_lastDrawCount = frame.drawCount;
	}
	PHSeriesAdd(&_physicsSeries, frame.physicsMs);
	PHSeriesAdd(&_collisionsSeries, frame.collisionsMs);
	PHSeriesAdd(&_treeSeries, frame.treeMs);
	PHSeriesAdd(&_submitSeries, frame.submitMs);
	PHSeriesAdd(&_trailsRecordSeries, frame.trailsRecordMs);
	PHSeriesAdd(&_trailsBuildSeries, frame.trailsBuildMs);
	if (frame.gpuMs >= 0.0f) {
		_gpuMs = frame.gpuMs;
	}

	if (_lastUpdateTime == 0) {
		_lastUpdateTime = now;
	}
	uint64_t sinceUpdate = (now - _lastUpdateTime) * _timebase.numer / _timebase.denom;
	if (sinceUpdate < PH_HUD_INTERVAL_NS) {
		return;
	}
	_lastUpdateTime = now;

	float frameMs = PHSeriesAverage(&_frameSeries);
	float fps = frameMs > 0.0f ? 1000.0f / frameMs : 0.0f;
	float physics = PHSeriesAverage(&_physicsSeries);
	float collisions = PHSeriesAverage(&_collisionsSeries);
	float tree = PHSeriesAverage(&_treeSeries);
	float submit = PHSeriesAverage(&_submitSeries);
	float record = PHSeriesAverage(&_trailsRecordSeries);
	float build = PHSeriesAverage(&_trailsBuildSeries);

	NSMutableArray *lines = [NSMutableArray arrayWithCapacity:7];
	if (frame.renderDivider > 1) {
		[lines addObject:[NSString stringWithFormat:@"FPS %.1f (кадр %.1f мс) [отрисовка 1 из %d]", fps, frameMs, frame.renderDivider]];
	} else {
		[lines addObject:[NSString stringWithFormat:@"FPS %.1f (кадр %.1f мс)", fps, frameMs]];
	}
	[lines addObject:[NSString stringWithFormat:@"физика %.1f мс (столкн. %.1f мс, дерево %.1f мс)", physics, collisions, tree]];
	[lines addObject:[NSString stringWithFormat:@"сборка кадра %.1f мс", submit]];
	[lines addObject:[NSString stringWithFormat:@"следы: запись %.1f мс, сборка %.1f мс", record, build]];
	if (_gpuMs < 0.0f) {
		[lines addObject:@"GPU н/д"];
	} else {
		[lines addObject:[NSString stringWithFormat:@"GPU %.1f мс", _gpuMs > submit ? _gpuMs - submit : 0.0f]];
	}
	[lines addObject:[NSString stringWithFormat:@"тела %d | вершины %d | %.0f КБ", frame.bodies, frame.vertices, frame.uploadKb]];
	if (frame.limited) {
		[lines addObject:[NSString stringWithFormat:@"подшаги %d (лимит)", frame.substeps]];
	} else {
		[lines addObject:[NSString stringWithFormat:@"подшаги %d", frame.substeps]];
	}
	self.text = [lines componentsJoinedByString:@"\n"];

	CGSize fit = [self sizeThatFits:CGSizeMake(260.0f, 1000.0f)];
	CGRect labelFrame = self.frame;
	labelFrame.size = CGSizeMake(260.0f, fit.height + 8.0f);
	self.frame = labelFrame;
}

@end
