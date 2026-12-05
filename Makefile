# unknown_Compiler —— 生产侧自举构建
#
# ★ 内部一律用相对路径，外部必须 cd 进来执行。
#   cd unknown_Compiler && make bin3
#
# 起点：./unkC（本目录，不入库，见 docs/BOOTSTRAP.md）
#
# target 分层：
#   unkC  —— 检查自举起点存在（不编译）
#   self  —— 自洽：./unkC 编 main.ls → unkC_new → unkC_new2，cmp 通过后覆盖 ./unkC
#   bin3  —— 发布产物：./unkC 编 main.ls 三层 → build/unkC{,2,3}，cmp(p2,p3) 后部署 unkC3
#
# ★ 本 Makefile 只引用本目录内文件，禁止触碰外部路径。
#   自举侧（src/main_ls/）构建由 scripts/bootstrap_self.sh 负责，不归本 Makefile 管。

OUT     := build
SRC     := src
RT_SRC  := $(SRC)/runtime_ls
MEM_SRC := $(SRC)/memory_ls
PLAT_SRC := $(SRC)/platform
PLAT_ASM := $(SRC)/platform_asm
RT_DIR  := runtime

# 自举起点（本目录，不入库）
BOOTSTRAP := ./unkC

# bin3 三层产物
BIN3_LSC  := $(OUT)/unkC
BIN3_LSC2 := $(OUT)/unkC2
BIN3_LSC3 := $(OUT)/unkC3

# self 中间产物
SELF_NEW  := $(OUT)/unkC_new
SELF_NEW2 := $(OUT)/unkC_new2
SELF_NEW3 := $(OUT)/unkC_new3

DEPLOY := unkC3

# runtime 模块：7 个无名语言 .ls + 2 个纯汇编 + platform.o
LS_RT_MODULES := mem string args arena print file process
RT_S_MODULES  := start syscall

RT_OBJ := $(addprefix $(RT_DIR)/,$(addsuffix .o,$(LS_RT_MODULES) $(RT_S_MODULES))) \
          $(RT_DIR)/platform.o

MEMORY_ASM := $(MEM_SRC)/mem_slot_x86_64_macos.s

PLATFORM_LS  := $(PLAT_SRC)/ls_platform.ls $(PLAT_SRC)/ls_platform_x86_64_macos.ls
PLATFORM_ASM := $(PLAT_ASM)/ls_platform_syscall_x86_64_macos.s \
                $(PLAT_ASM)/ls_platform_mmap_x86_64_macos.s \
                $(PLAT_ASM)/ls_platform_io_x86_64_macos.s

CC      ?= clang
ASFLAGS ?= -c -arch x86_64

.PHONY: unkC lsc self bin3 clean test test-h1

# ------------------------------------------------------------------
# 平台层 → runtime/platform.o（syscall/mmap 本体在 .s，必须 ld -r 合并）
# ------------------------------------------------------------------
$(RT_DIR)/platform.o: $(PLATFORM_LS) $(PLATFORM_ASM) $(BOOTSTRAP)
	@echo "  LS   $(PLAT_SRC)/ls_platform_x86_64_macos.ls → $@"
	@mkdir -p $(OUT)/plat $(RT_DIR)
	@cp $(PLAT_SRC)/ls_platform.ls $(OUT)/plat/ls_platform.ls
	@cp $(PLAT_SRC)/ls_platform_x86_64_macos.ls $(OUT)/plat/ls_platform_x86_64_macos.ls
	@$(BOOTSTRAP) $(OUT)/plat/ls_platform_x86_64_macos.ls -c -o $(OUT)/plat/platform.o
	@clang -c $(PLAT_ASM)/ls_platform_syscall_x86_64_macos.s -o $(OUT)/plat/syscall.o
	@clang -c $(PLAT_ASM)/ls_platform_mmap_x86_64_macos.s -o $(OUT)/plat/mmap.o
	@ld -r $(OUT)/plat/platform.o $(OUT)/plat/syscall.o $(OUT)/plat/mmap.o -o $@

# runtime/*.s → runtime/*.o（只能留汇编的模块）
$(RT_DIR)/%.o: $(RT_DIR)/%.s
	@mkdir -p $(RT_DIR)
	@echo "  AS   $< → $@"
	@$(CC) $(ASFLAGS) -o $@ $<

# runtime/<mod>.o ← src/runtime_ls/<mod>.ls
# ★ 必须用静态模式规则显式绑定，否则上面 .s 规则会抢走 .ls 目标
#   1. sed rt_ → ls_rt_（避免与 C 版 _ls_xxx 撞名）
#   2. 平台层 .ls 软链进临时目录（无名语言 import 只找同目录）
#   3. arena 特例：改 module 名 arena_core，并合并内存层状态槽 .s + 符号私有化
$(addprefix $(RT_DIR)/,$(addsuffix .o,$(LS_RT_MODULES))): $(RT_DIR)/%.o: $(RT_SRC)/%.ls $(BOOTSTRAP)
	@echo "  LS   $< → $@"
	@mkdir -p $(OUT)/ls_rt $(RT_DIR)
	@sed -E -e 's/(^|[^a-zA-Z0-9_])rt_/\1ls_rt_/g' $< > $(OUT)/ls_rt/$*.ls
	@ln -sf "$(abspath $(PLAT_SRC))/ls_platform.ls" $(OUT)/ls_rt/ls_platform.ls
	@ln -sf "$(abspath $(PLAT_SRC))/ls_platform_x86_64_macos.ls" $(OUT)/ls_rt/ls_platform_x86_64_macos.ls
	@if [ "$*" = "arena" ]; then \
		for m in mem_ptr mem_slot mem_hdr mem_chunk; do \
			ln -sf "$(abspath $(MEM_SRC))/$$m.ls" $(OUT)/ls_rt/$$m.ls; \
		done; \
		sed -e 's/^module arena;/module arena_core;/' "$(MEM_SRC)/arena.ls" > $(OUT)/ls_rt/arena_core.ls; \
		sed -e 's/^import arena;/import arena_core;/' "$(MEM_SRC)/mem_realloc.ls" > $(OUT)/ls_rt/mem_realloc.ls; \
		sed -i '' -e 's/^import arena;/import arena_core;/' $(OUT)/ls_rt/arena.ls; \
	fi
	@$(BOOTSTRAP) $(OUT)/ls_rt/$*.ls -c -o $(OUT)/ls_rt/$*.o
	@LS_RT_TMP="$(abspath $(OUT)/ls_rt)" sh scripts/ls_rt_alias.sh $* $(OUT)/ls_rt/$*.o $@
	@if [ "$*" = "arena" ] && [ -z "$(MEMORY_NO_EMBED)" ]; then \
		clang -c $(MEMORY_ASM) -o $(OUT)/ls_rt/arena_slot.o && \
		hide=""; \
		for sym in $$(nm -g $(OUT)/ls_rt/arena.o | grep " T " | awk '{print $$3}' | grep -E "^_(mp|ms|mh|mc|ar|mr)_" | grep -vE "^_ms_(slot_base|layer_bytes)$$"); do \
			hide="$$hide -unexported_symbol $$sym"; \
		done; \
		ld -r -o $(OUT)/ls_rt/arena_mem.o $(OUT)/ls_rt/arena_slot.o $(OUT)/ls_rt/arena.o $$hide && \
		ld -r -o $@ $(OUT)/ls_rt/arena_mem.o $(OUT)/ls_rt/arena_extra.o && \
		echo "      + 内存层状态槽 + $$(echo $$hide | wc -w | tr -d ' ') 个符号私有化"; \
	fi

# ------------------------------------------------------------------
# unkC：检查自举起点存在（不编译）
# lsc 保留为旧名别名，行为相同
# ------------------------------------------------------------------
unkC lsc:
	@test -x "$(BOOTSTRAP)" || { \
		echo "error: 缺自举起点 $(BOOTSTRAP)"; \
		echo "       首次须从 git 恢复或重建，见 docs/BOOTSTRAP.md"; \
		exit 1; }
	@echo "  OK   $(BOOTSTRAP) 存在（$$(ls -l $(BOOTSTRAP) | awk '{print $$5}') 字节）"

# ------------------------------------------------------------------
# self：生产侧自洽
#   ./unkC 编 main.ls  → unkC_new
#   unkC_new 编 main.ls → unkC_new2
#   cmp(unkC_new, unkC_new2) PASS → 覆盖 ./unkC = unkC_new2
#   FAIL → 保留旧 ./unkC，报错退出
#
# ★ 不依赖 $(RT_OBJ)：self 只编 main.ls 本身，不链接 runtime。
#   若依赖 $(RT_OBJ)，而 platform.o 又依赖 $(BOOTSTRAP)，
#   覆盖 unkC 的 mtime 会触发 8 个 .o 全量重建（实测产物稳定但纯浪费时间）。
# ------------------------------------------------------------------
self: unkC
	@test -f "$(SRC)/main.ls" || { echo "error: 缺 $(SRC)/main.ls"; exit 1; }
	@mkdir -p $(OUT)
	@rm -f $(SELF_NEW) $(SELF_NEW2) $(SELF_NEW3)
	@echo "=== self 第 1 层：$(BOOTSTRAP) → $(SELF_NEW) ==="
	@if ! $(BOOTSTRAP) "$(SRC)/main.ls" -o $(SELF_NEW) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 1 层失败"; exit 1; fi
	@test -f $(SELF_NEW) || { echo "  ❌ 第 1 层未产出"; exit 1; }
	@echo "=== self 第 2 层：$(SELF_NEW) → $(SELF_NEW2) ==="
	@if ! $(SELF_NEW) "$(SRC)/main.ls" -o $(SELF_NEW2) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 2 层失败"; exit 1; fi
	@test -f $(SELF_NEW2) || { echo "  ❌ 第 2 层未产出"; exit 1; }
	@echo "=== self 第 3 层：$(SELF_NEW2) → $(SELF_NEW3) ==="
	@if ! $(SELF_NEW2) "$(SRC)/main.ls" -o $(SELF_NEW3) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 3 层失败"; exit 1; fi
	@test -f $(SELF_NEW3) || { echo "  ❌ 第 3 层未产出"; exit 1; }
	@echo "=== 验证第 2/3 层等价（第 1 层是旧起点编的，不比 1/2）==="
	@ls -la $(SELF_NEW) $(SELF_NEW2) $(SELF_NEW3)
	@bash scripts/cmp_exe_ignore_uuid.sh $(SELF_NEW2) $(SELF_NEW3)
	@echo "=== 覆盖：$(SELF_NEW2) → $(BOOTSTRAP) ==="
	@cp $(SELF_NEW2) $(BOOTSTRAP)
	@chmod 700 $(BOOTSTRAP)
	@echo "  ✅ self 完成 → $(BOOTSTRAP)（$$(ls -l $(BOOTSTRAP) | awk '{print $$5}') 字节）"

# ------------------------------------------------------------------
# bin3：发布产物（3 层 + cmp(p2,p3) + 部署）
# ------------------------------------------------------------------
bin3: unkC $(RT_OBJ)
	@test -f "$(SRC)/main.ls" || { echo "error: 缺 $(SRC)/main.ls"; exit 1; }
	@mkdir -p $(OUT)
	@rm -f $(BIN3_LSC) $(BIN3_LSC2) $(BIN3_LSC3) $(DEPLOY)
	@echo "=== 自举第 1 层：$(BOOTSTRAP) → $(BIN3_LSC) ==="
	@if ! $(BOOTSTRAP) "$(SRC)/main.ls" -o $(BIN3_LSC) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 1 层失败"; exit 1; fi
	@test -f $(BIN3_LSC) || { echo "  ❌ 第 1 层未产出"; exit 1; }
	@echo "=== 自举第 2 层：$(BIN3_LSC) → $(BIN3_LSC2) ==="
	@if ! $(BIN3_LSC) "$(SRC)/main.ls" -o $(BIN3_LSC2) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 2 层失败"; exit 1; fi
	@test -f $(BIN3_LSC2) || { echo "  ❌ 第 2 层未产出"; exit 1; }
	@echo "=== 自举第 3 层：$(BIN3_LSC2) → $(BIN3_LSC3) ==="
	@if ! $(BIN3_LSC2) "$(SRC)/main.ls" -o $(BIN3_LSC3) 2>&1 | grep -E 'error:|FAILED'; then :; \
	 else echo "  ❌ 第 3 层失败"; exit 1; fi
	@test -f $(BIN3_LSC3) || { echo "  ❌ 第 3 层未产出"; exit 1; }
	@echo "=== 验证第 2/3 层等价 ==="
	@ls -la $(BIN3_LSC) $(BIN3_LSC2) $(BIN3_LSC3)
	@bash scripts/cmp_exe_ignore_uuid.sh $(BIN3_LSC2) $(BIN3_LSC3)
	@echo "=== 部署：$(BIN3_LSC3) → $(DEPLOY) ==="
	@cp $(BIN3_LSC3) $(DEPLOY)
	@chmod 700 $(DEPLOY)
	@echo "  ✅ 自举 3 层完成 → $(DEPLOY)（$$(ls -l $(DEPLOY) | awk '{print $$5}') 字节）"

clean:
	@rm -rf $(OUT) $(RT_DIR)/*.o $(DEPLOY)

# ------------------------------------------------------------------
# test：回归套件（用已部署的 ./unkC3 跑）
#   - run_case   生产侧用例
#   - smoke      冒烟
#   - h1_compat  h1 下标折叠兼容层锁（含 mutation 自检）
#   - tok_align  跨侧 TokenKind 对拍
#   - fail_matrix 报错矩阵（含既有 d03 待办）
# ------------------------------------------------------------------
test: test-h1
	@echo "=== run_case ==="
	@LSC="$(abspath $(DEPLOY))" bash tests/run_case.sh
	@echo "=== smoke ==="
	@LSC="$(abspath $(DEPLOY))" bash tests/smoke.sh
	@echo "=== tok_align ==="
	@bash tests/tok_align/check_tok_align.sh
	@echo "=== fail_matrix ==="
	@LSC="$(abspath $(DEPLOY))" bash tests/fail_matrix/run_matrix.sh || true

test-h1:
	@echo "=== h1_compat ==="
	@LSC="$(abspath $(DEPLOY))" bash tests/h1_compat/run.sh
