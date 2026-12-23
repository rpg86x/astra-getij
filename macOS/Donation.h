#import <Cocoa/Cocoa.h>

/// Shown only inside the player's information panel or a screen saver options sheet.
@interface KZDonationButton : NSButton
- (instancetype)initForSheet:(BOOL)sheet;
- (void)configureDutch:(BOOL)dutch frame:(NSRect)frame;
- (void)donate:(id)sender;
@end
