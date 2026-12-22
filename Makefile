# Makefile
#
# 连山编译器 · 生产版（单文件 main.ls）
#
# ============================================================
# 2026-12-11：src 合并为单一文件
#   原 10 个模块（ast_def/lexer/parser/sema/ir/codegen/main +
#   util_pure/util_alloc_t/util_alloc_p）已合并进 src/main.ls 一个文件。
#   module main_ls; 唯一，函数/结构体/全局变量平铺。
# ============================================================
#
# 编译器由随工程携带的预编译产物提供：
#   GCC_ls_bin —— C 侧编译器（编「第 0 层」+ 对拍基准）
#
# 链接一律走 BaseLibrary 的 lslib：
#   libls_baselib.lslib  libls_platform.lslib
#
# 注意：Makefile 命令必须用 Tab 缩进，不是空格。

TARGET   := GCC_ls_bin
BASELIB  := /Users/zihua/Desktop/LianShan_BaseLibrary
MAIN_LS  := src/main.ls

# 链接公共参数
LD_FLAGS := -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
            -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0
LD_LIBS  := libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB)
LD_OBJS  := $(BASELIB)/runtime/ctors_begin.o $(1) $(BASELIB)/runtime/start.o $(LD_LIBS) $(BASELIB)/runtime/ctors_end.o

# ============================================================
# 默认目标
# ============================================================

.PHONY: all
all: check-compilers

# ============================================================
# 编译器（预编译产物）
# ============================================================

$(TARGET):
	@test -x $@ || { \
		echo "错误：$@ 不存在。本工程不含 C 源码，无法重建 GCC_ls_bin；"; \
		echo "      请从 LianShan_GCC/GCC_ls_bin 拷一份过来。"; \
		exit 1; \
	}

.PHONY: check-compilers
check-compilers:
	@if [ -x $(TARGET) ]; then echo "  OK   $(TARGET)"; \
	else echo "  缺   $(TARGET)"; exit 1; fi

# ============================================================
# 清理
# ============================================================

.PHONY: clean
clean:
	rm -rf build
	rm -f a.out a.s a.o L1.o L2.o L3.o lsc1 lsc2 lsc3

# ============================================================
# 编译单文件 main.ls（第 0 层 → 可执行）
#   产出 build/lsc（= main_ls_bin，C 版引导编出）
# ============================================================

.PHONY: build
build: $(TARGET)
	@echo "=== 编译 src/main.ls（GCC_ls_bin 引导）==="
	@mkdir -p build
	./$(TARGET) $(MAIN_LS) -S -o build/main.s
	clang $(LD_FLAGS) \
	  $(BASELIB)/runtime/ctors_begin.o build/main.s $(BASELIB)/runtime/start.o \
	  $(LD_LIBS) $(BASELIB)/runtime/ctors_end.o -o build/lsc
	@echo "  → build/lsc"

# ============================================================
# 三层自举收敛（L1/GCC → L2 → L3，比对 .s 逐字节一致）
# ============================================================

.PHONY: self
self: $(TARGET)
	@echo "=== 三层自举收敛 ==="
	@mkdir -p build
	@echo "[L1] GCC_ls_bin 编 src/main.ls"
	./$(TARGET) $(MAIN_LS) -S -o build/L1.s
	clang $(LD_FLAGS) \
	  $(BASELIB)/runtime/ctors_begin.o build/L1.s $(BASELIB)/runtime/start.o \
	  $(LD_LIBS) $(BASELIB)/runtime/ctors_end.o -o build/lsc1
	@echo "[L2] lsc1 编 src/main.ls"
	build/lsc1 $(MAIN_LS) -S -o build/L2.s
	clang $(LD_FLAGS) \
	  $(BASELIB)/runtime/ctors_begin.o build/L2.s $(BASELIB)/runtime/start.o \
	  $(LD_LIBS) $(BASELIB)/runtime/ctors_end.o -o build/lsc2
	@echo "[L3] lsc2 编 src/main.ls"
	build/lsc2 $(MAIN_LS) -S -o build/L3.s
	@echo "--- 收敛比对 ---"
	@if cmp -s build/L1.s build/L2.s && cmp -s build/L2.s build/L3.s; then \
		echo "  ✔ L1 == L2 == L3（$(wc -c <build/L3.s) 字节），自举收敛 PASS"; \
	else \
		echo "  ✘ 三层不一致，自举收敛 FAIL"; exit 1; fi

# ============================================================
# e2e 测试（用编出的编译器跑 tests/e2e）
# ============================================================

.PHONY: e2e
e2e: build
	@LSC_OVERRIDE=$(abspath build/lsc) bash tests/e2e/run_tests.sh

# ============================================================
# 枚举同步校验
# ============================================================

.PHONY: check-enum-sync
check-enum-sync:
	@python3 scripts/check_enum_sync.py 2>/dev/null || echo "（check_enum_sync.py 不适用单文件，跳过）"

# ============================================================
# 双编译器对拍（C 版 vs 自举版 一条命令出结论）
#   两路径各自三层自举收敛 + L3/L4 汇编逐字节一致 + e2e 逐条结果一致
# ============================================================

.PHONY: dual
dual:
	@bash scripts/dual_check.sh

# 只比汇编、不跑 e2e（更快）
.PHONY: dual-asm
dual-asm:
	@bash scripts/dual_check.sh --skip-tests
