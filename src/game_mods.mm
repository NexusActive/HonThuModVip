// gamerac_mod/src/game_mods.mm — Unity TimeScale, FPS, Camera FOV, Keep-Awake, and Auto-Tapper
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include "game_mods.h"
#include "offsets.h"
#include <dlfcn.h>
#include <objc/message.h>

typedef void *(*il2cpp_domain_get_t)(void);
typedef void *(*il2cpp_resolve_icall_t)(const char *name);
typedef void (*set_time_scale_t)(float scale);
typedef void (*set_target_fps_t)(int fps);
typedef void *(*camera_get_main_t)(void);
typedef void (*camera_set_fov_t)(void *cam, float fov);

static uintptr_t g_unity_base = 0;
static set_time_scale_t g_set_time_scale = NULL;
static set_target_fps_t g_set_target_fps = NULL;
static camera_get_main_t g_camera_get_main = NULL;
static camera_set_fov_t g_camera_set_fov = NULL;
static bool g_icalls_resolved = false;
static bool g_last_keep_awake = false;

static void resolve_icalls_if_needed(void) {
    if (g_icalls_resolved) return;
    // Wait until il2cpp_init() has completed (il2cpp_domain_get() != NULL)
    il2cpp_domain_get_t domain_get = (il2cpp_domain_get_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    if (!domain_get || !domain_get()) return;

    il2cpp_resolve_icall_t resolver = (il2cpp_resolve_icall_t)dlsym(RTLD_DEFAULT, "il2cpp_resolve_icall");
    if (!resolver) return;

    g_set_time_scale = (set_time_scale_t)resolver("UnityEngine.Time::set_timeScale");
    g_set_target_fps = (set_target_fps_t)resolver("UnityEngine.Application::set_targetFrameRate");
    g_camera_get_main = (camera_get_main_t)resolver("UnityEngine.Camera::get_main");
    g_camera_set_fov = (camera_set_fov_t)resolver("UnityEngine.Camera::set_fieldOfView");

    if (g_set_time_scale || g_set_target_fps || g_camera_set_fov) {
        g_icalls_resolved = true;
    }
}

void game_mods_init(uintptr_t unity_base) {
    g_unity_base = unity_base;
}

void game_mods_tick(void) {
    // Only resolve icalls once the user actually turns on a Unity feature (or IL2CPP is ready)
    if (g_mod_cfg.speed_enabled || g_mod_cfg.fps_unlock_enabled || g_mod_cfg.fov_enabled) {
        resolve_icalls_if_needed();
    }

    if (g_set_time_scale && g_mod_cfg.speed_enabled) {
        g_set_time_scale(g_mod_cfg.speed_multiplier);
    }

    if (g_set_target_fps && g_mod_cfg.fps_unlock_enabled) {
        g_set_target_fps(g_mod_cfg.target_fps);
    }

    if (g_camera_get_main && g_camera_set_fov && g_mod_cfg.fov_enabled) {
        void *cam = g_camera_get_main();
        if (cam) {
            g_camera_set_fov(cam, g_mod_cfg.fov_value);
        }
    }

    if (g_mod_cfg.keep_awake_enabled != g_last_keep_awake) {
        g_last_keep_awake = g_mod_cfg.keep_awake_enabled;
        UIApplication.sharedApplication.idleTimerDisabled = g_last_keep_awake ? YES : NO;
    }
}

static UIWindow *find_game_window(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *win in ws.windows) {
            if (!win.hidden && win.windowLevel < UIWindowLevelAlert) {
                return win;
            }
        }
    }
    return nil;
}

void game_mods_send_tap(float x, float y) {
    UIWindow *gameWin = find_game_window();
    if (!gameWin) return;

    CGPoint pt = CGPointMake(x, y);
    UIView *targetView = [gameWin hitTest:pt withEvent:nil];
    if (!targetView) targetView = gameWin;

    // 1. If target is a UIControl (e.g. UIButton), trigger action directly
    if ([targetView isKindOfClass:[UIControl class]]) {
        [(UIControl *)targetView sendActionsForControlEvents:UIControlEventTouchUpInside];
        g_mod_cfg.autotap_count++;
        return;
    }

    // 2. Otherwise synthesize a safe UITouch for UnityView / Metal view
    @try {
        UITouch *touch = [[UITouch alloc] init];
        if (!touch) return;

        SEL selSetWin = NSSelectorFromString(@"setWindow:");
        SEL selSetView = NSSelectorFromString(@"setView:");
        SEL selSetPhase = NSSelectorFromString(@"setPhase:");
        SEL selSetTap = NSSelectorFromString(@"setTapCount:");
        SEL selSetTime = NSSelectorFromString(@"setTimestamp:");
        SEL selSetLoc = NSSelectorFromString(@"_setLocationInWindow:resetPrevious:");

        if ([touch respondsToSelector:selSetWin])   ((void (*)(id, SEL, id))objc_msgSend)(touch, selSetWin, gameWin);
        if ([touch respondsToSelector:selSetView])  ((void (*)(id, SEL, id))objc_msgSend)(touch, selSetView, targetView);
        if ([touch respondsToSelector:selSetTap])   ((void (*)(id, SEL, NSUInteger))objc_msgSend)(touch, selSetTap, 1);
        if ([touch respondsToSelector:selSetTime])  ((void (*)(id, SEL, NSTimeInterval))objc_msgSend)(touch, selSetTime, NSProcessInfo.processInfo.systemUptime);
        if ([touch respondsToSelector:selSetLoc])   ((void (*)(id, SEL, CGPoint, BOOL))objc_msgSend)(touch, selSetLoc, pt, YES);

        NSSet *touches = [NSSet setWithObject:touch];
        if ([touch respondsToSelector:selSetPhase]) ((void (*)(id, SEL, UITouchPhase))objc_msgSend)(touch, selSetPhase, UITouchPhaseBegan);
        [targetView touchesBegan:touches withEvent:nil];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.04 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            @try {
                if ([touch respondsToSelector:selSetTime])  ((void (*)(id, SEL, NSTimeInterval))objc_msgSend)(touch, selSetTime, NSProcessInfo.processInfo.systemUptime);
                if ([touch respondsToSelector:selSetPhase]) ((void (*)(id, SEL, UITouchPhase))objc_msgSend)(touch, selSetPhase, UITouchPhaseEnded);
                [targetView touchesEnded:touches withEvent:nil];
                g_mod_cfg.autotap_count++;
            } @catch (NSException *e) { (void)e; }
        });
    } @catch (NSException *e) {
        (void)e;
    }
}

void game_mods_try_lua_autobattle(void) {
    if (!g_unity_base) return;
    typedef void *(*luaengine_get_instance_t)(void);
    typedef int (*luaengine_exec_string_t)(void *engine, const char *codes);

    luaengine_get_instance_t get_inst = (luaengine_get_instance_t)(g_unity_base + RVA_LUAENGINE_INSTANCE);
    luaengine_exec_string_t exec_str = (luaengine_exec_string_t)(g_unity_base + RVA_LUAENGINE_EXECSTRING);
    void *engine = get_inst();
    if (!engine) return;

    // Safe pcall-wrapped auto-battle trigger; no-op outside battle
    static const char *kAutoLua =
        "pcall(function() "
        "  if ViewController and ViewController.GetStageView then "
        "    local v = ViewController:GetStageView() "
        "    if v and v.OnClickAuto and not v._auto then v:OnClickAuto() end "
        "  end "
        "end)";
    exec_str(engine, kAutoLua);
}
