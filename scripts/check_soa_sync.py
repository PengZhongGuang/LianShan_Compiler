#!/usr/bin/env python3
"""
check_soa_sync.py —— SoA 表同步扩容校验（优化清单 #7）

背景：
  ir.ls 的 IrBuilder 用多张 SoA 平行数组（var_name_ptr / var_vreg / ...）。
  这些表必须**同长度**，否则按同一 var 索引访问不同表会越界。
  扩容易漏：给 IrBuilder 加了新 `ls_bit64 *var_*` 字段，却忘记在
  var_ensure_cap 里补一行 `ir_grow_arr(ib.var_xxx, ...)`，该表就短一截。

本脚本静态比对：
  A) IrBuilder 里所有 `ls_bit64 *var_*` 指针字段（除名字外，均属平行表）
  B) var_ensure_cap 里出现的 `ir_grow_arr(ib.var_*, ...)` 表名
  A 与 B 必须一致（集合相等）。不一致 → 退出码 1 并打印缺口。

用法：
    python3 scripts/check_soa_sync.py
退出码：0=全对 1=有差异
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IR = ROOT / "src" / "ir.ls"


def extract_struct_block(text, name):
    """取 `open bitGroup <name> { ... }` 的块体（到第一个单独 } 行）。"""
    m = re.search(r"open\s+bitGroup\s+" + re.escape(name) + r"\s*\{", text)
    if not m:
        return ""
    start = m.end()
    depth = 1
    i = start
    while i < len(text) and depth > 0:
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1
    return text[start:i - 1]


def extract_func_block(text, name):
    """取函数定义块：`<ret> <name>:(...) { ... }` 到匹配的 }。"""
    # 找 `name:` 然后到后续第一个 { 开始的块
    m = re.search(r"\b" + re.escape(name) + r"\s*:\s*\(", text)
    if not m:
        return ""
    # 找这个 ( 之后的 { （跳过参数列表）
    j = text.find("{", m.end())
    if j < 0:
        return ""
    depth = 0
    i = j
    while i < len(text):
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return text[j + 1:i]
        i += 1
    return ""


def main():
    if not IR.exists():
        print(f"ERR: 找不到 {IR}")
        return 1
    text = IR.read_text(encoding="utf-8")

    # A) struct 里的平行表字段（var_ 指针字段）
    body = extract_struct_block(text, "IrBuilder")
    if not body:
        print("ERR: 找不到 open bitGroup IrBuilder")
        return 1
    fields = set()
    for m in re.finditer(r"ls_bit64\s*\*\s*(var_[a-z0-9_]+)\s*;", body):
        fields.add(m.group(1))
    # 排除「非平行表」的字段（如果有：比如 dims_start 每变量占一块但仍按 var 索引 → 仍算）
    # 目前全部 var_* 都是按 var 索引的平行表，全部纳入。

    # B) var_ensure_cap 里 grow 的表
    fbody = extract_func_block(text, "var_ensure_cap")
    if not fbody:
        print("ERR: 找不到 var_ensure_cap")
        return 1
    grown = set()
    for m in re.finditer(r"ir_grow_arr\s*\(\s*ib\.(var_[a-z0-9_]+)\s*,", fbody):
        grown.add(m.group(1))

    missing = fields - grown   # struct 有但没 grow → 扩容漏表（危险）
    extra = grown - fields     # grow 了但 struct 没这字段 → 笔误

    ok = True
    print(f"struct var_* 平行表字段数: {len(fields)}")
    print(f"var_ensure_cap grow 表数: {len(grown)}")
    if missing:
        ok = False
        print(f"❌ 缺扩容（struct 有、ensure_cap 没 grow）: {sorted(missing)}")
    if extra:
        ok = False
        print(f"❌ 多余（ensure_cap grow 了、struct 没字段）: {sorted(extra)}")
    if ok:
        print(f"✅ SoA 平行表同步一致（{len(fields)} 张表全部同步扩容）")
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
