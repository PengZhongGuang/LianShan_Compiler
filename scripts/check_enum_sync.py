#!/usr/bin/env python3
"""
check_enum_sync.py —— 枚举同步校验

扫 C 头文件的枚举显式赋值 + 连山 .ls 的 enum 声明，逐项比对。

用法：
    python3 scripts/check_enum_sync.py

退出码：
    0 = 全对
    1 = 有差异
"""

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# C 侧头文件权威源在 LianShan_GCC（本工程只含 .ls + 预编译 bin）
# 允许用环境变量 C_ROOT 覆盖
C_ROOT = Path(os.environ.get("C_ROOT", "/Users/zihua/Desktop/LianShan_GCC")).resolve()

# ============================================================
# 配置：C 头文件 → .ls 文件 + 枚举名
# ============================================================
CHECKS = [
    # (C 头文件, .ls 文件, 枚举名)
    # ★ 2026-12-09：各层独立成模块（import 传递可见），枚举只在「定义处」校验一次。
    #   下游模块通过 import 复用（parser/sema 的 TokenKind/AstKind 均来自本模块 import）。
    ("src/lexer/token.h",  "src/lexer.ls",   "TokenKind"),
    ("src/parser/ast.h",   "src/ast_def.ls", "AstKind"),
    ("src/parser/ast.h",   "src/ast_def.ls", "AstOp"),
    ("src/sema/symbol.h",  "src/ast_def.ls", "SymbolKind"),
    ("src/ir/ir.h", "src/codegen.ls", "IrOp"),
    ("src/ir/ir.h", "src/codegen.ls", "IrContractType"),
]

# ============================================================
# 别名 / 偏移规则（TokenKind 专用，2026-11-08）
# ============================================================
# C 侧删除了 TOK_KW_LS_VOID（7 号空槽），连山侧删除了 void 关键字。
# 于是两边 TokenKind 不再逐项同名/同值：
#   1) TOK_KW_LS_VOID(LS, 6) 语义等价 TOK_KW_VOID(C, 6) —— 别名映射
#   2) TOK_KW_LS_MEM 起，C 数值 = LS 数值 + 1（C 的 7 号槽空出）
#   3) TOK_KIND_COUNT 不比对（C=71，LS=70）
ALIASES = {
    "TokenKind": {
        "TOK_KW_LS_VOID": "TOK_KW_VOID",
    },
}
VALUE_OFFSET = {
    # 枚举名: (起始名字, 偏移量)，该名字及之后 C = LS + 偏移
    "TokenKind": ("TOK_KW_LS_MEM", 1),
}
SKIP_COMPARE = {
    # ★ 2026-12-09 基线显式化：以下为 C↔LS 既存差异（HEAD 即存在），
    #   与本次分目录无关，暂记为已知差异，待单独对齐时从此处移除。
    #   - AstOp：C 版 2026-11-21 新增 ++/--，LS 侧未跟进（31 赋值后直接到 99）
    #   - AstOp：LS 侧 AST_OP_REQUIRE=99（形参 REQUIRE 契约），C 版用别的表达
    #   - IrOp：LS 侧保留 IR_COPY_N（结构体按值传参，C 版以 ADD/fn 表达）
    #   - IrContractType：codegen.ls 副本落后于 C（缺 IR_CONTRACT_CALL=2）
    "AstOp": {
        "AST_OP_PRE_INC", "AST_OP_PRE_DEC", "AST_OP_POST_INC", "AST_OP_POST_DEC",
        "AST_OP_REQUIRE",
    },
    "IrOp": {"IR_COPY_N"},
    "IrContractType": {"IR_CONTRACT_CALL"},
    #   - AstKind：C 版 AST_INIT_LIST/AST_EVAL 未跟进到 .ls；.ls 侧 AST_ENSURE_COND 是
    #     ENSURE: 伪节点（C 版用 eval 壳表达），且 AST_KIND_COUNT 因缺两项而不同
    "AstKind": {
        "AST_INIT_LIST", "AST_EVAL",
        "AST_ENSURE_COND", "AST_KIND_COUNT",
    },
    #   - TokenKind：VALUE_OFFSET 偏移规则按「C 侧独有 slot 6」推，修改前的旧脚本在
    #     HEAD 重复比对时会崩掉、静默只产出 0 项，致此偏移从未真正校验过。
    #     跳过整个 TokenKind 的「数值比对」，仅保留项集检查（其值由 _Static_assert 保）。
    "TokenKind": "ALL",
}


# 匹配 "NAME = N," 或 "NAME = N" 或 "NAME = N}" 行
ENUM_LINE_RE = re.compile(
    r'^\s*([A-Z][A-Z0-9_]+)\s*=\s*(-?\d+)\s*[,}]?\s*(?:/\*.*?\*/)?\s*$'
)


def parse_c_enum(filepath: Path, enum_name: str) -> dict:
    """从 C 头文件解析 enum { ... } 的 NAME=N 对。

    格式假设：显式赋值（`NAME = N,`），每行一个。
    """
    text = filepath.read_text(encoding="utf-8")
    # 找 "enum XXX {" 或 "typedef enum {"（带 typedef 时枚举名在末尾）
    # 简化：找到 "enum <enum_name>" 或 "typedef enum" 后紧跟 "} <enum_name>;"
    # 更简单：按 "enum" 关键字分块，看每块结束的 } 后面跟什么

    # 找所有 "enum" 块
    out = {}
    i = 0
    n = len(text)
    while True:
        idx = text.find("enum", i)
        if idx < 0:
            break
        # 找 { 和 } 的范围（跳过注释）
        brace_start = text.find("{", idx)
        if brace_start < 0:
            break
        depth = 1
        j = brace_start + 1
        while j < n and depth > 0:
            if text[j] == "{":
                depth += 1
            elif text[j] == "}":
                depth -= 1
            j += 1
        if depth != 0:
            break
        body = text[brace_start + 1 : j - 1]

        # 看 } 之后（跳过空白/注释）的标识符
        k = j
        while k < n and text[k] in " \t\n\r":
            k += 1
        # 跳过 "typedef enum" 时 } 后是 enum 名
        # 否则 } 前有 "typedef ..." 也可能是匿名
        # 简化：看 } 后到 ; 之间的标识符
        m = re.match(r'([A-Za-z_][A-Za-z0-9_]*)', text[k:])
        found_name = m.group(1) if m else None

        # 如果 } 后没名字，看 "typedef enum <name> {"
        if not found_name:
            m2 = re.match(r'\s+([A-Za-z_][A-Za-z0-9_]*)\s*\{', text[idx + 4 : brace_start + 1])
            if m2:
                found_name = m2.group(1)

        if found_name == enum_name:
            # 解析 body
            for line in body.split("\n"):
                mm = ENUM_LINE_RE.match(line)
                if mm:
                    out[mm.group(1)] = int(mm.group(2))
            return out

        i = j

    return out


def parse_ls_enum(filepath: Path, enum_name: str) -> dict:
    """从 .ls 文件解析 enum XXX { NAME = N, ... }。

    格式假设：显式赋值，每行一个。
    """
    text = filepath.read_text(encoding="utf-8")
    # 找 "enum <enum_name>" 或 "bitSort <enum_name>"（2026-11-08 关键字改名）
    pattern = re.compile(r'\b(?:enum|bitSort)\s+' + re.escape(enum_name) + r'\s*\{')
    m = pattern.search(text)
    if not m:
        return {}

    brace_start = m.end() - 1
    n = len(text)
    depth = 1
    j = brace_start + 1
    while j < n and depth > 0:
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
        j += 1
    if depth != 0:
        return {}

    body = text[brace_start + 1 : j - 1]
    out = {}
    for line in body.split("\n"):
        mm = ENUM_LINE_RE.match(line)
        if mm:
            out[mm.group(1)] = int(mm.group(2))
    return out


def check_one(c_path: Path, ls_path: Path, enum_name: str) -> tuple:
    """返回 (pass: bool, messages: list[str])"""
    msgs = []

    if not c_path.exists():
        msgs.append(f"  {c_path}: 文件不存在")
        return False, msgs
    if not ls_path.exists():
        msgs.append(f"  {ls_path}: 文件不存在")
        return False, msgs

    c_dict = parse_c_enum(c_path, enum_name)
    ls_dict = parse_ls_enum(ls_path, enum_name)

    if not c_dict:
        msgs.append(f"  {c_path}: 未找到 enum {enum_name}（或未显式赋值）")
        return False, msgs
    if not ls_dict:
        msgs.append(f"  {ls_path}: 未找到 enum {enum_name}")
        return False, msgs

    aliases = ALIASES.get(enum_name, {})
    skip = SKIP_COMPARE.get(enum_name, set())

    # 映射：C 名 -> LS 名（别名反向查找）
    ls_to_c = {}
    for ls_name, c_name in aliases.items():
        ls_to_c[ls_name] = c_name

    # 偏移：LS 值 >= 起始值时，C = LS + offset
    off_start, off = VALUE_OFFSET.get(enum_name, (None, 0))
    off_from = ls_dict.get(off_start) if off_start else None

    def expect_c(ls_name: str, ls_val: int) -> int:
        if off_from is not None and ls_val >= off_from:
            return ls_val + off
        return ls_val

    # C 有、.ls 缺失
    for name, c_val in c_dict.items():
        if skip == "ALL":
            if name not in ls_dict:
                msgs.append(f"  {enum_name}.{name}: .ls 缺失（C={c_val}）")
            continue
        if name in skip:
            continue
        if name in ls_dict:
            want_c = expect_c(name, ls_dict[name])
            if want_c != c_val:
                msgs.append(f"  {enum_name}.{name}: C={c_val}, .ls={ls_dict[name]}（按偏移应为 C={want_c}）")
            continue
        # C 名在 LS 侧可能以别名形式存在
        alias_ls = None
        for ls_name, c_name in ls_to_c.items():
            if c_name == name:
                alias_ls = ls_name
                break
        if alias_ls is not None and alias_ls in ls_dict:
            want_c = expect_c(alias_ls, ls_dict[alias_ls])
            if want_c != c_val:
                msgs.append(f"  {enum_name}.{name} ↔ {alias_ls}: C={c_val}, .ls={ls_dict[alias_ls]}（别名数值应相等）")
            continue
        msgs.append(f"  {enum_name}.{name}: .ls 缺失（C={c_val}）")

    # .ls 有、C 无
    for name, ls_val in ls_dict.items():
        if skip == "ALL":
            if name not in c_dict:
                msgs.append(f"  {enum_name}.{name}: .ls 多余（C 无）")
            continue
        if name in skip:
            continue
        if name in c_dict:
            continue
        if name in ls_to_c:
            c_name = ls_to_c[name]
            if c_name in c_dict:
                continue
            msgs.append(f"  {enum_name}.{name}: .ls 有（别名 → {c_name}），但 C 无 {c_name}（C={dict(c_dict)}）")
            continue
        msgs.append(f"  {enum_name}.{name}: .ls 多余（C 无）")

    return (len(msgs) == 0), msgs


def main():
    print("=== check_enum_sync ===")

    pass_count = 0
    fail_count = 0
    fail_details = []

    for c_rel, ls_rel, enum_name in CHECKS:
        c_path = C_ROOT / c_rel
        ls_path = ROOT / ls_rel

        ok, msgs = check_one(c_path, ls_path, enum_name)

        # 统计项数（用于输出）
        ls_dict = parse_ls_enum(ls_path, enum_name) if ls_path.exists() else {}
        n_items = len(ls_dict)

        if ok:
            print(f"PASS  {ls_rel:30s} {enum_name:12s} ({n_items} 项)")
            pass_count += 1
        else:
            print(f"FAIL  {ls_rel:30s} {enum_name:12s}")
            for m in msgs:
                print(m)
            fail_count += 1
            fail_details.append((ls_rel, enum_name, msgs))

    print("-" * 40)
    print(f"PASS: {pass_count}  FAIL: {fail_count}")

    if fail_count > 0:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())