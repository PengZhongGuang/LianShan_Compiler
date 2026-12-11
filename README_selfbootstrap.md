# 连山编译器 · 自举工程（LianShan Self-Bootstrap）

连山（LianShan）语言编译器的**自举工程**：编译器核心由连山语言自身编写，
经「C 侧引导 → 连山三层自举」达成不动点。

| 项 | 值 |
|---|---|
| 版本 | v0.1.0 |
| 目标平台 | x86_64-apple-darwin（macOS 13+） |
| 引导层 | C11（`GCC_ls_bin`，**预编译产物，本工程不含 C 源码**） |
| 目标语言 | 连山（LianShan） |
| 自举状态 | ✅ 不动点已达成（L2 == L3，除 `LC_UUID`） |
| 许可证 | MIT |

---

## 2026-12-10 绑定式调用文法检查 + 调用数量/名称校验（对齐 C 版 6.0.20）

**性质：** 语言规则收紧 + 有符号类型修正。对齐 C 版 `LianShan_GCC` commit `5903957`。

### 1. 首形参不能带标签
函数声明/实现的**首形参是位置式**（无标签），必须写成 `:(类型)变量名`。
写成 `func:ib:(类型)ib`（标签落在了首参位置）属非法 → 报 `该函数声明/实现不合法`。

```
// 正确
ls_bit64 func_ensure_cap:(IrBuilder*)ib{ ... }
ls_bit64 func_add:(ls_bit64)cap,ib:(ls_bit64)x{ ... }   // 首参无标签，第二形参带标签
```

### 2. 绑定式调用数量/名称校验
调用 `func_add:1,ib:2` 时，校验实参数量与形参一致、带标签实参的名称与形参标签一致，
不符分别报 `被调函数实参数量不对` / `被调函数实参名称不对`。
- parser 新增 `find_func_sig`（查同名函数签名）+ `check_call_rec`（递归遍历 AST 校验）。
- 校验期 `Parser.call_chk_module` 指向当前 module AST（0 = 不在校验）。
- 据此**全库修正 177 处**旧写法 `fn:首参标签:(类型)名` → `fn:(类型)名`（ir 133 / sema 42 / codegen 2）。

### 3. build_expr 返回有符号
`build_expr` 失败返回 `0-1` 哨兵，原返回类型 `ls_bit64`（无符号）导致调用方 `x < 0`
恒假、错误被吞。改为 `ls_bit64_symbol`（+ 26 处接收变量 + 3 处哨兵变量），错误传播生效。

### 测试
新增 `tests/protocol/61~64`：61 首参带标签报错 / 62 数量不对 / 63 名称不对 / 64 全对通过。

### 回归基线（零回归）
| 层 | 结果 |
|---|---|
| check-enum-sync | 6/0 |
| lexer | 119/0/33 |
| parser | 129/0/23 |
| sema | 141/0/11 |
| ir | 125/0/27 |
| codegen | 5/0 |

---

## 2026-12-08/09 架构重构：各层独立成库 + main 纯 driver

**性质：** 工程结构调整（非语言特性）。把原本「各层一个带 main 的大文件、互相整份拷贝」的结构，
改为「每层独立成库（`module xxx;` + `import`），main.ls 只做 driver」。

### 目录与职责
| 层 | 文件 | 形态 |
|---|---|---|
| lexer | `src/lexer_ls/lexer.ls` | 纯库，入口 `lexer_run` |
| parser | `src/parser_ls/parser.ls` | 纯库，入口 `parser_run` |
| sema | `src/sema_ls/sema.ls` | 纯库，入口 `sema_run` |
| ir | `src/ir_ls/ir.ls` | 纯库，入口 `ir_run`；`import sema` |
| codegen | `src/codegen_ls/codegen.ls` | 纯库，`import ir/sema/...` |
| ast_def | `src/ast_def_ls/ast_def.ls` | 纯库，AST 定义/工具 |
| main | `src/main_ls/main.ls` | **纯 driver**（823 行，import 各层） |

### 关键改动
1. **删除各层外壳** `main_lexer.ls` / `main_parser.ls` / `main_sema.ls` / `main_ir.ls`；
   入口统一在 `build/<层>/entry.ls` 由 Makefile 临时生成（`import xxx; ... return xxx_run(...)`）。
2. **codegen 由整份拷贝改为 import**：`codegen_x86_64.ls`（旧整份拷贝）→ `codegen.ls`（`module codegen;` + import）。
3. **删除 runtime/memory/platgen/platout 整批**：运行时与平台层全部归 **BaseLibrary** 工程，
   链接统一走 `libls_baselib.lslib` + `libls_platform.lslib`。
4. **文件名 == module 名**：`lexer_ls.ls→lexer.ls`、`parser_ls.ls→parser.ls`、`sema_ls.ls→sema.ls`、
   `ast_def_ls.ls→ast_def.ls`。
5. **Makefile** 重写：各层 `xxx-ls` 目标用临时 entry 编译；清理旧 runtime/platform 目标。

### 对拍基线（重构后复核）
| 层 | PASS | FAIL | SKIP |
|---|---|---|---|
| lexer | 119 | 0 | 33 |
| parser | 129 | 0 | 23 |
| sema | 141 | 0 | 11 |
| ir（--dump-ir 对 C 版） | 125 | 0 | 27 |

### 修复：or 链多臂 → SWITCH 分派（重构回归，已修）
- 现象：给 codegen 补 module-dir 后跑 ir 对拍，`020_or_chain` / `127_or_comprehensive` 两例 FAIL，
  多臂 or 链被编成 `CMP_EQ + JUMP_IF_NOT` 的 if 链，而非 C 版的 `SWITCH` 跳转表。
- 根因：C 版在 `parser.c` 解析完 or 链后调 `mark_or_chain_dispatch(chain)` 给 chain 打
  `AST_FLAG_OR_SWITCH(256)`，ir 据此生成 SWITCH。自举版把该逻辑放在 sema 的
  `parse_or_chain_transform`，但**重构删外层 `main_sema.ls` 时调用点丢失**，
  全工程无人调用 → 多臂 chain 没打 flag → ir 退化 if 链。
- 修复：将 `or_cond_is_eq_ident_int` / `or_body_is_terminal` / `or_body_has_stop_or` /
  `mark_or_chain_dispatch` 搬进 **parser.ls**（对齐 C 版放置层级），在 `or_chain_to_if`
  多臂分支 `return chain` 前调用；删除 sema 中同名的死实现（`parse_or_chain_transform` 整块）。
- 注意：ir 同时 import parser 与 sema，两处同名函数会生成重复 `.L_` 汇编标签 → 链接失败，
  故只能保留一份（parser）。

#### Makefile module-dir 补全
各层 `xxx-ls` 目标的 `--module-dir` 原先不全（缺 parser/ main_ls/ 等），重构后 import 链
需要全套目录，已补齐。codegen.ls 现为纯库（`import ir/sema/parser/...`），
已补 `codegen_run` 入口（委托 `codegen_cli`），Makefile 走临时 entry 编成可执行，
纳入 `layers-check`。codegen 对拍 `tests/codegen_ls/cases` 5/0 全过。

---

## 2026-12-04 自举版：补齐「标签形参 / 标签调用 / `&*p` 取址」（commit `2830c4c`）

**依据：** C 版 `src/parser/parser.c` 的 `parse_func_colon`、`src/ir/ir_builder.c` 的 `case AST_ADDR`（§2.1）。
**结果：** `tests/e2e` **130 通过 / 0 失败 / 21 跳过**；自举三层收敛（仅差 `LC_UUID`）；与 C 版逐例对拍一致。

### 1. 标签形参声明 `f:(T)a,b:(T)b{...}`
- `src/main_ls/main.ls` 新增 `parse_func_colon_ls`（结构照抄 C 版 `parse_func_colon`），
  置于 `parse_module` 之前；`parse_func` 里 `is_col` 分支改为「先算到变量再 `return`」。
- ⚠️ `or (cond) { return f(); }` 这种写法会把整函数剩余的 `return` 判为不可达 → 函数返回 0
  → 声明不进 AST → 链接报 `Undefined _main`。必须拆成「赋值到变量 + 顺序 `return`」。

### 2. 标签调用 `f:标签,标签`
- 原实现 `ast_set_int(p, a, label)` 会覆盖 COMPOUND 节点的 `op`（`3+b` 被毁成 `b`，
  实测 `add:3,b:4` 算出 98 而非 4）。
- 改为按**子节点序号**存 `Parser.arg_label_blk`（packed 块：`[0]`=ptr 数组，`[1]`=len 数组；
  `Parser` 已有字段已达 64 上限，故打包）。`build_call` 检测到标签后按形参名重排实参。

### 3. `&*p` 取址
- C 版 `AST_ADDR` 有两个分支：**§2.1**（base 是指针变量 → `IR_ADDR(p)`，与 `&p` 机器码一致）
  与**兜底**（`build_expr(p)`）。自举版原来只抄了兜底，导致 `**pp = &*p` 拿到的是
  「p 的值」而不是「p 的槽地址」→ `**pp = 42` 的 `STORE` 写到 `0xa` → 139。
- 补齐 §2.1：剥完 `*` 的 base 是局部指针变量 → `IR_ADDR`；是全局 `SYM_VAR` → `IR_GLOBAL`。

### 4. `ENSURE:(cond)` 前缀函数
- `parse_module` 里 `or (...) { ...; loopStop; }` 包住函数解析会让后续 `main` 丢失，
  改为「标志位 + 顺序 `or`」。

#### 4.1 ENSURE 返回协议：隐式返回值变量（2026-12-05 自举版同步完成）
- `ENSURE:(result > 0) T f(...)` 里**最左裸标识符**（非形参）= 协议返回值变量，函数首行等效 `T result = 0;`。
- 每个 `return X;` 展开为 `result = X; <ENSURE守卫>; return result;`；函数尾兜底 `return result;`。
- 撞形参 → 报错（返回协议只管返回值，形参用 REQUIRE）；函数体内显式声明同名 → 报错。
- 有协议变量时豁免「所有路径必须有 return」（兜底天然有）。
- 取最左标识符：`ensure_first_ident_id` / `ensure_ret_ident`（每次从 AST 现算，不存名字）。
- 详见 C 版文档 `LianShan_GCC/docs/函数契约协议_REQUIRE_ENSURE_设计.md`。

### 5. 清理
- 删除不再被调用的死函数：`parse_func_colon`、`parse_one_param_colon_chain/tail/finish`、
  `poc_entry_probe`；并补回被连带删掉的 `parse_block` / `parse_return`。

### ⚠️ 连山语法踩坑（写 `main.ls` 必看）
1. **`loop` 循环体内不能声明变量** —— `loop (...) { ls_bit64 x = 0; ... }` 会被当语法错，
   且**报错行号会飘到函数外**（表现为「函数返回类型的声明缺失」），极误导。声明挪到循环外。
2. **`or (cond) { ls_bit64 x = ...; }` 的声明会泄漏到外层作用域**，覆盖后面的同名变量。
3. **`ls_print_str_fd(fd, lit_ptr("..."), N)` 的 N 必须等于字面量字节数**，
   写错会读飞 → 编译器本身体现为诡异行为（调试时极难发现）。

---

## 2026-12-06 自举版：loop 语句**必须**以 `;` 结尾（推翻 2026-12-04 的「禁止」规则）

**依据：** C 版 `01e8b72`（`parser.c`），本次自举版对齐同一规则。

### 规则反转
- **旧（2026-12-04，作废）**：`loop (...) { ... }` 尾部**禁止**写 `;`（`just_closed_loop` 拦截报「不能写 ';'」）。
- **新（2026-12-06）**：`loop (...) { ... };` 是完整语句，**必须**以 `;` 结尾；缺失报「loop 循环体后缺少 ';'」，定位到 `loop` 关键字行。
  - 合法：`loop(;;;;){};`
  - 非法：`loop(;;;;){}`

### 改动
- `src/parser_ls/parser.ls` 与 `src/main_ls/main.ls`（内联解析器同源）：
  - 删 `just_closed_loop` 字段/初始化/`parse_stmt` 拦截
  - `parse_for`：循环体后 `match(TOK_SEMI)`，缺则 `set_error_ex` 报「loop 循环体后缺少 ';'」+ 多行 hint
- 整棵树裸 `loop {...}` 全部补 `;`（src + tests）
- **extern 修复（附带，必需）**：`main.ls` 与被 import 的 util 模块不能同时声明同一 `extern`
  （否则「函数重复定义」），故把 `main.ls` 里 util 已声明的 `ls_alloc/ls_alloc_p/ls_memcpy/ls_memset/ls_char_at` 注释掉，靠模块声明的全局可见性。

### 自举验证（三步法）
旧编译器只吃裸 loop、新规则要 `;`，故：
1. 造「宽容编译器」（`；` 可选，两种写法都吃）
2. 补 `;` + 改硬约束
3. 宽容编译器编带 `;` 源码 → bin2 → bin3，**bin2 == bin3 逐字节一致（去 LC_UUID）收敛**

⚠️ **遗留（下一轮处理）：** 新编译器的 `open` 导出 / 符号前缀行为与旧编译器有差异，
`scripts/ls_rt_alias.sh`（按旧行为写的）在 `make runtime` 会撞符号（`_ls_nprint_uint_to` 重复、
`_string_ls_ls_rt_*` 未定义）。根 `GCC_ls_bin` 待换新编译器 + runtime 构建脚本适配后，
`make main-ls-self` 才能整链通。本轮先交付编译器源码规则（本提交）。

---

## 2026-12-04 自举版：同步 C 版两处「报错飘移」修复

**依据：** C 版 `0b54b29`（`parser.c` + `sema.c`），本次仅改 C 侧 → 自举版对齐。

### 1. `loop (...) { ... };` 尾部多余 `;` 精准定位
- `src/parser_ls/parser.ls`：`ParserErr` 加 `just_closed_loop`；`parse_for` 解析完循环体置 1；
  `parse_stmt` 入口见裸 `TOK_SEMI` 即报「loop 循环体后不能写 ';'」，定位到该分号行。
- 原来会漂移到下一条语句 / 函数尾，报 `expected expression`。

### 2. 缺兜底 `return` 定位到 or 链（不再飘到签名行/函数尾）
- `src/main_ls/main.ls`（自举版 `main.ls` 含一份与 sema 同源的 `check_func_body`）：
  新增 `expr_truthy_const` / `stmt_always_exits` / `find_fallthrough_stmt` 三个函数，
  **原样对齐 C 侧 sema.c 语义**。
- ⚠️ 关键口径修正：旧自举版用 `body_has_return`（「存在任一 return」）判缺兜底，
  与 C 侧 `stmt_always_exits`（「所有路径都离开」）不一致，会把 or 链局部 return 误判为已兜底。
  本次改为 `stmt_always_exits` 判定，错误定位到「最后一条不必然离开」的语句（or 链 → `or` 行）。
- `src/sema_ls/sema.ls` 同步加 `find_fallthrough_stmt` 并改 `sema_add_error` 位置（默认走 main.ls 路径）。

**验证（自举三层）：**
- 三层自举收敛：去掉 `LC_UUID` 后逐字节一致（1122024 字节）。
- 三个诊断与 C 版**逐一对齐**：v4 缺 return → `3:5`；r7 多分支 or 缺兜底 → `5:5`；
  loop 后 `;` → `6:6`。
- **零回归对照**：改动前后 E2E 均 85/45/21、contract 均 11/6、protocol 均 20/28，
  完全一致（45/6/28 为自举版既有语法支持差距，与本次无关）。

---

## 2026-12-01 自举版 sema_ls：同步 C 版「bitGroup 单层字段数 >= 64 报错」

**依据：** C 版 `src/sema/sema.c` 的 `check_struct_decl`（C 版 commit `4d3b68c`）。

**改动（`src/sema_ls/sema.ls`）：**
- `check_struct_decl` 签名加 `Sema *s`（原签名没有 Sema，无法报错），调用点同步
- 新增字段数检查：`n_decl_fields = ast_child_count(p, d)`，`>= 64` 直接报错
  「<名字> 结构体中单层变量已经超过64最大值，请优化你的结构体（当前 N 个）」
- 新增 `struct_msg_over64`（拼名字+中文前后缀）、`sw_int_to_dec`（整数转十进制）

**⚠️ 连山字符串字面量含中文会炸**：中文直接写在函数体内会报 `expected expression`；
写进命名辅助函数就正常。遇到这类报错先把字面量挪进独立函数。

**验证（2026-12-01 18:40 复测，引导/对拍基准已换成 `GCC_ls_bin`）：**
- `sema-ls-diff`：**PASS 97 / FAIL 43 / SKIP 11** —— 换基准后暴露 43 个旧基准差异（见下）
- 旧基准（`ls_clang`）下：PASS 140 / FAIL 0 / SKIP 11
- `make test`：e2e 130/0/21 · or 46/0 · contract 17/0 · protocol 48/0
- 手工：65 字段用例报错文案与 C 版 `GCC_ls_bin` 逐字一致；63 字段正常

**⚠️ 基准切换的影响（待处理）：** `ls_clang` 弃用后，e2e / contract / protocol / sema
的基准全部换成 `GCC_ls_bin`（最新 C 版）。sema 对拍由此暴露 43 个差异，
属于「自举 sema 还没对齐到最新 C 语义」的欠账，需逐项跟进。

## 1. 简介

连山编译器把连山源文件（`.ls`）编译成 x86-64 Mach-O 可执行文件。

设计哲学：

- **面向 AI**：确定性、可证明、机器可读
- **零依赖**：不链接 libc
- **三值逻辑**：`ls_bit1_bit11` / `ls_bit1_bit23` 表达 `TRUE` / `FALSE` / `UNKNOWN`
- **Arena 内存**：无 `malloc/free`，用 `ls_alloc` / `ls_realloc`
- **自举**：编译器自身由连山语言编写，L2 与 L3 完全一致

---

## 2. ⚠️ 写连山代码第一铁律：`ls_bit64` 是无符号的

`ls_bit64`（以及 `ls_bit8/16/32`）**全部是无符号类型**。所以：

```lsc
ls_bit64 x = foo();      // foo 未找到时返回 -1
or (x < 0) { ... }       // ❌ 永远为假！0xFFFF... 无符号下是最大值
```

正确写法：

```lsc
ls_bit64_symbol x = foo();   // ✅ 有符号，-1 判定正常
or (x < 0) { ... }
```

**规则：任何「返回 -1 表示失败」的函数调用，接收变量必须声明为 `ls_bit64_symbol`。**

编译器内置防呆警告，看到下面这条**绝不能忽略**：

```
warn: `x` is `ls_bit64` (unsigned); comparing with 0/negative is always true or always false
hint: declare it as `ls_bit64_symbol` instead
```

---

## 3. ⚠️ 底层操作必须走 ls_function_generation

> ⚠️ **2026-12-08 迁出**：本节的 runtime/platgen 生成器已从自举工程删除，
> 移入 **BaseLibrary** 工程。连山代码里需要「内存操作 / 系统调用 / 字节读写」时，
> 改用 BaseLibrary 提供的 `ls_baselib` / `ls_platform`（链接 `libls_baselib.lslib`
> / `libls_platform.lslib`），不再在本工程内生成。

原因：连山没有内联汇编、没有 syscall 语法、没有字节指针，底层操作只能靠 `.s` 桥接。
这部分现在统一由 BaseLibrary 工程负责。

**边界（重要）**：`ls_function_generation` **只负责内存操作**。
字符串、格式化、文件、进程、网络等上层功能，用传统连山写法编写，不进生成器。

---

## 4. 两个必须知道的语义坑

1. **连山没有 NULL** —— 函数返回"无"时用 `0`。
   调用方若不区分「返回值」与「参数」，很容易把 `0` 当作内容打印出去，
   表现为**输出里凭空多一个 `\0`**。

2. **连山没有 `char*`** —— 字节串一律用 `ls_bit64` 地址 + 长度。
   字符串**不以 `\0` 结尾**，长度必须由调用方精确给出。
   长度多算 1 就会多打一个 `\0`，多算一个换行符就会多打一个换行 ——
   这是自举期间最常见的一类 bug。

---

## 5. 构建

### 依赖

- macOS 13+
- Apple clang 15+（用于汇编与链接）
- GNU make
- Python 3（仅部分校验脚本需要）

### 预编译产物（本工程不含 C 源码）

本工程**不包含 C 侧源码**，以下二进制随工程携带：

| 文件 | 说明 |
|---|---|
| `GCC_ls_bin` | C 侧编译器（第 0 层引导 + 官方对拍基准 + 生产编译，从 `LianShan_GCC` 同步） |
| `main_ls_bin3` | 自举侧最终产物 |

> ⚠️ **2026-12-06 起 `lsc` / `ls_clang` 全部弃用删除**（过期预编译产物，语义落后 C 版）。
> 所有引导 / 对拍 / 编译一律用 `GCC_ls_bin`；Makefile 与脚本不再引用二者。

`GCC_ls_bin` 缺失时 `make check-compilers` 会报错并提示从上游工程拷贝。

### 构建

```bash
make            # 校验预编译产物 + 构建 runtime/*.o
make test       # 端到端测试（E2E + or 能力 + 契约 + 协议）
make check      # 全量回归：clean + all + test + 各层对照
make clean      # 清理产物
```

---

## 6. 使用

```bash
./GCC_ls_bin input.ls -o output            # 编译
./GCC_ls_bin input.ls -S -o output.s       # 只生成汇编
./GCC_ls_bin input.ls -c -o output.o       # 只生成目标文件
./GCC_ls_bin input.ls -v -o output         # 详细输出
./GCC_ls_bin input.ls --module-dir <dir>   # 指定模块搜索目录
```

调试输出：

```bash
./GCC_ls_bin input.ls --dump-tokens -S -o /dev/null   # Token 流
./GCC_ls_bin input.ls --dump-ast    -S -o /dev/null   # AST
./GCC_ls_bin input.ls --dump-sema   -S -o /dev/null   # 符号表
./GCC_ls_bin input.ls --dump-ir     -S -o /dev/null   # IR
```

---

## 7. 目录结构

```
.
├── Makefile
├── README.md / AGENTS.md / LICENSE
├── GCC_ls_bin / main_ls_bin3    # 预编译产物（lsc / ls_clang 已弃用删除）
├── include/
│   └── lianshan.h              # C 侧对外 API（本工程未直接使用）
├── src/
│   ├── lexer_ls/               # 词法分析（连山）
│   ├── parser_ls/              # 语法分析 + AST（连山）
│   ├── sema_ls/                # 语义分析 + 符号表（连山）
│   ├── ir_ls/                  # 中间表示 + IR 构造（连山）
│   ├── codegen_ls/             # x86-64 代码生成（连山）
│   ├── main_ls/                # 驱动层（连山，三层自举的源文件）
├── scripts/
│   ├── cmp_exe_ignore_uuid.sh  # 不动点判据（忽略 LC_UUID 全文件比较）
│   ├── check_enum_sync.py      # 枚举一致性校验
│   ├── ls_rt_alias.sh          # runtime 符号别名
│   └── bootstrap_check.py      # 自举状态自检
├── tests/
│   ├── e2e/                    # 端到端测试
│   ├── contract/               # 调用点契约 @fun
│   ├── protocol/               # 函数协议 @名(...)
│   ├── lexer_ls/ parser_ls/ sema_ls/ ir_ls/ codegen_ls/ main_ls/  # 自举对照
│   ├── runtime/                # runtime 自举对照
│   ├── memory/                 # 内存层验证
│   └── platform/               # 平台层验证
└── tools/
    └── proof_dump              # 证明导出（预编译）
```

**生产文件铁律：** 所有生产文件引入和链接必须是生产文件。若缺文件就从自举文件中复制；
若自举文件中也没有，就在自举文件中新开发，测试通过后移入生产文件。

---

## 8. 编译流程

```
input.ls
    │
    ▼
[module_load]  ── 加载 + import 解析（DFS 后序：依赖在前、入口在后）
    │
    ▼
[lexer]        ── Token 流
    │
    ▼
[parser]       ── AST
    │
    ▼
[sema]         ── 符号表 + 类型检查 + 契约检查
    │
    ▼
[ir_builder]   ── IrFunc
    │
    ▼
[codegen]      ── x86-64 汇编（AT&T）
    │
    ▼
[clang -c]     ── .o
    │
    ▼
[ld + runtime/*.o] ── 可执行文件
```

模块链接顺序固定为：

```
start syscall print string arena file args mem process
```

---

## 9. 自举状态

| 阶段 | 连山版 | 验证 |
|---|---|---|
| lexer | ✅ `src/lexer_ls/lexer.ls` | `make lexer-ls-diff` |
| parser | ✅ `src/parser_ls/parser.ls` | `make parser-ls-diff` / `parser-ls-self` |
| sema | ✅ `src/sema_ls/sema.ls` | `make sema-ls-diff` |
| IR | ✅ `src/ir_ls/ir.ls` | `make ir-ls-diff` |
| codegen | ✅ `src/codegen_ls/codegen.ls` | `make codegen-ls-diff` |
| **驱动层 main** | ✅ `src/main_ls/main.ls` | `make main-ls-self`（三层不动点） |
| **runtime（S8）** | 📦 已迁至 BaseLibrary 工程 | 链接 `libls_baselib.lslib` |

### 9.1 三层自举验证

```bash
make main-ls-self
```

```
L1 = GCC_ls_bin 编译 main.ls    →  /tmp/main_ls_bin
L2 = /tmp/main_ls_bin  编译 main.ls  →  /tmp/main_ls_bin2
L3 = /tmp/main_ls_bin2 编译 main.ls  →  /tmp/main_ls_bin3
```

**判据**（两道，缺一不可）：

- **判据 A**：`scripts/cmp_exe_ignore_uuid.sh L2 L3` —— 除 `LC_UUID`
  （ld 每次随机生成，16 字节）外**全部字节一致**
- **判据 B**：`otool -t` 提取 `__text` 段，L2 与 L3 逐行一致

> ⚠️ 不要用 `cmp` 直接比整个文件 —— `LC_UUID` 必然不同，会误报。
> 也**不能只比 `__text`** —— 那样只能证明代码相同，证明不了元数据相同。
>
> L1 与 L2 大小必然不同（C 版与自举版寄存器分配策略不同），这是正常的，
> **判据只看 L2 vs L3**。

### 9.2 runtime 自举（S8）

> ⚠️ **2026-12-08 已迁出**：runtime / memory / platform（`src/runtime_ls`、`src/memory_ls`、
> `src/platout_ls`、`src/platgen`）已从本工程删除——运行时归 **BaseLibrary**，
> 平台库/基础库各自独立工程，统一以 `libls_baselib.lslib` / `libls_platform.lslib` 提供。
> 源码保留在 `LianShan_BaseLibrary`（gen/ 与 src/）。下表为历史记录，仅供追溯。

| 模块 | 原连山版位置 | 内容 |
|---|---|---|
| `mem` | `src/runtime_ls/mem.ls` | `memcpy` / `memset`（纯循环，零 syscall） |
| `string` | `src/runtime_ls/string.ls` | `strlen` / `strcmp` / `strncmp` / `strcpy` / `strncpy` / `char_at` |
| `args` | `src/runtime_ls/args.ls` | `argv_at` |
| `arena` | `src/runtime_ls/arena.ls` | `alloc` / `realloc` / `reset` / `cap` / `used` |
| `print` | `src/runtime_ls/print.ls` | `int_to_buf` / `hex_to_buf`（格式化，零 syscall） |
| `file` | `src/runtime_ls/file.ls` | `open` / `read` / `close` |
| `process` | `src/runtime_ls/process.ls` | `dup` / `dup2` / `fork` / `waitpid` / `exit` |

```bash
# 这些目标已随目录删除，迁至 BaseLibrary 工程
```
```

---

## 10. macOS 适配要点

| 项目 | Linux | macOS |
|---|---|---|
| 入口符号 | `_start` | `start`（无下划线） |
| C 符号前缀 | 无 | `_main` / `_ls_print_str` |
| 系统调用号 | `N` | `0x2000000 + N` |
| syscall 第 4 参数 | `rcx` | **`r10`** |
| 汇编器 | `as --64` | `clang -c` |
| 链接器 | `ld` | `ld -ld_classic -platform_version macos 13.0 13.0` |
| 不支持指令 | — | `.type` / `.size` / `.note.GNU-stack` |
| 段名 | `.text` / `.data` | `__TEXT,__text` / `__DATA,__data` |

---

## 11. 输出系统

连山不支持 `printf`（变参 + 运行时格式串解析 + 依赖 libc），改为定长显式接口：

| 层 | 方式 | 用途 |
|---|---|---|
| 辅助 | `ls_print_str` / `ls_print_int` / `ls_print_hex` / `ls_print_ln` | 人类可读输出 |
| 定点 | `ls_print_fixed(x, scale)` | 无浮点时的定点输出 |
| 浮点 | `ls_print_float(x)` | SSE 路径 |

---

## 12. 常用开发命令

```bash
# ---- 自举单模块 ----
make lexer-ls        && make lexer-ls-diff
make parser-ls       && make parser-ls-diff && make parser-ls-self
make sema-ls         && make sema-ls-diff
make ir-ls           && make ir-ls-diff
make codegen-ls      && make codegen-ls-diff

# ---- 三层自举（耗时约 6 分钟）----
make main-ls-self

# ---- runtime / 平台层 ----
# 已迁至 BaseLibrary 工程，本工程不再包含

# ---- 各层对照 ----
make layers-check
```

---

## 13. 待办

- [ ] runtime 连山版 `.o` 实际替换 C 版 `.o`（目前"行为等价"已达成，"切换"未做）
- [ ] 摆脱 libSystem 依赖（`fork` / `execve` / `waitpid` / `exit` 目前仍转发宿主）
- [ ] `start.s` / `syscall.s` / 浮点 print —— 连山语言无法表达，需等内联汇编或 intrinsics
- [ ] Arena 动态扩容（`ls_realloc` 目前是"新分配 + 复制"）
- [ ] 指针算术通用形式 `p + var`（目前仅 `p + imm`）
- [ ] 多维数组 + strides
- [ ] `ls_printf`（编译期格式化）
- [ ] 能力系统 / 哈希体系
