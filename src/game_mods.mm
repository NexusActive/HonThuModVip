// gamerac_mod/src/game_mods.mm — Unity TimeScale, FPS Unlocker, and ToLua Executor
#import <Foundation/Foundation.h>
#include "game_mods.h"
#include "offsets.h"
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

typedef void *(*il2cpp_resolve_icall_t)(const char *name);
typedef void (*set_time_scale_t)(float scale);
typedef void (*set_target_fps_t)(int fps);

typedef void *(*luaengine_get_instance_t)(void);
typedef int (*luaengine_exec_string_t)(void *engine, const char *codes);

static uintptr_t g_unity_base = 0;
static set_time_scale_t g_set_time_scale = NULL;
static set_target_fps_t g_set_target_fps = NULL;
static bool g_icalls_resolved = false;

static void resolve_icalls_if_needed(void) {
    if (g_icalls_resolved) return;
    il2cpp_resolve_icall_t resolver = (il2cpp_resolve_icall_t)dlsym(RTLD_DEFAULT, "il2cpp_resolve_icall");
    if (!resolver) return;

    g_set_time_scale = (set_time_scale_t)resolver("UnityEngine.Time::set_timeScale");
    g_set_target_fps = (set_target_fps_t)resolver("UnityEngine.Application::set_targetFrameRate");
    if (g_set_time_scale || g_set_target_fps) {
        g_icalls_resolved = true;
    }
}

void game_mods_init(uintptr_t unity_base) {
    g_unity_base = unity_base;
    resolve_icalls_if_needed();
}

void game_mods_tick(void) {
    resolve_icalls_if_needed();

    if (g_set_time_scale) {
        if (g_mod_cfg.speed_enabled) {
            g_set_time_scale(g_mod_cfg.speed_multiplier);
        } else {
            // Only reset once when disabled? Keep gentle or let game manage when off.
        }
    }

    if (g_set_target_fps && g_mod_cfg.fps_unlock_enabled) {
        g_set_target_fps(g_mod_cfg.target_fps);
    }
}

bool game_mods_exec_lua(const char *lua_code, char *err_buf, int err_buf_len) {
    if (!g_unity_base || !lua_code || !lua_code[0]) {
        if (err_buf && err_buf_len > 0) snprintf(err_buf, err_buf_len, "UnityFramework not ready or empty script");
        return false;
    }
    luaengine_get_instance_t get_inst = (luaengine_get_instance_t)(g_unity_base + RVA_LUAENGINE_INSTANCE);
    luaengine_exec_string_t exec_str = (luaengine_exec_string_t)(g_unity_base + RVA_LUAENGINE_EXECSTRING);

    void *engine = get_inst();
    if (!engine) {
        if (err_buf && err_buf_len > 0) snprintf(err_buf, err_buf_len, "LuaEngine instance is null (wait for login/lobby)");
        return false;
    }

    int ret = exec_str(engine, lua_code);
    if (err_buf && err_buf_len > 0) {
        snprintf(err_buf, err_buf_len, ret == 0 ? "OK (ret=0)" : "Lua returned %d", ret);
    }
    return ret == 0;
}
