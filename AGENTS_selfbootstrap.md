# AGENTS.md — 连山自举工程开发约定

> 任何 Agent / 开发者接手本项目，先读本文件。

---

## ⚠️ 第一条铁律：底层「内存操作」必须走 ls_function_generation

**职责边界（2026-11-02 定）：生成器只负责内存操作。**

| 归生成器 | 不归生成器（传统连山写法） |
|---|---|
| memcpy / memset / memmove / memcmp / bzero | 字符串（strlen/strcmp/…） |
| 按字节 / 字访问（load1/store1/load64/…） | 整数格式化（to_dec/to_hex） |
| 字内取放字节（get_byte/put_byte） | 文件 / 进程 / 网络 |

理由：后期连山编译器要交给 AI 控制，基座必须让 AI 能**自我进化迭代** ——
探测到什么能力就生成什么代码，AI 只改生成器，不碰平台相关手写代码。

**新增任何需要「内存操作 / 系统调用 / CPU 指令 / 字节读写」的连山代码，
不要手写进 `src/runtime_ls/`，一律由 `src/platgen/ls_function_generation.ls` 生成。**

### 为什么

连山语言没有内联汇编、没有 syscall 语法、没有字节指针。
底层操作只能靠 `.s` 桥接。把这些代码集中到生成器，才能：

1. 保证「探测到什么就生成什么」，代码与平台能力永远一致
2. 换平台只换探针，不动上层
3. 一处修改，全局生效

### 怎么做

```c
// 1. src/platgen/ls_function_generation.ls 加 emit 函数
ls_bit64 rt_g_emit_ls_plat_xxx(){
    rt_g_puts("\n");
    rt_g_puts("open ls_bit64 ls_plat_xxx(ls_bit64 a){\n");
    rt_g_puts("    return a;\n");
    rt_g_puts("}\n");
    return 0;
}

// 2. 在 ls_gen_platform_module() 里调用
    rt_g_emit_xxx();

// 3. src/platout_ls/ls_platform.ls 加契约
extern ls_bit64 ls_plat_xxx(ls_bit64 a);
```

```bash
make platform-gen && make platform-test-full
```

生成器功能不够就**补生成器**，不要绕过它手写。

---

## 工程性质（必读，避免走错路）

本工程是**自举工程**，特点：

- **不含 C 源码** —— C 侧编译器 `GCC_ls_bin` 是随工程携带的**预编译产物**，
  无法在本工程内重建。缺失时从 `LianShan_GCC/GCC_ls_bin` 拷贝。
  （2026-12-06 起 `lsc` / `ls_clang` 全部弃用删除，只用 `GCC_ls_bin`。）
- **不含 `docs/` 目录** —— 语法/ABI/平台层等设计文档在上游工程，
  本工程只保留代码与测试。
- **`tests_LianShan_GCC` 是软链接** —— 指向 `LianShan_GCC/tests`，
  用于与 C 语言版对齐测试，**目录内文件不要修改**。

### 预编译产物

| 文件 | 说明 |
|---|---|
| `GCC_ls_bin` | C 侧编译器（第 0 层引导 + 官方对拍基准，从 `LianShan_GCC` 同步） |
| `main_ls_bin3` | 自举侧最终产物 |

---

## 平台层现状

- 38 个平台函数：内存 7 / 字节访问 9 / 位运算 6 / 字符串 6 / 格式化 4 / 探测 4
- 平台层实现来源：`src/platout_ls/`（两份快照：门面 + 生成实现）
- x86_64 macOS 实测（`make platform-test-full`，60+ 断言）

---

## 常用命令

```bash
make                      # 校验预编译产物 + 构建 runtime
make test                 # e2e + or 能力 + 契约 + 协议
make main-ls-self         # 三层自举不动点验证
make runtime-ls-diff      # runtime 连山版行为对照
make platform-gen         # 平台探针 + 生成模块
make platform-test-full   # 平台层全量验证
make check                # 全量回归
```

---

## 连山语法陷阱（会直接卡住你）

1. **没有 NULL** —— 用 `0`
2. **没有 `char*`** —— 字节串用 `ls_bit64` 地址 + 长度，**不保证 `\0` 结尾**
3. **长度按 UTF-8 字节算** —— 中文 3 字节/字
4. **`*p[] = 地址 + 偏移` 会多乘一次 8**
   ```c
   // ❌ 编译成 (dst + i*8) * 8
   ls_bit64 *dp[] = dst + i * 8;
   // ✅
   ls_bit64 da = dst + i * 8;
   ls_bit64 *dp[] = da;
   ```
5. **`or` 链语法严格** —— 块之间不能有代码、链尾必须 `;`、块内不能嵌 `or` 链
   - `or` 链语义等同 `switch`：臂命中执行完自动 break，不穿透
   - `or (1)` 是 `default` 臂，只在前面全不命中时执行
6. **`for (; cond ; )` 必须写 `for (; cond ; ;)`**
7. **模块级变量不能带初始化器** —— 可变状态挂到 arena 上
8. **`import` 只找同目录** —— 跨目录用软链接
9. **布尔表达式返回 `ls_bool`** —— 不能直接传给 `ls_print_int`，用 `or` 归一
10. **`ls_alloc` 前必须 `ls_arena_init`**
11. **`ls_bit64` 是无符号** —— `v < 0` 恒假；要判定 -1 用 `ls_bit64_symbol`
12. **`str_eq(p, len, "字面量", n)` 的 n 必须等于字面量字节长度** —— 传错静默匹配失败

---

## Darwin syscall 注意（若要做裸 syscall）

1. **判错必须用 `jc`**，`errno` 在 `rax`（正数）；`cmp $0, %rax` 会误判
2. **`waitpid(61)` 裸调用返回 EPERM** —— 必须用 `wait4(7)`，第 4 参在 `r10`
3. **`write(NULL, 0)` 会崩** —— 不返回 EFAULT
4. **`dup2(1,1)` 会弄坏裸程序 stdout** —— 改 `dup2(1, 99)` 再 close

---

## 提交规则

**代码修改完成后不自动提交**，等人工审查后提交。

---

## 文档索引

| 文档 | 内容 |
|---|---|
| [`README.md`](README.md) | 项目概览 + 构建 + 自举状态 |
| [`AGENTS.md`](AGENTS.md) | 本文件：开发约定（必读） |

> 语法规范、ABI、平台层设计、BUG 复盘等文档在上游工程
> （`QingHeTian_CC 1.0` 等），本工程不含 `docs/` 目录。
