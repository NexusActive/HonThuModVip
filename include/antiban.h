// gamerac_mod/include/antiban.h — Upgraded Anti-Ban & Vulnerability Scan Blocker
#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Install early C/dyld/syscall/ObjC anti-scan hooks (call in dylib constructor).
void antiban_install_early(void);

// Install UnityFramework-specific RVA hooks (YidunSafe, RuntimeGuard, FileHash, CRC)
// once UnityFramework is loaded in memory.
void antiban_install_unity_hooks(uintptr_t unity_base);

#ifdef __cplusplus
}
#endif
