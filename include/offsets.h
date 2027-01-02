// gamerac_mod/include/offsets.h — Verified RVAs for IGame-Vietnam / UnityFramework (v0.55.1 build 1371)
#pragma once
#include <stdint.h>
#include <stdbool.h>

// Target bundle & binary identifiers
#define GAMERAC_BUNDLE_ID        "com.farlightgames.pgame.ios.vn"
#define GAMERAC_UNITY_FRAMEWORK  "UnityFramework"

// --- IL2CPP / Unity exports ---
#define RVA_IL2CPP_INIT          0x019F22A4ULL

// --- ToLua / igame::LuaEngine / igame::LuaStack ---
#define RVA_LUAL_LOADBUFFERX     0x00889834ULL
#define RVA_LUA_PCALLK           0x008E00E4ULL
#define RVA_LUASTACK_LOADBUFFER  0x0079EB7CULL
#define RVA_LUASTACK_EXECSTRING  0x0079DFE4ULL
#define RVA_LUAENGINE_INSTANCE   0x008696C4ULL
#define RVA_LUAENGINE_EXECSTRING 0x00869844ULL

// --- Anti-Cheat / Integrity (embedded inside UnityFramework) ---
#define RVA_YIDUN_IS_RISK_ENABLED 0x009549A8ULL
#define RVA_YIDUN_IS_ENABLED      0x00954A64ULL
#define RVA_YIDUN_INIT_LOCAL      0x00954AA8ULL
#define RVA_YIDUN_INIT_SERVER     0x00955874ULL
#define RVA_YIDUN_GET_TOKEN_ASYNC 0x009559FCULL
#define RVA_YIDUN_REPORT_LOG      0x009558ECULL
#define RVA_YIDUN_IOCTL           0x00956100ULL
#define RVA_YIDUN_REG_TOUCH       0x009564A8ULL
#define RVA_RUNTIME_GUARD_START   0x00956CE0ULL

// --- File / Package Integrity ---
#define RVA_COMPARE_FILE_HASH     0x007E43FCULL
#define RVA_COMPARE_FILE_HASH2    0x007E3F50ULL
#define RVA_REUSE_COMPARE_HASH    0x0090CED4ULL
#define RVA_REUSE_COMPARE_HASH2   0x0090CE6CULL
#define RVA_AB_VERIFY_CRC         0x007F0500ULL

#define MAX_GRIND_POINTS 4

typedef struct {
    bool  enabled;
    float x;
    float y;
} GrindPoint;

typedef struct {
    // Gameplay
    bool  speed_enabled;
    float speed_multiplier;
    bool  fps_unlock_enabled;
    int   target_fps;
    bool  fov_enabled;
    float fov_value;
    bool  keep_awake_enabled;

    // Auto-Play / Auto-Grind
    bool  autotap_enabled;
    bool  autotap_show_marker;
    float autotap_interval;
    GrindPoint grind_pts[MAX_GRIND_POINTS];
    int   grind_step;
    uint32_t autotap_count;
    bool  lua_autobattle_enabled;
    bool  pinball_autoplay_enabled;
    bool  auto_collect_bubbles_enabled;
    bool  battle_speed_skip_enabled;

    // Anti-Ban
    bool  antiban_dyld_cloak;
    bool  antiban_fs_spoof;
    bool  antiban_debug_spoof;
    bool  antiban_yidun_hard_block;
    bool  antiban_hash_bypass;
    uint32_t blocked_scans_count;
} ModConfig;

#ifdef __cplusplus
extern "C" {
#endif

extern ModConfig g_mod_cfg;

#ifdef __cplusplus
}
#endif
