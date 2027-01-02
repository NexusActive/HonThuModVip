// gamerac_mod/src/entry.mm — Dylib constructor & lifecycle for gamerac.ipa
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <os/log.h>
#include "offsets.h"
#include "hook_engine.h"
#include "antiban.h"
#include "game_mods.h"
#include "mod_menu.h"

ModConfig g_mod_cfg = {
    .speed_enabled = false,
    .speed_multiplier = 2.0f,
    .fps_unlock_enabled = false,
    .target_fps = 120,
    .fov_enabled = false,
    .fov_value = 65.0f,
    .keep_awake_enabled = true,
    .autotap_enabled = false,
    .autotap_show_marker = false,
    .autotap_interval = 0.80f,
    .grind_pts = {
        {true,  0.0f, 0.0f},
        {true,  0.0f, 0.0f},
        {false, 0.0f, 0.0f},
        {false, 0.0f, 0.0f}
    },
    .grind_step = 0,
    .autotap_count = 0,
    .lua_autobattle_enabled = false,
    .pinball_autoplay_enabled = false,
    .auto_collect_bubbles_enabled = false,
    .battle_speed_skip_enabled = false,
    .antiban_dyld_cloak = false,
    .antiban_fs_spoof = true,
    .antiban_debug_spoof = false,
    .antiban_yidun_hard_block = false,
    .antiban_hash_bypass = false,
    .blocked_scans_count = 0
};

static bool g_unity_hooked = false;

static void try_attach_unity(void) {
    if (g_unity_hooked) return;
    uintptr_t unity_base = hook_find_image_base(GAMERAC_UNITY_FRAMEWORK);
    if (unity_base) {
        g_unity_hooked = true;
        antiban_install_unity_hooks(unity_base);
        game_mods_init(unity_base);
    }
}

__attribute__((constructor))
static void gamerac_mod_entry(void) {
    os_log(OS_LOG_DEFAULT, "[GameracMod] constructor start");

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        (void)note;
        static bool s_objc_done = false;
        if (!s_objc_done) {
            s_objc_done = true;
            antiban_install_early();
        }
        try_attach_unity();
        mod_menu_show();
    }];
}
