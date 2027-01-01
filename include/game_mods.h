// gamerac_mod/include/game_mods.h — Gameplay, Unity TimeScale, FPS, and ToLua hooks
#pragma once
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Initialize Unity IL2CPP & ToLua hooks once UnityFramework is loaded.
void game_mods_init(uintptr_t unity_base);

// Apply current TimeScale and FPS settings (called periodically on main thread).
void game_mods_tick(void);

// Execute an arbitrary Lua string in the game's active LuaEngine/lua_State.
bool game_mods_exec_lua(const char *lua_code, char *err_buf, int err_buf_len);

#ifdef __cplusplus
}
#endif
