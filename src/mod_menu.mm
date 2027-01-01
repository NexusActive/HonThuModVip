// gamerac_mod/src/mod_menu.mm — Floating UIKit Mod Menu (Gameplay, Auto-Play, Anti-Ban)
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "mod_menu.h"
#include "game_mods.h"
#include "offsets.h"

@interface GMOverlayWindow : UIWindow
@end
@implementation GMOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || hit == self.rootViewController.view) return nil;
    return hit;
}
@end

@interface GMMenuController : UIViewController
@property (nonatomic, strong) UIButton *fabButton;
@property (nonatomic, strong) UIView *targetMarker;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UISegmentedControl *tabControl;
@property (nonatomic, strong) UIView *gameplayTab;
@property (nonatomic, strong) UIView *autoplayTab;
@property (nonatomic, strong) UIView *antibanTab;
@property (nonatomic, strong) UILabel *speedLabel;
@property (nonatomic, strong) UILabel *fovLabel;
@property (nonatomic, strong) UILabel *tapIntervalLabel;
@property (nonatomic, strong) UILabel *tapCountLabel;
@property (nonatomic, strong) UILabel *blockedCountLabel;
@property (nonatomic, strong) NSTimer *tickTimer;
@property (nonatomic, assign) NSTimeInterval lastTapTime;
@end

@implementation GMMenuController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    CGSize scr = UIScreen.mainScreen.bounds.size;
    if (g_mod_cfg.autotap_x <= 0.0f) {
        g_mod_cfg.autotap_x = (float)(scr.width * 0.5);
        g_mod_cfg.autotap_y = (float)(scr.height * 0.78);
    }

    // Floating toggle button ("GM")
    self.fabButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.fabButton.frame = CGRectMake(20, 120, 50, 50);
    self.fabButton.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.90];
    self.fabButton.layer.cornerRadius = 25;
    self.fabButton.layer.borderWidth = 1.8;
    self.fabButton.layer.borderColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0].CGColor;
    [self.fabButton setTitle:@"GM" forState:UIControlStateNormal];
    self.fabButton.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.fabButton setTitleColor:[UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0] forState:UIControlStateNormal];
    [self.fabButton addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFabPan:)];
    [self.fabButton addGestureRecognizer:pan];
    [self.view addSubview:self.fabButton];

    // Draggable Auto-Tap target crosshair
    self.targetMarker = [[UIView alloc] initWithFrame:CGRectMake(g_mod_cfg.autotap_x - 20, g_mod_cfg.autotap_y - 20, 40, 40)];
    self.targetMarker.backgroundColor = [UIColor colorWithRed:0.96 green:0.25 blue:0.37 alpha:0.28];
    self.targetMarker.layer.cornerRadius = 20;
    self.targetMarker.layer.borderWidth = 2.0;
    self.targetMarker.layer.borderColor = [UIColor colorWithRed:0.96 green:0.25 blue:0.37 alpha:0.95].CGColor;
    UILabel *cross = [[UILabel alloc] initWithFrame:self.targetMarker.bounds];
    cross.text = @"🎯";
    cross.textAlignment = NSTextAlignmentCenter;
    cross.font = [UIFont systemFontOfSize:18];
    [self.targetMarker addSubview:cross];
    UIPanGestureRecognizer *markerPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleMarkerPan:)];
    [self.targetMarker addGestureRecognizer:markerPan];
    self.targetMarker.hidden = !g_mod_cfg.autotap_show_marker;
    [self.view addSubview:self.targetMarker];

    [self buildPanel];
    self.panelView.hidden = YES;

    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.10 target:self selector:@selector(onTick) userInfo:nil repeats:YES];
}

- (void)buildPanel {
    CGSize scr = UIScreen.mainScreen.bounds.size;
    CGFloat w = 320, h = 400;
    self.panelView = [[UIView alloc] initWithFrame:CGRectMake((scr.width - w) * 0.5, (scr.height - h) * 0.5, w, h)];
    self.panelView.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.95];
    self.panelView.layer.cornerRadius = 14;
    self.panelView.layer.borderWidth = 1.2;
    self.panelView.layer.borderColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:0.6].CGColor;

    UIPanGestureRecognizer *panelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanelPan:)];
    [self.panelView addGestureRecognizer:panelPan];
    [self.view addSubview:self.panelView];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, w - 60, 26)];
    title.text = @"Clash of Critters • Mod Menu";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:14];
    [self.panelView addSubview:title];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(w - 40, 8, 30, 30);
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panelView addSubview:closeBtn];

    self.tabControl = [[UISegmentedControl alloc] initWithItems:@[@"Gameplay", @"Auto-Play", @"Anti-Ban"]];
    self.tabControl.frame = CGRectMake(12, 42, w - 24, 30);
    self.tabControl.selectedSegmentIndex = 0;
    [self.tabControl addTarget:self action:@selector(onTabChanged) forControlEvents:UIControlEventValueChanged];
    [self.panelView addSubview:self.tabControl];

    CGRect bodyFrame = CGRectMake(12, 82, w - 24, h - 94);
    [self buildGameplayTab:bodyFrame];
    [self buildAutoplayTab:bodyFrame];
    [self buildAntibanTab:bodyFrame];
    [self onTabChanged];
}

- (void)addToggleRow:(UIView *)parent y:(CGFloat)y title:(NSString *)title on:(BOOL)on sel:(SEL)sel {
    CGFloat w = parent.bounds.size.width;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(0, y, w - 60, 28)];
    lbl.text = title;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    [parent addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(w - 52, y - 2, 51, 31)];
    sw.on = on;
    [sw addTarget:self action:sel forControlEvents:UIControlEventValueChanged];
    [parent addSubview:sw];
}

- (void)buildGameplayTab:(CGRect)frame {
    self.gameplayTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.gameplayTab];
    CGFloat w = frame.size.width;

    [self addToggleRow:self.gameplayTab y:6 title:@"TimeScale Speed Hack" on:g_mod_cfg.speed_enabled sel:@selector(onSpeedToggle:)];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 38, w, 18)];
    self.speedLabel.text = [NSString stringWithFormat:@"Speed: %.2fx", g_mod_cfg.speed_multiplier];
    self.speedLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.gameplayTab addSubview:self.speedLabel];

    UISlider *spdSlider = [[UISlider alloc] initWithFrame:CGRectMake(0, 58, w, 28)];
    spdSlider.minimumValue = 1.0f;
    spdSlider.maximumValue = 5.0f;
    spdSlider.value = g_mod_cfg.speed_multiplier;
    [spdSlider addTarget:self action:@selector(onSpeedSlider:) forControlEvents:UIControlEventValueChanged];
    [self.gameplayTab addSubview:spdSlider];

    [self addToggleRow:self.gameplayTab y:98 title:@"Unlock 120 FPS" on:g_mod_cfg.fps_unlock_enabled sel:@selector(onFpsToggle:)];

    [self addToggleRow:self.gameplayTab y:138 title:@"Wide View (Camera FOV)" on:g_mod_cfg.fov_enabled sel:@selector(onFovToggle:)];

    self.fovLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 170, w, 18)];
    self.fovLabel.text = [NSString stringWithFormat:@"FOV: %.0f°", g_mod_cfg.fov_value];
    self.fovLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.fovLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.gameplayTab addSubview:self.fovLabel];

    UISlider *fovSlider = [[UISlider alloc] initWithFrame:CGRectMake(0, 190, w, 28)];
    fovSlider.minimumValue = 30.0f;
    fovSlider.maximumValue = 110.0f;
    fovSlider.value = g_mod_cfg.fov_value;
    [fovSlider addTarget:self action:@selector(onFovSlider:) forControlEvents:UIControlEventValueChanged];
    [self.gameplayTab addSubview:fovSlider];

    [self addToggleRow:self.gameplayTab y:232 title:@"Keep Screen Awake" on:g_mod_cfg.keep_awake_enabled sel:@selector(onAwakeToggle:)];
}

- (void)buildAutoplayTab:(CGRect)frame {
    self.autoplayTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.autoplayTab];
    CGFloat w = frame.size.width;

    [self addToggleRow:self.autoplayTab y:8 title:@"Auto-Tapper Active" on:g_mod_cfg.autotap_enabled sel:@selector(onAutoTapToggle:)];
    [self addToggleRow:self.autoplayTab y:48 title:@"Show Drag Target (🎯)" on:g_mod_cfg.autotap_show_marker sel:@selector(onMarkerToggle:)];

    self.tapIntervalLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 90, w, 20)];
    self.tapIntervalLabel.text = [NSString stringWithFormat:@"Tap Interval: %.2fs", g_mod_cfg.autotap_interval];
    self.tapIntervalLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.tapIntervalLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.autoplayTab addSubview:self.tapIntervalLabel];

    UISlider *tapSlider = [[UISlider alloc] initWithFrame:CGRectMake(0, 114, w, 28)];
    tapSlider.minimumValue = 0.10f;
    tapSlider.maximumValue = 3.00f;
    tapSlider.value = g_mod_cfg.autotap_interval;
    [tapSlider addTarget:self action:@selector(onTapSlider:) forControlEvents:UIControlEventValueChanged];
    [self.autoplayTab addSubview:tapSlider];

    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(0, 156, w, 54)];
    tip.text = @"Tip: Turn on Show Drag Target, drag 🎯 onto any Skill / Attack / Next button, then turn on Auto-Tapper.";
    tip.textColor = [UIColor lightGrayColor];
    tip.font = [UIFont systemFontOfSize:11.5];
    tip.numberOfLines = 3;
    [self.autoplayTab addSubview:tip];

    self.tapCountLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 224, w, 24)];
    self.tapCountLabel.textColor = [UIColor colorWithRed:0.55 green:0.95 blue:0.65 alpha:1.0];
    self.tapCountLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.tapCountLabel.text = @"Auto-Taps Sent: 0";
    [self.autoplayTab addSubview:self.tapCountLabel];
}

- (void)buildAntibanTab:(CGRect)frame {
    self.antibanTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.antibanTab];

    [self addToggleRow:self.antibanTab y:8  title:@"JB / Tweak Path Spoof" on:g_mod_cfg.antiban_fs_spoof sel:@selector(onToggleFs:)];

    UILabel *status = [[UILabel alloc] initWithFrame:CGRectMake(0, 52, frame.size.width, 60)];
    status.text = @"Safe ObjC-swizzle mode active (CrashSight isJailBreak/isDebugger + NSFileManager path spoof) for App Store + TrollFools stability.";
    status.textColor = [UIColor lightGrayColor];
    status.font = [UIFont systemFontOfSize:11.5];
    status.numberOfLines = 3;
    [self.antibanTab addSubview:status];

    self.blockedCountLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 126, frame.size.width, 24)];
    self.blockedCountLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.blockedCountLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.blockedCountLabel.text = @"Blocked / Spoofed Scans: 0";
    [self.antibanTab addSubview:self.blockedCountLabel];
}

- (void)togglePanel {
    self.panelView.hidden = !self.panelView.hidden;
}

- (void)onTabChanged {
    NSInteger idx = self.tabControl.selectedSegmentIndex;
    self.gameplayTab.hidden = (idx != 0);
    self.autoplayTab.hidden = (idx != 1);
    self.antibanTab.hidden = (idx != 2);
}

- (void)onSpeedToggle:(UISwitch *)sw { g_mod_cfg.speed_enabled = sw.isOn; }
- (void)onSpeedSlider:(UISlider *)sl {
    g_mod_cfg.speed_multiplier = sl.value;
    self.speedLabel.text = [NSString stringWithFormat:@"Speed: %.2fx", sl.value];
}
- (void)onFpsToggle:(UISwitch *)sw { g_mod_cfg.fps_unlock_enabled = sw.isOn; }
- (void)onFovToggle:(UISwitch *)sw { g_mod_cfg.fov_enabled = sw.isOn; }
- (void)onFovSlider:(UISlider *)sl {
    g_mod_cfg.fov_value = sl.value;
    self.fovLabel.text = [NSString stringWithFormat:@"FOV: %.0f°", sl.value];
}
- (void)onAwakeToggle:(UISwitch *)sw { g_mod_cfg.keep_awake_enabled = sw.isOn; }

- (void)onAutoTapToggle:(UISwitch *)sw { g_mod_cfg.autotap_enabled = sw.isOn; }
- (void)onMarkerToggle:(UISwitch *)sw {
    g_mod_cfg.autotap_show_marker = sw.isOn;
    self.targetMarker.hidden = !sw.isOn;
}
- (void)onTapSlider:(UISlider *)sl {
    g_mod_cfg.autotap_interval = sl.value;
    self.tapIntervalLabel.text = [NSString stringWithFormat:@"Tap Interval: %.2fs", sl.value];
}

- (void)onToggleFs:(UISwitch *)sw { g_mod_cfg.antiban_fs_spoof = sw.isOn; }

- (void)onTick {
    game_mods_tick();

    if (g_mod_cfg.autotap_enabled) {
        NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
        if (now - self.lastTapTime >= g_mod_cfg.autotap_interval) {
            self.lastTapTime = now;
            game_mods_send_tap(g_mod_cfg.autotap_x, g_mod_cfg.autotap_y);
        }
    }

    self.tapCountLabel.text = [NSString stringWithFormat:@"Auto-Taps Sent: %u", g_mod_cfg.autotap_count];
    self.blockedCountLabel.text = [NSString stringWithFormat:@"Blocked / Spoofed Scans: %u", g_mod_cfg.blocked_scans_count];
}

- (void)handleFabPan:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self.view];
    self.fabButton.center = CGPointMake(self.fabButton.center.x + delta.x, self.fabButton.center.y + delta.y);
    [pan setTranslation:CGPointZero inView:self.view];
}

- (void)handleMarkerPan:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self.view];
    CGPoint c = CGPointMake(self.targetMarker.center.x + delta.x, self.targetMarker.center.y + delta.y);
    self.targetMarker.center = c;
    g_mod_cfg.autotap_x = (float)c.x;
    g_mod_cfg.autotap_y = (float)c.y;
    [pan setTranslation:CGPointZero inView:self.view];
}

- (void)handlePanelPan:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self.view];
    self.panelView.center = CGPointMake(self.panelView.center.x + delta.x, self.panelView.center.y + delta.y);
    [pan setTranslation:CGPointZero inView:self.view];
}

@end

static GMOverlayWindow *g_overlay_window = nil;

void mod_menu_show(void) {
    if (g_overlay_window) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_overlay_window) return;
        UIWindowScene *activeScene = nil;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                activeScene = (UIWindowScene *)scene;
                break;
            }
        }
        if (activeScene) {
            g_overlay_window = [[GMOverlayWindow alloc] initWithWindowScene:activeScene];
        } else {
            g_overlay_window = [[GMOverlayWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        }
        g_overlay_window.windowLevel = UIWindowLevelAlert + 50;
        g_overlay_window.backgroundColor = [UIColor clearColor];
        g_overlay_window.rootViewController = [[GMMenuController alloc] init];
        g_overlay_window.hidden = NO;
    });
}
