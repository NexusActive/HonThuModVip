# HonThuModVip (`GameracMod`)

In-game iOS ARM64 Mod Menu & Anti-Ban dylib for **Clash of Critters / Chiến Thú Hỗn Chiến** (`com.farlightgames.pgame.ios.vn`, v0.55.1 build 1371).

[![Build GameracMod Dylib](https://github.com/NexusActive/HonThuModVip/actions/workflows/build.yml/badge.svg)](https://github.com/NexusActive/HonThuModVip/actions/workflows/build.yml)

---

## Features

### Gameplay
- **TimeScale Speed Hack** (`1.0x` – `5.0x`) via `UnityEngine.Time::set_timeScale`
- **120 FPS Unlocker** via `UnityEngine.Application::set_targetFrameRate`

### ToLua Console
- Live Lua execution in the active `igame::LuaEngine` (`executeString`) directly from the in-game menu

### Anti-Ban & Scan Protection
- **Dyld & Image Cloaking:** Rebinds `_dyld_image_count`, `_dyld_get_image_name`, `_dyld_get_image_header`, `_dyld_get_image_vmaddr_slide`, `dladdr`, and `getenv("DYLD_INSERT_LIBRARIES")`
- **Filesystem Path Spoof:** Rebinds `stat`, `lstat`, `access`, `fopen`, and swizzles `NSFileManager -fileExistsAtPath:` against jailbreak/tweak paths (`/var/jb`, `ellekit-loader`, `cydiaSubstrate`, `Filza`, `Frida`, etc.)
- **Anti-Debug Masking:** Rebinds `sysctl` to clear `P_TRACED`
- **CrashSight Neutralizer:** Swizzles `+[CSDevice isJailBreak]` and `+[CSUtility isDebugger]` to `NO`
- **YiDun / Integrity Bypass:** Patches `igame::YidunSafe::reportLog`, `igame::RuntimeGuard::startAsync`, `igame::AbstractUnit::compareFileHash`, `igame::ReuseUnit::_compareFileHash`, and `igame::AbBundleReader::_verifyCrcAndCacheCipher`, plus an optional toggle for hard-blocking `YidunSafe::isRiskEnabled`

---

## Project Layout

```text
gamerac_mod/
├── .github/workflows/build.yml   # Automated iOS ARM64 dylib build (ubuntu-latest + clang + lld + ldid)
├── include/
│   ├── antiban.h
│   ├── game_mods.h
│   ├── hook_engine.h
│   ├── mod_menu.h
│   └── offsets.h
├── src/
│   ├── antiban.mm
│   ├── entry.mm
│   ├── game_mods.mm
│   ├── hook_engine.c
│   └── mod_menu.mm
└── Makefile
```

---

## Building `GameracMod.dylib`

### Automated (GitHub Actions)
Every push to `main` (or manual **Run workflow** in the **Actions** tab) automatically builds and signs `GameracMod.dylib` and uploads it as the **`GameracMod-dylib`** workflow artifact.

### Local (macOS with Xcode)
```bash
make
```
Output: `build/GameracMod.dylib`

---

## Injection into IPA

1. Download `GameracMod.dylib` from the **Actions** artifact (or `build/GameracMod.dylib`).
2. Copy `GameracMod.dylib` into `Payload/IGame-Vietnam.app/Frameworks/`.
3. Add `LC_LOAD_DYLIB` for `@rpath/GameracMod.dylib` to `Payload/IGame-Vietnam.app/IGame-Vietnam` (e.g., via `insert_dylib` / `optool` / Sideloadly / ESign).
4. Re-sign and install the `.ipa`.
