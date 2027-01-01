// gamerac_mod/include/hook_engine.h — ARM64 inline hook + Mach-O symbol rebinding + ObjC swizzle
#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <objc/runtime.h>

#ifdef __cplusplus
extern "C" {
#endif

// Rebind an imported C symbol across all currently loaded Mach-O images (fishhook-style).
bool hook_rebind_symbol(const char *symbol_name, void *replacement, void **out_original);

// Find the ASLR slide & base address of a loaded Mach-O image by substring (e.g. "UnityFramework").
uintptr_t hook_find_image_base(const char *image_substr);

// Patch an ARM64 function at `target_addr` with an absolute 16-byte jump to `replacement`.
// Note: for void/bool/int return overrides where calling original is not required, or use
// `hook_patch_ret_bool` / `hook_patch_ret_void` for rock-solid W^X-safe small stubs.
bool hook_inline_jump(uintptr_t target_addr, void *replacement);

// Patch a function to immediately `mov w0, #<val>; ret` (8 bytes).
bool hook_patch_ret_u32(uintptr_t target_addr, uint32_t ret_val);

// Patch a function to immediately `ret` (4 bytes).
bool hook_patch_ret_void(uintptr_t target_addr);

// Swizzle an Objective-C class or instance method safely.
bool hook_objc_method(const char *cls_name, const char *sel_name, bool is_class_method, IMP replacement, IMP *out_original);

#ifdef __cplusplus
}
#endif
