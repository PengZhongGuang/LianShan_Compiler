# tests/h1_compat —— h1 数组下标折叠「兼容层锁」

## 为什么有这套测试

历史缺陷：**h1（自举第一层）的数组下标代码生成会把 `arr[i]` 的 `i` 折叠成 0**，
生成 `imul $0, i` 再 `add base` → 永远访问第 0 项。生产版 `src/main.ls` 用
`*_load_at` / `*_store_at`（`base + i*8` 指针算术）绕开它，见
`src/main.ls:1421 ast_load_at`、`:1537 ast_store_at`、`:1627 tok_load_at`、
`:1680 tok_store_at`。

**当前实测：折叠不复现**（汇编证据 `imul %rcx,%rax`/`imul %rcx, %rcx` 未折叠成 0，
见《优化报告核实对照》）。本套测试是**防未来真折叠时静默错**的对冲锁 ——
h1 换代前必须全绿。

## 怎么跑

```bash
bash tests/h1_compat/run.sh                 # 跑全部 t*.ls
LSC=./unkC3 bash tests/h1_compat/run.sh     # 指定编译器（建议用 L3 自举产物）
```

- **不用退出码**（退出码截断 8 位，>255 的值会假通过/假失败），
  而是用 `ls_print_int` 打完整值，与同名 `.expected` 文件逐字节比对 stdout。
- 脚本末尾有**有效性自检（mutation test）**：现场编译一个「故意折叠」的坏实现，
  若它的输出仍等于 `.expected` → 报 FAIL（说明测试形同虚设）；若不等 → PASS（测试有效）。

## 用例

| 文件 | 覆盖 |
|---|---|
| `t01_load_store_at.ls` | 单元数 0/1/多、连续下标、间隔下标（0/7/15）读回各自值 |
| `t02_struct_array.ls` | 结构体内数组下标读/写、跨槽位、循环填写、与其它字段隔离 |
| `t03_prod_helpers.ls` | 与生产版 `ast_load_at`/`ast_store_at` **同形**实现，大值(1000/4000/11000)防截断 |

每个 `tXX.ls` 旁有 `tXX.expected`（期望 stdout，由当前编译器产出后人工核对）。

## 失效时的含义

- **注入折叠后测试仍 PASS** → mutation 自检会 FAIL，说明测试坏了，别信绿灯。
- **正常编译器跑 FAIL** → 真的出现了下标折叠（或相关回归），必须查 codegen 下标路径。
