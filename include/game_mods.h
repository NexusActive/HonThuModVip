// gamerac_mod/include/game_mods.h — Gameplay, Unity TimeScale, FPS, and ToLua hooks
#pragma once
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Initialize Unity IL2CPP icalls once UnityFramework is loaded.
void game_mods_init(uintptr_t unity_base);

// Apply current TimeScale, FPS, FOV, Keep-Awake settings.
void game_mods_tick(void);

// Dispatch a synthetic tap at screen point (x, y) in the game window.
void game_mods_send_tap(float x, float y);

// Safely trigger in-game Lua Auto-Battle, Pinball Auto-Play, and Bubble Collection.
void game_mods_try_lua_autobattle(char *status_buf, int status_len);
void game_mods_try_pinball_autoplay(void);
void game_mods_try_collect_bubbles(void);

#ifdef __cplusplus
}
#endif
