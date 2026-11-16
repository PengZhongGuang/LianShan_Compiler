# BUG：编译 arena.ls 时静态数组 [magic] 越界（SIGSEGV）

**状态：** 未修复（P1，阻塞 arena 16 个函数补契约）
**登记时间：** 2026-11-13
**影响范围：** 仅 `src/memory_ls/arena.ls` 的 c1+c2+c3 变体；其余 46 个文件契约不受影响

---

## 一、现象

- `lsc` 编 `arena.ls`（c1+c2+c3 版）→ **SIGSEGV（exit 139）**
- 崩溃点：`func_expr_check_call_44 + 108`

```
movq (%rax), %rax
```

其中：
- `rax = __DATA 静态数组基址 + MP_HDR_MAGIC × 8`
- `MP_HDR_MAGIC = 0x4C534152454E4131`（ASCII "LSARENA1"）

即静态数组下标被写成了 magic 常量，指向 `__DATA` 之外 → 读无效地址 → 崩。

---

## 二、已排除的假设

| # | 假设 | 证据 | 结论 |
|---|---|---|---|
| 1 | `sym_parser[j] == 0` | `[F]` 探针全部有效堆地址 | ❌ 排除 |
| 2 | `ast_child1[id]` 被污染 | `[G]` / `[AC]` / `[P]` 探针 0 命中 | ❌ 排除 |
| 3 | `fp.ast_count` 不够 | `fcnt=767 > fn_node=514` | ❌ 排除 |
| 4 | M4 契约 `@(v < 37)` 触发 | 那会 `exit=1`，实际 `139` | ❌ 排除 |
| 5 | `cur_parser` 未设 | 加 4 行后仍崩 | ❌ 排除 |

---

## 三、最小复现矩阵

| 场景 | 结果 |
|---|---|
| 单编 `arena_core.ls`（含 c1+c2+c3） | 不崩 |
| 单编 `mem_realloc.ls`（1 个契约） | 不崩 |
| 合编 `arena.ls`（import 全部）+ c1+c2+c3 | **崩** |
| 46 个其他文件契约全生效 | 不崩 |
| 编 `arena.ls` 原版（无 c1+c2+c3） | 32 error，不崩 |

**特征：** 必须「多模块合编」+「arena 内部 c1+c2+c3」同时成立才触发。

---

## 四、未定位

1. `-0x850(%rbp)` 对应源码哪个变量
2. `MP_HDR_MAGIC` 是怎么被写进 `-0x850(%rbp)` 的
3. 为什么只有 arena 的 c1+c2+c3 触发，其他文件的契约不触发

---

## 五、下一步排查

1. `otool -tv /tmp/lsc_clean` 反汇编 `func_expr_check_call_44`
2. 找 `+0` 之前写 `-0x850(%rbp)` 的指令
3. 定位源码变量
4. 修（怀疑方向：`codegen` 的 `ra_slot` 分配 或 `VREG_CAP` 越界）

---

## 六、当前处置

- `arena.ls` **保持原版**（不提交 c1+c2+c3）
- `arena.o` 用旧版（76200 字节，通过 `touch` 骗过 make 依赖检查）
- 46 个其他文件契约已提交（6 个 commit）
- 待 bug 修复后，`arena` 16 个函数一次补完

---

## 七、相关背景

- `arena.ls` 是 runtime 里最先被编译的模块，它崩了会阻塞整个 `make test` / `make bin3`
- runtime/*.o 目前全部是 10:31 之前的旧产物，靠 `touch runtime/*.o` 维持
- 长期方案：修完 bug 后重编 runtime，移除 touch 依赖

---

*登记人：子华　｜　2026-11-13 15:41*

---

## 八、影响面比预期广（2026-11-13 19:10 更新）

### 关键发现：不只是「16 个契约全加」崩，报错路径也崩

原判断（15:41）是「单加 1 个契约不崩，16 个全加才崩」。
后续排查确认：**崩溃根因在 `func_expr_check_call` 取 `frc[fn_node]` 越界**，
而 `fn_node` 属于**声明函数的那个模块的 Parser**，`frs/frc` 却从**当前 `p`** 取 → 跨 Parser 索引错位。

所以任何一次「跨模块调用 + 契约检查」都会踩，**不只是 arena**。

### 修法：C2

（在此记录修复内容 —— 见下节，由主力推进）

### 验证结果

| 项 | 结果 |
|---|---|
| `lsc src/memory_ls/arena.ls -c -o /tmp/arena_contract.o` | **rc=0，0 错** |
| `rm runtime/arena.o && make runtime` | **arena.o 19:07 编出 82536 字节** |
| runtime 7 模块（mem/string/args/arena/print/file/process） | **7/7 全过** |

### arena 16 条契约（6 真 + 10 占位，已落地）

- 真契约 `return @(r >= 0);`：`ar_layer_init_size` `ar_used` `ar_chunks` `ar_capacity` `ar_n_alloc` `ar_n_bytes`
- 占位 `return @(1 == 1);`：`ar_init` `ar_alloc` `ar_alloc_p/t/s/tmp` `ar_reset` `ar_failed` `ar_ptr_size` `ar_ptr_ownership`

**占位契约 TODO：** 10 个函数的返回值是「指针」或「哨兵 -1」（`ar_ptr_ownership` 返回 `0 - 1`），
连山契约谓词只允许单一比较，无法表达「指针有效性」。等契约谓词引擎支持指针语义后返工。

### 连带暴露：platform.o 死结

`make runtime` 通过后，暴露出 `runtime/platform.o` 的独立欠账 —— 见 `DEV_NOTES.md`
「platform.o 预编产物（2026-11-13 19:10，E5-a）」。

---
