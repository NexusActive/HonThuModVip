// gamerac_mod/src/hook_engine.c — Mach-O fishhook rebinding, ARM64 inline patch, ObjC swizzle
#include "hook_engine.h"
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <libkern/OSCacheControl.h>
#include <string.h>
#include <stdlib.h>

// Max tracked rebindings so we don't allocate per call
typedef struct {
    const char *name;
    void       *replacement;
    void      **original;
} RebindEntry;

#define MAX_REBINDS 64
static RebindEntry g_rebinds[MAX_REBINDS];
static int g_rebind_count = 0;

#ifndef MH_DYLIB_IN_CACHE
#define MH_DYLIB_IN_CACHE 0x80000000u
#endif

static void rebind_symbols_for_image(const struct mach_header *header, intptr_t slide) {
    if (!header || header->magic != MH_MAGIC_64) return;
    if (header->flags & MH_DYLIB_IN_CACHE) return;
    const struct mach_header_64 *mh = (const struct mach_header_64 *)header;

    const struct symtab_command *symtab_cmd = NULL;
    const struct dysymtab_command *dysymtab_cmd = NULL;
    const struct segment_command_64 *linkedit_seg = NULL;

    uintptr_t cur = (uintptr_t)mh + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmd == LC_SYMTAB) {
            symtab_cmd = (const struct symtab_command *)lc;
        } else if (lc->cmd == LC_DYSYMTAB) {
            dysymtab_cmd = (const struct dysymtab_command *)lc;
        } else if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, SEG_LINKEDIT) == 0) {
                linkedit_seg = seg;
            }
        }
        cur += lc->cmdsize;
    }

    if (!symtab_cmd || !dysymtab_cmd || !linkedit_seg || dysymtab_cmd->nindirectsyms == 0) return;

    uintptr_t linkedit_base = (uintptr_t)slide + linkedit_seg->vmaddr - linkedit_seg->fileoff;
    const struct nlist_64 *symtab = (const struct nlist_64 *)(linkedit_base + symtab_cmd->symoff);
    const char *strtab = (const char *)(linkedit_base + symtab_cmd->stroff);
    const uint32_t *indirect_symtab = (const uint32_t *)(linkedit_base + dysymtab_cmd->indirectsymoff);

    cur = (uintptr_t)mh + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, SEG_DATA) != 0 && strcmp(seg->segname, "__DATA_CONST") != 0) {
                cur += lc->cmdsize;
                continue;
            }
            const struct section_64 *sects = (const struct section_64 *)((uintptr_t)seg + sizeof(struct segment_command_64));
            for (uint32_t s = 0; s < seg->nsects; s++) {
                uint32_t stype = sects[s].flags & SECTION_TYPE;
                if (stype != S_LAZY_SYMBOL_POINTERS && stype != S_NON_LAZY_SYMBOL_POINTERS) continue;
                if (sects[s].size == 0) continue;

                uint32_t indirect_offset = sects[s].reserved1;
                uint32_t count = (uint32_t)(sects[s].size / sizeof(void *));
                void **ptrs = (void **)((uintptr_t)slide + sects[s].addr);

                for (uint32_t j = 0; j < count; j++) {
                    if (indirect_offset + j >= dysymtab_cmd->nindirectsyms) break;
                    uint32_t symidx = indirect_symtab[indirect_offset + j];
                    if (symidx == INDIRECT_SYMBOL_ABS || symidx == INDIRECT_SYMBOL_LOCAL ||
                        symidx == (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS)) {
                        continue;
                    }
                    if (symidx >= symtab_cmd->nsyms) continue;
                    uint32_t strx = symtab[symidx].n_un.n_strx;
                    if (strx >= symtab_cmd->strsize) continue;
                    const char *sym_name = strtab + strx;
                    if (sym_name[0] != '_') continue;

                    for (int r = 0; r < g_rebind_count; r++) {
                        if (strcmp(sym_name + 1, g_rebinds[r].name) == 0) {
                            if (g_rebinds[r].original && *g_rebinds[r].original == NULL && ptrs[j] != g_rebinds[r].replacement) {
                                *g_rebinds[r].original = ptrs[j];
                            }
                            kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)&ptrs[j], sizeof(void *), FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                            if (kr == KERN_SUCCESS) {
                                ptrs[j] = g_rebinds[r].replacement;
                            }
                        }
                    }
                }
            }
        }
        cur += lc->cmdsize;
    }
}

static bool is_target_rebind_image(const char *img_name) {
    if (!img_name || strstr(img_name, ".app/") == NULL) return false;
    if (strstr(img_name, "GameracMod") != NULL) return false;
    return strstr(img_name, "UnityFramework") != NULL ||
           strstr(img_name, "CrashSight") != NULL ||
           strstr(img_name, "LLHSDKCoreKit") != NULL ||
           strstr(img_name, "/IGame-Vietnam") != NULL;
}

bool hook_rebind_symbol(const char *symbol_name, void *replacement, void **out_original) {
    if (!symbol_name || !replacement || g_rebind_count >= MAX_REBINDS) return false;
    if (out_original) *out_original = NULL;
    g_rebinds[g_rebind_count].name = symbol_name;
    g_rebinds[g_rebind_count].replacement = replacement;
    g_rebinds[g_rebind_count].original = out_original;
    g_rebind_count++;

    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *img_name = _dyld_get_image_name(i);
        if (!is_target_rebind_image(img_name)) continue;
        rebind_symbols_for_image(_dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i));
    }
    return true;
}

uintptr_t hook_find_image_base(const char *image_substr) {
    if (!image_substr) return 0;
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, image_substr) != NULL) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

static bool write_text_bytes(uintptr_t addr, const void *bytes, size_t len) {
    kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)(addr & ~0xFFFULL), 0x2000, FALSE,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    if (kr != KERN_SUCCESS) return false;
    memcpy((void *)addr, bytes, len);
    sys_icache_invalidate((void *)addr, len);
    vm_protect(mach_task_self(), (vm_address_t)(addr & ~0xFFFULL), 0x2000, FALSE,
               VM_PROT_READ | VM_PROT_EXECUTE);
    return true;
}

bool hook_inline_jump(uintptr_t target_addr, void *replacement) {
    if (!target_addr || !replacement) return false;
    // LDR X16, #8 (0x58000050); BR X16 (0xD61F0200); .quad replacement
    uint32_t stub[4];
    stub[0] = 0x58000050u;
    stub[1] = 0xD61F0200u;
    uint64_t dst = (uint64_t)(uintptr_t)replacement;
    memcpy(&stub[2], &dst, sizeof(dst));
    return write_text_bytes(target_addr, stub, sizeof(stub));
}

bool hook_patch_ret_u32(uintptr_t target_addr, uint32_t ret_val) {
    if (!target_addr || ret_val > 0xFFFFu) return false;
    // MOV W0, #ret_val; RET
    uint32_t insns[2];
    insns[0] = 0x52800000u | (ret_val << 5);
    insns[1] = 0xD65F03C0u;
    return write_text_bytes(target_addr, insns, sizeof(insns));
}

bool hook_patch_ret_void(uintptr_t target_addr) {
    if (!target_addr) return false;
    uint32_t ret_insn = 0xD65F03C0u;
    return write_text_bytes(target_addr, &ret_insn, sizeof(ret_insn));
}

bool hook_objc_method(const char *cls_name, const char *sel_name, bool is_class_method, IMP replacement, IMP *out_original) {
    if (!cls_name || !sel_name || !replacement) return false;
    Class cls = objc_getClass(cls_name);
    if (!cls) return false;
    SEL sel = sel_registerName(sel_name);
    Method m = is_class_method ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
    if (!m) return false;
    IMP orig = method_setImplementation(m, replacement);
    if (out_original) *out_original = orig;
    return true;
}
