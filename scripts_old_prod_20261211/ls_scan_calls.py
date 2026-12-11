#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""扫描 .ls 文件里某函数的【前向声明 / 定义 / 调用点】

用法:
    python3 ls_scan_calls.py <file.ls> <func_name> [func_name2 ...]

规则:
  - 剥离 // 行注释、/* */ 块注释、字符串字面量后再匹配
  - 只匹配完整标识符（func_name 后不能紧跟 \\w）
  - 分类：前向声明（以 ; 结尾且无 {） / 定义（后有 {） / 调用（其它）
"""
import io
import re
import sys

# ★ 行首黑名单：这些 token 出现在行首 → 该行不可能是函数声明
LINE_START_BLACKLIST = {
    "return",     # return f(...);
    "or",         # or (x) { return f(...); };
    "loop",       # loop (...) { ... };
    "loopStop", "orNext", "if", "else",
    "break", "continue", "goto", "case", "default",   # C 兼容
    "open", "bitGroup", "bitSort", "bitNickName",     # 无名语言声明关键字
    "extern", "import", "const",
}
# ★ 行首运算符：续行或表达式，绝不是声明
LINE_START_OPERATORS = {"|", "&", "&&", "||", "+", "-", "*", "/", "%", "^", "~", "!", "(", "["}


def build_mask(text):
    """返回与 text 等长的布尔列表：True = 该字符是有效代码（非注释/非字符串内容）"""
    n = len(text)
    valid = [True] * n
    i = 0
    in_line = False
    in_blk = False
    while i < n:
        c = text[i]
        if in_line:
            if c == "\n":
                in_line = False
            else:
                valid[i] = False
            i += 1
            continue
        if in_blk:
            if c == "*" and i + 1 < n and text[i + 1] == "/":
                valid[i] = valid[i + 1] = False
                in_blk = False
                i += 2
                continue
            valid[i] = False
            i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            valid[i] = valid[i + 1] = False
            in_line = True
            i += 2
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "*":
            valid[i] = valid[i + 1] = False
            in_blk = True
            i += 2
            continue
        if c == '"':
            valid[i] = False
            i += 1
            while i < n:
                valid[i] = False
                if text[i] == "\\":
                    if i + 1 < n:
                        valid[i + 1] = False
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if c == "'":
            valid[i] = False
            i += 1
            while i < n:
                valid[i] = False
                if text[i] == "\\":
                    if i + 1 < n:
                        valid[i + 1] = False
                    i += 2
                    continue
                if text[i] == "'":
                    i += 1
                    break
                i += 1
            continue
        i += 1
    return valid


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    path = sys.argv[1]
    names = sys.argv[2:]
    text = io.open(path, encoding="utf-8").read()
    valid = build_mask(text)
    lines = text.split("\n")
    # 行首偏移
    offs = [0]
    for l in lines[:-1]:
        offs.append(offs[-1] + len(l) + 1)

    def line_of(pos):
        lo, hi = 0, len(offs) - 1
        while lo < hi:
            mid = (lo + hi + 1) // 2
            if offs[mid] <= pos:
                lo = mid
            else:
                hi = mid - 1
        return lo

    total_bad = 0
    for name in names:
        pat = re.compile(r"(?<![\w])" + re.escape(name) + r"(?![\w])")
        fwd, dfn, calls = [], [], []
        for m in pat.finditer(text):
            s, e = m.start(), m.end()
            if not valid[s]:
                continue
            # 该行有效部分
            li = line_of(s)
            # 检查是否为声明/定义：向后看是否先遇到 ; 还是 {
            item = (li + 1, lines[li].strip())

            # ---- 关键：只有「行首是返回类型 + 名字 + (参数);」才是声明 ----
            # 取该行有效代码（去注释）
            raw = lines[li]
            code_chars = []
            base = offs[li]
            for k, ch in enumerate(raw):
                if base + k < len(valid) and valid[base + k]:
                    code_chars.append(ch)
            code = "".join(code_chars).strip()

            # ★ 行首黑名单：无名语言关键字 / 运算符出现在行首 → 一定不是声明
            first_tok = ""
            mf = re.match(r"^([A-Za-z_]\w*|[|&+\-*/%^~!(])", code)
            if mf:
                first_tok = mf.group(1)
            if first_tok in LINE_START_BLACKLIST or first_tok in LINE_START_OPERATORS:
                calls.append(item)
                continue

            # 名字紧跟 ( 且整行以 ; 结尾、不以 { 结尾、无 '='、名字在行首附近
            m2 = re.match(r"^([A-Za-z_]\w*)\s+" + re.escape(name) + r"\s*\(", code)
            is_decl_line = (m2 is not None and code.endswith(";")
                            and "=" not in code and "{" not in code)
            is_def_line = False
            if re.match(r"^([A-Za-z_]\w*)\s+" + re.escape(name) + r"\s*\(", code) and "{" in code:
                is_def_line = True

            if is_decl_line:
                fwd.append(item)
            elif is_def_line:
                dfn.append(item)
            else:
                calls.append(item)

        print(f"=== {name} ===")
        print(f"  前向声明 {len(fwd)}:")
        for ln, txt in fwd:
            print(f"    L{ln}: {txt[:110]}")
        print(f"  定义 {len(dfn)}:")
        for ln, txt in dfn:
            print(f"    L{ln}: {txt[:110]}")
        print(f"  调用 {len(calls)}:")
        for ln, txt in calls:
            print(f"    L{ln}: {txt[:110]}")
        if len(dfn) > 1:
            print(f"  ⚠️⚠️ 定义了 {len(dfn)} 次！无名语言对同名函数不报错，必须查")
            total_bad += 1
        print()

    if total_bad:
        print(f"❌ 发现 {total_bad} 个函数存在重复定义")
        sys.exit(2)


if __name__ == "__main__":
    main()
