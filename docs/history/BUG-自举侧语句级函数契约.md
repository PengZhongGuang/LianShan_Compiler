// BUG-自举侧语句级函数契约.md
// 用途：登记「自举侧 parser 不支持语句级 @函数名(...)」这一独立缺陷
// 限制：本文档只记录事实与证据链，不包含修复代码；修复需另立项

# BUG：自举侧 parser 不支持语句级 `@函数名(...)` 函数契约

- **状态**：未修复（独立问题，不阻塞 C2）
- **登记时间**：2026-11-13 19:20
- **登记人**：子华
- **发现于**：C2 修复验证时（`make bin3` 编生产侧 `main.ls` 挂）

---

## 一、现象

### 1.1 最小用例（新旧 bin3 都挂）

```ls
module t3;
ls_bit64 ir_emit_mov_imm(ls_bit64 ib, ls_bit64 fid, ls_bit64 v, ls_bit64 imm){ return 0; }
ls_bit64 expr_build_int_lit(ls_bit64 ib, ls_bit64 ast_id){
    ls_bit64 v = 0;
    ls_bit64 imm = 7;
    @ir_emit_mov_imm(ib, 0, v, imm);     // ← line 7:36
    return v;
}
```

| 编译器 | 结果 |
|---|---|
| `/tmp/main_ls_bin3`（新，含 C2） | `error: expected expression语法错误 at line 7:36` |
| `main_ls_bin3`（旧，15:56） | `error: expected expression语法错误 at line 7:36` |
| 根目录 `lsc`（C 版生产侧） | ✅ rc=0，仅提示 `[契约提示] 函数契约穿透功能未实现（Bug-穿透-01）` |

**新旧 bin3 报一模一样的错** → 与 C2 修复无关，是既有缺陷。

更小的用例 `@f(x);` 同样报 `expected expression`。

### 1.2 生产侧触发点

`Lian Shan Compiler/src/main.ls:6767`：

```ls
ls_bit64 expr_build_int_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 v = ir_new_vreg(ib, ib.current_func);
    ls_bit64 imm = ast_get_int(p, ast_id);
    // ir_emit_mov_imm(ib, ib.current_func, v, imm);    ← 旧的普通调用注释还在

    //契约自举优化
    // v3.1 函数契约：调用 ir_emit_mov_imm 前检查 dst/src 合法
    //   imm 是任意 ls_bit64，无约束；v 是刚分配的 vreg，必须 < VREG_CAP
    @ir_emit_mov_imm(ib, ib.current_func, v, imm);      ← line 6767，列 50
    return v;
}
```

生产侧 `main.ls` 全文只有 **1 处**真实的语句级 `@` 调用（就这行；其余 3 处 `@return` 都在注释说明里）。

### 1.3 make bin3 表现

```
=== 自举第 1 层：../main_ls_bin3 → build/bin3_lsc ===   ← 历史输出（当时 BOOTSTRAP 还是 ../main_ls_bin3）
error: expected expression语法错误 at line 6767:50
  ❌ 第 1 层失败
make: *** [bin3] Error 1
```

`make bin3` 编的是 `Lian Shan Compiler/src/main.ls`（生产侧），第 1 层就挂。

---

## 二、引入时间

```
commit 83bef18    Fri Nov 13 12:44:57 2026 +0800
refactor(编译器): 阶段1 按 17 区重命名 314 个函数
```

该次重构把 `ir_emit_mov_imm(...)` 普通调用改成了 `@ir_emit_mov_imm(...)` 函数契约形态
（原注释行保留在上一行），但**自举侧 parser 没有同步支持这种语句形态**。

**所以 `make bin3` 从 2026-11-13 12:44 起就是坏的。**

---

## 三、根因

连山**自举侧 parser**（`src/main_ls/main.ls`）的语句分发不支持语句级 `@函数名(...)`：

- `parse_primary`（约 7264 行）遇 `TOK_AT` 时分支为：
  - `peek_kind(p,1) == TOK_LPAREN` → `parse_at_cond`（谓词 `@(P)`）
  - `peek_kind(p,2) == TOK_LPAREN` → `parse_call_contract`（函数契约）
  - 否则报 `返回契约只能在 return 之后出现`
- 语句级分发（约 8036 行）同样有 `TOK_AT` 分支，看似完整
- **但实际执行时报 `expected expression`，说明守门员（contract gate，约 6032–6082 行）没有把 `@名字(` 形态放行为 `TOK_AT`**，或在 `parse_call_contract` 内部失败

C 版生产侧 `lsc` 支持该形态（只是提示「穿透未实现」，不报错）。

**具体卡在守门员还是 `parse_call_contract` 内部，需修复时用探针定位。**

---

## 四、影响面

| 项 | 影响 |
|---|---|
| `make bin3` | ❌ 从 12:44 起坏（编生产侧 main.ls 挂） |
| 生产侧 `lsc` | ✅ 不受影响（C 版支持） |
| `make test` | ✅ 131 / 8 / 21 不减（用根目录 lsc） |
| C2 修复 | ✅ 不阻塞（C2 是契约数组索引，与 parser 无关） |
| 自举侧编自身 | ✅ 不挂（`src/main_ls/main.ls` 里没有语句级 `@` 调用） |

---

## 五、修复方向（待单独立项）

给自举侧 parser 补语句级 `@函数名(...)` 支持，三层：

1. **parser**：`parse_primary` / 语句分发遇 `TOK_AT` + `IDENT` + `(` → 产出 `AST_CALL_CONTRACT` 节点
2. **sema**：加 `contract_func_check_call`（校验参数个数/类型、目标函数有契约）
3. **ir**：加 `contract_func_build_call`（发射守卫检查 + 真实调用）

工作量：parser + sema + ir 三层，独立任务，不在 C2 范围。

**⚠️ 修复前必须先查守门员 `lex_contract_scan_at_guard`**：它决定 `@` 是否被放行为 `TOK_AT`。如果守门员只放行 `@(` 和 `return @(`，那语句级 `@名字(` 在词法层就被挡掉，改 parser 无用。

---

## 六、当前处置

- 生产侧 `main.ls:6767` **保留** `@ir_emit_mov_imm(...)`（C 版支持，生产侧不挂）
- 自举侧 `make bin3` **仍挂**，已知、记录、不修
- `docs/agreement.md` 被删（982 行）是 `83bef18` 的遗留，**与本 BUG 同源**，一并记
- `src/main_ls/` 在 `.gitignore:37`，自举侧 C2 改动只在工作区，补丁见 `src/main_ls_c2.patch`

---

## 七、相关文档

- `BUG-静态数组越界.md` — C2 修复记录（同批次发现）
- `DEV_NOTES.md` — platform.o 预编产物、自举侧 C2 补丁说明
