#import "Scene.h"
#import "Donation.h"
#import "Overlay.h"

@interface KZWindow:NSWindow
@end
@implementation KZWindow
- (BOOL)canBecomeKeyWindow{return YES;}
- (BOOL)canBecomeMainWindow{return YES;}
@end

@interface KZPlayer:NSObject<NSApplicationDelegate>
@property(strong) KZWindow *window;
@property(strong) KZScene *scene;
@property(strong) id monitor;
@property(strong) NSButton *help;
@property(strong) KZDonationButton *support;
@property(strong) NSTimer *timer;
@end

@implementation KZPlayer
- (void)hint:(double)t {
    [self.timer invalidate];
    self.help.hidden=self.scene.info;
    if (self.scene.info) return;
    self.help.title=self.scene.dutch?@"  I   Info     ·     T   English  ":@"  I   Info     ·     T   Nederlands  ";
    self.help.alphaValue=1;
    __weak KZPlayer *weak=self;
    self.timer=[NSTimer scheduledTimerWithTimeInterval:t repeats:NO block:^(NSTimer *timer) {
        KZPlayer *p=weak;
        if (!p || p.timer!=timer || p.scene.info) return;
        if (NSPointInRect(p.window.mouseLocationOutsideOfEventStream,p.help.frame)) { [p hint:1];return; }
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c){
            c.duration=.4; p.help.animator.alphaValue=0;
        } completionHandler:^{if (p.timer==timer) p.help.hidden=YES;}];
        [NSCursor setHiddenUntilMouseMoves:YES];
    }];
}
- (void)placeSupport {
    self.support.hidden=!self.scene.info;
    if (!self.support.hidden) {
        [self.support configureDutch:self.scene.dutch frame:KZDonationFrame(self.window.contentView.bounds.size)];
    }
}
- (void)showInfo:(id)sender {
    [self.scene toggleInfo];
    [self placeSupport];
    [self hint:2.5];
    [NSCursor setHiddenUntilMouseMoves:!self.scene.info];
}
- (NSEvent *)handle:(NSEvent *)e {
    if (e.type==NSEventTypeMouseMoved){[self hint:3];return e;}
    BOOL key=e.type==NSEventTypeKeyDown;
    NSString *s=key?e.charactersIgnoringModifiers.lowercaseString:nil;
    if(key && e.isARepeat) return nil;
    if (self.scene.info && !self.support.hidden) {
        if ([s isEqual:@"d"] && !(e.modifierFlags & (NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption))) {
            [self.support performClick:nil];
            return nil;
        }
        if (e.type==NSEventTypeLeftMouseDown && NSPointInRect(e.locationInWindow,self.support.frame))
            return e;
    }
    if ([s isEqual:@"t"] || [s isEqual:@"l"]) {
        [self.scene toggleLanguage]; [self placeSupport]; [self hint:3];return nil;
    }
    if ([s isEqual:@"r"]){[self.scene refresh];return nil;}
    if ([s isEqual:@"i"] || e.type==NSEventTypeRightMouseDown ||
        (self.scene.info && (!key || e.keyCode==53 || e.keyCode==36))) {
        [self showInfo:nil];return nil;
    }
    if (!key && !self.help.hidden && NSPointInRect(e.locationInWindow,self.help.frame)) {
        if (e.locationInWindow.x>NSMidX(self.help.frame)) { [self.scene toggleLanguage];[self hint:3];return nil; }
        return e;
    }
    if(!key || e.keyCode==53 || e.keyCode==49 || ((e.modifierFlags & NSEventModifierFlagCommand) && [s isEqual:@"q"])) {
        dispatch_async(dispatch_get_main_queue(),^{[NSApp terminate:nil];}); return nil;
    }
    return e;
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSScreen *screen=NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    if(!screen){[NSApp terminate:nil];return;}
    self.window=[[KZWindow alloc] initWithContentRect:screen.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    self.window.backgroundColor=NSColor.blackColor;
    self.window.opaque=YES;self.window.hasShadow=NO;self.window.releasedWhenClosed=NO;
    self.window.collectionBehavior=NSWindowCollectionBehaviorMoveToActiveSpace|NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.window.title=@"Astra Getij";
    self.window.animationBehavior=NSWindowAnimationBehaviorNone;
    self.window.acceptsMouseMovedEvents=YES;
    self.window.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSView *root=self.window.contentView;
    root.wantsLayer=YES;
    self.scene=[[KZScene alloc] initWithFrame:root.bounds defaults:NSUserDefaults.standardUserDefaults];
    [root addSubview:self.scene];
    self.help=[NSButton buttonWithTitle:@"Info" target:self action:@selector(showInfo:)];
    self.help.frame=NSMakeRect(NSMidX(root.bounds)-98,NSHeight(root.bounds)*.424-16,196,32);
    self.help.autoresizingMask=NSViewMinXMargin|NSViewMaxXMargin|NSViewMinYMargin|NSViewMaxYMargin;
    self.help.wantsLayer=YES;
    self.help.bordered=NO;
    self.help.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    self.help.contentTintColor=NSColor.whiteColor;
    self.help.layer.cornerRadius=16;
    self.help.layer.backgroundColor=[NSColor colorWithSRGBRed:.04 green:.17 blue:.235 alpha:.97].CGColor;
    self.help.layer.borderColor=[NSColor colorWithCalibratedWhite:.93 alpha:.28].CGColor;
    self.help.layer.borderWidth=.7;
    [root addSubview:self.help];
    self.support=[[KZDonationButton alloc] initForSheet:NO];
    self.support.hidden=YES;
    [root addSubview:self.support];
    [NSApp setPresentationOptions:NSApplicationPresentationHideDock | NSApplicationPresentationHideMenuBar];
    [NSApp activateIgnoringOtherApps:YES];
    [self.window setFrame:screen.frame display:NO];
    [self.window makeKeyAndOrderFront:nil];
    [NSCursor setHiddenUntilMouseMoves:YES];
    [self.scene start];
    [self hint:6];
    __weak KZPlayer *weak=self;
    self.monitor=[NSEvent addLocalMonitorForEventsMatchingMask:(NSEventMaskKeyDown|NSEventMaskMouseMoved|
       NSEventMaskLeftMouseDown|NSEventMaskRightMouseDown|NSEventMaskOtherMouseDown)
       handler:^NSEvent *(NSEvent *e){return [weak handle:e];}];
}
- (void)applicationDidChangeScreenParameters:(NSNotification *)n {
    NSScreen *screen=self.window.screen ?: NSScreen.mainScreen;
    if(screen) [self.window setFrame:screen.frame display:YES];
    [self placeSupport];
}
- (void)applicationDidResignActive:(NSNotification *)n {
    if(self.window.isVisible) [NSApp terminate:nil];
}
- (void)applicationWillTerminate:(NSNotification *)n {
    [self.timer invalidate]; [self.scene stop];
    if (self.monitor) [NSEvent removeMonitor:self.monitor];
    [NSCursor setHiddenUntilMouseMoves:NO];
    [NSApp setPresentationOptions:NSApplicationPresentationDefault];
}
@end

int main(int argc,const char *argv[]) {
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        if(argc==2 && !strcmp(argv[1],"--check")) {
            [app setActivationPolicy:NSApplicationActivationPolicyProhibited];
            KZScene *v=[[KZScene alloc] initWithFrame:NSMakeRect(0,0,1200,750) defaults:nil];
            NSWindow *test=[[NSWindow alloc] initWithContentRect:v.bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
            test.contentView.wantsLayer=YES;
            [test.contentView addSubview:v];
            [v start];
            NSDate *end=[NSDate dateWithTimeIntervalSinceNow:20];
            while (v.busy && end.timeIntervalSinceNow>0) @autoreleasepool{
                [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.06]];
            }
            [test.contentView layoutSubtreeIfNeeded];
            [test.contentView displayIfNeeded];
            [v stop];
            if(v.layer.sublayers.count!=2 || v.layer.sublayers.firstObject.sublayers.count<4 || !v.layer.sublayers.lastObject.contents) return 3;
            printf("direction %ld, %.0f cm NAP, %lu forecasts, %lu weather values\n",(long)v.report.flow,v.report.height,(unsigned long)v.report.prediction.count,(unsigned long)v.report.weather.count);
            return v.report.flow && v.report.weather.count?0:1;
        }
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) KZPlayer *delegate=[KZPlayer new];
        app.delegate=delegate;[app run];
    }
    return 0;
}
