// gamerac_mod/src/mod_menu.mm — Floating UIKit Mod Menu for gamerac.ipa
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "mod_menu.h"
#include "game_mods.h"
#include "antiban.h"
#include "hook_engine.h"
#include "offsets.h"

@interface GMOverlayWindow : UIWindow
@end
@implementation GMOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    // Pass through touches on transparent background
    if (hit == self || hit == self.rootViewController.view) return nil;
    return hit;
}
@end

@interface GMMenuController : UIViewController
@property (nonatomic, strong) UIButton *fabButton;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong) UISegmentedControl *tabControl;
@property (nonatomic, strong) UIView *gameplayTab;
@property (nonatomic, strong) UIView *luaTab;
@property (nonatomic, strong) UIView *antibanTab;
@property (nonatomic, strong) UILabel *speedLabel;
@property (nonatomic, strong) UITextView *luaTextView;
@property (nonatomic, strong) UILabel *luaStatusLabel;
@property (nonatomic, strong) UILabel *blockedCountLabel;
@property (nonatomic, strong) NSTimer *tickTimer;
@end

@implementation GMMenuController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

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

    [self buildPanel];
    self.panelView.hidden = YES;

    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.15 target:self selector:@selector(onTick) userInfo:nil repeats:YES];
}

- (void)buildPanel {
    CGSize scr = UIScreen.mainScreen.bounds.size;
    CGFloat w = 320, h = 390;
    self.panelView = [[UIView alloc] initWithFrame:CGRectMake((scr.width - w) * 0.5, (scr.height - h) * 0.5, w, h)];
    self.panelView.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.95];
    self.panelView.layer.cornerRadius = 14;
    self.panelView.layer.borderWidth = 1.2;
    self.panelView.layer.borderColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:0.6].CGColor;

    UIPanGestureRecognizer *panelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanelPan:)];
    [self.panelView addGestureRecognizer:panelPan];
    [self.view addSubview:self.panelView];

    // Header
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

    // Tabs
    self.tabControl = [[UISegmentedControl alloc] initWithItems:@[@"Gameplay", @"Lua", @"Anti-Ban"]];
    self.tabControl.frame = CGRectMake(12, 42, w - 24, 30);
    self.tabControl.selectedSegmentIndex = 0;
    [self.tabControl addTarget:self action:@selector(onTabChanged) forControlEvents:UIControlEventValueChanged];
    [self.panelView addSubview:self.tabControl];

    CGRect bodyFrame = CGRectMake(12, 82, w - 24, h - 94);
    [self buildGameplayTab:bodyFrame];
    [self buildLuaTab:bodyFrame];
    [self buildAntibanTab:bodyFrame];

    [self onTabChanged];
}

- (void)buildGameplayTab:(CGRect)frame {
    self.gameplayTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.gameplayTab];

    CGFloat w = frame.size.width;
    UILabel *spdTitle = [[UILabel alloc] initWithFrame:CGRectMake(0, 8, 180, 26)];
    spdTitle.text = @"TimeScale Speed Hack";
    spdTitle.textColor = [UIColor whiteColor];
    spdTitle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [self.gameplayTab addSubview:spdTitle];

    UISwitch *spdSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(w - 52, 5, 51, 31)];
    spdSwitch.on = g_mod_cfg.speed_enabled;
    [spdSwitch addTarget:self action:@selector(onSpeedToggle:) forControlEvents:UIControlEventValueChanged];
    [self.gameplayTab addSubview:spdSwitch];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 44, w, 20)];
    self.speedLabel.text = [NSString stringWithFormat:@"Multiplier: %.2fx", g_mod_cfg.speed_multiplier];
    self.speedLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.gameplayTab addSubview:self.speedLabel];

    UISlider *spdSlider = [[UISlider alloc] initWithFrame:CGRectMake(0, 68, w, 30)];
    spdSlider.minimumValue = 1.0f;
    spdSlider.maximumValue = 5.0f;
    spdSlider.value = g_mod_cfg.speed_multiplier;
    [spdSlider addTarget:self action:@selector(onSpeedSlider:) forControlEvents:UIControlEventValueChanged];
    [self.gameplayTab addSubview:spdSlider];

    UILabel *fpsTitle = [[UILabel alloc] initWithFrame:CGRectMake(0, 114, 180, 26)];
    fpsTitle.text = @"Unlock 120 FPS";
    fpsTitle.textColor = [UIColor whiteColor];
    fpsTitle.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [self.gameplayTab addSubview:fpsTitle];

    UISwitch *fpsSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(w - 52, 111, 51, 31)];
    fpsSwitch.on = g_mod_cfg.fps_unlock_enabled;
    [fpsSwitch addTarget:self action:@selector(onFpsToggle:) forControlEvents:UIControlEventValueChanged];
    [self.gameplayTab addSubview:fpsSwitch];
}

- (void)buildLuaTab:(CGRect)frame {
    self.luaTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.luaTab];

    CGFloat w = frame.size.width;
    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(0, 4, w, 18)];
    hint.text = @"Execute Lua in active igame::LuaEngine:";
    hint.textColor = [UIColor lightGrayColor];
    hint.font = [UIFont systemFontOfSize:11];
    [self.luaTab addSubview:hint];

    self.luaTextView = [[UITextView alloc] initWithFrame:CGRectMake(0, 26, w, 150)];
    self.luaTextView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    self.luaTextView.textColor = [UIColor colorWithRed:0.55 green:0.95 blue:0.65 alpha:1.0];
    self.luaTextView.font = [UIFont fontWithName:@"Menlo" size:11];
    self.luaTextView.layer.cornerRadius = 8;
    self.luaTextView.text = @"print('[GM] LuaEngine active!')";
    [self.luaTab addSubview:self.luaTextView];

    UIButton *execBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    execBtn.frame = CGRectMake(0, 186, w, 36);
    execBtn.backgroundColor = [UIColor colorWithRed:0.14 green:0.48 blue:0.82 alpha:1.0];
    execBtn.layer.cornerRadius = 8;
    [execBtn setTitle:@"Run Lua Script" forState:UIControlStateNormal];
    [execBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    execBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [execBtn addTarget:self action:@selector(onExecLua) forControlEvents:UIControlEventTouchUpInside];
    [self.luaTab addSubview:execBtn];

    self.luaStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 230, w, 40)];
    self.luaStatusLabel.text = @"Ready.";
    self.luaStatusLabel.textColor = [UIColor lightGrayColor];
    self.luaStatusLabel.font = [UIFont systemFontOfSize:11];
    self.luaStatusLabel.numberOfLines = 2;
    [self.luaTab addSubview:self.luaStatusLabel];
}

- (void)addToggleRow:(UIView *)parent y:(CGFloat)y title:(NSString *)title on:(BOOL)on sel:(SEL)sel {
    CGFloat w = parent.bounds.size.width;
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(0, y, w - 60, 28)];
    lbl.text = title;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont systemFontOfSize:12.5];
    [parent addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(w - 52, y - 2, 51, 31)];
    sw.on = on;
    [sw addTarget:self action:sel forControlEvents:UIControlEventValueChanged];
    [parent addSubview:sw];
}

- (void)buildAntibanTab:(CGRect)frame {
    self.antibanTab = [[UIView alloc] initWithFrame:frame];
    [self.panelView addSubview:self.antibanTab];

    [self addToggleRow:self.antibanTab y:8   title:@"Dyld / Image Cloaking"     on:g_mod_cfg.antiban_dyld_cloak       sel:@selector(onToggleDyld:)];
    [self addToggleRow:self.antibanTab y:48  title:@"JB / Tweak Path Spoof"     on:g_mod_cfg.antiban_fs_spoof         sel:@selector(onToggleFs:)];
    [self addToggleRow:self.antibanTab y:88  title:@"Anti-Debug / sysctl Mask"  on:g_mod_cfg.antiban_debug_spoof      sel:@selector(onToggleDbg:)];
    [self addToggleRow:self.antibanTab y:128 title:@"FileHash / CRC Bypass"     on:g_mod_cfg.antiban_hash_bypass      sel:@selector(onToggleHash:)];
    [self addToggleRow:self.antibanTab y:168 title:@"Hard-Block YidunSafe"      on:g_mod_cfg.antiban_yidun_hard_block sel:@selector(onToggleYidun:)];

    self.blockedCountLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 220, frame.size.width, 24)];
    self.blockedCountLabel.textColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.97 alpha:1.0];
    self.blockedCountLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.blockedCountLabel.text = @"Blocked / Spoofed Scans: 0";
    [self.antibanTab addSubview:self.blockedCountLabel];
}

- (void)togglePanel {
    self.panelView.hidden = !self.panelView.hidden;
    if (self.panelView.hidden) {
        [self.luaTextView resignFirstResponder];
    }
}

- (void)onTabChanged {
    NSInteger idx = self.tabControl.selectedSegmentIndex;
    self.gameplayTab.hidden = (idx != 0);
    self.luaTab.hidden = (idx != 1);
    self.antibanTab.hidden = (idx != 2);
}

- (void)onSpeedToggle:(UISwitch *)sw { g_mod_cfg.speed_enabled = sw.isOn; }
- (void)onSpeedSlider:(UISlider *)sl {
    g_mod_cfg.speed_multiplier = sl.value;
    self.speedLabel.text = [NSString stringWithFormat:@"Multiplier: %.2fx", sl.value];
}
- (void)onFpsToggle:(UISwitch *)sw { g_mod_cfg.fps_unlock_enabled = sw.isOn; }

- (void)onExecLua {
    [self.luaTextView resignFirstResponder];
    char err[256] = {0};
    game_mods_exec_lua(self.luaTextView.text.UTF8String, err, sizeof(err));
    self.luaStatusLabel.text = [NSString stringWithUTF8String:err];
}

- (void)onToggleDyld:(UISwitch *)sw  { g_mod_cfg.antiban_dyld_cloak = sw.isOn; }
- (void)onToggleFs:(UISwitch *)sw    { g_mod_cfg.antiban_fs_spoof = sw.isOn; }
- (void)onToggleDbg:(UISwitch *)sw   { g_mod_cfg.antiban_debug_spoof = sw.isOn; }
- (void)onToggleHash:(UISwitch *)sw  { g_mod_cfg.antiban_hash_bypass = sw.isOn; }
- (void)onToggleYidun:(UISwitch *)sw {
    g_mod_cfg.antiban_yidun_hard_block = sw.isOn;
    if (sw.isOn) {
        uintptr_t base = hook_find_image_base(GAMERAC_UNITY_FRAMEWORK);
        if (base) hook_patch_ret_u32(base + RVA_YIDUN_IS_RISK_ENABLED, 0);
    }
}

- (void)onTick {
    game_mods_tick();
    self.blockedCountLabel.text = [NSString stringWithFormat:@"Blocked / Spoofed Scans: %u", g_mod_cfg.blocked_scans_count];
}

- (void)handleFabPan:(UIPanGestureRecognizer *)pan {
    CGPoint delta = [pan translationInView:self.view];
    self.fabButton.center = CGPointMake(self.fabButton.center.x + delta.x, self.fabButton.center.y + delta.y);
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
