# Makefile
#
# 连山编译器 · 自举工程
#
# 本工程只保留编译器本体的 6 层（每层一个 .ls）+ main_ls：
#   src/lexer_ls   src/parser_ls   src/sema_ls   src/ir_ls
#   src/codegen_ls src/ast_def_ls  src/main_ls
#
# 2026-12-08 清理：已删除 src/runtime_ls src/memory_ls src/platout_ls src/platgen
#   （运行时归 BaseLibrary，平台库/基础库各自工程，已在 BaseLibrary 的 lslib 里）。
#   随之删除依赖它们的旧目标（runtime / platform-* / memory-test / runtime-ls-*）。
#
# 编译器由随工程携带的预编译产物提供：
#   GCC_ls_bin —— C 侧编译器（官方对拍基准 + 编「第 0 层」）
#
# 链接一律走 BaseLibrary 的 lslib：
#   libls_baselib.lslib  libls_platform.lslib
#
# 注意：Makefile 命令必须用 Tab 缩进，不是空格。

TARGET   := GCC_ls_bin
BASELIB  := /Users/zihua/Desktop/LianShan_BaseLibrary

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
	else echo "  缺   $(TARGET)"; \
		echo "错误：缺少预编译产物 $(TARGET)"; exit 1; fi

# ============================================================
# 清理
# ============================================================

.PHONY: clean
clean:
	rm -rf build
	rm -f a.out a.s a.o

# ============================================================
# 枚举同步校验（C 头文件 vs .ls enum 声明）
# ============================================================

.PHONY: check-enum-sync
check-enum-sync:
	@python3 scripts/check_enum_sync.py

.PHONY: check-soa-sync
check-soa-sync:
	@python3 scripts/check_soa_sync.py


# ============================================================
# 自举 lexer（纯库，被上层 import，不带 main）
# 入口：build/lexer_ls/entry.ls 临时生成，转调 lexer_run
# ============================================================

LEXER_LS := src/lexer.ls
LEXER_BIN := build/lexer_ls/lexer_ls_bin

.PHONY: lexer-ls
lexer-ls: $(TARGET)
	@echo "=== 编译自举 lexer（纯库 lexer.ls + build/ 临时入口）==="
	@mkdir -p build/lexer_ls
	@printf 'module lexer_entry;\nimport lexer;\nopen ls_bit64 main:(ls_bit64)argc,argv:(ls_bit64)argv{ return lexer_run:argc,argv:argv; }\n' > build/lexer_ls/entry.ls
	./$(TARGET) build/lexer_ls/entry.ls --module-dir src -c -o build/lexer_ls/lexer_ls.o
	clang -o $(LEXER_BIN) -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
	  -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
	  $(BASELIB)/runtime/ctors_begin.o build/lexer_ls/lexer_ls.o $(BASELIB)/runtime/start.o \
	  libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB) \
	  $(BASELIB)/runtime/ctors_end.o
	@echo "  → $(LEXER_BIN)"

.PHONY: lexer-ls-diff
lexer-ls-diff: lexer-ls
	@CODEGEN_BIN=$(abspath $(LEXER_BIN)) bash tests/lexer_ls/run_diff.sh

.PHONY: lexer-ls-test
lexer-ls-test: lexer-ls
	@echo "=== 运行自举 lexer ==="
	$(LEXER_BIN)


# ============================================================
# 自举 parser（纯库）
# ============================================================

PARSER_LS := src/parser.ls
PARSER_BIN := build/parser_ls/parser_ls_bin

.PHONY: parser-ls
parser-ls: $(TARGET)
	@echo "=== 编译自举 parser（纯库 parser.ls + build/ 临时入口）==="
	@mkdir -p build/parser_ls
	@printf 'module parser_entry;\nimport parser;\nopen ls_bit64 main:(ls_bit64)argc,argv:(ls_bit64)argv{ return parser_run:argc,argv:argv; }\n' > build/parser_ls/entry.ls
	./$(TARGET) build/parser_ls/entry.ls --module-dir src -c -o build/parser_ls/parser_ls.o
	clang -o $(PARSER_BIN) -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
	  -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
	  $(BASELIB)/runtime/ctors_begin.o build/parser_ls/parser_ls.o $(BASELIB)/runtime/start.o \
	  libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB) \
	  $(BASELIB)/runtime/ctors_end.o
	@echo "  → $(PARSER_BIN)"

.PHONY: parser-ls-diff
parser-ls-diff: parser-ls
	@PARSER_BIN=$(abspath $(PARSER_BIN)) bash tests/parser_ls/run_diff.sh

.PHONY: parser-ls-self
parser-ls-self: parser-ls
	@PARSER_BIN=$(abspath $(PARSER_BIN)) bash tests/parser_ls/run_self.sh


# ============================================================
# 自举 sema（纯库）
# ============================================================

SEMA_LS := src/sema.ls
SEMA_BIN := build/sema_ls/sema_ls_bin

.PHONY: sema-ls
sema-ls: $(TARGET)
	@echo "=== 编译自举 sema（纯库 sema.ls + build/ 临时入口）==="
	@mkdir -p build/sema_ls
	@printf 'module sema_entry;\nimport sema;\nopen ls_bit64 main:(ls_bit64)argc,argv:(ls_bit64)argv{ return sema_run:argc,argv:argv; }\n' > build/sema_ls/entry.ls
	./$(TARGET) build/sema_ls/entry.ls --module-dir src -c -o build/sema_ls/sema_ls.o
	clang -o $(SEMA_BIN) -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
	  -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
	  $(BASELIB)/runtime/ctors_begin.o build/sema_ls/sema_ls.o $(BASELIB)/runtime/start.o \
	  libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB) \
	  $(BASELIB)/runtime/ctors_end.o
	@echo "  → $(SEMA_BIN)"

.PHONY: sema-ls-diff
sema-ls-diff: sema-ls
	@SEMA_BIN=$(abspath $(SEMA_BIN)) bash tests/sema_ls/run_diff.sh


# ============================================================
# 自举 ir（纯库）
# ============================================================

IR_LS := src/ir.ls
IR_BIN := build/ir_ls/ir_ls_bin

.PHONY: ir-ls
ir-ls: $(TARGET)
	@echo "=== 编译自举 ir（纯库 ir.ls + build/ 临时入口）==="
	@mkdir -p build/ir_ls
	@printf 'module ir_entry;\nimport ir;\nopen ls_bit64 main:(ls_bit64)argc,argv:(ls_bit64)argv{ return ir_run:argc,argv:argv; }\n' > build/ir_ls/entry.ls
	./$(TARGET) build/ir_ls/entry.ls --module-dir src -c -o build/ir_ls/ir_ls.o
	clang -o $(IR_BIN) -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
	  -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
	  $(BASELIB)/runtime/ctors_begin.o build/ir_ls/ir_ls.o $(BASELIB)/runtime/start.o \
	  libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB) \
	  $(BASELIB)/runtime/ctors_end.o
	@echo "  → $(IR_BIN)"

.PHONY: ir-ls-diff
ir-ls-diff: ir-ls
	@bash tests/ir_ls/run_diff.sh


# ============================================================
# 自举 codegen（纯库 codegen.ls，import ir/sema/parser/...）
# 入口：build/codegen_ls/entry.ls 临时生成，转调 codegen_run
# ============================================================

CODEGEN_LS := src/codegen.ls
CODEGEN_BIN := build/codegen_ls/codegen_ls_bin

.PHONY: codegen-ls
codegen-ls: $(TARGET)
	@echo "=== 编译自举 codegen（纯库 codegen.ls + build/ 临时入口）==="
	@mkdir -p build/codegen_ls
	@printf 'module codegen_entry;\nimport codegen;\nopen ls_bit64 main:(ls_bit64)argc,argv:(ls_bit64)argv{ return codegen_run:argc,argv:argv; }\n' > build/codegen_ls/entry.ls
	./$(TARGET) build/codegen_ls/entry.ls \
	  --module-dir src \
	  -c -o build/codegen_ls/codegen_ls.o
	clang -o $(CODEGEN_BIN) -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
	  -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
	  $(BASELIB)/runtime/ctors_begin.o build/codegen_ls/codegen_ls.o $(BASELIB)/runtime/start.o \
	  libls_baselib.lslib libls_platform.lslib -Wl,-rpath,$(PWD) -Wl,-rpath,$(BASELIB) \
	  $(BASELIB)/runtime/ctors_end.o
	@echo "  → $(CODEGEN_BIN)"

# 单文件：make codegen-ls-diff FILE=tests/e2e/001_return.ls
.PHONY: codegen-ls-diff
codegen-ls-diff: codegen-ls
	@if [ -z "$(FILE)" ]; then \
		echo "❌ 必须显式指定单个文件，例如："; \
		echo "   make codegen-ls-diff FILE=tests/e2e/001_return.ls"; \
		exit 2; \
	fi
	@CODEGEN_BIN=$(abspath $(CODEGEN_BIN)) bash tests/codegen_ls/run_diff.sh $(FILE)

# 逐个跑 tests/codegen_ls/cases/*.ls
.PHONY: codegen-ls-diff-all
codegen-ls-diff-all: codegen-ls
	@CODEGEN_BIN=$(abspath $(CODEGEN_BIN)) bash tests/codegen_ls/run_diff.sh --list


# ============================================================
# 各层对照总入口
# ============================================================

.PHONY: layers-check
layers-check: check-enum-sync check-soa-sync lexer-ls-diff parser-ls-diff sema-ls-diff ir-ls-diff codegen-ls-diff-all
