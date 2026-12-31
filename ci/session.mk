# Session C and modified Lua use their original ICK revision. The shared
# Android makefile supplies the target, sysroot and installed compiler rules.
ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
include $(ROOT)/.aici-platform/ick-android/Makefile
SOURCE := $(ROOT)/app/src/main/c
LUA := $(ROOT)/.session-lua
POLICY := $(ROOT)/policy/quiz-session.lua
OBJECTS := $(ROOT)/build/session/$(ABI)
LUA_PIN := 87306483cec50f8c750a22dda1d0742246fad756
FLAGS = $(ICK_NDK_BASE_FLAGS) -D__ANDROID_API__=26 -D__ANDROID_MIN_SDK_VERSION__=26 -I"$(SOURCE)" -I"$(LUA)" -std=c17 -O2 -Wall -Wextra -Werror -fPIC -ffunction-sections -fdata-sections

# The r27 assembler rejects the divided syntax emitted by this older ICK.
ifeq ($(ABI),armeabi-v7a)
FLAGS += -masm-syntax-unified
endif

.PHONY: session
session: check-compiler
	test "$(ICK_REVISION)" = 515c0f29fe6e2e96e10495fbaf25da93532e7722
	test "$$(git -C "$(LUA)" rev-parse HEAD)" = "$(LUA_PIN)"
	test -z "$$(git -C "$(LUA)" status --porcelain)"
	grep -Fx 'Pkg.Revision = 27.2.12479018' "$(NDK)/source.properties"
	test ! -e "$(OBJECTS)"
	mkdir -p "$(OBJECTS)"
	"$(ICK_COMPILER)" $(FLAGS) -Wpedantic -Wconversion -Wshadow '-DTOKI_SESSION_SOURCE="$(POLICY)"' -S "$(SOURCE)/quiz_session.c" -o "$(OBJECTS)/quiz_session.s"
	"$(ICK_COMPILER)" $(FLAGS) -DMAKE_LIB -DLUA_USE_POSIX -S "$(LUA)/onelua.c" -o "$(OBJECTS)/icky-lua.s"
	"$(NDK_CC)" -x assembler -c "$(OBJECTS)/quiz_session.s" -o "$(OBJECTS)/quiz_session.o"
	"$(NDK_CC)" -x assembler -c "$(OBJECTS)/icky-lua.s" -o "$(OBJECTS)/icky-lua.o"
	"$(NDK_BIN)/llvm-objcopy" --dump-section ".toki_session_source=$(OBJECTS)/policy.lua" "$(OBJECTS)/quiz_session.o" "$(OBJECTS)/inspection.o"
	cmp "$(POLICY)" "$(OBJECTS)/policy.lua"
	"$(NDK_BIN)/llvm-nm" --defined-only "$(OBJECTS)/icky-lua.o" > "$(OBJECTS)/runtime.symbols"
	grep -E ' T lua_newstate$$' "$(OBJECTS)/runtime.symbols"
	"$(NDK_BIN)/llvm-nm" --defined-only "$(OBJECTS)/quiz_session.o" > "$(OBJECTS)/session.symbols"
	grep -E ' T quiz_session_apply$$' "$(OBJECTS)/session.symbols"
	"$(NDK_READELF)" -h "$(OBJECTS)/quiz_session.o" "$(OBJECTS)/icky-lua.o" > "$(OBJECTS)/abi.txt"
	test "$$(grep -c 'Class:.*$(ELF_CLASS)$$' "$(OBJECTS)/abi.txt")" = 2
	test "$$(grep -c 'Machine:.*$(ELF_MACHINE)$$' "$(OBJECTS)/abi.txt")" = 2
	sha256sum "$(ICK_COMPILER)" "$$("$(ICK_COMPILER)" -print-prog-name=cc1)" "$(NDK_BIN)/clang" "$(LUA)/onelua.c" > "$(OBJECTS)/producer.sha256"
	printf 'key\tvalue\nabi\t%s\ncompiler_stage\tick\nick_revision\t%s\nlua_revision\t%s\n' "$(ABI)" "$(ICK_REVISION)" "$(LUA_PIN)" > "$(OBJECTS)/pending.tsv"
	sha256sum "$(SOURCE)/quiz_session.c" "$(SOURCE)/quiz_session.h" "$(SOURCE)/quiz_model.h" "$(POLICY)" "$(OBJECTS)/quiz_session.o" "$(OBJECTS)/icky-lua.o" > "$(OBJECTS)/inputs.sha256"
	awk 'BEGIN {split("bridge_source session_header model_header policy_source bridge_object runtime_object", key)} {print key[NR] "_sha256\t" $$1} END {if (NR != 6) exit 1}' "$(OBJECTS)/inputs.sha256" >> "$(OBJECTS)/pending.tsv"
	cp "$(ROOT)/third_party/lua-LICENSE" "$(OBJECTS)/LUA-LICENSE"
	mv "$(OBJECTS)/pending.tsv" "$(OBJECTS)/source.receipt.tsv"
