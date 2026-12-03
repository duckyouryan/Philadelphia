#import <UIKit/UIKit.h>

@interface PHDropdown : UIView

@property (nonatomic, copy) void (^selection)(NSInteger index);

- (instancetype)initWithAnchor:(UIButton *)anchor items:(NSArray *)items inView:(UIView *)container;
- (void)close;

@end
