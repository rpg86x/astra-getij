#import "Donation.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const supportURL = @"https://urbantechmonk.gumroad.com/coffee";

@implementation KZDonationButton {
    BOOL _sheet;
}
- (instancetype)initForSheet:(BOOL)sheet {
    if ((self = [super initWithFrame:NSZeroRect])) {
        _sheet = sheet;
        self.target = self;
        self.action = @selector(donate:);
        self.bordered = NO;
        self.wantsLayer = YES;
        self.layer.backgroundColor = [NSColor colorWithSRGBRed:.05 green:.235 blue:.29 alpha:1].CGColor;
        self.layer.borderColor = [NSColor colorWithSRGBRed:.53 green:.93 blue:.87 alpha:.56].CGColor;
        self.layer.borderWidth = 1;
        self.contentTintColor = [NSColor colorWithSRGBRed:.81 green:1 blue:.97 alpha:1];
        self.toolTip = supportURL;
        if (sheet) {
            self.keyEquivalent = @"d";
            self.keyEquivalentModifierMask = 0;
        }
    }
    return self;
}
- (void)configureDutch:(BOOL)dutch frame:(NSRect)frame {
    self.frame = NSIntegralRect(frame);
    self.layer.cornerRadius = NSHeight(self.bounds) / 2;
    self.font = [NSFont systemFontOfSize:MIN(17, MIN(NSHeight(frame)*.39, NSWidth(frame)*.049))
                                 weight:NSFontWeightMedium];
    self.title = dutch ? @"D    ·    Vrijwillig doneren via Gumroad   ↗"
                       : @"D    ·    Optional donation on Gumroad   ↗";
    [self setAccessibilityLabel:dutch ? @"Vrijwillig doneren via Gumroad, toets D" :
                                        @"Optional donation on Gumroad, press D"];
}
- (void)donate:(id)sender {
    // A user action inside the open panel is the only path to the browser.
    if (sender != self || !self.window.isVisible || self.isHiddenOrHasHiddenAncestor) return;
    if (_sheet && !self.window.sheetParent && NSApp.modalWindow != self.window) return;
    if (![NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:supportURL]]) NSBeep();
}
@end
