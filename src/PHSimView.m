#import "PHSimView.h"
#import "PHMaterial.h"
#import <OpenGLES/ES2/gl.h>
#import <mach/mach_time.h>
#import <stddef.h>
#import <string.h>

#define PH_TRAIL_SEGMENTS 32768
#define PH_GL_MAX_VERTICES 16384
#define PH_UID_MAP_SIZE 4096
#define PH_MAX_LABELS 64
#define PH_LABEL_GLYPHS 16
#define PH_GLYPH_CELL 16
#define PH_ATLAS_COLS 16
#define PH_ATLAS_ROWS 16
#define PH_ATLAS_CELLS (PH_ATLAS_COLS * PH_ATLAS_ROWS)

typedef struct {
	float x, y, u, v, r, g, b, a, kind, aa, thick;
} GLVertex;

typedef struct {
	float x, y, ox, oy, side, birth, life;
	GLubyte color[4];
} TrailVertex;

_Static_assert(sizeof(TrailVertex) == 32, "TrailVertex must be 32 bytes");

typedef struct {
	int uid;
	BOOL hasLast;
	vec2 last;
} Trail;

World *PHCurrentWorld = NULL;

static int PHTrailBudget(void) {
	int alive = 1;
	if (PHCurrentWorld && PHCurrentWorld->count > 1) {
		alive = PHCurrentWorld->count;
	}
	int budget = 6666 / alive;
	if (budget < 6) budget = 6;
	if (budget > 95) budget = 95;
	return budget;
}

static const char *PHVertexShader =
	"attribute vec2 a_pos;\n"
	"attribute vec2 a_uv;\n"
	"attribute vec4 a_color;\n"
	"attribute vec3 a_params;\n"
	"uniform vec2 u_half;\n"
	"varying vec2 v_uv;\n"
	"varying vec4 v_color;\n"
	"varying vec3 v_params;\n"
	"void main() {\n"
	"	v_uv = a_uv;\n"
	"	v_color = a_color;\n"
	"	v_params = a_params;\n"
	"	gl_Position = vec4(a_pos.x / u_half.x, -a_pos.y / u_half.y, 0.0, 1.0);\n"
	"}\n";

static const char *PHFragmentShader =
	"precision mediump float;\n"
	"varying vec2 v_uv;\n"
	"varying vec4 v_color;\n"
	"varying vec3 v_params;\n"
	"void main() {\n"
	"	float kind = v_params.x;\n"
	"	float aa = v_params.y;\n"
	"	float thick = v_params.z;\n"
	"	float alpha = 1.0;\n"
	"	if (kind < 0.5) {\n"
	"		alpha = 1.0 - smoothstep(1.0 - aa, 1.0, length(v_uv));\n"
	"	} else if (kind < 1.5) {\n"
	"		float d = length(v_uv);\n"
	"		alpha = smoothstep(1.0 - thick - aa, 1.0 - thick, d) * (1.0 - smoothstep(1.0 - aa, 1.0, d));\n"
	"	} else if (kind < 2.5) {\n"
	"		alpha = 1.0 - smoothstep(1.0 - aa, 1.0, abs(v_uv.y));\n"
	"	} else {\n"
	"		alpha = (1.0 - smoothstep(1.0 - aa, 1.0, abs(v_uv.y))) * step(fract(v_uv.x / 10.0), 0.6);\n"
	"	}\n"
	"	gl_FragColor = vec4(v_color.rgb, v_color.a * alpha);\n"
	"}\n";

static const char *PHTrailVertexShader =
	"attribute vec2 a_pos;\n"
	"attribute vec2 a_offset;\n"
	"attribute float a_side;\n"
	"attribute float a_birth;\n"
	"attribute float a_life;\n"
	"attribute vec4 a_color;\n"
	"uniform vec2 u_half;\n"
	"uniform vec2 u_cam;\n"
	"uniform float u_zoom;\n"
	"uniform float u_now;\n"
	"varying float v_side;\n"
	"varying vec4 v_color;\n"
	"void main() {\n"
	"	vec2 view = (a_pos - u_cam) * u_zoom + a_offset;\n"
	"	gl_Position = vec4(view.x / u_half.x, -view.y / u_half.y, 0.0, 1.0);\n"
	"	float fade = clamp(1.0 - (u_now - a_birth) / a_life, 0.0, 1.0);\n"
	"	v_color = vec4(a_color.rgb, 0.5 * fade);\n"
	"	v_side = a_side;\n"
	"}\n";

static const char *PHTrailFragmentShader =
	"precision mediump float;\n"
	"varying float v_side;\n"
	"varying vec4 v_color;\n"
	"void main() {\n"
	"	float alpha = 1.0 - smoothstep(0.0, 1.0, abs(v_side));\n"
	"	gl_FragColor = vec4(v_color.rgb, v_color.a * alpha);\n"
	"}\n";

static const char *PHPointVertexShader =
	"attribute vec2 a_pos;\n"
	"attribute float a_radius;\n"
	"attribute vec3 a_color;\n"
	"uniform vec2 u_half;\n"
	"uniform vec2 u_cam;\n"
	"uniform float u_zoom;\n"
	"uniform float u_maxPoint;\n"
	"varying vec3 v_color;\n"
	"varying float v_scale;\n"
	"varying float v_aa;\n"
	"void main() {\n"
	"	vec2 view = (a_pos - u_cam) * u_zoom;\n"
	"	gl_Position = vec4(view.x / u_half.x, -view.y / u_half.y, 0.0, 1.0);\n"
	"	float r = max(a_radius * u_zoom, 1.5);\n"
	"	gl_PointSize = min(2.0 * (r + 2.0), u_maxPoint);\n"
	"	v_scale = (r + 2.0) / r;\n"
	"	v_aa = min(1.0, 1.5 / r);\n"
	"	v_color = a_color;\n"
	"}\n";

static const char *PHPointFragmentShader =
	"precision mediump float;\n"
	"varying vec3 v_color;\n"
	"varying float v_scale;\n"
	"varying float v_aa;\n"
	"void main() {\n"
	"	vec2 uv = (gl_PointCoord * 2.0 - 1.0) * v_scale;\n"
	"	float alpha = 1.0 - smoothstep(1.0 - v_aa, 1.0, length(uv));\n"
	"	gl_FragColor = vec4(v_color, alpha);\n"
	"}\n";

static const char *PHTextVertexShader =
	"attribute vec2 a_pos;\n"
	"attribute vec2 a_uv;\n"
	"attribute vec4 a_color;\n"
	"uniform vec2 u_half;\n"
	"varying vec2 v_uv;\n"
	"varying vec4 v_color;\n"
	"void main() {\n"
	"	v_uv = a_uv;\n"
	"	v_color = a_color;\n"
	"	gl_Position = vec4(a_pos.x / u_half.x, -a_pos.y / u_half.y, 0.0, 1.0);\n"
	"}\n";

static const char *PHTextFragmentShader =
	"precision mediump float;\n"
	"uniform sampler2D u_tex;\n"
	"varying vec2 v_uv;\n"
	"varying vec4 v_color;\n"
	"void main() {\n"
	"	float alpha = texture2D(u_tex, v_uv).a;\n"
	"	gl_FragColor = vec4(v_color.rgb, v_color.a * alpha);\n"
	"}\n";

static GLVertex _vertices[PH_GL_MAX_VERTICES];
static int _vertexCount;
static TrailVertex _trailStage[MAX_BODIES * 6];
static GLVertex _textVertices[PH_MAX_LABELS * PH_LABEL_GLYPHS * 6];
static int _textVertexCount;
static float _glyphAdvance[PH_ATLAS_CELLS];
static GLuint _glyphTexture;

@interface PHSimView () {
	Trail _trails[MAX_BODIES];
	int _trailCount;
	int _frameCounter;
	real _renderMs;
	real _predictMs;
	uint64_t _lastPredictTime;
	real _tickMs;
	real _trailsRecordMs;
	real _trailsBuildMs;
	size_t _uploadBytes;
	float _uploadKb;
	int _drawCount;
	real _labelsMs;
	real _submitMs;
	real _gpuMs;
	int _drawFrameCounter;
	int _substeps;
	real _lastPhysicsMs;
	BOOL _limited;
	int _renderDivider;
	int _ticksSinceDraw;
	int _decisionTicks;
	float _physAvg;
	float _drawAvg;
	uint64_t _lastTickTime;
	mach_timebase_info_data_t _timebase;
	GLuint _program;
	GLint _uHalf;
	BOOL _programReady;
	GLuint _trailVBO;
	GLuint _trailProgram;
	GLint _uTrailHalf;
	GLint _uTrailCam;
	GLint _uTrailZoom;
	GLint _uTrailNow;
	int _trailCursor;
	int _trailValid;
	GLuint _bodyVBO;
	GLuint _pointProgram;
	GLint _uPointHalf;
	GLint _uPointCam;
	GLint _uPointZoom;
	GLint _uPointMax;
	GLuint _textProgram;
	GLint _uTextHalf;
	GLint _uTextTex;
	float _maxPoint;
	BOOL _pointsEnabled;
	vec2 _predictPoints[MAX_PREDICT_POINTS];
	int _predictCount;
	int _predictSteps;
	int _predictTick;
	real _predictSeconds;
	vec2 _cameraCenter;
	int _predictHit;
	vec2 _touchStart;
	vec2 _touchOffset;
	BOOL _touchMoved;
	BOOL _draggingHandle;
	BOOL _draggingGhost;
	CGRect _labelRects[PH_MAX_LABELS];
	int _labelUids[PH_MAX_LABELS];
	int _labelCount;
	float _labelWidths[PH_MAX_LABELS];
	char _labelNames[PH_MAX_LABELS][16];
	int _uidKeys[PH_UID_MAP_SIZE];
	int _uidValues[PH_UID_MAP_SIZE];
	int _trailKeys[PH_UID_MAP_SIZE];
	int _trailValues[PH_UID_MAP_SIZE];
	int _trailMapVersion;
	int _builtTrailVersion;
	BOOL _uidMapReady;
}
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) UIView *reverseStrip;
@property (nonatomic, strong) UILabel *reverseLabel;
- (void)pruneTrails;
- (vec2)worldToView:(vec2)point;
- (vec2)viewToWorld:(vec2)point;
- (int)bodyIndexAtViewPoint:(vec2)point;
- (vec2)handleViewPosition;
- (vec2)viewPointForTouch:(UITouch *)touch;
- (void)updatePrediction;
- (void)updateCircularVelocity;
- (void)requestBeltAtWorldPoint:(vec2)point;
- (void)appendLabels;
- (void)rebuildUidMap;
- (void)rebuildTrailMap;
- (BOOL)isViewPointVisible:(vec2)point;
@end

static real PHMillisecondsBetween(uint64_t start, uint64_t end, mach_timebase_info_data_t *timebase) {
	uint64_t nanoseconds = (end - start) * timebase->numer / timebase->denom;
	return (real)nanoseconds / 1000000.0f;
}

static int PHGlyphIndexForCode(unsigned int code) {
	if (code >= 32 && code <= 126) {
		return (int)(code - 32);
	}
	if (code >= 0x410 && code <= 0x44F) {
		return 95 + (int)(code - 0x410);
	}
	if (code == 0x401) {
		return 159;
	}
	if (code == 0x451) {
		return 160;
	}
	return -1;
}

static unsigned int PHNextUTF8(const char **cursor) {
	const unsigned char *p = (const unsigned char *)*cursor;
	unsigned int code = *p++;
	if (code < 0x80u) {
		*cursor = (const char *)p;
		return code;
	}
	if ((code & 0xE0u) == 0xC0u) {
		if (*p == 0) {
			*cursor = (const char *)p;
			return 0xFFFDu;
		}
		code = ((code & 0x1Fu) << 6) | ((unsigned int)*p & 0x3Fu);
		p++;
	} else if ((code & 0xF0u) == 0xE0u) {
		if (*p == 0 || *(p + 1) == 0) {
			*cursor = (const char *)p;
			return 0xFFFDu;
		}
		code = ((code & 0x0Fu) << 12) | ((unsigned int)*p & 0x3Fu) << 6 | ((unsigned int)*(p + 1) & 0x3Fu);
		p += 2;
	} else {
		code = 0xFFFDu;
	}
	*cursor = (const char *)p;
	return code;
}

static void PHBuildGlyphAtlas(void) {
	UIFont *mono = [UIFont fontWithName:@"Menlo" size:10.0f];
	if (!mono) {
		mono = [UIFont systemFontOfSize:10.0f];
	}
	UIFont *plain = [UIFont systemFontOfSize:10.0f];
	size_t width = (size_t)PH_ATLAS_COLS * PH_GLYPH_CELL;
	size_t height = (size_t)PH_ATLAS_ROWS * PH_GLYPH_CELL;
	CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4, CGColorSpaceCreateDeviceRGB(), kCGImageAlphaPremultipliedLast);
	if (!context) {
		return;
	}
	CGContextClearRect(context, CGRectMake(0.0f, 0.0f, (CGFloat)width, (CGFloat)height));
	UIGraphicsPushContext(context);
	int cell = 0;
	UIColor *white = [UIColor whiteColor];
	[white setFill];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	for (unsigned int code = 32; code <= 126; code++) {
		NSString *character = [NSString stringWithFormat:@"%C", (unichar)code];
		_glyphAdvance[cell] = (float)[character sizeWithFont:mono].width;
		[character drawAtPoint:CGPointMake((CGFloat)((cell % PH_ATLAS_COLS) * PH_GLYPH_CELL) + 1.0f, (CGFloat)(PH_ATLAS_ROWS * PH_GLYPH_CELL) - (CGFloat)((cell / PH_ATLAS_COLS + 1) * PH_GLYPH_CELL) + 1.0f) withFont:mono];
		cell++;
	}
	for (unsigned int code = 0x410; code <= 0x44F; code++) {
		NSString *character = [NSString stringWithFormat:@"%C", (unichar)code];
		_glyphAdvance[cell] = (float)[character sizeWithFont:plain].width;
		[character drawAtPoint:CGPointMake((CGFloat)((cell % PH_ATLAS_COLS) * PH_GLYPH_CELL) + 1.0f, (CGFloat)(PH_ATLAS_ROWS * PH_GLYPH_CELL) - (CGFloat)((cell / PH_ATLAS_COLS + 1) * PH_GLYPH_CELL) + 1.0f) withFont:plain];
		cell++;
	}
	unsigned int extras[2] = { 0x401, 0x451 };
	for (int i = 0; i < 2; i++) {
		NSString *character = [NSString stringWithFormat:@"%C", (unichar)extras[i]];
		_glyphAdvance[cell] = (float)[character sizeWithFont:plain].width;
		[character drawAtPoint:CGPointMake((CGFloat)((cell % PH_ATLAS_COLS) * PH_GLYPH_CELL) + 1.0f, (CGFloat)(PH_ATLAS_ROWS * PH_GLYPH_CELL) - (CGFloat)((cell / PH_ATLAS_COLS + 1) * PH_GLYPH_CELL) + 1.0f) withFont:plain];
		cell++;
	}
#pragma clang diagnostic pop
	for (int i = cell; i < PH_ATLAS_CELLS; i++) {
		_glyphAdvance[i] = 6.0f;
	}
	[white setFill];
	UIGraphicsPopContext();
	glGenTextures(1, &_glyphTexture);
	glBindTexture(GL_TEXTURE_2D, _glyphTexture);
	glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, (GLsizei)width, (GLsizei)height, 0, GL_RGBA, GL_UNSIGNED_BYTE, CGBitmapContextGetData(context));
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
	glBindTexture(GL_TEXTURE_2D, 0);
	CGContextRelease(context);
}

static void PHAppendTextQuad(vec2 origin, real width, real height, float u0, float v0, float u1, float v1, float r, float g, float b, float a) {
	if (_textVertexCount + 6 > PH_MAX_LABELS * PH_LABEL_GLYPHS * 6) {
		return;
	}
	vec2 p[4] = { vmake(origin.x, origin.y), vmake(origin.x, origin.y + height), vmake(origin.x + width, origin.y), vmake(origin.x + width, origin.y + height) };
	vec2 uv[4] = { vmake(u0, v1), vmake(u0, v0), vmake(u1, v1), vmake(u1, v0) };
	int order[6] = { 0, 1, 2, 2, 1, 3 };
	for (int k = 0; k < 6; k++) {
		int corner = order[k];
		GLVertex *vertex = &_textVertices[_textVertexCount++];
		vertex->x = p[corner].x;
		vertex->y = p[corner].y;
		vertex->u = uv[corner].x;
		vertex->v = uv[corner].y;
		vertex->r = r;
		vertex->g = g;
		vertex->b = b;
		vertex->a = a;
		vertex->kind = 0.0f;
		vertex->aa = 0.0f;
		vertex->thick = 0.0f;
	}
}

static BOOL PHReserve(int needed) {
	return _vertexCount + needed <= PH_GL_MAX_VERTICES;
}

static void PHAppendVertex(vec2 position, vec2 uv, real r, real g, real b, real alpha, int kind, real aa, real thick) {
	if (_vertexCount >= PH_GL_MAX_VERTICES) {
		return;
	}
	GLVertex *vertex = &_vertices[_vertexCount++];
	vertex->x = position.x;
	vertex->y = position.y;
	vertex->u = uv.x;
	vertex->v = uv.y;
	vertex->r = r;
	vertex->g = g;
	vertex->b = b;
	vertex->a = alpha;
	vertex->kind = (float)kind;
	vertex->aa = aa;
	vertex->thick = thick;
}

static void PHAddShape(vec2 center, real radius, real r, real g, real b, real alpha, int kind, real lineWidth) {
	if (radius <= 0.0f || !PHReserve(6)) {
		return;
	}
	real extent = radius + 2.0f;
	vec2 corner[4] = { vmake(-extent, -extent), vmake(extent, -extent), vmake(-extent, extent), vmake(extent, extent) };
	int order[6] = { 0, 1, 2, 2, 1, 3 };
	real aa = fminf(1.0f, 1.5f / radius);
	real thick = kind == 1 ? fminf(1.0f, lineWidth / radius) : 0.0f;
	for (int i = 0; i < 6; i++) {
		vec2 offset = corner[order[i]];
		PHAppendVertex(vadd(center, offset), vscale(offset, 1.0f / radius), r, g, b, alpha, kind, aa, thick);
	}
}

static void PHAddDisc(vec2 center, real radius, real r, real g, real b, real alpha) {
	PHAddShape(center, radius, r, g, b, alpha, 0, 0.0f);
}

static void PHAddRing(vec2 center, real radius, real width, real r, real g, real b, real alpha) {
	PHAddShape(center, radius, r, g, b, alpha, 1, width);
}

static void PHAddSegment(vec2 p0, vec2 p1, real width, real r, real g, real b, real alpha0, real alpha1, real uvx0, real uvx1, int kind) {
	vec2 delta = vsub(p1, p0);
	real length = vlen(delta);
	if (length < 0.001f || !PHReserve(6)) {
		return;
	}
	vec2 normal = vscale(vmake(-delta.y, delta.x), (width * 0.5f) / length);
	vec2 points[4] = { vadd(p0, normal), vsub(p0, normal), vadd(p1, normal), vsub(p1, normal) };
	vec2 uv[4] = { vmake(uvx0, 1.0f), vmake(uvx0, -1.0f), vmake(uvx1, 1.0f), vmake(uvx1, -1.0f) };
	real alpha[4] = { alpha0, alpha0, alpha1, alpha1 };
	int order[6] = { 0, 1, 2, 2, 1, 3 };
	real aa = fminf(1.0f, 1.5f / (width * 0.5f));
	for (int i = 0; i < 6; i++) {
		int index = order[i];
		PHAppendVertex(points[index], uv[index], r, g, b, alpha[index], kind, aa, 0.0f);
	}
}

static void PHAddDashedSegment(vec2 p0, vec2 p1, real width, real r, real g, real b, real alpha, real uvx) {
	PHAddSegment(p0, p1, width, r, g, b, alpha, alpha, uvx, uvx + vlen(vsub(p1, p0)), 3);
}

static void PHAddCross(vec2 center, real size, real width, real r, real g, real b, real alpha) {
	vec2 a = vmake(center.x - size, center.y - size);
	vec2 c = vmake(center.x + size, center.y + size);
	vec2 d = vmake(center.x - size, center.y + size);
	vec2 e = vmake(center.x + size, center.y - size);
	PHAddSegment(a, c, width, r, g, b, alpha, alpha, 0.0f, 0.0f, 2);
	PHAddSegment(d, e, width, r, g, b, alpha, alpha, 0.0f, 0.0f, 2);
}

static GLuint PHCompileShader(GLenum type, const char *source) {
	GLuint shader = glCreateShader(type);
	glShaderSource(shader, 1, &source, NULL);
	glCompileShader(shader);
	GLint compiled = 0;
	glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
	if (!compiled) {
		GLchar info[512];
		GLsizei length = 0;
		glGetShaderInfoLog(shader, sizeof(info), &length, info);
		NSLog(@"GL shader compile failed: %@", [NSString stringWithUTF8String:info]);
		glDeleteShader(shader);
		return 0;
	}
	return shader;
}

static void PHLogGLDiagnostics(void) {
	static BOOL logged = NO;
	if (logged) {
		return;
	}
	logged = YES;
	const char *renderer = (const char *)glGetString(GL_RENDERER);
	const char *version = (const char *)glGetString(GL_VERSION);
	const char *shading = (const char *)glGetString(GL_SHADING_LANGUAGE_VERSION);
	const char *extensions = (const char *)glGetString(GL_EXTENSIONS);
	NSLog(@"GL_RENDERER: %@", [NSString stringWithUTF8String:renderer ? renderer : ""]);
	NSLog(@"GL_VERSION: %@", [NSString stringWithUTF8String:version ? version : ""]);
	NSLog(@"GL_SHADING_LANGUAGE_VERSION: %@", [NSString stringWithUTF8String:shading ? shading : ""]);
	if (extensions) {
		size_t length = strlen(extensions);
		size_t offset = 0;
		while (offset < length) {
			size_t chunk = length - offset < 200 ? length - offset : 200;
			char buffer[201];
			memcpy(buffer, extensions + offset, chunk);
			buffer[chunk] = 0;
			NSLog(@"GL_EXTENSIONS: %@", [NSString stringWithUTF8String:buffer]);
			offset += chunk;
		}
	} else {
		NSLog(@"GL_EXTENSIONS: ");
	}
	GLint units = 0;
	GLint textureSize = 0;
	GLint attribs = 0;
	glGetIntegerv(GL_MAX_VERTEX_TEXTURE_IMAGE_UNITS, &units);
	glGetIntegerv(GL_MAX_TEXTURE_SIZE, &textureSize);
	glGetIntegerv(GL_MAX_VERTEX_ATTRIBS, &attribs);
	NSLog(@"GL_MAX_VERTEX_TEXTURE_IMAGE_UNITS: %d", (int)units);
	NSLog(@"GL_MAX_TEXTURE_SIZE: %d", (int)textureSize);
	NSLog(@"GL_MAX_VERTEX_ATTRIBS: %d", (int)attribs);
	static const GLenum shaderTypes[] = { GL_FRAGMENT_SHADER, GL_VERTEX_SHADER };
	static const GLenum precisions[] = { GL_HIGH_FLOAT, GL_MEDIUM_FLOAT };
	static const char *shaderNames[] = { "FRAGMENT", "VERTEX" };
	static const char *precisionNames[] = { "HIGH_FLOAT", "MEDIUM_FLOAT" };
	for (int s = 0; s < 2; s++) {
		for (int p = 0; p < 2; p++) {
			GLint range[2] = { 0, 0 };
			GLint precision = 0;
			glGetShaderPrecisionFormat(shaderTypes[s], precisions[p], range, &precision);
			NSLog(@"GL_PRECISION %@ %@: range %d %d precision %d", [NSString stringWithUTF8String:shaderNames[s]], [NSString stringWithUTF8String:precisionNames[p]], (int)range[0], (int)range[1], (int)precision);
		}
	}
	static const char *wanted[] = { "GL_OES_texture_float", "GL_OES_texture_half_float", "GL_EXT_color_buffer_half_float", "GL_OES_vertex_array_object", "GL_EXT_draw_instanced" };
	for (int i = 0; i < 5; i++) {
		BOOL present = extensions && strstr(extensions, wanted[i]) != NULL;
		NSLog(@"GL_EXT %@: %@", [NSString stringWithUTF8String:wanted[i]], present ? @"YES" : @"NO");
	}
	NSLog(@"activeProcessorCount: %lu", (unsigned long)[[NSProcessInfo processInfo] activeProcessorCount]);
}

@implementation PHSimView

- (instancetype)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
		self.context = context;
		self.drawableDepthFormat = GLKViewDrawableDepthFormatNone;
		self.drawableMultisample = GLKViewDrawableMultisampleNone;
		self.enableSetNeedsDisplay = NO;
		self.opaque = YES;
		self.clearsContextBeforeDrawing = NO;
		self.backgroundColor = [UIColor blackColor];
		_speed = 1.0f;
		_zoom = 1.0f;
		_labelMode = PHLabelModeSmall;
		_orbitDirection = -1;
		_predictSeconds = 4.0f;
		_renderDivider = 1;
		_gpuMs = -1.0f;
		_trailsVisible = YES;

		_reverseStrip = [[UIView alloc] initWithFrame:CGRectZero];
		_reverseStrip.backgroundColor = [UIColor colorWithRed:1.0f green:0.0f blue:0.0f alpha:0.6f];
		_reverseStrip.hidden = YES;
		_reverseLabel = [[UILabel alloc] initWithFrame:CGRectZero];
		_reverseLabel.text = NSLocalizedString(@"<< TIME REVERSED", nil);
		_reverseLabel.textColor = [UIColor whiteColor];
		_reverseLabel.font = [UIFont boldSystemFontOfSize:14.0f];
		_reverseLabel.backgroundColor = [UIColor clearColor];
		[_reverseStrip addSubview:_reverseLabel];
		[self addSubview:_reverseStrip];

		mach_timebase_info(&_timebase);
	}
	return self;
}

- (void)setReversed:(BOOL)reversed {
	_reversed = reversed;
	_reverseStrip.hidden = !reversed;
	[self resetTrails];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect bounds = self.bounds;
	_reverseStrip.frame = CGRectMake(0.0f, 0.0f, CGRectGetWidth(bounds), 24.0f);
	_reverseLabel.frame = CGRectMake(12.0f, 0.0f, CGRectGetWidth(bounds) - 24.0f, 24.0f);
}

- (BOOL)setupGL {
	if (![EAGLContext setCurrentContext:self.context]) {
		return NO;
	}
	GLuint vertexShader = PHCompileShader(GL_VERTEX_SHADER, PHVertexShader);
	GLuint fragmentShader = PHCompileShader(GL_FRAGMENT_SHADER, PHFragmentShader);
	if (!vertexShader || !fragmentShader) {
		if (vertexShader) {
			glDeleteShader(vertexShader);
		}
		if (fragmentShader) {
			glDeleteShader(fragmentShader);
		}
		return NO;
	}
	GLuint program = glCreateProgram();
	glAttachShader(program, vertexShader);
	glAttachShader(program, fragmentShader);
	glBindAttribLocation(program, 0, "a_pos");
	glBindAttribLocation(program, 1, "a_uv");
	glBindAttribLocation(program, 2, "a_color");
	glBindAttribLocation(program, 3, "a_params");
	glLinkProgram(program);
	GLint linked = 0;
	glGetProgramiv(program, GL_LINK_STATUS, &linked);
	if (!linked) {
		GLchar info[512];
		GLsizei length = 0;
		glGetProgramInfoLog(program, sizeof(info), &length, info);
		NSLog(@"GL program link failed: %@", [NSString stringWithUTF8String:info]);
		glDeleteProgram(program);
		glDeleteShader(vertexShader);
		glDeleteShader(fragmentShader);
		return NO;
	}
	glDeleteShader(vertexShader);
	glDeleteShader(fragmentShader);
	_program = program;
	_uHalf = glGetUniformLocation(program, "u_half");
	NSLog(@"GL error after program creation: %d", glGetError());
	GLuint trailVertexShader = PHCompileShader(GL_VERTEX_SHADER, PHTrailVertexShader);
	GLuint trailFragmentShader = PHCompileShader(GL_FRAGMENT_SHADER, PHTrailFragmentShader);
	if (!trailVertexShader || !trailFragmentShader) {
		if (trailVertexShader) {
			glDeleteShader(trailVertexShader);
		}
		if (trailFragmentShader) {
			glDeleteShader(trailFragmentShader);
		}
		return NO;
	}
	GLuint trailProgram = glCreateProgram();
	glAttachShader(trailProgram, trailVertexShader);
	glAttachShader(trailProgram, trailFragmentShader);
	glBindAttribLocation(trailProgram, 0, "a_pos");
	glBindAttribLocation(trailProgram, 1, "a_offset");
	glBindAttribLocation(trailProgram, 2, "a_side");
	glBindAttribLocation(trailProgram, 3, "a_birth");
	glBindAttribLocation(trailProgram, 4, "a_life");
	glBindAttribLocation(trailProgram, 5, "a_color");
	glLinkProgram(trailProgram);
	GLint trailLinked = 0;
	glGetProgramiv(trailProgram, GL_LINK_STATUS, &trailLinked);
	if (!trailLinked) {
		GLchar info[512];
		GLsizei length = 0;
		glGetProgramInfoLog(trailProgram, sizeof(info), &length, info);
		NSLog(@"GL trail program link failed: %@", [NSString stringWithUTF8String:info]);
		glDeleteProgram(trailProgram);
		glDeleteShader(trailVertexShader);
		glDeleteShader(trailFragmentShader);
		return NO;
	}
	glDeleteShader(trailVertexShader);
	glDeleteShader(trailFragmentShader);
	_trailProgram = trailProgram;
	_uTrailHalf = glGetUniformLocation(trailProgram, "u_half");
	_uTrailCam = glGetUniformLocation(trailProgram, "u_cam");
	_uTrailZoom = glGetUniformLocation(trailProgram, "u_zoom");
	_uTrailNow = glGetUniformLocation(trailProgram, "u_now");
	glGenBuffers(1, &_trailVBO);
	glBindBuffer(GL_ARRAY_BUFFER, _trailVBO);
	glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(PH_TRAIL_SEGMENTS * 6 * sizeof(TrailVertex)), NULL, GL_DYNAMIC_DRAW);
	glBindBuffer(GL_ARRAY_BUFFER, 0);
	NSLog(@"GL error after trail setup: %d", glGetError());
	GLfloat pointRange[2] = { 0.0f, 0.0f };
	glGetFloatv(GL_ALIASED_POINT_SIZE_RANGE, pointRange);
	NSLog(@"GL_ALIASED_POINT_SIZE_RANGE: %.1f %.1f", pointRange[0], pointRange[1]);
	_maxPoint = pointRange[1];
	_pointsEnabled = _maxPoint >= 16.0f;
	GLuint pointVertexShader = PHCompileShader(GL_VERTEX_SHADER, PHPointVertexShader);
	GLuint pointFragmentShader = PHCompileShader(GL_FRAGMENT_SHADER, PHPointFragmentShader);
	if (!pointVertexShader || !pointFragmentShader) {
		if (pointVertexShader) {
			glDeleteShader(pointVertexShader);
		}
		if (pointFragmentShader) {
			glDeleteShader(pointFragmentShader);
		}
		return NO;
	}
	GLuint pointProgram = glCreateProgram();
	glAttachShader(pointProgram, pointVertexShader);
	glAttachShader(pointProgram, pointFragmentShader);
	glBindAttribLocation(pointProgram, 0, "a_pos");
	glBindAttribLocation(pointProgram, 1, "a_radius");
	glBindAttribLocation(pointProgram, 2, "a_color");
	glLinkProgram(pointProgram);
	GLint pointLinked = 0;
	glGetProgramiv(pointProgram, GL_LINK_STATUS, &pointLinked);
	if (!pointLinked) {
		GLchar info[512];
		GLsizei length = 0;
		glGetProgramInfoLog(pointProgram, sizeof(info), &length, info);
		NSLog(@"GL point program link failed: %@", [NSString stringWithUTF8String:info]);
		glDeleteProgram(pointProgram);
		glDeleteShader(pointVertexShader);
		glDeleteShader(pointFragmentShader);
		return NO;
	}
	glDeleteShader(pointVertexShader);
	glDeleteShader(pointFragmentShader);
	_pointProgram = pointProgram;
	_uPointHalf = glGetUniformLocation(pointProgram, "u_half");
	_uPointCam = glGetUniformLocation(pointProgram, "u_cam");
	_uPointZoom = glGetUniformLocation(pointProgram, "u_zoom");
	_uPointMax = glGetUniformLocation(pointProgram, "u_maxPoint");
	glGenBuffers(1, &_bodyVBO);
	glBindBuffer(GL_ARRAY_BUFFER, _bodyVBO);
	glBufferData(GL_ARRAY_BUFFER, (GLsizeiptr)(MAX_BODIES * sizeof(Body)), NULL, GL_DYNAMIC_DRAW);
	glBindBuffer(GL_ARRAY_BUFFER, 0);
	NSLog(@"GL error after point setup: %d", glGetError());
	GLuint textVertexShader = PHCompileShader(GL_VERTEX_SHADER, PHTextVertexShader);
	GLuint textFragmentShader = PHCompileShader(GL_FRAGMENT_SHADER, PHTextFragmentShader);
	if (!textVertexShader || !textFragmentShader) {
		if (textVertexShader) {
			glDeleteShader(textVertexShader);
		}
		if (textFragmentShader) {
			glDeleteShader(textFragmentShader);
		}
		return NO;
	}
	GLuint textProgram = glCreateProgram();
	glAttachShader(textProgram, textVertexShader);
	glAttachShader(textProgram, textFragmentShader);
	glBindAttribLocation(textProgram, 0, "a_pos");
	glBindAttribLocation(textProgram, 1, "a_uv");
	glBindAttribLocation(textProgram, 2, "a_color");
	glLinkProgram(textProgram);
	GLint textLinked = 0;
	glGetProgramiv(textProgram, GL_LINK_STATUS, &textLinked);
	if (!textLinked) {
		GLchar info[512];
		GLsizei length = 0;
		glGetProgramInfoLog(textProgram, sizeof(info), &length, info);
		NSLog(@"GL text program link failed: %@", [NSString stringWithUTF8String:info]);
		glDeleteProgram(textProgram);
		glDeleteShader(textVertexShader);
		glDeleteShader(textFragmentShader);
		return NO;
	}
	glDeleteShader(textVertexShader);
	glDeleteShader(textFragmentShader);
	_textProgram = textProgram;
	_uTextHalf = glGetUniformLocation(textProgram, "u_half");
	_uTextTex = glGetUniformLocation(textProgram, "u_tex");
	PHBuildGlyphAtlas();
	NSLog(@"GL error after text setup: %d", glGetError());
	glEnable(GL_BLEND);
	glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
	glClearColor(0.02f, 0.02f, 0.04f, 1.0f);
	return YES;
}

- (void)didMoveToWindow {
	[super didMoveToWindow];
	if (self.window && !_displayLink) {
		_displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
		[_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
	}
}

- (void)willMoveToWindow:(UIWindow *)newWindow {
	if (!newWindow) {
		[_displayLink invalidate];
		_displayLink = nil;
	}
	[super willMoveToWindow:newWindow];
}

- (void)dealloc {
	[_displayLink invalidate];
}

- (vec2)viewPointForTouch:(UITouch *)touch {
	CGPoint point = [touch locationInView:self];
	return vmake((real)point.x - (real)self.bounds.size.width * 0.5f, (real)point.y - (real)self.bounds.size.height * 0.5f);
}

- (vec2)worldToView:(vec2)point {
	return vscale(vsub(point, _cameraCenter), self.zoom);
}

- (vec2)viewToWorld:(vec2)point {
	real zoom = self.zoom > 0.001f ? self.zoom : 1.0f;
	return vadd(vscale(point, 1.0f / zoom), _cameraCenter);
}

- (int)bodyIndexAtViewPoint:(vec2)point {
	if (!_world) {
		return -1;
	}
	for (int i = 0; i < _labelCount; i++) {
		if (_labelUids[i] != 0 && CGRectContainsPoint(_labelRects[i], CGPointMake(point.x + CGRectGetWidth(self.bounds) * 0.5f, point.y + CGRectGetHeight(self.bounds) * 0.5f))) {
			return [self indexForUid:_labelUids[i]];
		}
	}
	int best = -1;
	real bestScore = 0.0f;
	for (int i = 0; i < _world->count; i++) {
		vec2 d = vsub(point, [self worldToView:_world->b[i].pos]);
		real reach = _world->b[i].radius * self.zoom;
		if (reach < 6.0f) {
			reach = 6.0f;
		}
		reach += 12.0f;
		real distance2 = vdot(d, d);
		if (distance2 > reach * reach) {
			continue;
		}
		real score = distance2 / (reach * reach);
		if (best < 0 || score < bestScore) {
			bestScore = score;
			best = i;
		}
	}
	return best;
}

- (vec2)handleViewPosition {
	Body ghost = self.ghost;
	vec2 center = [self worldToView:ghost.pos];
	if (vlen(ghost.vel) * self.zoom < 4.0f) {
		return vadd(center, vmake(0.0f, -(MAX(ghost.radius * self.zoom, 1.5f) + 24.0f)));
	}
	return vsub(center, vscale(ghost.vel, self.zoom));
}

- (void)beginGhostAt:(vec2)point material:(int)material radius:(real)radius {
	Body ghost;
	memset(&ghost, 0, sizeof(Body));
	ghost.uid = -1;
	ghost.pos = point;
	ghost.vel = vzero();
	ghost.acc = vzero();
	ghost.radius = radius;
	ghost.material = material;
	ghost.mass = PHMaterialMass(material, radius);
	const PHMaterialInfo *info = PHMaterialGet(material);
	ghost.cr = info ? info->r : 1.0f;
	ghost.cg = info ? info->g : 1.0f;
	ghost.cb = info ? info->b : 1.0f;
	ghost.fixed = 0;
	ghost.alive = 1;
	self.ghost = ghost;
	self.ghostMaterial = material;
	self.ghostRadius = radius;
	_mode = PHSimModeEditNew;
	_predictCount = 0;
	_predictHit = 0;
	[_simDelegate simViewDidChangeMode:self];
}

- (void)discardGhost {
	_mode = PHSimModeIdle;
	_predictCount = 0;
	_predictHit = 0;
	_draggingHandle = NO;
	_draggingGhost = NO;
	[_simDelegate simViewDidChangeMode:self];
}

- (void)updateSelectedMaterial:(int)material radius:(real)radius {
	if (_mode != PHSimModeEditExisting || !_world) {
		return;
	}
	int index = world_index_of_uid(_world, self.selectedUid);
	if (index < 0) {
		return;
	}
	Body body = _world->b[index];
	body.material = material;
	body.radius = radius;
	body.mass = PHMaterialMass(material, radius);
	const PHMaterialInfo *info = PHMaterialGet(material);
	body.cr = info ? info->r : 1.0f;
	body.cg = info ? info->g : 1.0f;
	body.cb = info ? info->b : 1.0f;
	_world->b[index] = body;
}

- (void)restoreSelectedBody {
	if (!_world) {
		return;
	}
	int index = world_index_of_uid(_world, self.selectedUid);
	if (index < 0) {
		return;
	}
	Body original = self.selectedOriginal;
	_world->b[index].vel = original.vel;
	_world->b[index].fixed = original.fixed;
	_world->b[index].material = original.material;
	_world->b[index].radius = original.radius;
	_world->b[index].mass = original.mass;
	_world->b[index].cr = original.cr;
	_world->b[index].cg = original.cg;
	_world->b[index].cb = original.cb;
}

- (void)finishExisting {
	_mode = PHSimModeIdle;
	[_simDelegate simViewDidChangeMode:self];
}

- (void)updateGhostMaterial:(int)material radius:(real)radius {
	Body ghost = self.ghost;
	ghost.material = material;
	ghost.radius = radius;
	ghost.mass = PHMaterialMass(material, radius);
	const PHMaterialInfo *info = PHMaterialGet(material);
	ghost.cr = info ? info->r : 1.0f;
	ghost.cg = info ? info->g : 1.0f;
	ghost.cb = info ? info->b : 1.0f;
	self.ghost = ghost;
	self.ghostMaterial = material;
	self.ghostRadius = radius;
	[self invalidatePrediction];
}

- (void)invalidatePrediction {
	_predictCount = 0;
	_predictHit = 0;
	[self updatePrediction];
}

- (void)updatePrediction {
	if (_mode != PHSimModeEditNew) {
		_predictMs = 0.0f;
		return;
	}
	uint64_t now = mach_absolute_time();
	if ((_draggingGhost || _draggingHandle) && _lastPredictTime != 0 &&
	    PHMillisecondsBetween(_lastPredictTime, now, &_timebase) < 50.0) {
		return;
	}
	_lastPredictTime = now;
	uint64_t start = now;
	world_predict(_world, self.ghost, _predictPoints, &_predictCount, &_predictHit, self.predictSeconds);
	_predictMs = PHMillisecondsBetween(start, mach_absolute_time(), &_timebase);
	real dt = PHYS_DT;
	_predictSteps = (int)(self.predictSeconds / dt);
	if (_predictSteps > 600) {
		_predictSteps = 600;
	}
}

- (void)rebuildUidMap {
	memset(_uidKeys, 0, sizeof(_uidKeys));
	_uidMapReady = _world != nil;
	if (!_world) {
		return;
	}
	for (int i = 0; i < _world->count; i++) {
		int uid = _world->b[i].uid;
		unsigned int slot = ((unsigned int)uid * 2654435761u) & (PH_UID_MAP_SIZE - 1);
		while (_uidKeys[slot] != 0) {
			slot = (slot + 1) & (PH_UID_MAP_SIZE - 1);
		}
		_uidKeys[slot] = uid;
		_uidValues[slot] = i;
	}
}

- (int)indexForUid:(int)uid {
	if (uid <= 0 || !_world) {
		return -1;
	}
	if (_uidMapReady) {
		unsigned int slot = ((unsigned int)uid * 2654435761u) & (PH_UID_MAP_SIZE - 1);
		while (_uidKeys[slot] != 0) {
			if (_uidKeys[slot] == uid) {
				int index = _uidValues[slot];
				if (index >= 0 && index < _world->count && _world->b[index].uid == uid) {
					return index;
				}
				[self rebuildUidMap];
				return [self indexForUid:uid];
			}
			slot = (slot + 1) & (PH_UID_MAP_SIZE - 1);
		}
		return -1;
	}
	return world_index_of_uid(_world, uid);
}

- (BOOL)isViewPointVisible:(vec2)point {
	CGRect enlarged = CGRectInset(self.bounds, -50.0f, -50.0f);
	return CGRectContainsPoint(enlarged, CGPointMake(point.x + CGRectGetWidth(self.bounds) * 0.5f, point.y + CGRectGetHeight(self.bounds) * 0.5f));
}

- (int)currentCenterUid {
	if (!_world) {
		return 0;
	}
	if (_centerUid != 0 && [self indexForUid:_centerUid] >= 0) {
		return _centerUid;
	}
	Body ghost = self.ghost;
	int best = 0;
	real bestScore = -1.0f;
	for (int i = 0; i < _world->count; i++) {
		if (_world->b[i].uid == ghost.uid) {
			continue;
		}
		vec2 d = vsub(ghost.pos, _world->b[i].pos);
		real distance2 = vdot(d, d);
		if (distance2 < 1.0f) {
			distance2 = 1.0f;
		}
		real score = _world->b[i].mass / distance2;
		if (score > bestScore) {
			bestScore = score;
			best = _world->b[i].uid;
		}
	}
	return best;
}

- (void)updateCircularVelocity {
	if (_mode != PHSimModeEditNew || !_circular || !_world) {
		return;
	}
	int uid = [self currentCenterUid];
	int index = [self indexForUid:uid];
	if (index < 0) {
		return;
	}
	Body *center = &_world->b[index];
	Body ghost = self.ghost;
	vec2 d = vsub(ghost.pos, center->pos);
	real radius = vlen(d);
	if (radius < 1.0f) {
		radius = 1.0f;
	}
	real r2 = radius * radius;
	real soft2 = r2 + SOFTENING * SOFTENING;
	real speed = sqrtf(G_CONST * (center->mass + ghost.mass) * r2 / (soft2 * sqrtf(soft2)));
	vec2 tangent = vscale(vmake(-d.y, d.x), (real)_orbitDirection / radius);
	ghost.vel = vadd(center->vel, vscale(tangent, speed));
	self.ghost = ghost;
}

- (void)fitToBodies {
	if (!_world || _world->count == 0) {
		self.cameraUid = 0;
		self.cameraPoint = vzero();
		self.zoom = 1.0f;
		return;
	}
	int cameraIndex = -1;
	if (self.cameraUid != 0) {
		cameraIndex = world_index_of_uid(_world, self.cameraUid);
	}
	vec2 center = self.cameraPoint;
	real extent;
	if (cameraIndex >= 0) {
		center = _world->b[cameraIndex].pos;
		self.cameraPoint = center;
		real farthest = 0.0f;
		for (int i = 0; i < _world->count; i++) {
			real distance = vlen(vsub(_world->b[i].pos, center)) + _world->b[i].radius;
			if (distance > farthest) {
				farthest = distance;
			}
		}
		extent = 2.0f * farthest;
	} else {
		vec2 low = _world->b[0].pos;
		vec2 high = low;
		for (int i = 1; i < _world->count; i++) {
			vec2 p = _world->b[i].pos;
			if (p.x < low.x) low.x = p.x;
			if (p.y < low.y) low.y = p.y;
			if (p.x > high.x) high.x = p.x;
			if (p.y > high.y) high.y = p.y;
		}
		center = vscale(vadd(low, high), 0.5f);
		self.cameraUid = 0;
		self.cameraPoint = center;
		extent = high.x - low.x;
		if (high.y - low.y > extent) {
			extent = high.y - low.y;
		}
	}
	if (extent < 50.0f) {
		extent = 50.0f;
	}
	CGFloat viewSize = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
	real zoom = 0.9f * (real)viewSize / extent;
	if (zoom < 0.002f) zoom = 0.002f;
	if (zoom > 8.0f) zoom = 8.0f;
	self.zoom = zoom;
}

- (void)requestBeltAtWorldPoint:(vec2)point {
	vec2 center = vzero();
	vec2 velocity = vzero();
	real mass = 0.0f;
	if (_world && self.cameraUid != 0) {
		int index = world_index_of_uid(_world, self.cameraUid);
		if (index >= 0) {
			center = _world->b[index].pos;
			velocity = _world->b[index].vel;
			mass = _world->b[index].mass;
		}
	} else if (_world && _world->count > 0) {
		int best = 0;
		for (int i = 1; i < _world->count; i++) {
			if (_world->b[i].mass > _world->b[best].mass) {
				best = i;
			}
		}
		center = _world->b[best].pos;
		velocity = _world->b[best].vel;
		mass = _world->b[best].mass;
	}
	real radius = vlen(vsub(point, center));
	if (radius < 20.0f) {
		radius = 20.0f;
	}
	[_simDelegate simView:self didRequestBeltWithCenter:center velocity:velocity mass:mass radius:radius];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
	UITouch *touch = [touches anyObject];
	if (!touch) {
		return;
	}
	vec2 point = [self viewPointForTouch:touch];
	_touchStart = point;
	_touchMoved = NO;
	_draggingHandle = NO;
	_draggingGhost = NO;
	real zoom = self.zoom > 0.001f ? self.zoom : 1.0f;

	if (_mode == PHSimModeIdle) {
		if (self.beltPending) {
			self.beltPending = NO;
			[self requestBeltAtWorldPoint:[self viewToWorld:point]];
			return;
		}
		int index = [self bodyIndexAtViewPoint:point];
		if (index >= 0) {
			self.selectedUid = _world->b[index].uid;
			self.selectedOriginal = _world->b[index];
			self.ghostMaterial = _world->b[index].material;
			self.ghostRadius = _world->b[index].radius;
			_mode = PHSimModeEditExisting;
			[_simDelegate simViewDidChangeMode:self];
			return;
		}
		[self beginGhostAt:[self viewToWorld:point] material:self.ghostMaterial radius:self.ghostRadius];
		_draggingHandle = YES;
		return;
	}
	if (_mode == PHSimModeEditNew) {
		vec2 handle = [self handleViewPosition];
		vec2 ghostView = [self worldToView:self.ghost.pos];
		real ghostReach = MAX(self.ghost.radius * zoom, 1.5f) + 12.0f;
		if (!self.ghost.fixed && vlen(vsub(point, handle)) <= 26.0f) {
			_draggingHandle = YES;
			Body ghost = self.ghost;
			ghost.vel = vscale(vsub(ghostView, point), 1.0f / zoom);
			self.ghost = ghost;
		} else if (vlen(vsub(point, ghostView)) <= ghostReach) {
			_draggingGhost = YES;
			_touchOffset = vsub(self.ghost.pos, [self viewToWorld:point]);
		} else if (_circular) {
			int index = [self bodyIndexAtViewPoint:point];
			if (index >= 0 && _world->b[index].uid != self.ghost.uid) {
				_centerUid = _world->b[index].uid;
				[_simDelegate simViewDidChangeCenter:self];
			}
		}
	}
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
	UITouch *touch = [touches anyObject];
	if (!touch) {
		return;
	}
	vec2 point = [self viewPointForTouch:touch];
	if (vlen(vsub(point, _touchStart)) > 10.0f) {
		_touchMoved = YES;
	}
	if (_mode != PHSimModeEditNew) {
		return;
	}
	real zoom = self.zoom > 0.001f ? self.zoom : 1.0f;
	Body ghost = self.ghost;
	if (_draggingHandle) {
		ghost.vel = vscale(vsub([self worldToView:ghost.pos], point), 1.0f / zoom);
		if (_circular) {
			_circular = NO;
			[_simDelegate simViewDidChangeOrbit:self];
		}
	} else if (_draggingGhost) {
		ghost.pos = vadd([self viewToWorld:point], _touchOffset);
	}
	self.ghost = ghost;
	[self updateCircularVelocity];
	[self updatePrediction];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
	_draggingHandle = NO;
	_draggingGhost = NO;
	[self updatePrediction];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
	_draggingHandle = NO;
	_draggingGhost = NO;
}

- (void)rebuildTrailMap {
	memset(_trailKeys, 0, sizeof(_trailKeys));
	for (int i = 0; i < _trailCount; i++) {
		unsigned int slot = ((unsigned int)_trails[i].uid * 2654435761u) & (PH_UID_MAP_SIZE - 1);
		while (_trailKeys[slot] != 0) {
			slot = (slot + 1) & (PH_UID_MAP_SIZE - 1);
		}
		_trailKeys[slot] = _trails[i].uid;
		_trailValues[slot] = i;
	}
	_builtTrailVersion = _trailMapVersion;
}

- (Trail *)trailForUid:(int)uid create:(BOOL)create {
	if (_builtTrailVersion != _trailMapVersion) {
		[self rebuildTrailMap];
	}
	unsigned int slot = ((unsigned int)uid * 2654435761u) & (PH_UID_MAP_SIZE - 1);
	while (_trailKeys[slot] != 0) {
		if (_trailKeys[slot] == uid) {
			return &_trails[_trailValues[slot]];
		}
		slot = (slot + 1) & (PH_UID_MAP_SIZE - 1);
	}
	if (!create || _trailCount >= MAX_BODIES) {
		return NULL;
	}
	int index = _trailCount++;
	Trail *trail = &_trails[index];
	memset(trail, 0, sizeof(Trail));
	trail->uid = uid;
	_trailKeys[slot] = uid;
	_trailValues[slot] = index;
	return trail;
}

- (void)resetTrails {
	for (int i = 0; i < _trailCount; i++) {
		_trails[i].hasLast = NO;
	}
	_trailCount = 0;
	_frameCounter = 0;
	_trailCursor = 0;
	_trailValid = 0;
	_trailMapVersion++;
}

- (void)pruneTrails {
	int i = 0;
	int removed = 0;
	while (i < _trailCount) {
		if (!_world || [self indexForUid:_trails[i].uid] < 0) {
			_trailCount--;
			removed = 1;
			if (i != _trailCount) {
				_trails[i] = _trails[_trailCount];
			}
			continue;
		}
		i++;
	}
	if (removed) {
		_trailMapVersion++;
	}
}

- (void)recordTrails {
	if (self.paused || self.reversed) {
		return;
	}
	_frameCounter++;
	if (!_world) {
		return;
	}
	BOOL crowded = _world->count > 200;
	int stageCount = 0;
	for (int i = 0; i < _world->count; i++) {
		if (_world->b[i].fixed) {
			continue;
		}
		BOOL light = world_is_tracer(_world, i) || _world->b[i].radius < 2.0f;
		int budget;
		int cadence;
		if (crowded && light) {
			if (_frameCounter % 4 != 0) {
				continue;
			}
			budget = 12;
			cadence = 4;
		} else {
			if (_frameCounter % 2 != 0) {
				continue;
			}
			budget = PHTrailBudget();
			if (world_is_tracer(_world, i)) {
				budget = 24;
			}
			cadence = 2;
		}
		Trail *trail = [self trailForUid:_world->b[i].uid create:YES];
		if (!trail) {
			continue;
		}
		vec2 position = _world->b[i].pos;
		if (!trail->hasLast) {
			trail->last = position;
			trail->hasLast = YES;
			continue;
		}
		vec2 from = trail->last;
		vec2 delta = vsub(position, from);
		real distance = vlen(delta);
		if (distance < 0.5f) {
			continue;
		}
		trail->last = position;
		if (stageCount >= MAX_BODIES) {
			continue;
		}
		vec2 direction = vscale(delta, 1.0f / distance);
		vec2 normal = vmake(-direction.y, direction.x);
		vec2 corners[4] = { vadd(from, normal), vsub(from, normal), vadd(position, normal), vsub(position, normal) };
		int order[6] = { 0, 1, 2, 2, 1, 3 };
		float sides[4] = { 1.0f, -1.0f, 1.0f, -1.0f };
		GLubyte color[4];
		color[0] = (GLubyte)(_world->b[i].cr * 255.0f);
		color[1] = (GLubyte)(_world->b[i].cg * 255.0f);
		color[2] = (GLubyte)(_world->b[i].cb * 255.0f);
		color[3] = 255;
		for (int k = 0; k < 6; k++) {
			int corner = order[k];
			TrailVertex *vertex = &_trailStage[stageCount * 6 + k];
			vertex->x = corners[corner].x;
			vertex->y = corners[corner].y;
			vertex->ox = normal.x * sides[corner];
			vertex->oy = normal.y * sides[corner];
			vertex->side = sides[corner];
			vertex->birth = (float)_frameCounter - (corner < 2 ? (float)cadence : 0.0f);
			vertex->life = (float)(budget * cadence);
			memcpy(vertex->color, color, sizeof(vertex->color));
		}
		stageCount++;
	}
	if (!_programReady || stageCount == 0) {
		return;
	}
	[EAGLContext setCurrentContext:self.context];
	glBindBuffer(GL_ARRAY_BUFFER, _trailVBO);
	size_t bytesPerSegment = 6 * sizeof(TrailVertex);
	size_t capacity = (size_t)PH_TRAIL_SEGMENTS * bytesPerSegment;
	size_t first = (size_t)_trailCursor * bytesPerSegment;
	size_t bytes = (size_t)stageCount * bytesPerSegment;
	if (first + bytes <= capacity) {
		glBufferSubData(GL_ARRAY_BUFFER, (GLsizeiptr)first, (GLsizeiptr)bytes, _trailStage);
	} else {
		size_t split = capacity - first;
		glBufferSubData(GL_ARRAY_BUFFER, (GLsizeiptr)first, (GLsizeiptr)split, _trailStage);
		glBufferSubData(GL_ARRAY_BUFFER, 0, (GLsizeiptr)(bytes - split), (const void *)((const char *)_trailStage + split));
	}
	_uploadBytes += bytes;
	_trailCursor = (_trailCursor + stageCount) % PH_TRAIL_SEGMENTS;
	_trailValid = MIN(_trailValid + stageCount, PH_TRAIL_SEGMENTS);
	glBindBuffer(GL_ARRAY_BUFFER, 0);
}

- (void)appendBodies {
	if (!_world) {
		return;
	}
	for (int i = 0; i < _world->count; i++) {
		Body *body = &_world->b[i];
		const PHMaterialInfo *material = PHMaterialGet(body->material);
		if (!material) {
			continue;
		}
		real radius = body->radius * self.zoom;
		if (!_pointsEnabled || 2.0f * (radius + 2.0f) > fminf(_maxPoint, 16.0f) || body->fixed || material->whiteRing) {
			vec2 center = [self worldToView:body->pos];
			if (![self isViewPointVisible:center]) {
				continue;
			}
			if (radius < 1.5f) {
				radius = 1.5f;
			}
			PHAddDisc(center, radius, body->cr, body->cg, body->cb, 1.0f);
			if (body->fixed) {
				PHAddRing(center, radius + 4.0f, 2.0f, 1.0f, 1.0f, 1.0f, 0.3f);
			}
			if (material->whiteRing) {
				PHAddRing(center, radius, 1.5f, 1.0f, 1.0f, 1.0f, 1.0f);
			}
		}
	}
}

- (void)appendLabels {
	_textVertexCount = 0;
	int order[PH_MAX_LABELS];
	real masses[PH_MAX_LABELS];
	int count = 0;
	if (_labelMode == PHLabelModeOff || !_world) {
		for (int k = 0; k < PH_MAX_LABELS; k++) {
			_labelRects[k] = CGRectZero;
			_labelUids[k] = 0;
		}
		_labelCount = 0;
		return;
	}
	for (int i = 0; i < _world->count; i++) {
		Body *body = &_world->b[i];
		BOOL forced = body->uid == self.selectedUid || body->uid == self.cameraUid;
		if (_world->count > 100 && !forced && world_is_tracer(_world, i)) {
			continue;
		}
		BOOL small = body->radius * self.zoom < 4.0f;
		if (!small && !forced && _labelMode == PHLabelModeSmall) {
			continue;
		}
		if (![self isViewPointVisible:[self worldToView:body->pos]]) {
			continue;
		}
		int slot;
		if (count < PH_MAX_LABELS) {
			slot = count++;
		} else {
			if (body->mass <= masses[PH_MAX_LABELS - 1]) {
				continue;
			}
			slot = PH_MAX_LABELS - 1;
		}
		while (slot > 0 && masses[slot - 1] < body->mass) {
			masses[slot] = masses[slot - 1];
			order[slot] = order[slot - 1];
			slot--;
		}
		masses[slot] = body->mass;
		order[slot] = i;
	}
	_labelCount = count;
	CGRect bounds = CGRectMake(-CGRectGetWidth(self.bounds) * 0.5f, -CGRectGetHeight(self.bounds) * 0.5f, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
	CGRect placed[PH_MAX_LABELS];
	int placedCount = 0;
	real lengths[3] = { 18.0f, 36.0f, 54.0f };
	float atlasWidth = (float)(PH_ATLAS_COLS * PH_GLYPH_CELL);
	float atlasHeight = (float)(PH_ATLAS_ROWS * PH_GLYPH_CELL);

	for (int k = 0; k < count; k++) {
		Body *body = &_world->b[order[k]];
		const char *name = body->name[0] != 0 ? body->name : "Body";
		if (strncmp(_labelNames[k], name, 15) != 0) {
			memset(_labelNames[k], 0, sizeof(_labelNames[k]));
			strncpy(_labelNames[k], name, sizeof(_labelNames[k]) - 1);
			UIFont *font = [UIFont fontWithName:@"Menlo" size:10.0f];
			if (!font) {
				font = [UIFont systemFontOfSize:10.0f];
			}
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
			_labelWidths[k] = (float)[[NSString stringWithUTF8String:name] sizeWithFont:font].width;
#pragma clang diagnostic pop
		}
		CGFloat width = _labelWidths[k] + 6.0f;
		CGFloat height = 14.0f;
		vec2 center = [self worldToView:body->pos];
		PHAddRing(center, 5.0f, 1.2f, 1.0f, 1.0f, 1.0f, 0.6f);
		_labelRects[k] = CGRectZero;
		_labelUids[k] = 0;

		for (int li = 0; li < 3; li++) {
			real length = lengths[li];
			for (int option = 0; option < 4; option++) {
				real dirX = (option == 0 || option == 2) ? 1.0f : -1.0f;
				real dirY = (option == 0 || option == 1) ? -1.0f : 1.0f;
				vec2 start = vadd(center, vmake(dirX * 3.54f, dirY * 3.54f));
				vec2 end = vadd(start, vmake(dirX * length, dirY * length));
				vec2 shelf = vadd(end, vmake(dirX * 8.0f, 0.0f));
				CGRect rect = dirX > 0.0f
					? CGRectMake(shelf.x + 6.0f, shelf.y - height * 0.5f, width, height)
					: CGRectMake(shelf.x - 6.0f - width, shelf.y - height * 0.5f, width, height);
				if (!CGRectContainsRect(bounds, rect)) {
					continue;
				}
				int intersects = 0;
				for (int p = 0; p < placedCount; p++) {
					if (CGRectIntersectsRect(rect, placed[p])) {
						intersects = 1;
						break;
					}
				}
				if (intersects) {
					continue;
				}
				PHAddSegment(start, end, 1.0f, 1.0f, 1.0f, 1.0f, 0.7f, 0.7f, 0.0f, 0.0f, 2);
				PHAddSegment(end, shelf, 1.0f, 1.0f, 1.0f, 1.0f, 0.7f, 0.7f, 0.0f, 0.0f, 2);
				_labelRects[k] = rect;
				_labelUids[k] = body->uid;
				placed[placedCount++] = rect;
				const char *counter = name;
				int glyphCount = 0;
				while (*counter != 0) {
					PHNextUTF8(&counter);
					glyphCount++;
				}
				real advance = glyphCount > 0 ? _labelWidths[k] / (real)glyphCount : 6.0f;
				const char *cursor = name;
				real penX = rect.origin.x + 3.0f;
				real textY = rect.origin.y + 1.0f;
				while (*cursor != 0 && penX < rect.origin.x + rect.size.width - 2.0f) {
					unsigned int code = PHNextUTF8(&cursor);
					int glyph = PHGlyphIndexForCode(code);
					if (glyph < 0) {
						continue;
					}
					int column = glyph % PH_ATLAS_COLS;
					float u0 = (float)column / (float)PH_ATLAS_COLS + 1.0f / atlasWidth;
					float v0 = (float)(glyph / PH_ATLAS_COLS) / (float)PH_ATLAS_ROWS;
					float cellEnd = (float)(column + 1) / (float)PH_ATLAS_COLS;
					float u1 = u0 + advance / atlasWidth;
					if (u1 > cellEnd) {
						u1 = cellEnd;
					}
					float v1 = v0 + 14.0f / atlasHeight;
					PHAppendTextQuad(vmake(penX, textY), advance, 14.0f, u0, v0, u1, v1, 1.0f, 1.0f, 1.0f, 0.8f);
					penX += advance;
				}
				li = 3;
				break;
			}
		}
	}
	for (int k = count; k < PH_MAX_LABELS; k++) {
		_labelRects[k] = CGRectZero;
		_labelUids[k] = 0;
	}
}

- (void)appendPrediction {
	if (_mode != PHSimModeEditNew || self.ghost.fixed || _predictCount < 2) {
		return;
	}
	real distance = 0.0f;
	for (int i = 0; i < _predictCount - 1; i++) {
		vec2 p0 = [self worldToView:_predictPoints[i]];
		vec2 p1 = [self worldToView:_predictPoints[i + 1]];
		PHAddDashedSegment(p0, p1, 2.0f, 1.0f, 1.0f, 1.0f, 0.8f, distance);
		distance += vlen(vsub(p1, p0));
	}
	if (_predictHit) {
		PHAddCross([self worldToView:_predictPoints[_predictCount - 1]], 4.0f, 1.5f, 1.0f, 1.0f, 1.0f, 0.9f);
	}
}

- (void)appendVelocityLine {
	if (_mode != PHSimModeEditNew || self.ghost.fixed) {
		return;
	}
	PHAddDashedSegment([self worldToView:self.ghost.pos], [self handleViewPosition], 1.5f, 1.0f, 1.0f, 1.0f, 0.5f, 0.0f);
}

- (void)appendHalos {
	if (_mode == PHSimModeEditExisting) {
		int index = [self indexForUid:self.selectedUid];
		if (index >= 0) {
			Body *body = &_world->b[index];
			vec2 center = [self worldToView:body->pos];
			if ([self isViewPointVisible:center]) {
				real radius = MAX(body->radius * self.zoom, 1.5f);
				PHAddRing(center, radius + 8.0f, 1.5f, 1.0f, 1.0f, 1.0f, 0.9f);
			}
		}
		return;
	}
	if (_mode != PHSimModeEditNew) {
		return;
	}
	Body ghost = self.ghost;
	vec2 ghostView = [self worldToView:ghost.pos];
	if ([self isViewPointVisible:ghostView]) {
		PHAddRing(ghostView, MAX(ghost.radius * self.zoom, 1.5f) + 8.0f, 1.5f, 1.0f, 1.0f, 1.0f, 0.9f);
	}
	if (ghost.fixed) {
		return;
	}
	if (_circular) {
		int uid = [self currentCenterUid];
		int index = [self indexForUid:uid];
		if (index >= 0) {
			Body *center = &_world->b[index];
			vec2 centerView = [self worldToView:center->pos];
			if ([self isViewPointVisible:centerView]) {
				real radius = MAX(center->radius * self.zoom, 1.5f) + 10.0f;
				for (int i = 0; i < 16; i++) {
					real a0 = 2.0f * (real)M_PI * (real)i / 16.0f;
					real a1 = 2.0f * (real)M_PI * (real)(i + 6) / 160.0f;
					vec2 p0 = vadd(centerView, vmake(cosf(a0) * radius, sinf(a0) * radius));
					vec2 p1 = vadd(centerView, vmake(cosf(a1) * radius, sinf(a1) * radius));
					PHAddSegment(p0, p1, 2.0f, 1.0f, 0.55f, 0.1f, 0.9f, 0.9f, 0.0f, 0.0f, 2);
				}
			}
		}
	}
	vec2 handle = [self handleViewPosition];
	PHAddDisc(handle, 12.0f, 0.0f, 1.0f, 1.0f, 0.25f);
	PHAddRing(handle, 12.0f, 1.5f, 0.0f, 1.0f, 1.0f, 0.9f);
	if (vlen(ghost.vel) * self.zoom < 4.0f) {
		vec2 tip = vadd(handle, vmake(0.0f, -7.0f));
		PHAddSegment(vadd(tip, vmake(-4.0f, 5.0f)), tip, 1.5f, 0.0f, 1.0f, 1.0f, 0.9f, 0.9f, 0.0f, 0.0f, 2);
		PHAddSegment(vadd(tip, vmake(4.0f, 5.0f)), tip, 1.5f, 0.0f, 1.0f, 1.0f, 0.9f, 0.9f, 0.0f, 0.0f, 2);
	}
}

- (real)worldMs {
	return _lastPhysicsMs;
}

- (real)trailsRecordMs {
	return _trailsRecordMs;
}

- (real)trailsBuildMs {
	return _trailsBuildMs;
}

- (int)drawCount {
	return _drawCount;
}

- (real)labelsMs {
	return _labelsMs;
}

- (real)submitMs {
	return _submitMs;
}

- (real)gpuMs {
	return _gpuMs;
}

- (int)vertices {
	return _vertexCount;
}

- (real)uploadKb {
	return _uploadKb;
}

- (void)tick {
	uint64_t tickStart = mach_absolute_time();
	uint64_t now = tickStart;
	real elapsed = 0.0f;
	if (_lastTickTime != 0) {
		uint64_t nanoseconds = (now - _lastTickTime) * _timebase.numer / _timebase.denom;
		elapsed = (real)nanoseconds / 1000000000.0f;
		if (elapsed > 0.05f) {
			elapsed = 0.05f;
		}
	}
	_lastTickTime = now;

	int requestedSteps = (int)ceilf(elapsed * self.speed / PHYS_DT);
	if (requestedSteps > MAX_SUBSTEPS) requestedSteps = MAX_SUBSTEPS;
	[self rebuildUidMap];
	uint64_t physicsStart = mach_absolute_time();
	PHCurrentWorld = _world;
	_substeps = _world ? world_update_timed(_world, elapsed, self.speed, self.paused, self.reversed, MAX_SUBSTEPS, PH_PHYSICS_BUDGET_MS) : 0;
	_limited = _substeps < requestedSteps;
	_cameraCenter = self.cameraPoint;
	if (_world && self.cameraUid != 0) {
		int cameraIndex = [self indexForUid:self.cameraUid];
		if (cameraIndex >= 0) {
			_cameraCenter = _world->b[cameraIndex].pos;
		} else {
			self.cameraUid = 0;
			_cameraCenter = self.cameraPoint;
		}
	}
	real physicsMs = PHMillisecondsBetween(physicsStart, mach_absolute_time(), &_timebase);
	_lastPhysicsMs = physicsMs;
	[self updateCircularVelocity];
	_predictTick++;
	if (_mode == PHSimModeEditNew && _predictTick % 2 == 0) {
		[self updatePrediction];
	}
	uint64_t trailsStart = mach_absolute_time();
	[self pruneTrails];
	[self recordTrails];
	_trailsRecordMs = PHMillisecondsBetween(trailsStart, mach_absolute_time(), &_timebase);
	float physTickMs = PHMillisecondsBetween(tickStart, mach_absolute_time(), &_timebase);
	_physAvg += 0.1f * (physTickMs - _physAvg);
	_ticksSinceDraw++;
	if (self.paused || _mode != PHSimModeIdle || _ticksSinceDraw >= _renderDivider) {
		_ticksSinceDraw = 0;
		uint64_t drawStart = mach_absolute_time();
		[self display];
		float drawMs = PHMillisecondsBetween(drawStart, mach_absolute_time(), &_timebase);
		_drawAvg += 0.1f * (drawMs - _drawAvg);
	}
	if (++_decisionTicks >= 30) {
		_decisionTicks = 0;
		if (_renderDivider < 4 && _physAvg + _drawAvg / (float)_renderDivider > 15.0f) {
			_renderDivider++;
		} else if (_renderDivider > 1 && _physAvg + _drawAvg / (float)(_renderDivider - 1) < 12.5f) {
			_renderDivider--;
		}
	}
	_tickMs = PHMillisecondsBetween(tickStart, mach_absolute_time(), &_timebase);
	[_simDelegate simView:self didTickPhysicsMs:physicsMs renderMs:_renderMs revision:(_world ? _world->revision : 0)];
}

- (void)drawText {
	if (_textVertexCount == 0) {
		return;
	}
	glUseProgram(_textProgram);
	glUniform2f(_uTextHalf, (float)(self.bounds.size.width * 0.5f), (float)(self.bounds.size.height * 0.5f));
	glUniform1i(_uTextTex, 0);
	glActiveTexture(GL_TEXTURE0);
	glBindTexture(GL_TEXTURE_2D, _glyphTexture);
	GLvoid *base = (GLvoid *)_textVertices;
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, x)));
	glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, u)));
	glVertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, r)));
	glEnableVertexAttribArray(0);
	glEnableVertexAttribArray(1);
	glEnableVertexAttribArray(2);
	glDrawArrays(GL_TRIANGLES, 0, _textVertexCount);
	glDisableVertexAttribArray(0);
	glDisableVertexAttribArray(1);
	glDisableVertexAttribArray(2);
	glBindTexture(GL_TEXTURE_2D, 0);
}

- (void)drawRect:(CGRect)rect {
	uint64_t renderStart = mach_absolute_time();
	_drawCount++;
	[EAGLContext setCurrentContext:self.context];
	if (!_programReady) {
		_programReady = [self setupGL];
	}
	if (!_programReady) {
		_renderMs = PHMillisecondsBetween(renderStart, mach_absolute_time(), &_timebase);
		return;
	}
	PHLogGLDiagnostics();

	if (self.reversed) {
		glClearColor(0.08f, 0.02f, 0.02f, 1.0f);
	} else {
		glClearColor(0.02f, 0.02f, 0.04f, 1.0f);
	}
	glClear(GL_COLOR_BUFFER_BIT);
	_vertexCount = 0;
	uint64_t trailsStart = mach_absolute_time();
	if (_trailsVisible && _trailValid > 0) {
		glUseProgram(_trailProgram);
		glUniform2f(_uTrailHalf, (float)(self.bounds.size.width * 0.5f), (float)(self.bounds.size.height * 0.5f));
		glUniform2f(_uTrailCam, _cameraCenter.x, _cameraCenter.y);
		glUniform1f(_uTrailZoom, self.zoom);
		glUniform1f(_uTrailNow, (float)_frameCounter);
		glBindBuffer(GL_ARRAY_BUFFER, _trailVBO);
		glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, x));
		glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, ox));
		glVertexAttribPointer(2, 1, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, side));
		glVertexAttribPointer(3, 1, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, birth));
		glVertexAttribPointer(4, 1, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, life));
		glVertexAttribPointer(5, 4, GL_UNSIGNED_BYTE, GL_TRUE, (GLsizei)sizeof(TrailVertex), (GLvoid *)offsetof(TrailVertex, color));
		glEnableVertexAttribArray(0);
		glEnableVertexAttribArray(1);
		glEnableVertexAttribArray(2);
		glEnableVertexAttribArray(3);
		glEnableVertexAttribArray(4);
		glEnableVertexAttribArray(5);
		glDrawArrays(GL_TRIANGLES, 0, _trailValid * 6);
		glDisableVertexAttribArray(4);
		glDisableVertexAttribArray(5);
		glBindBuffer(GL_ARRAY_BUFFER, 0);
	}
	_trailsBuildMs = PHMillisecondsBetween(trailsStart, mach_absolute_time(), &_timebase);
	if (_pointsEnabled && _world && _world->count > 0) {
		glUseProgram(_pointProgram);
		glUniform2f(_uPointHalf, (float)(self.bounds.size.width * 0.5f), (float)(self.bounds.size.height * 0.5f));
		glUniform2f(_uPointCam, _cameraCenter.x, _cameraCenter.y);
		glUniform1f(_uPointZoom, self.zoom);
		glUniform1f(_uPointMax, _maxPoint);
		glBindBuffer(GL_ARRAY_BUFFER, _bodyVBO);
		glBufferSubData(GL_ARRAY_BUFFER, 0, (GLsizeiptr)(_world->count * sizeof(Body)), _world->b);
		_uploadBytes += (size_t)_world->count * sizeof(Body);
		glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(Body), (GLvoid *)offsetof(Body, pos));
		glVertexAttribPointer(1, 1, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(Body), (GLvoid *)offsetof(Body, radius));
		glVertexAttribPointer(2, 3, GL_FLOAT, GL_FALSE, (GLsizei)sizeof(Body), (GLvoid *)offsetof(Body, cr));
		glEnableVertexAttribArray(0);
		glEnableVertexAttribArray(1);
		glEnableVertexAttribArray(2);
		glDrawArrays(GL_POINTS, 0, _world->count);
		glDisableVertexAttribArray(0);
		glDisableVertexAttribArray(1);
		glDisableVertexAttribArray(2);
		glBindBuffer(GL_ARRAY_BUFFER, 0);
	}
	[self appendPrediction];
	[self appendVelocityLine];
	[self appendBodies];
	[self appendHalos];
	uint64_t labelsStart = mach_absolute_time();
	[self appendLabels];
	_labelsMs = PHMillisecondsBetween(labelsStart, mach_absolute_time(), &_timebase);

	glUseProgram(_program);
	glUniform2f(_uHalf, (float)(self.bounds.size.width * 0.5f), (float)(self.bounds.size.height * 0.5f));
	GLvoid *base = (GLvoid *)_vertices;
	glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, x)));
	glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, u)));
	glVertexAttribPointer(2, 4, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, r)));
	glVertexAttribPointer(3, 3, GL_FLOAT, GL_FALSE, sizeof(GLVertex), (GLvoid *)((char *)base + offsetof(GLVertex, kind)));
	glEnableVertexAttribArray(0);
	glEnableVertexAttribArray(1);
	glEnableVertexAttribArray(2);
	glEnableVertexAttribArray(3);
	glDrawArrays(GL_TRIANGLES, 0, _vertexCount);
	[self drawText];
	_uploadKb = (float)(_uploadBytes + (size_t)_vertexCount * sizeof(GLVertex)) / 1024.0f;
	_uploadBytes = 0;
	_drawFrameCounter++;
	uint64_t submitEnd = mach_absolute_time();
	if (_hudVisible && _drawFrameCounter % 30 == 0) {
		glFinish();
		_gpuMs = PHMillisecondsBetween(renderStart, mach_absolute_time(), &_timebase);
	}
	_submitMs = PHMillisecondsBetween(renderStart, submitEnd, &_timebase);
	_renderMs = PHMillisecondsBetween(renderStart, mach_absolute_time(), &_timebase);
}

@end
