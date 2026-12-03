#import "PHDropdown.h"

@interface PHDropdown () {
	CGRect _listRect;
}
@end

@implementation PHDropdown

- (instancetype)initWithAnchor:(UIButton *)anchor items:(NSArray *)items inView:(UIView *)container {
	CGRect anchorRect = [anchor convertRect:anchor.bounds toView:container];
	CGFloat width = CGRectGetWidth(anchorRect) < 160.0f ? 160.0f : CGRectGetWidth(anchorRect);
	CGFloat rowHeight = 44.0f;
	CGFloat fullHeight = rowHeight * (CGFloat)[items count];
	CGFloat maxHeight = CGRectGetHeight(container.bounds) - 120.0f;
	if (maxHeight < rowHeight) {
		maxHeight = rowHeight;
	}
	CGFloat height = fullHeight < maxHeight ? fullHeight : maxHeight;
	CGFloat x = CGRectGetMinX(anchorRect);
	CGFloat y = CGRectGetMinY(anchorRect) - height;
	if (y < 0.0f) {
		y = 0.0f;
	}
	if (x + width > CGRectGetWidth(container.bounds)) {
		x = CGRectGetWidth(container.bounds) - width;
	}
	if (x < 0.0f) {
		x = 0.0f;
	}
	self = [super initWithFrame:container.bounds];
	if (self) {
		self.backgroundColor = [UIColor clearColor];
		_listRect = CGRectMake(x, y, width, height);
		UIScrollView *list = [[UIScrollView alloc] initWithFrame:_listRect];
		list.contentSize = CGSizeMake(width, fullHeight);
		list.backgroundColor = [UIColor colorWithRed:0.12f green:0.12f blue:0.15f alpha:1.0f];
		list.layer.cornerRadius = 4.0f;
		list.clipsToBounds = YES;
		for (NSInteger i = 0; i < [items count]; i++) {
			UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
			row.frame = CGRectMake(0.0f, rowHeight * (CGFloat)i, width, rowHeight);
			row.tag = i;
			[row setTitle:[items objectAtIndex:i] forState:UIControlStateNormal];
			[row setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
			row.titleLabel.font = [UIFont systemFontOfSize:14.0f];
			row.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
			row.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 12.0f, 0.0f, 0.0f);
			[row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
			[list addSubview:row];
		}
		[self addSubview:list];
		[container addSubview:self];
	}
	return self;
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
	UITouch *touch = [touches anyObject];
	CGPoint point = [touch locationInView:self];
	if (!CGRectContainsPoint(_listRect, point)) {
		[self close];
	}
}

- (void)rowTapped:(UIButton *)button {
	void (^selected)(NSInteger) = self.selection;
	NSInteger index = button.tag;
	[self close];
	if (selected) {
		selected(index);
	}
}

- (void)close {
	[self removeFromSuperview];
}

@end
