#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
compare_asm_by_func.py —— 按函数名分段对比两份 .s 汇编

用途：阶段 2 纯重排后，验证「每个函数的机器码字节完全一致」。
      （函数在 .s 里的先后顺序可能变，但每个函数的内容不能变。）

做法：
  1. 扫描 .s，识别每个函数的边界：
     - 起点：以 _ 开头的符号标签（如 `_util_strbuf_new:`）
     - 终点：下一个函数标签或 .section 切换
  2. 把每个函数的指令块规范化（去掉地址列/局部标签编号差异）
  3. 逐函数比对

用法：
  python3 compare_asm_by_func.py before.s after.s
"""
import argparse
import re
import sys

RE_FUNC_LABEL = re.compile(r'^(_[A-Za-z_]\w*):\s*$')
RE_ANY_LABEL = re.compile(r'^([._A-Za-z]\w*):')


def load_funcs(path):
    """把 .s 切成 {函数名: [指令行]}"""
    funcs = {}
    cur = None
    buf = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for raw in f:
            line = raw.rstrip('\n')
            m = RE_FUNC_LABEL.match(line)
            if m:
                if cur:
                    funcs[cur] = buf
                cur = m.group(1)
                buf = []
                continue
            # 遇到 .section/.data/.globl 等伪指令：若当前函数已开始，则结束
            if line.startswith('\t.section') or line.startswith('.section'):
                if cur:
                    funcs[cur] = buf
                    cur = None
                    buf = []
                continue
            # ★ 进入 __proof 段后，后续内容不属于任何函数
            #   （旧版仅判 .section 前缀，被字符串内容 ".section __TEXT,__proof" 骗过）
            # 字符串池/数据段/证明段都不是函数代码
            if re.match(r'^\s*\.section\s+__TEXT,(__proof|__cstring)', line) \
               or re.match(r'^\s*\.(cstring|data|const|bss)\b', line):
                if cur:
                    funcs[cur] = buf
                    cur = None
                    buf = []
                if '__proof' in line:
                    break
                continue
            if cur is not None:
                # 去掉地址列（如 0000000000000000）和行号注释
                t = re.sub(r'^\s*[0-9a-f]{8,}\s+', '', line)
                t = re.sub(r'\s+##.*$', '', t)
                # ★ 剔除编译器生成的「# function <下一个函数名>」标记
                #   该标记天然随函数物理顺序变化，不属于机器码本身
                if re.match(r'^\s*#\s*function\s+\w+\s*$', t):
                    continue
                # .globl 属于「下一个函数」的声明，会被错误吞进上一函数块尾部
                # 归一到固定占位，消除顺序差异
                if re.match(r'^\s*\.globl\s+_\w+\s*$', t):
                    continue
                if t.strip():
                    buf.append(t.rstrip())
    if cur:
        funcs[cur] = buf
    return funcs


def normalize(lines):
    """把局部标签/字符串标号规范化，消除「因重排产生的编号差异」

    消除项：
      - LBB0_1 → LBB              （基本块标号，随顺序变）
      - .L_123 / l_.str.5 → .L    （局部/字符串标号，随字符串池顺序变）
      - 字符串内容本身保留（内容一致即通过）
    """
    out = []
    for l in lines:
        t = re.sub(r'\bLBB\d+_\d+\b', 'LBB', l)
        # 所有 .L<任意前缀>_<数字> 形式统一归一到 .L<PREFIX>
        # 覆盖 .Lstr_N / .Ljt_xxx_N / .Lccok_N / .L_N 等
        t = re.sub(r'\.L([A-Za-z_]*?)_?\d+\b', r'.L\1', t)
        t = re.sub(r'\bL_\w+\d+\b', 'L', t)
        t = re.sub(r'\bl_\w+\.\d+\b', 'LSTR', t)
        out.append(t)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("before")
    ap.add_argument("after")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    a = load_funcs(args.before)
    b = load_funcs(args.after)

    print(f"before: {len(a)} 个函数")
    print(f"after : {len(b)} 个函数")

    only_a = set(a) - set(b)
    only_b = set(b) - set(a)
    if only_a:
        print(f"\n⚠️ 只在 before 里: {sorted(only_a)[:10]}")
    if only_b:
        print(f"\n⚠️ 只在 after 里: {sorted(only_b)[:10]}")

    same = 0
    diff = []
    for name in sorted(set(a) & set(b)):
        la, lb = normalize(a[name]), normalize(b[name])
        if la == lb:
            same += 1
        else:
            diff.append((name, la, lb))

    print(f"\n一致: {same}   不同: {len(diff)}")

    for name, la, lb in diff[:10]:
        print(f"\n--- {name} ---")
        print(f"  行数 {len(la)} vs {len(lb)}")
        # 找第一个差异
        for i, (x, y) in enumerate(zip(la, lb)):
            if x != y:
                print(f"  首个差异 @ 第 {i+1} 行:")
                print(f"    before: {x[:110]}")
                print(f"    after : {y[:110]}")
                break
        else:
            if len(la) != len(lb):
                print(f"  前缀相同，长度不同")
        if args.verbose:
            for x in la[:5]:
                print(f"    A| {x[:100]}")
            for x in lb[:5]:
                print(f"    B| {x[:100]}")

    ok = (len(only_a) == 0 and len(only_b) == 0 and len(diff) == 0)
    print(f"\n{'✅ PASS' if ok else '❌ FAIL'}  按函数名分段对比")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
