# DEV_NOTES.md — 连山编译器开发记录

> 记录关键决策、教训、已知缺陷、验证判据。按时间倒序，最新的在最上面。

---

## 2026-11-13 15:56 — runtime_ls/print.ls 契约补齐（commit `b0c76ce`）

### 改动
`src/runtime_ls/print.ls` 8 个 open 函数补返回契约（+8 / -8）：

| 函数 | 契约 |
|---|---|
| `ls_nprint_int` / `_uint` / `_hex` / `_strn` / `_int_to` / `_uint_to` / `_str_fd` | `return @(n >= 0);` |
| `ls_nprint_ln` | `return @(1 == 1);` |

- 编译 0 error（原 16 条契约错全消失）
- `ls_print_str` / `ls_print_str_fd` **保持原样不包 `@`**（避开 Bug-穿透-01）

### 关键发现：规则 A 早已是 OR 逻辑
`src/main.ls` L5619+ 的规则 A 判据是 `has_call_c == 0 && has_ret_c == 0`
→ **只加返回契约即可同时满足规则 A + 规则 B，main.ls 一行未改。**

### ★ 关键流程：print.o 必须走 ls_rt_alias.sh
```
手搓 `./lsc print.ls -c -o print.o` → U _ls_print_str → 链接失败（make test 崩到 13/126）
正路：rm runtime/print.o && make runtime USE_LS_RUNTIME=1
      → lsc 编 /tmp/ls_rt_build/print.ls → ls_rt_alias.sh 从 print.s 摘 9 个
        _ls_print_* 定义 + .L_* 数据符号 → ld -r 合并 → 11424 字节，全 T
```
`ls_rt_alias.sh` 第 150-178 行的 `print)` 分支就是干这个的（awk 按标签摘函数体）。

### USE_LS_RUNTIME 纠正（重要）
`Makefile:77` → `USE_LS_RUNTIME ?= 1`（**默认 1，连山版**）。
记忆里「两条模式规则抢同一目标，.s 永远赢」**是错的**——它是 `ifeq` 包着的两套 recipe，不是规则竞争。
切换目标：`make runtime-ls-switch` / `make runtime-c-switch`。

### 两边 print.o 现状（配置差异，非 bug）

| 位置 | 大小 | 来源 | 一句话 |
|---|---|---|---|
| `runtime/print.o` | 11424 | `USE_LS_RUNTIME=1` + 跳板 | 父工程，`make test` 用 |
| `Lian Shan Compiler/runtime/print.o` | 9480 | `.s` 基线（`USE_LS_RUNTIME=0`） | `make bin3` 用 |

### 三方同源（新基线）
```
sha256  ce3354f958643c93d9e3db7ef9b533316ddae3fac349f329ccda8a423c901a60
大小    1,080,544 字节（原 1,080,696，**少 152 字节**）
        lsc / Lian Shan Compiler/lsc / main_ls_bin3 / build/bin3_lsc3
```
152 字节缩小来自「连山版 runtime `.o` 链接」（mem / string / args 被重编为 .ls 版），
功能等价，`make test` **131/8/21** 确认。第 3 层两次独立跑 sha256 相同 → 自举不动点仍在。

### 遗留
- `arena.ls` 16 个契约：受 `BUG-静态数组越界.md` 阻塞
- `Lian Shan Compiler/runtime/print.o`：等该目录 Makefile 的 `USE_LS_RUNTIME` 切到 1 时同步
- strict 契约欠账 8 个测试文件（056/091/092/093/094/095/096/099）

---

## 2026-11-13 15:41 — 本日收尾状态

### 当前产物（三处同源）

```
sha256  017cbe0998a935676258fc849aa4abdd9f213b0b22ab2d21f00c84f9b8976ad2
  大小  1,080,696 字节
  lsc                            （生产侧 / 根目录）
  Lian Shan Compiler/lsc
  main_ls_bin3                   （自举起点 / 根目录）
```

自举不动点已验证：两次独立跑 `make bin3`，第 3 层产物 **sha256 完全相同**（`017cbe09…`）。

### 回归基线

| 项 | 结果 |
|---|---|
| `make test` | **131 / 8 / 21**（通过/失败/跳过） |
| `make bin3` | rc=0，三层除 LC_UUID 外一致 |
| 8 个 FAIL | `056_import` `091_uint128` `092_ls_env` `093_ls_region` `094_ls_cap` `095_ls_hash` `096_ls_determ` `099_ls_spec` —— 全是 strict 契约既有欠账，非回归 |

> 历史基线演变：`130/9/21`（strict 首次引入）→ `131/8/21`（本次，`272_entermust_const_ok` 转 PASS）

---

## 一、三侧铁律（长期有效）

### 三侧定义

| 侧 | 定义 | 根目录产物 |
|---|---|---|
| 生产侧 | `Lian Shan Compiler/*.*` | `lsc` |
| C 侧 | 文件夹名**没有** `_ls` + 后缀 `*.c`/`*.h`/`*.s` | `ls_clang`（gcc 编 `*.c`） |
| 自举侧 | 除 `Lian Shan *` 外、文件夹名有 `*_ls` / `*.ls` 的 | `main_ls_bin3`（三层自举最后一层） |

### 核心规则

1. **主要修改侧 = 生产侧**，产物放根目录 `lsc`
2. **功能调整** → C 侧对齐 → 自举侧再对齐；**纯结构/性能优化** → 不同步
3. 验证方式：「C 版 lsc 编一次做对照 → 新编译器三层自举 → 比对」，**不是**去改 C 版凑验证
4. `Lian Shan Compiler` 独立自己的 Makefile；C 侧与自举侧共用父工程 Makefile
5. **三侧对齐标准：要错都错，要对都对**。失败 < 10 个继续推进；三侧相同失败 → 测试文件问题，上报

### 生产侧流程

```
lsc 编 Lian Shan Compiler/src/main.ls → Lian Shan Compiler/lsc
  ↓ 测试 Lian Shan Compiler/tests/*.* 通过
  ↓ 覆盖根目录 lsc
  ↓ Lian Shan Compiler/src/main.ls → 覆盖 src/main_ls/main.ls
```

### 自举侧流程

```
ls_clang 编 → main_ls_bin → 编 → main_ls_bin2 → 编 → main_ls_bin3（部署到根目录）
```

---

## 二、当前已知缺陷

### Bug-穿透-01（P1）

`@ls_print_str(str_v, len_v);` 在 `contract_func_build_call` 里生成**真实 `callq _ls_print_str`** 而非 `IR_CALL`。

- **根因猜测：** `contract_scan_in_body` 把无表达式传参的 `@f(...)` 登记为穿透目标；`func_build` 不区分「同模块内定义」vs「extern」
- **现状：** 路径 A（全无表达式）已加「跳过穿透 + stderr 提示」，功能未实现
- **待查：** `trav_add` 是否应只登记同模块内定义的函数

### Bug-静态数组越界（P1，阻塞 arena 契约）

详见 `docs/BUG-静态数组越界.md`。

### strict 契约欠账（P2）

8 个 e2e 测试文件未写契约：`056_import` `091_uint128` `092_ls_env` `093_ls_region` `094_ls_cap` `095_ls_hash` `096_ls_determ` `099_ls_spec`

### runtime 库契约欠账（P2）

`src/runtime_ls/*.ls`（mem / string / args / print / file / process / arena）全部未写契约。
目前靠 `touch runtime/*.o` 维持，**不能重编**。

- `print.ls` 8 个 open 函数 / 16 条契约缺失（最小，可优先）
- `arena.ls` 16 个函数 / 32 条契约缺失，且会触发静态数组越界 bug

### `test_parser` 段错误（P3，预存）

`tests/unit/test_parser.c:62 ast != NULL` 失败 + SIGSEGV，`HEAD d69056a` worktree 上同样复现 → 预存 bug，不阻塞。

### TOK_AT 37/38 技术债（P3）

- 自举侧 `main.ls` `bitSort TokenKind` 里 `TOK_AT = 37`
- C 侧 `src/lexer/token.h:71` `TOK_AT = 38`
- 两边各自内部自洽，仅跨侧比较 token 数值会错位。已在源码加注释登记。

---

## 三、函数数演化链（阶段 2 → 阶段 3）

| commit | 阶段 | 函数数 | 净增 |
|---|---|---|---|
| `098aef8` | 阶段 2 完成 | 374 | 基线 |
| `6b28311` | 3.1 `control_assign_build` | 378 | +4 |
| `d85e232` | 3.2 `var_array_struct_build_decl` | 385 | +7 |
| `be356ff` | 3.3 `control_parse_stmt` | 391 | +6 |
| `af646cb` | 3.4 `expr_operator_build_binary` | 396 | +5 |
| `ce43bdb` | 3.5 `ir_module_build` | 399 | +3 |
| `584141b` | 3.6 `func_build` | 404 | +5 |
| `95e69ae` | 3.7 `contract_func_build_call` | **407** | +3 |

拆分后最长函数只剩 49 行（`func_build`，是分发器）。

---

## 四、拆分函数的验证判据（6 条 + 3 条加强）

### 基础 6 条（每个 commit 必跑）

1. `../main_ls_bin3 src/main.ls -S -o /tmp/t.s` → 0 error
2. 三层自举：`../main_ls_bin3 src/main.ls -o build/main_ls_bin_re1` → re1 编 re2 → re2 编 re3
3. `bash scripts/cmp_exe_ignore_uuid.sh build/main_ls_bin_re2 build/main_ls_bin_re3` → PASS
4. `LSC="$(pwd)/build/main_ls_bin_re3" bash tests/run_case.sh` → 基线不变
5. `python3 ~/.openclaw/workspace_Zihua/work/rename/cmp_proof.py` → 6 用例 6 一致
6. `python3 scripts/ls_map_current_layout.py src/main.ls --out /tmp/xx.json` → 函数列表只多新增、原有零丢失

### 加强 3 条

7. **缩进检查**：函数体内顶格 `or (` 数量必须为 0
8. **产物对比法**：用拆分前基线编译器与拆分后三层产物分别编译同一测试程序，`cmp_exe_ignore_uuid` PASS（直接证明 vreg 编号顺序没变）
9. **负向用例逐例对比**：对 `tests/protocol/` 的负向用例，比的不是「成功失败」，而是**报错是否逐字相同**

---

## 五、血泪教训（写代码前必读）

### 1. 连山对同名函数不报错

3.4 里新增 `operator_is_cmp_op`，编译 **0 error**，但函数数只 +5 不是 +6 —— 文件里早有一个一模一样的。

**规则：拆分前必须 `ls_scan_calls.py` 查目标函数名，重复定义直接 exit 2。**

### 2. 外壳剥离「二侧差一」

剥离 `or (k == TOK_XXX) { ... };` 外壳时，`br_end` 返回的是 `};` 那一行索引，
`body[s+1:e]` 只剥了首行，末行 `};` 还在 —— 正确是 `body[s+2:e]`。

**规则：拆完必须扫全部分支，不能抽前 N 行看。**

### 3. 缩进不要 strip4

函数体片段搬到新函数时，原内层 4 缩进保持不变。误做 strip4 会导致全部顶格。
**编译能过**，但扫描器会把顶格 `or (` 误判成假函数（出现单字母名字如 `r` 就是信号）。

### 4. 多段切分必须用行号集合断言

初版 3.5 段落边界重叠（段1 141..156 vs 段2 155..165）。
→ 加 `len(covered) == 三段行数和`，直接拦住。

### 5. 有副作用的调用只能在一处

拆分 `var_array_struct_build_decl` 时，`diag_record` 只能在分发函数执行一次。
方案 B（前置只在分发函数做，各分支重算纯读取部分）vs 方案 A（各自重算全部）—— **选 B**。

### 6. `nm -S` 的 size 不可信

那是编译器自己写进符号表的，编译器有 bug 时 size 也是错的。
**比对指令必须 `otool -tV` 数行。**

### 7. 管道陷阱

`cmd | head` 的 `$?` 是 `head` 的。必须 `${PIPESTATUS[0]}` 或先重定向到文件再取 `$?`。

### 8. `|| true` 是红旗

它会让「一直坏着」伪装成「一直好的」（platform-gen 的旧坑）。
看到就警惕。

### 9. 中文字符串长度必须按 UTF-8 字节数

一个汉字 3 字节。历史上 38 处写成字符数 → 输出混入 `\x00` →
`grep` 遇 NUL 静默变「Binary file matches」，排查极难。
`scripts/check_str_len.py --fix` 可自动修。

### 10. 心算不可信

验证 `return` 退出码前一律用 python 算：`python3 -c "print(expr & 255)"`。
历史上至少 4 次 8 位截断算错，浪费大量时间。

### 11. 结构体按值传参/返回丢字段

- 按值传参只传部分字段 → **必须用指针**
- 作返回值字段丢失 → **必须用输出指针**

### 12. 连山不支持嵌套成员访问

`r.tl.x` → `member base must be identifier`。

### 13. 编译 0 error ≠ 正确

3.6 里 `func_build_params` 搬出后缺 `ls_bit64 i = 0;` 声明，
编译**不报错**，但 IR 构建期 fail（`IB_ERR_BUILD_CALL`）。
必须跑到生成可执行文件才算验证。

---

## 六、常用命令

```bash
# 工作目录（路径含空格，所有命令必须加引号）
cd "/Users/zihua/Desktop/QingHeTian_CC 1.0/Lian Shan Compiler"

# 编译单文件
../lsc src/main.ls -S -o /tmp/t.s

# 三层自举
make bin3

# 查函数调用点 / 检测重复定义
python3 scripts/ls_scan_calls.py src/main.ls <func_name>

# 扫函数布局
python3 scripts/ls_map_current_layout.py src/main.ls --out /tmp/layout.json

# 按函数对比汇编
python3 scripts/compare_asm_by_func.py /tmp/before.s /tmp/after.s

# 字符串长度检查
python3 scripts/check_str_len.py <file> --fix

# 回归测试
make test                  # 131/8/21
bash tests/run_case.sh     # 生产侧测试
```

---

## 七、脚本清单（`Lian Shan Compiler/scripts/`）

| 脚本 | 用途 |
|---|---|
| `ls_rename_funcs.py` | 按映射表重命名函数（支持注释、形参保护、前向声明） |
| `ls_map_current_layout.py` | 扫函数/结构体/前向声明 → JSON |
| `ls_reorder_by_zone.py` | 按 17 区规划布局 |
| `ls_apply_reorder.py` | 零丢失应用重排 |
| `ls_scan_calls.py` | 查函数前向声明/定义/调用点，重复定义 exit 2 |
| `compare_asm_by_func.py` | 按函数名分段对比 .s |
| `check_str_len.py` | 中文字符串长度检查 + 自动修复 |

---

## 八、17 区定义

| 区 | 前缀 | 职责 |
|---|---|---|
| 1 | `util_` | 通用工具 |
| 2 | `ast_` | 抽象语法树 |
| 3 | `tok_` | 记号 |
| 4 | `lex_` | 词法 |
| 5 | `symtab_` | 符号表 |
| 6 | `type_` | 类型 |
| 7 | `var_` | 变量 |
| 8 | `array_` | 数组 |
| 9 | `struct_` / `enum_` | 结构体枚举 |
| 10 | `func_` | 函数 |
| 11 | `expr_` | 表达式 |
| 12 | `operator_` | 运算 |
| 13 | `control_` | 控制流 |
| 14 | `contract_` | 契约 |
| 15 | `ir_` | 中间表示发射 |
| 16 | `err_` / `diag_` | 诊断 |
| 17 | `flow_` / `loader_` / `parser_` / `sema_` / `codegen_` | 主流程 |

---

## platform.o 预编产物（2026-11-13 19:10，E5-a）

### 现状

`runtime/platform.o` 是 **2026-11-13 15:55 人工预编产物**，不是 `make` 自动生成的。

| 项 | 值 |
|---|---|
| 文件大小 | 21624 字节 |
| `nm | grep -c ' T _ls_plat_'` | **64**（52 个来自 .ls 连山实现 + 12 个 `_raw` 来自 .s 汇编） |
| 生成方式 | 人工跑 `cp facade` → `cp module` → `lsc -c` → `clang -c *.s ×2` → `ld -r` |
| 用的 lsc | **strict 契约之前的版本** |

### 问题

`Lian Shan Platform/src/ls_platform_x86_64_macos.ls` 里 **52 个 `open` 函数一条契约都没写**
（`grep -c 'return @(' ` → 0）。当前 lsc 编它：

```
rc=1，104 错
error: 25:6: open 函数有参数时必须写函数契约 @被调函数(传参)     ← 规则 A（码 51）
error: 25:6: open 非 ls_void 函数必须写返回契约 return @(条件);   ← 规则 B（码 52）
... 52 个函数 × 2 = 104
```

根 Makefile 原规则 `$(PLATFORM_RT_OBJ): $(PLATFORM_MODULE) $(TARGET)` 依赖 `$(TARGET)`（lsc 二进制），
**只要换了 lsc，`make runtime` 就必须重编 platform.o → 必炸**。
（此前一直靠 mtime 侥幸活着：`PLATFORM_MODULE` mtime 是 11-10 14:46，比 .o 老，make 不重编。）

### 临时处置（E5-a，已落地）

根 Makefile 的 `$(PLATFORM_RT_OBJ)` 规则改成「echo + test -f」跳过自动重编：

```make
$(PLATFORM_RT_OBJ): $(PLATFORM_MODULE) $(TARGET)
	@echo "  ⚠️  platform.o 用预编产物（平台层 52 契约欠账，见 DEV_NOTES.md）"
	@test -f $(PLATFORM_RT_OBJ) || { echo "错误：runtime/platform.o 不存在，无法跳过。"; ... exit 1; }
```

性质说明（**两条必须分清**）：

1. **不是「临时绕过」**（touch mtime 那种骗法）——是**规则层面显式跳过**，源码 mtime 变了也不重编。
2. **是「承认它是人工产物」** —— `make clean` 删掉后，recipe 明确报错并指向本文档，
   不会静默重编炸掉。

### 根治方案（待单独立项）

改 **`src/platgen/` 生成器**，让它在生成 `ls_platform_x86_64_macos.ls` 时，
给 52 个函数自动带上契约：

- 计数/大小类（`align_up` / `clz` / `ctz` / `popcount` / `strlen` …）→ 真契约 `return @(r >= 0);`
- 指针/状态类（`mmap` / `memcpy` / `open` / `read` …）→ 占位 `return @(1 == 1);`

**不要直接改生成物**（`Lian Shan Platform/src/ls_platform_x86_64_macos.ls`），下次重新生成会被覆盖。

### 历史依据

爸爸 2026-11-10 定调：

> platform 本来就没有做，是临时用的。以后会单独立项做 platform

所以当前阶段不为平台层补契约做长期投入。

---

## 自举侧 C2 补丁（2026-11-13 19:20）

### 为什么需要补丁

`src/main_ls/` 整个目录在 **`.gitignore:37`** 被忽略 —— 它是父工程的自举侧**工作目录**，设计上不进版本库。

后果：C2 修复在自举侧 `src/main_ls/main.ls` 的改动**只存在于工作区**，`git checkout` / 清理 / 重装都会丢失。

### 补丁文件

**`src/main_ls_c2.patch`**（仓库根，与 `src/` 同级）

放仓库根而不是 `Lian Shan Compiler/docs/`，因为：
- `Lian Shan Compiler/docs/` 是**生产侧**文档目录
- 这个补丁是**父工程自举侧**的改动，混在一起会模糊两侧边界
- `src/main_ls_c2.patch` 名字一眼能看出是 `src/main_ls/` 的补丁

### 补丁内容（三处，31 行增删）

| 位置 | 改动 |
|---|---|
| `check_call_t` 约 4849–4862 | `frs` / `frc` / `rcp` / `rip` / `rmp` / `rml` / `rit` 全部 `p.` → `fp.`；加 `fn_node >= fp.ast_cap` 和 `cnt > 32` 两道防护 |
| `parser_new` 约 9657–9660 | `func_req_start` / `func_req_count` 后加 2 行 `ls_memset(..., 0, abytes)` |
| `parser_new` 约 9671–9679 | `req_cond` / `req_msg_ptr` / `req_msg_len` / `req_is_pre` / `req_is_type_form` / `req_type_ast` / `req_init_ast` / `req_name_ptr` / `req_name_len` 各加 1 行 `ls_memset(..., 0, 128)` |

### 恢复方法

在仓库根执行：

```bash
git apply src/main_ls_c2.patch
# 或（不依赖 git）
patch -p1 < src/main_ls_c2.patch
```

反向撤销：

```bash
git apply --reverse src/main_ls_c2.patch
```

已验证：`git apply --check --reverse src/main_ls_c2.patch` 通过（补丁与当前工作区文件匹配）。

### 与生产侧的关系

生产侧 `Lian Shan Compiler/src/main.ls` 的同样修复**已正常提交**（commit `57c1954`），那份是权威版本。
本补丁只是把自举侧工作区改动留个痕，防止丢失。

---

## 待办清单（2026-11-13 19:28 登记）

### TODO-1：契约谓词在 `ls_bit64` 上的系统性缺陷

**现象**：`return @(r >= 0);` 对 `ls_bit64` 返回值**恒真** —— `ls_bit64` 无符号，`-1` 就是 `0xFFFFFFFFFFFFFFFF`，`>= 0` 成立。

**影响面（全局，不只 arena）**：

| 文件 | 契约条数 |
|---|---|
| `src/memory_ls/arena.ls` | 6 条（`ar_used` / `ar_chunks` / `ar_capacity` / `ar_n_alloc` / `ar_n_bytes` / `ar_layer_init_size`） |
| `src/memory_ls/mem_slot.ls` | 20+ 条 |
| `src/memory_ls/mem_chunk.ls` | 5 条 |
| 其他 memory_ls / runtime_ls 模块 | 同类写法 |

**性质**：这些契约**约束力为 0**，等价 `1 == 1`。但写法和 `1 == 1` 不同，制造了「看起来有约束」的假象。

**当前处置（爸爸 2026-11-13 19:16 裁决 C 案）**：保留 `r >= 0` 写法（与 memory_ls 46 条统一），记 TODO，等谓词设计支持后统一返工。不用 A 案（全改 `1 == 1`），因为局部改会制造 arena 与 mem_slot 写法不一致。

**根治方向（3 条，待设计）**：

1. 谓词支持 `ls_bit64_symbol` 强转（`@((ls_bit64_symbol)r >= 0)`）—— 但 grammar.md §7.6 只允许「单一比较」，强转算不算「单一」需定
2. 谓词支持「无符号非负」专用语法（如 `@(r is_nonneg)`）—— 新语法，需设计
3. 谓词支持「指针有效性」（arena 10 个占位契约的根治线）

### TODO-2：生产侧 `Lian Shan Compiler/src/memory_ls/` 整体是父工程旧快照

**事实**：`Lian Shan Compiler/src/memory_ls/`（生产侧）与 `src/memory_ls/`（父工程）**不是同一份文件**：

| 文件 | 生产侧 | 父工程 | 差异 |
|---|---|---|---|
| `arena.ls` | 10629 字节，**0 契约** | 10629+ 字节，**16 契约** | 未同步 |
| `mem_slot.ls` | 6499 字节（14:50） | +154 行改动 | 未同步 |
| `mem_chunk.ls` | 4389 字节（14:49） | +27 行改动 | 未同步 |
| `mem_hdr.ls` | 4773 字节（14:49） | +97 行改动 | 未同步 |
| `mem_ptr.ls` | 2847 字节（14:55） | +20 行改动 | 未同步 |
| `mem_realloc.ls` | 6075 字节（14:56） | +7 行改动 | 未同步 |
| `mem_dump.ls` | 4568 字节（14:55） | +6 行改动 | 未同步 |

**当前影响**：`Lian Shan Compiler/Makefile` 的 `MEM_SRC := $(SRC)/memory_ls`（第 18 行）指向**生产侧的旧内存层**，第 87 行 `sed ... "$(MEM_SRC)/arena.ls" > $(OUT)/ls_rt/arena_core.ls`。
所以生产侧 `make bin3` 编的 `runtime/arena.o` 用的是**旧内存层**（0 契约，能编过，strict 不检查）。

**性质**：生产侧 runtime 链**没坏**（能用旧内存层编过），但和父工程不同步。这是两条独立构建链，不是 bug，是待对齐。

**待办**：评估是否需要把父工程内存层的改动同步到生产侧。

### TODO-3：`Lian Shan Compiler/bin3_lsc3` 是误提交残留

**事实**：`bin3_lsc3` 是 commit `57c1954` 里 `git add -A` 顺带提交的（我本意只提交 C2 相关，但它那时正好在 untracked 里）。

**当前状态**：当前自举起点是**本目录 `./lsc`**（`BOOTSTRAP := ./lsc`，2026-11-15 拆脚手架改动，见 `docs/BOOTSTRAP.md`）。`bin3_lsc3` 是 `make bin3` 的部署产物，已加进 `Lian Shan Compiler/.gitignore`，不入库。

**为什么暂时保留**：`make bin3` 会 `rm -f` 后重新生成，但现在 `make bin3` 是坏的（见 `BUG-自举侧语句级函数契约.md`），生成不了。删了会让工作区显示 `D`，人看到会困惑。

**待办**：`@ir_emit_mov_imm` 修复后，`make bin3` 恢复生成能力，再决定是否清掉这个文件（或加进 `.gitignore`）。

---

---

*维护：子华*
