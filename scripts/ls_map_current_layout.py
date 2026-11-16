#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ls_map_current_layout.py —— 步骤1：扫描 main.ls，生成函数位置表

输出 JSON：
{
  "file": "...",
  "total_lines": N,
  "header": {"start": 1, "end": X},          # 区 0：文件头 + 常量 + 枚举
  "structs": [{"name":..., "start":..., "end":...}],   # 结构体（不动）
  "externs": {"start":..., "end":...},        # extern 块（不动）
  "forward_decls": {"start":..., "end":...},  # 顶部批量前向声明块（不动）
  "functions": [{"name":..., "prefix":..., "zone":N, "start":..., "end":...}]
}

识别规则：
- 函数定义：顶格 `类型 名字(`，且以 `{` 结尾（或下一行是 `{`）
- 前向声明：顶格 ... `);`  —— 顶部连续的声明块整体不搬
- 结构体：`open bitGroup X {` / `open bitSort X {` / `open bitNickName X`
- extern：`extern ...`
"""
import argparse
import json
import re
import sys

ZONE_PREFIX = [
    ("util_", 1), ("ast_", 2), ("tok_", 3), ("lex_", 4),
    ("symtab_", 5), ("type_", 6), ("var_", 7), ("array_", 8),
    ("struct_", 9), ("enum_", 9),
    ("func_", 10), ("expr_", 11), ("operator_", 12), ("control_", 13),
    ("contract_", 14), ("ir_", 15),
    ("err_", 16), ("diag_", 16),
    ("flow_", 17), ("loader_", 17), ("parser_", 17), ("sema_", 17), ("codegen_", 17),
]

# 特例：跨类归主责
ZONE_OVERRIDE = {
    "lex_contract_scan_at_guard": 4,
    "type_parse_decl": 6,
    "parser_parse_module": 17,
    "main": 17,
}

# ★ 类型放宽为任意标识符：ls_mem / ls_bit64 / TypeStr 都算
#   旧版白名单漏了 ls_mem 等非 ls_bit* 的小写类型（2026-11-13 踩）
TYPES = r'[A-Za-z_]\w*'
NOT_TYPE_KW = {'or','loop','of','return','import','module','const','open',
               'extern','bitGroup','bitSort','bitNickName'}

RE_DEF = re.compile(r'^(' + TYPES + r')\s*\*{0,3}\s*([A-Za-z_]\w*)\s*\(')
RE_FWD = re.compile(r'^(' + TYPES + r')\s*\*{0,3}\s*([A-Za-z_]\w*)\s*\([^;]*\)\s*;\s*$')
RE_STRUCT = re.compile(r'^open\s+(bitGroup|bitSort|bitNickName)\s+([A-Za-z_]\w*)')
RE_EXTERN = re.compile(r'^extern\b')


def brace_delta(lines, start, end_inclusive):
    """计算 [start, end]（0-based）区间的花括号净增量。
    正确处理 // 行注释、/* */ 块注释、字符串字面量。
    ★ 2026-11-13 踩：旧版只清 // 不清 /* */，`/* { */` 里的 { 让深度永不平衡，
      导致 control_parse_stmt 之后所有函数的 end 算错（end 保持初值）。
    """
    depth = 0
    in_block = False
    for j in range(start, end_inclusive + 1):
        line = lines[j]
        i = 0
        L = len(line)
        while i < L:
            if in_block:
                k = line.find('*/', i)
                if k < 0:
                    i = L
                else:
                    in_block = False
                    i = k + 2
                continue
            c = line[i]
            if c == '/' and i + 1 < L and line[i+1] == '/':
                break                      # 行注释，剩余忽略
            if c == '/' and i + 1 < L and line[i+1] == '*':
                in_block = True
                i += 2
                continue
            if c == '"':
                k = i + 1
                while k < L:
                    if line[k] == '\\':
                        k += 2
                        continue
                    if line[k] == '"':
                        k += 1
                        break
                    k += 1
                i = k
                continue
            if c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
            i += 1
    return depth


def zone_of(name):
    if name in ZONE_OVERRIDE:
        return ZONE_OVERRIDE[name]
    best = None
    for pfx, z in ZONE_PREFIX:
        if name.startswith(pfx):
            # 取最长前缀匹配
            if best is None or len(pfx) > len(best[0]):
                best = (pfx, z)
    return best[1] if best else 0


def scan(path):
    lines = open(path, encoding='utf-8').read().split('\n')
    n = len(lines)

    structs = []
    extern_lines = []
    fwd_decl_lines = []
    funcs = []

    for i, raw in enumerate(lines):
        if RE_STRUCT.match(raw):
            structs.append({"name": RE_STRUCT.match(raw).group(2), "start": i + 1})
            continue
        if RE_EXTERN.match(raw):
            extern_lines.append(i + 1)
            continue
        m = RE_FWD.match(raw)
        if m and m.group(1) not in NOT_TYPE_KW:
            fwd_decl_lines.append((i + 1, m.group(2)))
            continue
        m = RE_DEF.match(raw)
        if m and m.group(1) not in NOT_TYPE_KW:
            # ★ 排除单行声明：以 ');' 结尾且不含 '{'
            #   （L7623 的 control_parse_stmt 前向声明曾被当定义，2026-11-13 踩）
            stripped = raw.rstrip()
            if stripped.endswith(');') and '{' not in stripped:
                fwd_decl_lines.append((i + 1, m.group(2)))
                continue
            funcs.append({"name": m.group(2), "start": i + 1})
            continue

    # 计算每个函数的结束行：从 start 起找配对的 '}'
    for f in funcs:
        s = f["start"] - 1
        depth = 0
        started = False
        end = s
        for j in range(s, n):
            d = brace_delta(lines, j, j)
            depth += d
            if '{' in lines[j]:
                started = True
            if started and depth <= 0:
                end = j
                break
        if not (started and depth <= 0):
            print(f"⚠️ {f['name']} L{f['start']} 未找到闭合括号（depth={depth}）")
        f["end"] = end + 1

        f["prefix"] = (re.match(r'[a-z]+_', f["name"]).group(0)
                       if re.match(r'[a-z]+_', f["name"]) else f["name"])
        f["zone"] = zone_of(f["name"])

    # 结构体的结束行
    for st in structs:
        s = st["start"] - 1
        depth = 0
        started = False
        st["end"] = st["start"]
        for j in range(s, n):
            depth += brace_delta(lines, j, j)
            if '{' in lines[j]:
                started = True
            if started and depth <= 0:
                st["end"] = j + 1
                break

        f["start_orig"] = f["start"]

    # ★ 把「函数之间的孤立注释块」并入下方最近函数的块
    #   规则：向上回溯，遇到空行最多隔 1 行，遇到注释/块注释边界就继续，
    #   遇到实质代码行或其他块的边界就停。
    #   2026-11-13：不加这步，638 行注释会丢。
    fs_sorted = sorted(funcs, key=lambda x: x["start"])
    occupied = set()
    for st in structs:
        for i in range(st["start"], st["end"] + 1):
            occupied.add(i)

    for k, f in enumerate(fs_sorted):
        top = f["start"]
        prev_block_end = (fs_sorted[k - 1]["end"] if k > 0
                          else (structs[-1]["end"] if structs else 0))
        j = top - 1
        while j > prev_block_end and j > 0:
            t = lines[j - 1].strip()
            if t == "":
                j -= 1
                continue
            if t.startswith("//") or t.startswith("*") or t.startswith("/*") \
               or t.endswith("*/") or t.startswith("/*") or t.endswith("*/"):
                j -= 1
                continue
            break
        # 回溯终点：j 指向最后一条非注释行；注释从 j+1 开始
        new_top = j + 1 if j + 1 < top else top
        # 若回溯到头一行的上一行是非空非注释，说明回溯失败，保守不动
        if new_top < top:
            f["start"] = new_top
        f["end"] = f["end"]

    return {
        "file": path,
        "total_lines": n,
        "structs": structs,
        "extern_lines": extern_lines,
        "forward_decls": [{"line": l, "name": nm} for l, nm in fwd_decl_lines],
        "functions": funcs,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--out", default="/tmp/current_layout.json")
    args = ap.parse_args()

    data = scan(args.src)
    json.dump(data, open(args.out, "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

    fs = data["functions"]
    print(f"文件: {args.src}")
    print(f"总行数: {data['total_lines']}")
    print(f"结构体: {len(data['structs'])}")
    print(f"extern 行: {len(data['extern_lines'])}")
    print(f"前向声明: {len(data['forward_decls'])}")
    print(f"函数定义: {len(fs)}")

    from collections import Counter
    zc = Counter(f["zone"] for f in fs)
    print("\n=== 各区函数数 ===")
    for z in sorted(zc):
        print(f"  区 {z:>2}: {zc[z]:>3}")

    nozone = [f for f in fs if f["zone"] == 0]
    if nozone:
        print(f"\n⚠️ 无区归属 {len(nozone)} 个:")
        for f in nozone:
            print(f"  L{f['start']} {f['name']}")

    # 重叠检查
    fs_sorted = sorted(fs, key=lambda x: x["start"])
    for a, b in zip(fs_sorted, fs_sorted[1:]):
        if a["end"] >= b["start"]:
            print(f"\n⚠️ 范围重叠: {a['name']}(L{a['start']}-{a['end']}) "
                  f"vs {b['name']}(L{b['start']}-{b['end']})")

    print(f"\n已写 {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
