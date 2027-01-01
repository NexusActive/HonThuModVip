# gamerac_mod/Makefile — iOS ARM64 Mod Menu + Anti-Ban Dylib
SDK     := $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CC      := clang
CXX     := clang++

ARCH    := -arch arm64 -miphoneos-version-min=15.0
SYSROOT := $(if $(SDK),-isysroot $(SDK),)
CFLAGS_C := $(ARCH) $(SYSROOT) -O2 -Wall -Wextra -Iinclude
CFLAGS   := $(CFLAGS_C) -fobjc-arc
LDFLAGS  := $(ARCH) $(SYSROOT) -dynamiclib -install_name @executable_path/Frameworks/GameracMod.dylib \
           -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics

SRCS_C  := src/hook_engine.c
SRCS_MM := src/antiban.mm src/game_mods.mm src/mod_menu.mm src/entry.mm
OBJS    := $(SRCS_C:.c=.o) $(SRCS_MM:.mm=.o)

TARGET  := build/GameracMod.dylib

all: $(TARGET)

build:
	mkdir -p build

$(TARGET): build $(OBJS)
	$(CXX) $(OBJS) $(LDFLAGS) -o $@

%.o: %.c
	$(CC) $(CFLAGS_C) -std=c11 -c $< -o $@

%.o: %.mm
	$(CXX) $(CFLAGS) -std=c++17 -c $< -o $@

clean:
	rm -rf build $(OBJS)

.PHONY: all clean
