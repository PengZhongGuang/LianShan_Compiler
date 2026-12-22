# LianShan_Compiler（连山编译器 · 生产版）

连山（LianShan / 「无名语言」）编译器的**生产版**。

> **2026-12-11 重大变更**：本目录的 `src/` 已**原封不动复制自「自举版」
> `LianShan_self_bootstrap`** —— 即已完成、最新的自举版架构与全部功能。
> 生产版与自举版现在是同一份源码/同一套构链，仅作为发布载体独立存在。
> 旧的单文件生产版 `src/main.ls`（17533 行）已归档为 `src_old_prod_20261211/`，
> 旧 Makefile / scripts / tests 同样归档为 `*_old_prod_20261211`。

---

## 1. 项目简介

- **语言：** 连山（无名语言）。关键字带 `bitGroup`（结构体）/ `bitSort`（枚举）/
  `bitNickName`（类型别名），无 `for`（用四段式 `loop`）、无 `if`（用 `or (...){}`）。
- **编译器：** 模块化多层架构（见下），实现词法→语法→语义→IR→x86_64 代码生成全链路。
- **自举：** 编译器用自己编译自己，三层收敛后二进制稳定。
- **平台：** 目标 **macOS x86_64**（运行时/平台收口在 `LianShan_BaseLibrary` 的 lslib）。
- **语言名：** 模块名 `main_ls`，CLI 名 `lsc`。

## 2. 目录结构

```
src/
├── lexer.ls          0 层：词法
├── parser.ls         1 层：语法
├── sema.ls           2 层：语义
├── ir.ls             3 层：中间表示
├── codegen.ls        4 层：x86_64 代码生成
├── ast_def.ls        AST 定义（各层共享）
├── main.ls           驱动入口（纯 driver，import 各层）
├── util_pure.ls      纯函数工具库
├── util_alloc_t.ls   TRANSIENT 分配工具库
└── util_alloc_p.ls   PERSISTENT 分配工具库

libls_baselib.lslib     基础库（来自 LianShan_BaseLibrary）
libls_platform.lslib    平台库（来自 LianShan_BaseLibrary）
GCC_ls_bin              C 侧编译器（第 0 层引导 + 对拍基准）
main_ls_bin / 2 / 3     自举三层产物（size 分别 1398400 / 1349576 / 1366000）
include/lianshan.h      平台头
tests/                  各层对拍 + e2e 用例
scripts/                对拍/同步检查脚本
```

## 3. 构建

每层均可独立编译，链接一律走 BaseLibrary 的两个 lslib：

```bash
make lexer-ls        # 编 0 层
make parser-ls       # 编 1 层
make sema-ls         # 编 2 层
make ir-ls           # 编 3 层
make codegen-ls      # 编 4 层
make layers-check    # 全层对拍（enum 同步 + 各层 diff）
```

三层自举收敛（`-c` + clang 手动链接，因 `-o` 直链受 runtime 硬编码影响）：

```bash
BL=/Users/zihua/Desktop/LianShan_BaseLibrary
# L1：C 版编 src/main.ls → lsc1
./GCC_ls_bin src/main.ls --module-dir src -c -o L1.o
clang -o lsc1 ... L1.o libls_baselib.lslib libls_platform.lslib ...
# L2、L3 同理用上一层产物编 src/main.ls
```

## 4. 预编译产物（已随工程携带）

| 文件 | 尺寸 | 来源 |
|------|------|------|
| GCC_ls_bin   | 520592  | C 侧编译器（编第 0 层） |
| main_ls_bin  | 1398400 | C 版编 src/main.ls（L1） |
| main_ls_bin2 | 1349576 | L1 编 src/main.ls（L2） |
| main_ls_bin3 | 1366000 | L2 编 src/main.ls（L3，最终，L3==L4 收敛） |

## 5. 归档（历史生产版快照）

- `src_old_prod_20261211/`：旧单文件 `main.ls`（17533 行）+ memory_ls/platform/runtime_ls
- `Makefile_prod_old_20261211`：旧 Makefile
- `scripts_old_prod_20261211/`、`tests_old_prod_20261211/`：旧脚本/测试
- `README_selfbootstrap.md`、`AGENTS_selfbootstrap.md`：自举版原文档（对照参考）

> 归档目录仅为审计与回滚保留，不参与当前构建；确认无误后可删除。
