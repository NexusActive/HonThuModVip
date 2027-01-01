// gamerac_mod/src/antiban.mm — Anti-Ban & Vulnerability Scan Blocker for gamerac.ipa
#import <Foundation/Foundation.h>
#include "antiban.h"
#include "hook_engine.h"
#include "offsets.h"
#include <mach-o/dyld.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

// Originals
static uint32_t (*orig_dyld_image_count)(void) = NULL;
static const char *(*orig_dyld_get_image_name)(uint32_t) = NULL;
static const struct mach_header *(*orig_dyld_get_image_header)(uint32_t) = NULL;
static intptr_t (*orig_dyld_get_image_vmaddr_slide)(uint32_t) = NULL;
static int (*orig_dladdr)(const void *, Dl_info *) = NULL;
static int (*orig_stat)(const char *, struct stat *) = NULL;
static int (*orig_lstat)(const char *, struct stat *) = NULL;
static int (*orig_access)(const char *, int) = NULL;
static FILE *(*orig_fopen)(const char *, const char *) = NULL;
static char *(*orig_getenv)(const char *) = NULL;
static int (*orig_sysctl)(int *, u_int, void *, size_t *, void *, size_t) = NULL;
static int (*orig_sysctlbyname)(const char *, void *, size_t *, void *, size_t) = NULL;
static IMP orig_fileExistsAtPath = NULL;
static IMP orig_cs_isJailBreak = NULL;
static IMP orig_cs_isDebugger = NULL;
static void (*orig_exit)(int) = NULL;
static void (*orig__exit)(int) = NULL;

static void hooked_exit(int code) {
    NSLog(@"[GameracMod] blocked exit(%d) stack=%@", code, [NSThread callStackSymbols]);
    g_mod_cfg.blocked_scans_count++;
    if (code != 0 && orig_exit) orig_exit(code);
}

static void hooked__exit(int code) {
    NSLog(@"[GameracMod] blocked _exit(%d) stack=%@", code, [NSThread callStackSymbols]);
    g_mod_cfg.blocked_scans_count++;
    if (code != 0 && orig__exit) orig__exit(code);
}

static bool is_suspicious_image(const char *name) {
    if (!name) return false;
    static const char *kHidden[] = {
        "GameracMod", "Substrate", "Cydia", "ellekit", "Substitute",
        "libhooker", "Frida", "frida", "SSLKillSwitch", "Shadow",
        "Liberty", "Choicy", "TweakInject", "MobileSubstrate"
    };
    for (size_t i = 0; i < sizeof(kHidden) / sizeof(kHidden[0]); i++) {
        if (strcasestr(name, kHidden[i]) != NULL) return true;
    }
    return false;
}

static bool is_suspicious_path(const char *path) {
    if (!path) return false;
    static const char *kPaths[] = {
        "/Applications/Cydia.app",
        "/Applications/Sileo.app",
        "/Applications/Zebra.app",
        "/Applications/Filza.app",
        "/Library/MobileSubstrate",
        "/var/lib/cydia",
        "/var/lib/apt",
        "/var/cache/apt",
        "/var/jb",
        "/var/mobile/Library/Filza",
        "/usr/sbin/sshd",
        "/usr/bin/sshd",
        "/etc/apt",
        "ellekit-loader",
        "cydiaSubstrate",
        "frida-server",
        "Dopamine",
        "roothide"
    };
    for (size_t i = 0; i < sizeof(kPaths) / sizeof(kPaths[0]); i++) {
        if (strcasestr(path, kPaths[i]) != NULL) return true;
    }
    return false;
}

// --- Dyld cloaking ---
// Map visible index -> real index skipping hidden images
static uint32_t map_visible_index(uint32_t visible_idx) {
    if (!orig_dyld_image_count || !orig_dyld_get_image_name) return visible_idx;
    uint32_t real_total = orig_dyld_image_count();
    uint32_t vis = 0;
    for (uint32_t i = 0; i < real_total; i++) {
        const char *nm = orig_dyld_get_image_name(i);
        if (g_mod_cfg.antiban_dyld_cloak && is_suspicious_image(nm)) continue;
        if (vis == visible_idx) return i;
        vis++;
    }
    return real_total;
}

static uint32_t hooked_dyld_image_count(void) {
    if (!orig_dyld_image_count) return _dyld_image_count();
    uint32_t real_total = orig_dyld_image_count();
    if (!g_mod_cfg.antiban_dyld_cloak || !orig_dyld_get_image_name) return real_total;
    uint32_t vis = 0;
    for (uint32_t i = 0; i < real_total; i++) {
        if (!is_suspicious_image(orig_dyld_get_image_name(i))) vis++;
    }
    return vis;
}

static const char *hooked_dyld_get_image_name(uint32_t idx) {
    if (!orig_dyld_get_image_name) return NULL;
    return orig_dyld_get_image_name(map_visible_index(idx));
}

static const struct mach_header *hooked_dyld_get_image_header(uint32_t idx) {
    if (!orig_dyld_get_image_header) return NULL;
    return orig_dyld_get_image_header(map_visible_index(idx));
}

static intptr_t hooked_dyld_get_image_vmaddr_slide(uint32_t idx) {
    if (!orig_dyld_get_image_vmaddr_slide) return 0;
    return orig_dyld_get_image_vmaddr_slide(map_visible_index(idx));
}

static int hooked_dladdr(const void *addr, Dl_info *info) {
    int r = orig_dladdr ? orig_dladdr(addr, info) : 0;
    if (r != 0 && info && g_mod_cfg.antiban_dyld_cloak && is_suspicious_image(info->dli_fname)) {
        g_mod_cfg.blocked_scans_count++;
        memset(info, 0, sizeof(*info));
        return 0;
    }
    return r;
}

// --- Filesystem & Env spoofing ---
static int hooked_stat(const char *path, struct stat *buf) {
    if (g_mod_cfg.antiban_fs_spoof && is_suspicious_path(path)) {
        g_mod_cfg.blocked_scans_count++;
        return -1;
    }
    return orig_stat ? orig_stat(path, buf) : -1;
}

static int hooked_lstat(const char *path, struct stat *buf) {
    if (g_mod_cfg.antiban_fs_spoof && is_suspicious_path(path)) {
        g_mod_cfg.blocked_scans_count++;
        return -1;
    }
    return orig_lstat ? orig_lstat(path, buf) : -1;
}

static int hooked_access(const char *path, int mode) {
    if (g_mod_cfg.antiban_fs_spoof && is_suspicious_path(path)) {
        g_mod_cfg.blocked_scans_count++;
        return -1;
    }
    return orig_access ? orig_access(path, mode) : -1;
}

static FILE *hooked_fopen(const char *path, const char *mode) {
    if (g_mod_cfg.antiban_fs_spoof && is_suspicious_path(path)) {
        g_mod_cfg.blocked_scans_count++;
        return NULL;
    }
    return orig_fopen ? orig_fopen(path, mode) : NULL;
}

static char *hooked_getenv(const char *name) {
    if (g_mod_cfg.antiban_dyld_cloak && name && strcmp(name, "DYLD_INSERT_LIBRARIES") == 0) {
        g_mod_cfg.blocked_scans_count++;
        return NULL;
    }
    return orig_getenv ? orig_getenv(name) : NULL;
}

static BOOL hooked_fileExistsAtPath(id self, SEL _cmd, NSString *path) {
    if (g_mod_cfg.antiban_fs_spoof && path && is_suspicious_path(path.UTF8String)) {
        g_mod_cfg.blocked_scans_count++;
        return NO;
    }
    typedef BOOL (*Fn)(id, SEL, NSString *);
    return ((Fn)orig_fileExistsAtPath)(self, _cmd, path);
}

// --- Anti-debug / sysctl masking ---
#ifndef CTL_KERN
#define CTL_KERN 1
#endif
#ifndef KERN_PROC
#define KERN_PROC 14
#endif
#ifndef KERN_PROC_PID
#define KERN_PROC_PID 1
#endif
#ifndef P_TRACED
#define P_TRACED 0x00000800
#endif

static int hooked_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    int r = orig_sysctl ? orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen) : -1;
    // On arm64 Darwin, struct kinfo_proc.kp_proc.p_flag (int32_t) is at offset 0x20 (32 bytes)
    if (r == 0 && g_mod_cfg.antiban_debug_spoof && name && namelen >= 4 &&
        name[0] == CTL_KERN && name[1] == KERN_PROC && name[2] == KERN_PROC_PID && oldp && oldlenp && *oldlenp >= 0x24) {
        int32_t *p_flag = (int32_t *)((uint8_t *)oldp + 0x20);
        if (*p_flag & P_TRACED) {
            *p_flag &= ~P_TRACED;
            g_mod_cfg.blocked_scans_count++;
        }
    }
    return r;
}

static int hooked_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    return orig_sysctlbyname ? orig_sysctlbyname(name, oldp, oldlenp, newp, newlen) : -1;
}

// --- CrashSight ObjC neutralizers ---
static BOOL hooked_cs_isJailBreak(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    g_mod_cfg.blocked_scans_count++;
    return NO;
}

static BOOL hooked_cs_isDebugger(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    g_mod_cfg.blocked_scans_count++;
    return NO;
}

void antiban_install_early(void) {
    // Resolve true function pointers via dlsym (never use unresolved lazy stub pointers from __la_symbol_ptr)
    orig_dyld_image_count = (uint32_t (*)(void))dlsym(RTLD_DEFAULT, "_dyld_image_count");
    orig_dyld_get_image_name = (const char *(*)(uint32_t))dlsym(RTLD_DEFAULT, "_dyld_get_image_name");
    orig_dyld_get_image_header = (const struct mach_header *(*)(uint32_t))dlsym(RTLD_DEFAULT, "_dyld_get_image_header");
    orig_dyld_get_image_vmaddr_slide = (intptr_t (*)(uint32_t))dlsym(RTLD_DEFAULT, "_dyld_get_image_vmaddr_slide");
    orig_dladdr = (int (*)(const void *, Dl_info *))dlsym(RTLD_DEFAULT, "dladdr");

    orig_stat = (int (*)(const char *, struct stat *))dlsym(RTLD_DEFAULT, "stat");
    orig_lstat = (int (*)(const char *, struct stat *))dlsym(RTLD_DEFAULT, "lstat");
    orig_access = (int (*)(const char *, int))dlsym(RTLD_DEFAULT, "access");
    orig_fopen = (FILE *(*)(const char *, const char *))dlsym(RTLD_DEFAULT, "fopen");
    orig_getenv = (char *(*)(const char *))dlsym(RTLD_DEFAULT, "getenv");

    orig_sysctl = (int (*)(int *, u_int, void *, size_t *, void *, size_t))dlsym(RTLD_DEFAULT, "sysctl");
    orig_sysctlbyname = (int (*)(const char *, void *, size_t *, void *, size_t))dlsym(RTLD_DEFAULT, "sysctlbyname");
    orig_exit = (void (*)(int))dlsym(RTLD_DEFAULT, "exit");
    orig__exit = (void (*)(int))dlsym(RTLD_DEFAULT, "_exit");

    hook_rebind_symbol("_dyld_image_count", (void *)hooked_dyld_image_count, NULL);
    hook_rebind_symbol("_dyld_get_image_name", (void *)hooked_dyld_get_image_name, NULL);
    hook_rebind_symbol("_dyld_get_image_header", (void *)hooked_dyld_get_image_header, NULL);
    hook_rebind_symbol("_dyld_get_image_vmaddr_slide", (void *)hooked_dyld_get_image_vmaddr_slide, NULL);
    hook_rebind_symbol("dladdr", (void *)hooked_dladdr, NULL);

    hook_rebind_symbol("stat", (void *)hooked_stat, NULL);
    hook_rebind_symbol("lstat", (void *)hooked_lstat, NULL);
    hook_rebind_symbol("access", (void *)hooked_access, NULL);
    hook_rebind_symbol("fopen", (void *)hooked_fopen, NULL);
    hook_rebind_symbol("getenv", (void *)hooked_getenv, NULL);

    hook_rebind_symbol("sysctl", (void *)hooked_sysctl, NULL);
    hook_rebind_symbol("sysctlbyname", (void *)hooked_sysctlbyname, NULL);
    hook_rebind_symbol("exit", (void *)hooked_exit, NULL);
    hook_rebind_symbol("_exit", (void *)hooked__exit, NULL);

    hook_objc_method("NSFileManager", "fileExistsAtPath:", false, (IMP)hooked_fileExistsAtPath, &orig_fileExistsAtPath);
    hook_objc_method("CSDevice", "isJailBreak", true, (IMP)hooked_cs_isJailBreak, &orig_cs_isJailBreak);
    hook_objc_method("CSUtility", "isDebugger", true, (IMP)hooked_cs_isDebugger, &orig_cs_isDebugger);
}

void antiban_install_unity_hooks(uintptr_t unity_base) {
    if (!unity_base) return;

    // Refresh ObjC swizzles now that UnityFramework & CrashSight are loaded
    hook_objc_method("CSDevice", "isJailBreak", true, (IMP)hooked_cs_isJailBreak, &orig_cs_isJailBreak);
    hook_objc_method("CSUtility", "isDebugger", true, (IMP)hooked_cs_isDebugger, &orig_cs_isDebugger);

    // Note: __TEXT code-page patching is disabled by default so jailed/TrollStore
    // devices never hit EXC_BAD_ACCESS (CODESIGNING). Only patch if explicitly toggled.
    if (g_mod_cfg.antiban_yidun_hard_block) {
        hook_patch_ret_u32(unity_base + RVA_YIDUN_IS_RISK_ENABLED, 0);
    }
}
