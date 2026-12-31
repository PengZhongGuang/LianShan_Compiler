# LianShan_Compiler（连山编译器 · 生产版）

连山（LianShan / 「无名语言」）编译器的**生产版**。

- **语言**：连山（全栈一种语言：汇编器 LSA / 链接器 LSL / 脚本器 LSS / 编译器，全部用连山写）
- **目标平台**：x86_64-apple-darwin（macOS 13+，Intel）
- **源码**：`src/` 是模块化的自举版架构（与 `LianShan_self_bootstrap` 同一份源码）
- **构建入口**：`LSS`（连山脚本执行器）跑 `MAIN_ls.lss` 八步流水线

> 2026-12-11：本目录 `src/` 原封不动复制自「自举版」`LianShan_self_bootstrap`。
> 旧单文件生产版 `src/main.ls`（17533 行）已归档为 `src_old_prod_20261211/`。

---

## 1. 目录结构

```
LianShan_Compiler/
├── MAIN_ls.lss            8 步流水线脚本（连山脚本，由 LSS 执行）
├── Makefile               层编译 / 自举 / e2e / 枚举同步 / 双编译器对拍
├── ctor_sentinel.ls       ctor 哨兵源码（LSL 链需要）
├── a.ls                   cmp_lsa_route.sh 的默认对拍用例
├── src/                   编译器源码（模块化，连山）
│   ├── lexer.ls           0 层：词法
│   ├── parser.ls          1 层：语法
│   ├── sema.ls            2 层：语义
│   ├── ir.ls              3 层：中间表示
│   ├── codegen.ls         4 层：x86_64 代码生成
│   ├── as_lower.ls        汇编伪函数 → .lsa 文本（as_emit_lsa）
│   ├── lsa_out.ls         .lsa 出口（lsa_out 相关）
│   ├── ast_def.ls         AST 定义（各层共享）
│   ├── main.ls            驱动入口（CLI + 各路径分发）
│   ├── util_pure.ls       纯函数工具库
│   ├── util_alloc_t.ls    TRANSIENT 分配工具库
│   └── util_alloc_p.ls    PERSISTENT 分配工具库
├── libs/                  LSS / 平台相关源码
│   ├── ls_platform.ls     平台门面（供脚本用）
│   ├── lss_prelude.ls     LSS 预置函数
│   └── start_lslink.s     LSL 链的 _start（LC_UNIXTHREAD）
├── bin/                   工具链二进制
│   ├── GCC_ls_bin         C 侧编译器（第 0 层引导 + 对拍基准）
│   ├── main_ls_bin4       自举版编译器（L2==L3 收敛产物）
│   ├── LSA               连山汇编器（.lsa → .o）
│   ├── LSL               连山链接器（.o → 可执行）
│   ├── LSS               连山脚本执行器（跑 .lss 脚本）
│   ├── ls_link.a/.lslib  链接器的静态/连山库
│   └── net                 网络工具（实验）
├── lib/                   库产物
│   ├── libls_baselib.a/.lslib    基础库
│   ├── libls_platform.a/.lslib   平台库
│   ├── libls_scripts.a/.lslib    脚本库
│   └── ls_link.a/.lslib          链接器库
├── build/                 构建产物（LSC → LSC1..4，.lsa，.o，start_*.o）
├── tests/                 回归测试（C 版同一套脚本驱动）
│   ├── e2e/               端到端（run_tests.sh、or、multi_dir、cross_module、dup_symbol）
│   ├── contract/          契约（REQUIRE/ENSURE）尚未做深度测试。
│   ├── protocol/          协议
│   ├── platform/          平台层
│   ├── unit/              单元
│   ├── bugs/              已知缺陷用例
│   └── probe_func_decl_align/ 探针用例
├── scripts/
│   ├── cmp_lsa_route.sh   .lsa 路线 vs JSON 路线 三栏对拍
│   ├── dual_check.lss     双编译器对拍（C 版 vs 自举版）
│   ├── check_enum_sync.lss 枚举同步校验
│   └── lss_err_fix.lss    LSS 错误修补脚本
├── include/lianshan.h     平台头
└── docs/                  文档（含《连山语言现状与AI优势报告》）
```

---

## 2. 语言速览（写 `.ls` 前必读）

### 2.1 关键字

| 连山 | 相当于 | 说明 |
|---|---|---|
| `open` | 公开/导出 | 不加 `open` = 私有；`open ls_void f(){}` 是模块构造器 |
| `or (cond) { }` | if | 判断；链尾必须有 `;` |
| `of (cond) { } of (1) { };` | else / 互斥分支 | 与 `or` 配套 |
| `loop (init; cond; step; ;) { };` | for / while | **四个分号固定**，`}` 后面需要加 `;` |
| `bitGroup` | struct | 单层字段上限 63 |
| `bitSort` | enum | — |
| `bitNickName` | typedef | — |
| `sizeByte(T)` | sizeof | — |

- **没有** `if` / `for` / `printf` / `sizeof` / `static` / `inline`。
- 注释 **只有 `//`**，`#` 报错。
- 没有数组初始化列表、没有 NULL、没有 `char*`（字节串 = 地址 + 精确长度，**不以 `\0` 结尾**）。

### 2.2 类型

| C | 连山 | 字节 |
|---|---|---|
| `int64_t` | `ls_bit64`（无符号） | 8 |
| `int64_t`（有符号） | `ls_bit64_symbol` | 8 |
| `int` | `ls_bit32` | 4 |
| `short` | `ls_bit16` | 2 |
| `char` / `uint8_t` | `ls_bit8` | 1 |
| `void*` | `ls_mem *` | 8 |

- **正负号写在类型里**；无符号量与负数比较会被编译器警告。
- 无符号判空写 `x != 0-1`（`x < 0` 在 `ls_bit64` 恒假）。
- 非 `ls_void` 函数**所有路径必须 return**。
- 函数参数 **≤ 11 个**，超了静默丢参。

### 2.3 指针铁律（编译期强制）

1. `&` 后 `*` 数必须写满被取址指针的级数
2. 同一地址只能有一个指针（`&x` 是**转移**，不是共享），指针不能在赋予二级指针。
3. `&` 必须在表达式首位（`*&p` 直接报错）
4. 强转目标是指针时，源必须是地址来源

### 2.4 内存：Arena，没有 malloc/free

一律 `ls_alloc` / `ls_realloc`。**测试程序必须 `ls_arena_init()`**，否则 `ls_alloc` 返回 0 → SIGBUS(139)。

### 2.5 契约（REQUIRE / ENSURE）

```ls
// 入参契约（管形参）
ls_bit64 fun:(ls_bit64)x, p:(REQUIRE:(pp != 0 && x >= 0) ls_bit64*)pp { ... }

// 返回契约（管返回值）
ENSURE:(result > 0) ls_bit64 f(ls_bit64 a){ return a * 2; }
```

- **各管各的**：REQUIRE 只管形参，ENSURE 只管返回值（谓词最左侧裸标识符）。
- 违反 → 打印 `contract violation: REQUIRE(形参名): 条件原文` 并 `ls_exit(1)`。

### 2.6 更多规则（血泪沉淀）

- 实参不能是函数调用（`f:name_ptr:x` 报「实参中不允许调用函数」）；调用表达式别直接参与比较，先存变量。
- 双份形参：定义 `ls_bit64 f:(ls_bit64)a, str:(ls_bit64)b{...}`；调用 `f:首参,名:值`；零参调用 `f:;`；extern 零参 `extern T f:();`。
- `str_eq(p,len,"字面量",n)` 的 n 必须等于字面量长度。
- 文件名须 == module 名（用 symlink 也行）；同名函数只能一份。
- 结构体按值传参 COPY_N；局部符号参数传值只读，要改传指针。
- 跨模块结构体字段访问在自举版**不支持**（C 版有）—— 能力边界，不是 bug。
- 字符串字面量不能直接当整数，需 `ls_plat_load1` 逐字节读。
- 大常量写十六进制（超 2^62 的十进制参与乘法会错）。
- 没有内联汇编/syscall，平台层 `.s` 桥接，汇编符号一律 `_raw` 后缀。
- `>>` 是算术右移；逻辑右移要掩码。

---

## 3. 构建

### 3.1 一键流水线（推荐）

```bash
cd /Users/zihua/Desktop/LianShan_Scripts
./LSS /Users/zihua/Desktop/LianShan_Compiler/MAIN_ls.lss
```

> ⚠️ **LSS 必须使用它自己那套工具链所在位置**（`LianShan_Scripts/` 根，
> 和 `main_ls_bin4` / `LSA` / `LSL` / `libs` / `scripts` / `build` 同级）。
> 放在 `LianShan_Compiler/bin/LSS` 会报 `LSS: cannot open script` ——
> 原因：LSS 用「自身所在目录」当 root 找兄弟文件，`bin/` 下缺这些文件。
> 详见 §7 排障。

常用参数：

```bash
./LSS <path>/MAIN_ls.lss --dry      # 只打印要做什么
./LSS <path>/MAIN_ls.lss --no-git   # 跳过 git 提交
```

**退出码**：`0` 全绿完成；`1` 测试失败 / 报告不一致（已停）；`2` 环境错误。

### 3.2 八步流水线（MAIN_ls.lss）

| 步骤 | 做什么 | 产物 |
|---|---|---|
| 1 | `bin/GCC_ls_bin` 编 `src/main.ls` → `-S` 出 `.s` → `clang -c` → `.o` → `LSL` 链 | `build/LSC` |
| 2 | `build/LSC` 编 `src/main.ls` | `build/LSC1` |
| 3 | `build/LSC1` 编 `src/main.ls` | `build/LSC2` |
| 4 | `build/LSC2` 编 `src/main.ls` | `build/LSC3` |
| 5 | `build/LSC3` 编 `src/main.ls` | `build/LSC4`（收敛） |
| 6 | `build/LSC4` 跑 C 版 tests（9 组：e2e/or/multi_dir/cross_module/dup_symbol/contract/protocol/platform/unit） | 对拍结果 |
| 6.5 | `scripts/cmp_lsa_route.sh`：**.lsa 路线 vs JSON 路线** 三栏对拍（`__text` / `__lsfinger` / 符号名） | `rc=0` 才算通过 |
| 7 | 写 `LSC_MAIN_TestReport.md`，与 C 版报告对比 | 报告 |
| 8 | git 提交 | — |

**流程要点**：

- 步骤 1~5 的编译链是 **`编译器 -S 出 .s` → `clang -c` → `.o` → `LSL` 链**。
  ⚠️ **这是有意设计，不要改**：第一步（`GCC_ls_bin` 引导）拿 `.s` 跟 clang 对拍，是基准。
  后面 LSC1~LSC4 的 `.lsa` 路线（编译器内 `as_lower` → `LSA` 出 `.o`）才是新路线。
- 链接只用两个连山库：`lib/libls_baselib.lslib` + `lib/libls_platform.lslib`，
  外加 `build/start_lslink.o`（`libs/start_lslink.s` 编出）与 `build/ctor_sentinel.o`。
  **禁 `runtime/*.o`。**
- 链 LSL 的参数：`-nostartfiles -Wl,-e,_start ...`。

### 3.3 Makefile 目标

```bash
make build            # GCC_ls_bin 编 src/main.ls → build/lsc
make self             # 三层自举收敛（比对 .s 逐字节一致）
make e2e              # 用 build/lsc 跑 tests/e2e
make layers-check     # 全层对拍
make check-enum-sync  # ./LSS scripts/check_enum_sync.lss（需 LSS 在工程根）
make dual             # ./LSS scripts/dual_check.lss（C 版 vs 自举版）
make dual-asm         # 只比汇编
make clean
```

### 3.4 三层自举收敛（手工）

```bash
# L1：C 版编 src/main.ls → lsc1
./bin/GCC_ls_bin src/main.ls --module-dir src -c -o L1.o
clang -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
      -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
      ../BaseLibrary/runtime/ctors_begin.o L1.o ../BaseLibrary/runtime/start.o \
      libls_baselib.lslib libls_platform.lslib \
      ../BaseLibrary/runtime/ctors_end.o -o lsc1

# L2、L3 同理用上一层产物编 src/main.ls
# 收敛判据：L1.s == L2.s == L3.s（逐字节）
```

---

## 4. 工具链（bin/）

| 工具 | 用法 | 作用 |
|---|---|---|
| `GCC_ls_bin` | `GCC_ls_bin src/main.ls -S -o out.s` | C 侧编译器（第 0 层 + 对拍基准） |
| `main_ls_bin4` | `main_ls_bin4 x.ls -c -o x.o` | 自举版编译器（收敛产物） |
| `LSA` | `LSA in.lsa -o out.o` / `LSA - -o out.o` | 连山汇编器（.lsa → .o，支持 stdin） |
| `LSL` | `LSL obj... -o out [-v] [-L dir] [-l name] [-U sym] [-e entry]` | 连山链接器（LC_UNIXTHREAD 静态格式） |
| `LSS` | `LSS [--linker=lsl\|clang] [-c] <script.lss> [args...]` | 连山脚本执行器 |

**LSS 退出码**：`0` ok / `2` 用法 / `3` 打不开 / `6` 工具链失败。

**编译器选项**（`src/main.ls` 支持）：
`-c`（编成 .o）、`-S`（只出 .s）、`-o`、`--module-dir`、`--dump-tokens`、
`--dump-ast`、`--dump-sema`、`--dump-ir`。

### 4.1 `.lsa` 路线（新）

编译器遇到「有汇编伪函数」的模块时走 `.lsa` 路线（2026-12-23 定案）：

- `-S`：写 `.lsa` 文件（与 `-o` 同路径，后缀换 `.lsa`）
- `-c`：**不落文件**，用 pipe 喂 `LSA - -o obj`
- 编译器内 `as_lower.ls` 的 `as_emit_lsa` 负责把 `asm_prog` 序列化成 `.lsa` 文本

---

## 5. 测试

```bash
# 用编出的编译器跑 e2e
LSC_OVERRIDE=$(abspath build/lsc) bash tests/e2e/run_tests.sh

# .lsa 路线 vs JSON 路线 三栏对拍
bash scripts/cmp_lsa_route.sh <file.ls> [workdir]

# 双编译器对拍（C 版 vs 自举版）
./LSS scripts/dual_check.lss
```

**测试基线**（2026-12-27）：

| 套件 | 结果 |
|---|---|
| e2e | 225 通过 / 0 失败 / 52 跳过 |
| or 判断 | 46 / 0 |
| 契约 contract | 17 / 0 |
| 协议 protocol | 49 / 0 |
| 平台 platform | 4 / 0 |

---

## 6. 与其它工程的关系（生态）

| 工程 | 位置 | 关系 | 语言 |
|---|---|---|---|
| 基础库 | `LianShan_BaseLibrary` | 提供 `libls_baselib.lslib` / `libls_platform.lslib` | 连山语言 |
| 平台层 | `LianShan_Platform` | 平台门面 + `ls_plat_*` 实现（汇编桥接） | 连山语言 |
| 汇编器 | `LianShan_Assembler`（LSA） | .lsa → .o | 连山语言 |
| 链接器 | `LianShan_Linker`（LSL） | .o → 可执行 | 连山语言 |
| 脚本 | `LianShan_Scripts`（LSS） | .lss 脚本执行器（本工程流水线入口） | 连山语言 |
| 自举版 | `LianShan_self_bootstrap` | 与本工程 `src/` 同一份源码 | 连山语言 |
| C 版 | `LianShan_GCC` | 根编译器 / 对拍基准 | C、连山 |

**三侧对齐标准**：要错都错、要对都对；失败 <10 个就继续推；三侧同样失败 = 测试文件问题，上报。

---

## 7. 排障

### 7.1 `LSS: cannot open script`

**不是路径问题。** LSS 用「自身所在目录」当 root 找同级的工具链兄弟文件
（`main_ls_bin4` / `LSA` / `LSL` / `build/mods` / `libs` / `scripts/lss_err_fix.lss` 等）。
放在 `LianShan_Compiler/bin/` 下这些都没有 → 自定位失败 → 报这个错。


**正确用法**：
```bash
//zihua是我的目录，还成你的就行，因为连山运行环境极端，对相对路径、绝对路径应用范围要求极严。目前为了适应平台无奈之举。
cd /Users/zihua/Desktop/LianShan_Scripts
./LSS /Users/zihua/Desktop/LianShan_Compiler/MAIN_ls.lss
```

### 7.2 其它常见坑

- `ls_arena_init()` 没调 → SIGBUS(139)
- `}` 后面加 `;` → 报错行号会跳行
- 超 11 个参数 → 编译报错“超出范围”
- 并发跑 make → 共用 `/tmp` 因为连山设计要求单进程单线程，在多线程环境下make会假 FAIL，**必须串行**
- `make tmp` 依赖判断会漏编 → 直接 `make -B tmp`
- `-o` 直链会拉旧 runtime/*.o 全套 → **一律 `-c` + clang 手工链**
- `libtool -static` 打静态库（`ar` 进程会卡死）
- `.lslib` 必须显式路径（`-l` 找不到，设计需求不是功能缺失，过渡阶段）
- 收敛判据用 `scripts/cmp_exe_ignore_uuid.sh` 比 m3/m4（别用 bootstrap_check.py，硬编码偏移）

---

## 8. 预编译产物

| 文件 | 位置 | 来源 |
|---|---|---|
| `GCC_ls_bin` | `bin/` | C 侧编译器（第 0 层引导） |
| `main_ls_bin4` | `bin/` | 自举版编译器（L2==L3 收敛） |
| `LSA` | `bin/` | 连山汇编器 |
| `LSL` | `bin/` | 连山链接器 |
| `LSS` | `bin/` | 连山脚本执行器 |
| `LSC` ~ `LSC4` | `build/` | 本工程五级自举产物（LSC4 为最终） |
| `*.lsa` | `build/` | .lsa 路线文本产物 |

---

## 9. 归档（历史快照）

- `src_old_prod_20261211/`：旧单文件 `main.ls`（17533 行）+ memory_ls/platform/runtime_ls
- `Makefile_prod_old_20261211`：旧 Makefile
- `scripts_old_prod_20261211/`、`tests_old_prod_20261211/`：旧脚本/测试
- `README_selfbootstrap.md`、`AGENTS_selfbootstrap.md`：自举版原文档

> 归档目录仅为审计与回滚保留，不参与当前构建。

---

## 10. 参考

- 语言全貌与设计原则：`docs/连山语言现状与AI优势报告_2026-12-27.md`
- 生态总目录：`docs/连山生态总目录.md`
- 平台工具速查：`TOOLS.md`（Xcode 命令行工具）

---

*最后更新：2026-12-27*
