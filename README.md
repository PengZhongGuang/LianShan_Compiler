# unknown_Compiler（连山编译器 · 生产版）

连山（LianShan / 「无名语言」）编译器的**生产版**：用自举产物 `unkC3` 把
`src/main.ls` 编译成 macOS x86_64 可执行文件。本目录是「拆除脚手架后」的最终形态。

> 本文件对应《发布前工作清单》任务 6。Known Limitations 与清单待办一一对应。

---

## 1. 项目简介

- **语言：** 连山（无名语言）。关键字带 `bitGroup`（结构体）/ `bitSort`（枚举）/
  `bitNickName`（类型别名），无 `for`（用四段式 `loop`）、无 `if`（用 `or (...){}`）。
- **编译器：** 单文件 `src/main.ls`（约 17500 行），实现词法→语法→语义→IR→x86_64 代码生成全链路。
- **自举：** 编译器用自己编译自己，三层收敛后二进制稳定。
- **平台：** 目标 **macOS x86_64**（平台差异收口在 `src/platform/`，目前仅此一套实现）。
- **语言名：** 模块名 `main_ls`，CLI 名 `lsc`。

### 目录

| 路径 | 内容 |
|---|---|
| `src/main.ls` | ★ 编译器主文件（生产版真身） |
| `src/main_zj.ls` | 历史快照，**勿改勿用**（保留参考） |
| `src/runtime_ls/` | 运行时模块（mem/string/args/arena/print/file/process） |
| `src/memory_ls/` | 内存层（arena 分配器 + 槽位汇编） |
| `src/platform/` | 平台门面 `ls_platform.ls` + x86_64 macOS 实现 |
| `src/platform_asm/` | 系统调用 / mmap / io 汇编桥接 |
| `tests/` | 回归套件（见 §4） |
| `docs/` | 发布清单、技术债、核实对照等 |
| `unkC` | 自举起点（L2，引导器，不入库时从 git 恢复） |
| `unkC3` | ★ 发布产物（L3 自举产物，部署到用户） |
| `build/` | 构建中间产物 |

---

## 2. 构建

内部一律用相对路径，**必须 cd 进本目录执行**。

```bash
cd unknown_Compiler

# 检查自举起点存在
make unkC

# 自洽校验：unkC 编 main.ls 三层，cmp(2,3) 通过后覆盖 ./unkC
make self

# 发布产物：三层自举 + cmp(p2,p3) + 部署 unkC3
make bin3

# 全量回归
make test          # run_case + smoke + h1_compat + tok_align + fail_matrix
make test-h1       # 只跑 h1 兼容层锁
```

- `unkC`（起点）缺失时须从 git 恢复或重建（见 `docs/`）。
- 三层自举产物除 `LC_UUID` 外应字节一致（`scripts/cmp_exe_ignore_uuid.sh`）。

### 用法

```bash
./unkC3 input.ls -o output        # 编译
./unkC3 input.ls -S               # 只产汇编
./unkC3 input.ls --dump-ir        # 打印 IR
./unkC3 input.ls --dump-ast       # 打印 AST
```

---

## 3. Known Limitations

> 标注 ✅ 的条目在 2026-12-05 已修复，列出仅为对照；未标注的是**当前仍存在**的限制。

### 3.1 语言能力限制（当前仍存在）

- **平台单一：** 仅 **macOS x86_64**。aarch64 / Linux 未提供实现（平台层已留门面，无落地）。
- **无空块 `{}`：** 空函数体 / 空块报错（`无名语言不支持空块`）。
- **结构体字段不支持动态数组：** 只能用定长 `[N]`，`[]` 报错。
- **枚举非连续值：** 非常量表达式（如 `1 << 4`）作枚举值暂不支持，vval 沿默认递增。
- **无 `static` / `inline`：** 声明默认私有、函数默认内联；显式写 `static`/`inline` **报错**
  （公有请用 `open`）。
- **指针形参当循环变量会崩：** 用参数当 `for`/`loop` 循环变量会解析崩溃（MEMORY 铁律）。
- **函数参数 ≤ 11 个：** 超过静默丢参（实参 >6 走栈，拆成少量参数更稳）。
- **模块级变量对 import 方不可见：** 不能用 `foo.g_var`，多返回值须传输出缓冲指针。
- **`&arr[0]` 不支持：** 要指针用 `ls_alloc()` 或简单变量 `&x`。

### 3.2 已修复（2026-12-05，列此作对照）

- ✅ **BUILD_ERR 哨兵迁移：** `BUILD_ERR`→`IR_SLOT_NONE`（27 处纯改名）+ `ir_module_*` 补 status；
  `VAR_NOT_FOUND` 当前 0 处。（清单任务 1）
- ✅ **TOK_AT 跨侧错位：** 生产版枚举已对齐 C 侧 / 自举解析侧，`TOK_AT=38` / `TOK_COLON=37` /
  `TOK_KIND_COUNT=73`；`tests/tok_align/` 跨侧对拍锁定。（清单任务 2）
- ✅ **ls_bit64 无符号比较隐患：** 比较语义本身正确（无符号走 `setb/seta`）；
  真隐患是「`0-1` 错误哨兵 + 无符号变量 + `x<0` 判断」三件套恒假漏检，已修 5 处改
  `ls_bit64_symbol`。（清单任务 3）
- ✅ **h1 下标折叠兼容层：** `tests/h1_compat/` 回归锁 + mutation 自检
  （当前折叠不复现，兼容层为对冲；h1 换代前须全绿）。（清单任务 4）
- ✅ **数组下标读写误报澄清：** P0-1「指针形参/`&数组` 下标不一致」实为退出码截断假象
  （333 & 0xFF = 77），printf 打完整值三侧全对。**教训：退出码 ≠ 完整值。**

### 3.3 已知缺陷 / 待办（当前仍存在）

- **ENSURE 违约守卫未生效（`d03_ensure_violate`）：**
  `ENSURE:(r >= 0) ... r = 0 - 10;` 违约时期望 `exit(1)` 打印 contract violation，
  实际 `exit(0)`（守卫未触发）。fail_matrix 唯一 FAIL，等语义裁决。
- **浮点后端：** 整数↔浮点提升须显式 I2F（混算 `3.14 * 10` 不提升会算出垃圾）；
  `float_cast` 相关路径覆盖度有限。
- **标签形参 / 双份形参覆盖度：** 双份形参语法
  （`f:(T)a,...`）+ `ENSURE:`/`REQUIRE:` 契约仍在补全运行期守卫，边界用例覆盖不全。
- **全局数组下标赋值：** 部分历史路径曾报 `IB_ERR_BUILD_SUBSCRIPT`（已绕开，边界待补回归）。
- **死字段：** 结构体存在声明+初始化但从不读取的死字段（未清理，后做）。

### 3.4 自举层能力边界

- 自举版不支持「结构体定义在模块 A、访问字段的函数在模块 B」→ `IB_ERR_BUILD_ADDR`。
  （C 版支持，三侧差异，C 领先。）
- 自举版 parser/sema/ir/codegen 各层模块互不 import，结构体+函数须本模块自洽。

---

## 4. 测试

| 套件 | 入口 | 基线 |
|---|---|---|
| 生产侧用例 | `bash tests/run_case.sh` | 13 / 0 |
| 冒烟 | `bash tests/smoke.sh` | 14 / 0 |
| h1 兼容层 | `bash tests/h1_compat/run.sh` | 3 / 0 + mutation PASS |
| TokenKind 对拍 | `bash tests/tok_align/check_tok_align.sh` | PASS |
| 报错矩阵 | `bash tests/fail_matrix/run_matrix.sh` | 47 / 1（仅 d03） |
| 数组下标正法 | `tests/array_index_verify.ls` | 全对 |
| 无符号哨兵 | `tests/unsigned_cmp_guard.ls` | 1 / 0 |

**约定：** 凡「返回值 / 期望 > 255」的用例，**必须用 `ls_print_int` 打完整值比对 stdout**，
不能靠进程退出码（退出码截断 8 位，会假通过/假失败）。

---

## 5. 回归基线（2026-12-05）

- 三层自举收敛：产物 1267960 字节，除 `LC_UUID` 外一致。
- `run_case` 13/0 · `smoke` 14/0 · `tok_align` PASS · `h1_compat` 3/0 · `fail_matrix` 47/1。

---

*本 README 与 `docs/发布前工作清单.md` 的任务状态保持同步；Limitations 与待办一一对应。*
