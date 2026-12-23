#import <ScreenSaver/ScreenSaver.h>
#import "Scene.h"
#import "Donation.h"

@interface KZScreenSaver:ScreenSaverView
@end
@implementation KZScreenSaver {
    KZScene *_scene;
    NSPanel *_sheet;
    NSUserDefaults *_defaults;
    KZDonationButton *_support;
    NSTextField *_label;
}
- (instancetype)initWithFrame:(NSRect)rect isPreview:(BOOL)preview {
    if ((self=[super initWithFrame:rect isPreview:preview])) {
        self.animationTimeInterval=1.;
        _defaults=[ScreenSaverDefaults defaultsForModuleWithName:[NSBundle bundleForClass:self.class].bundleIdentifier];
        _scene=[[KZScene alloc] initWithFrame:self.bounds defaults:_defaults];
        [self addSubview:_scene];
    }
    return self;
}
- (void)startAnimation { [super startAnimation];[_scene start]; }
- (void)stopAnimation { [_scene stop];[super stopAnimation]; }
- (void)animateOneFrame {}
- (BOOL)hasConfigureSheet {return YES;}
- (NSWindow *)configureSheet {
    if (_sheet) return _sheet;
    _sheet=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,410,227) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    _sheet.title=@"Astra Getij";
    _sheet.releasedWhenClosed=NO;
    _label=[NSTextField labelWithString:@""];
    _label.frame=NSMakeRect(25,179,365,22);
    _label.font=[NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    [_sheet.contentView addSubview:_label];
    NSSegmentedControl *lang=[NSSegmentedControl segmentedControlWithLabels:@[@"Nederlands",@"English"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(change:)];
    lang.frame=NSMakeRect(21,134,368,32);lang.segmentDistribution=NSSegmentDistributionFillEqually;
    lang.selectedSegment=_scene.dutch?0:1;
    [_sheet.contentView addSubview:lang];
    _support=[[KZDonationButton alloc] initForSheet:YES];
    [_sheet.contentView addSubview:_support];
    [self localize];
    NSButton *ok=[NSButton buttonWithTitle:@"OK" target:self action:@selector(done:)];
    ok.frame=NSMakeRect(297,16,94,34);ok.keyEquivalent=@"\r";
    [_sheet.contentView addSubview:ok];
    return _sheet;
}
- (void)localize {
    _label.stringValue = _scene.dutch ? @"Kijkduin  ·  Getij in Scheveningen" : @"Kijkduin  ·  Tides at Scheveningen";
    [_support configureDutch:_scene.dutch frame:NSMakeRect(24,71,362,38)];
}
- (void)change:(NSSegmentedControl *)sender {
    if ((sender.selectedSegment==0)!=_scene.dutch)[_scene toggleLanguage];
    [self localize];
    [_defaults synchronize];
}
- (void)done:(id)sender {
    if (_sheet.sheetParent) [_sheet.sheetParent endSheet:_sheet];else [_sheet orderOut:nil];
}
@end
