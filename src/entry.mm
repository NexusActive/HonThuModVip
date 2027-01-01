// gamerac_mod/src/entry.mm — Dylib constructor & lifecycle for gamerac.ipa
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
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
    .lua_dump_enabled = false,
    .antiban_dyld_cloak = true,
    .antiban_fs_spoof = true,
    .antiban_debug_spoof = true,
    .antiban_yidun_hard_block = false,
    .antiban_hash_bypass = true,
    .blocked_scans_count = 0,
    .dumped_lua_count = 0
};

static bool g_unity_hooked = false;

static void try_attach_unity(void) {
    if (g_unity_hooked) return;
    uintptr_t unity_base = hook_find_image_base(GAMERAC_UNITY_FRAMEWORK);
    NSLog(@"[GameracMod] try_attach_unity unity_base=0x%lx", (unsigned long)unity_base);
    if (unity_base) {
        g_unity_hooked = true;
        antiban_install_unity_hooks(unity_base);
        game_mods_init(unity_base);
    }
}

__attribute__((constructor))
static void gamerac_mod_entry(void) {
    NSLog(@"[GameracMod] constructor loaded");
    // 1. Install dyld/fs/sysctl/CrashSight anti-ban hooks immediately at dylib load
    antiban_install_early();
    NSLog(@"[GameracMod] antiban_install_early done");

    // 2. Attach UnityFramework hooks & UI once app becomes active
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        (void)note;
        try_attach_unity();
        mod_menu_show();
    }];

    // Fallback delayed check in case UnityFramework loads before DidBecomeActive
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        try_attach_unity();
    });
}
