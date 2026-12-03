#import "PHIcons.h"

static CGPoint PHPoint(CGFloat size, CGFloat x, CGFloat y) {
	return CGPointMake(size * x, size * y);
}

static UIImage *PHIconDraw(CGFloat size, UIColor *color, void (^draw)(CGFloat size)) {
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0.0f);
	draw(size);
	UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return image;
}

static void PHStroke(UIBezierPath *path, UIColor *color) {
	path.lineWidth = 2.0f;
	[color setStroke];
	[path stroke];
}

UIImage *PHIconCheck(CGFloat size, UIColor *color) {
	return PHIconDraw(size, color, ^(CGFloat s) {
		UIBezierPath *path = [UIBezierPath bezierPath];
		[path moveToPoint:PHPoint(s, 0.18f, 0.52f)];
		[path addLineToPoint:PHPoint(s, 0.44f, 0.78f)];
		[path addLineToPoint:PHPoint(s, 0.84f, 0.22f)];
		PHStroke(path, color);
	});
}

UIImage *PHIconCross(CGFloat size, UIColor *color) {
	return PHIconDraw(size, color, ^(CGFloat s) {
		UIBezierPath *path = [UIBezierPath bezierPath];
		[path moveToPoint:PHPoint(s, 0.24f, 0.24f)];
		[path addLineToPoint:PHPoint(s, 0.76f, 0.76f)];
		[path moveToPoint:PHPoint(s, 0.76f, 0.24f)];
		[path addLineToPoint:PHPoint(s, 0.24f, 0.76f)];
		PHStroke(path, color);
	});
}
