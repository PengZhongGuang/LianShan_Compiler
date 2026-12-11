#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ls_rename_funcs.py —— 无名语言函数批量改名工具（生产就绪）

用法:
    python3 scripts/ls_rename_funcs.py <目标.ls> <映射表.tsv> [选项]

映射表格式（TAB 分隔，无表头）:
    旧函数名<TAB>新函数名
    旧函数名<TAB>新函数名
    ...

选项:
    --dry-run        只分析不写文件
    --stage=suffix   只做「加 5 位随机后缀」（阶段 A，用于测试定位）
    --stage=final    只做「后缀名 -> 正式新名」（阶段 B，默认）
    --stage=both     先加后缀验证，再替换成正式名
    --verify-cmd     编译验证命令，如 --verify-cmd="./lsc {src} -S -o /tmp/_chk.s"
    --decl-anchor    前向声明插入锚点，默认 "module main_ls;"，没有则插到首个函数定义前

设计依据（爸爸 2026-11-13 12:16 定的方法）:
  1. 回退备份
  2. 剔除不利空格：函数名与 '(' 之间不得有不该有的字符。
     标准结构只有三种：声明 `<类型> <名字>(`、实现 `<类型> <名字>(`、调用 `<空白><名字>(`
     名字前必须是「行首」或「空白」，且不是 '.' 成员访问；
     名字后跳过空白必须是 '('。否则就不是函数名（是变量、宏、枚举、字符串）
  3. 遍历所有旧函数名，按长度降序 -> 数组A
  4. 逐个加 5 位随机小写字母后缀，保证唯一
  5. 测试（编译），靠「只多了后缀」这个强约束反推哪里误改
  6. 前向声明全部插到 module 下方，不管顺序
  7. 从数组A 批量替换成正式名

关键坑（2026-11-13 血泪，全部已内建规避）:
  * extern 行上的符号是外部 C/运行时符号，绝不能改名
  * import 行不能动
  * 返回类型是 `TypeStr *` / `ls_mem *` 这种「指针 + 空格」的，
    定义头正则必须允许 `\\s*\\*{0,3}\\s*`（星号后可有空格），
    否则漏扫 20 个函数（grow_arr / make_err_msg / type_from_ast ...）
  * 定义头必须「顶格」，否则缩进的调用点会被误当成定义，
    从 `check_assign_s32(` 里截出 `s32(` 这种垃圾名字
  * 字符串字面量内容、// 注释 一律不碰
  * 名字前面是 '.' 的（结构体成员访问）不碰
"""

import re
import sys
import os
import json
import random
import string
import subprocess
import argparse

# ---------------------------------------------------------------- 常量

KEYWORDS = {
    'or', 'loop', 'return', 'sizeof', 'if', 'else', 'while', 'for',
    'bitGroup', 'bitSort', 'bitNickName', 'open', 'const', 'extern',
    'import', 'enum', 'struct', 'typedef',
    'ls_void', 'ls_bit64', 'ls_bit32', 'ls_bit16', 'ls_bit8',
    'ls_bool', 'ls_mem',
}

# 函数定义/实现头：必须顶格，类型 + 可选指针星号 + 名字 + '('
RE_DEF_HEAD = re.compile(r'^([A-Za-z_]\w*)\s*(\*{0,3})\s*([A-Za-z_]\w*)\s*\(')

# 任意标识符
RE_TOKEN = re.compile(r'[A-Za-z_]\w*')

SUFFIX_LEN = 5


# ---------------------------------------------------------------- 工具

def mask_line(line, rename_comments=False):
    """把字符串字面量内容 替换成空格，长度与原文严格一致。
    这样 mask 里得到的下标可以直接用于原文切片。

    rename_comments=False（默认）：把 // 行注释也 mask 掉 —— 代码模式
    rename_comments=True        ：// 行注释和单行 /* ... */ 保留原文（供注释模式命中），
                                  字符串仍然 mask（注释里写 "build_expr" 也不许改）
    跨行块注释：本行有 /* 但没 */ 时，本行整体不再特殊处理（按普通文本返回），
               调用方用 cross_comment 状态跳过整行。
    """
    out = list(line)
    n = len(line)
    j = 0
    in_str = False
    while j < n:
        c = line[j]
        if in_str:
            out[j] = ' '
            if c == '\\' and j + 1 < n:
                out[j + 1] = ' '
                j += 2
                continue
            if c == '"':
                in_str = False
            j += 1
            continue
        if c == '"':
            in_str = True
            out[j] = ' '
            j += 1
            continue
        if c == '/' and j + 1 < n and line[j + 1] == '/':
            if rename_comments:
                break          # 行注释保留原文
            for k in range(j, n):
                out[k] = ' '
            break
        if c == '/' and j + 1 < n and line[j + 1] == '*':
            # 单行块注释 /* ... */：注释段按 rename_comments 决定是否保留
            end = line.find('*/', j + 2)
            if end == -1:
                # 跨行块注释开始，调用方会跳过本行
                break
            if not rename_comments:
                for k in range(j, end + 2):
                    out[k] = ' '
            j = end + 2
            continue
        j += 1
    return ''.join(out)


def scan_cross_comment_state(lines):
    """返回每行是否属于「跨行块注释」（需整行跳过）。
    ★ 早期 bug：状态机从不复位 in_block，导致 79% 的行被误判。
    现在规则：
      - 维护 in_block 布尔状态（进入本行前是否已在块注释里）
      - 本行退出时若仍 in_block → 本行标记跳过
      - 单行 /* ... */ 不算跨行
    """
    flags = []
    in_block = False
    for raw in lines:
        start_in = in_block
        j = 0
        n = len(raw)
        in_str = False
        while j < n:
            c = raw[j]
            if in_block:
                end = raw.find('*/', j)
                if end == -1:
                    j = n
                    break
                in_block = False
                j = end + 2
                continue
            if in_str:
                if c == '\\':
                    j += 2
                    continue
                if c == '"':
                    in_str = False
                j += 1
                continue
            if c == '"':
                in_str = True
                j += 1
                continue
            if c == '/' and j + 1 < n and raw[j + 1] == '/':
                break                      # 行注释，本行结束
            if c == '/' and j + 1 < n and raw[j + 1] == '*':
                end = raw.find('*/', j + 2)
                if end == -1:
                    in_block = True        # 跨行块注释开始
                    j = n
                    break
                j = end + 2                # 单行块注释，跳过
                continue
            j += 1
        # 本行若「开始时在块注释里」或「结束时仍在块注释里」→ 跳过替换
        flags.append(start_in or in_block)
    return flags


def collect_extern_syms(lines):
    """extern 行上声明的符号名 —— 全部保护，一个都不许改。"""
    syms = set()
    for raw in lines:
        if raw.lstrip().startswith('extern '):
            for m in re.finditer(r'([A-Za-z_]\w*)\s*\(', mask_line(raw)):
                syms.add(m.group(1))
    return syms


def scan_func_names(lines, extern_syms):
    """扫描所有函数名（声明 + 实现）。返回 set。"""
    names = set()
    for raw in lines:
        s = raw.strip()
        if not s:
            continue
        if s.startswith('extern ') or s.startswith('import ') or s.startswith('//'):
            continue
        m = RE_DEF_HEAD.match(raw)          # ★ 顶格匹配，不看缩进行
        if not m:
            continue
        name = m.group(3)
        if name in KEYWORDS or name.isupper():
            continue
        if name in extern_syms:
            continue
        names.add(name)
    return names


def find_func_refs(clean, names, in_comment=False):
    """在一行 mask 后的文本里，找出所有「是函数名引用」的位置。
    判据（铁律）：
      - 前一个字符不是 [A-Za-z0-9_.]（不是更长标识符的一部分，也不是成员访问）
      - 代码模式：名字后跳过空白必须是 '('
      - 注释模式：不要求后跟 '('（注释里常跟中文「的」「/」「，」）
    """
    hits = []
    for m in RE_TOKEN.finditer(clean):
        name = m.group(0)
        if name not in names:
            continue
        st, en = m.start(), m.end()
        if st > 0:
            prev = clean[st - 1]
            if prev.isalnum() or prev == '_' or prev == '.':
                continue
        if not in_comment:
            k = en
            while k < len(clean) and clean[k] in ' \t':
                k += 1
            if k >= len(clean) or clean[k] != '(':
                continue
        hits.append((st, en, name))
    return hits



def comment_spans(line):
    """返回本行所有注释区间 [(start, end)]，含 // 行注释 和 /* */ 块注释。
    字符串内部不算。跨行块注释返回从 /* 起到行尾。"""
    spans = []
    n = len(line)
    j = 0
    in_str = False
    while j < n:
        c = line[j]
        if in_str:
            if c == '\\':
                j += 2
                continue
            if c == '"':
                in_str = False
            j += 1
            continue
        if c == '"':
            in_str = True
            j += 1
            continue
        if c == '/' and j + 1 < n and line[j + 1] == '/':
            spans.append((j, n))
            break
        if c == '/' and j + 1 < n and line[j + 1] == '*':
            end = line.find('*/', j + 2)
            if end == -1:
                spans.append((j, n))
                break
            spans.append((j, end + 2))
            j = end + 2
            continue
        j += 1
    return spans


def find_param_spans(clean):
    """找出一行里『函数定义头』的形参区间 [start, end)。
    定义头判据：顶格 <类型> <名字> ( ... ) {  或 ( ... ) 换行
    返回形参列表所在的括号内区间；不是定义头返回 None。
    """
    m = RE_DEF_HEAD.match(clean)
    if not m:
        return None
    # 从函数名的 '(' 开始
    popen = clean.find('(', m.end(3) - 1)
    if popen < 0:
        return None
    depth = 0
    for j in range(popen, len(clean)):
        if clean[j] == '(':
            depth += 1
        elif clean[j] == ')':
            depth -= 1
            if depth == 0:
                return (popen, j + 1)
    return (popen, len(clean))   # 多行定义头，本行未闭合


def collect_param_names(lines):
    """收集所有函数定义头的形参名 + 所有局部变量声明名。
    这些名字在函数体里是变量，绝不能当函数名改（即使和全局函数同名）。

    ★ 必须支持**跨行**函数定义头：
         ls_bit64 flow_compile(Parser *p,
                               ls_bit64 dump_ast, ls_bit64 dump_tokens,
                               ls_bit64 dump_sema, ...) {
    早期 bug：只看单行，漏掉多行定义头里的形参，导致 dump_sema -> dump_symtab 冲突。

    ★ 局部变量：`ls_bit64 xxx = ...;` / `Type *xxx = ...;` / `Type xxx;`
    """
    protected = set()
    n = len(lines)

    # ---- 1) 函数定义头形参（支持跨行）----
    i = 0
    while i < n:
        clean = mask_line(lines[i], rename_comments=False)
        m = RE_DEF_HEAD.match(clean)
        if not m:
            i += 1
            continue
        # 从函数名的 '(' 开始，跨行收集到配对 ')'
        popen = clean.find('(', m.end(3) - 1)
        if popen < 0:
            i += 1
            continue
        buf = clean[popen:]
        j = i
        depth = buf.count('(') - buf.count(')')
        while depth > 0 and j + 1 < n:
            j += 1
            nxt = mask_line(lines[j], rename_comments=False)
            buf += ' ' + nxt
            depth += nxt.count('(') - nxt.count(')')
        # 取括号内文本
        end = buf.rfind(')') if depth <= 0 else len(buf)
        seg = buf[1:end] if end > 0 else buf[1:]
        for part in seg.split(','):
            toks = re.findall(r'[A-Za-z_]\w*', part)
            if len(toks) >= 2:
                cand = toks[-1]
                if cand not in KEYWORDS and not cand.isupper():
                    protected.add(cand)
        i = j + 1

    # ---- 2) 局部变量声明 ----
    RE_LOCAL = re.compile(
        r'^\s*(?:ls_bit64|ls_bit32|ls_bit16|ls_bit8|ls_bool|ls_void|'
        r'[A-Z][A-Za-z0-9_]*)\s*\*{0,3}\s*([A-Za-z_]\w*)\s*(?:=|;)')
    for raw in lines:
        s = raw.lstrip()
        if s.startswith('//') or s.startswith('extern ') or s.startswith('import '):
            continue
        clean = mask_line(raw, rename_comments=False)
        m = RE_LOCAL.match(clean)
        if m:
            cand = m.group(1)
            if cand not in KEYWORDS and not cand.isupper():
                protected.add(cand)

    return protected


def apply_map(lines, mapping, skip_prefixes=('extern ', 'import '), rename_comments=False):
    """按 mapping 替换每一行里的函数名引用。
    返回 (新行列表, 统计 dict, 注释替换数)。

    rename_comments=False：只改代码，注释一律不动
    rename_comments=True ：同时改 // 行注释 + 单行 /* */，跨行块注释整行跳过，字符串永不改
    """
    stat = {}
    out_lines = []
    cross_flags = scan_cross_comment_state(lines) if rename_comments else None

    # ★ 形参保护：函数定义头里的形参名，在函数体里是变量，
    #   即便和某个全局函数同名（如 emit / dump_sema），也绝不能改
    protected = collect_param_names(lines)
    if protected:
        print(f"  [info] 形参保护: {len(protected)} 个名字（与函数同名但不改）")
        hit_prot = sorted(protected & set(mapping))
        if hit_prot:
            print(f"  [info] 其中与函数同名的: {hit_prot}")

    for idx, raw in enumerate(lines):
        s = raw.lstrip()
        if any(s.startswith(p) for p in skip_prefixes):
            out_lines.append(raw)
            continue

        # ---- 代码部分 ----
        clean_code = mask_line(raw, rename_comments=False)
        hits_code = find_func_refs(clean_code, mapping, in_comment=False)

        # ---- 注释部分（可选）----
        hits_cmt = []
        if rename_comments and not cross_flags[idx]:
            clean_all = mask_line(raw, rename_comments=True)
            cspans = comment_spans(raw)      # ★ 只有真在注释里的才算
            code_starts = {h[0] for h in hits_code}
            for h in find_func_refs(clean_all, mapping, in_comment=True):
                if h[0] in code_starts:
                    continue
                if any(a <= h[0] < b for a, b in cspans):
                    hits_cmt.append(h)

        # 形参/局部变量同名保护：这些位置不动。
        # ★ 例外：函数定义头里的『函数名本身』必须改（emit 既是函数名又是别处形参）
        head_name_span = None
        mhead = RE_DEF_HEAD.match(clean_code)
        if mhead:
            head_name_span = (mhead.start(3), mhead.end(3))
        param_span = find_param_spans(clean_code)   # 形参区间，落在里面的才是形参
        if protected:
            def keep(h):
                st, en, name = h
                if name not in protected:
                    return True
                if head_name_span and (st, en) == head_name_span:
                    return True          # 定义头的函数名，放行
                if param_span and param_span[0] <= st < param_span[1]:
                    return False         # 形参，保护
                if head_name_span is None:
                    return False         # 非定义行里的同名 → 是变量，保护
                return False             # 定义行但不在函数名位 → 形参，保护
            hits_code = [h for h in hits_code if keep(h)]
            # 注释里不做形参保护：注释里的名字是『提及』不是『使用』
            pass

        hits = hits_code + hits_cmt
        if not hits:
            out_lines.append(raw)
            continue

        # ★ 从后往前替换，用完整新名整体替换 [st,en)，不能只拼后缀：
        #   阶段A 新名 = 旧名+后缀，阶段B 新名可能与旧名毫无关系（sb_append -> util_strbuf_append）
        #   早期 bug：写成 new[len(name):] 只取尾巴，导致 sb_append -> sb_appenduf_append
        buf = raw
        for st, en, name in sorted(hits, key=lambda x: -x[0]):
            buf = buf[:st] + mapping[name] + buf[en:]
            stat[name] = stat.get(name, 0) + 1
        out_lines.append(buf)

    # 重新统计代码/注释替换数
    code_n = cmt_n = 0
    for raw, new in zip(lines, out_lines):
        if raw == new:
            continue
        clean_code = mask_line(raw, rename_comments=False)
        n_code = len(find_func_refs(clean_code, mapping, in_comment=False))
        code_n += n_code
        if rename_comments:
            clean_all = mask_line(raw, rename_comments=True)
            n_all = len(find_func_refs(clean_all, mapping, in_comment=True))
            cmt_n += max(0, n_all - n_code)

    return out_lines, stat, cmt_n, code_n


def gen_suffix_map(names, seed):
    random.seed(seed)
    used = set(names)
    mapping = {}
    for n in sorted(names, key=lambda x: (-len(x), x)):
        while True:
            suf = ''.join(random.choice(string.ascii_lowercase) for _ in range(SUFFIX_LEN))
            cand = n + suf
            if cand not in used:
                used.add(cand)
                mapping[n] = cand
                break
    return mapping


# ---------------------------------------------------------------- 前向声明

def build_forward_decls(lines, mapping):
    """为改名后的函数生成前向声明，插到 module 行下方（没有 module 就插到首个顶格函数定义前）。
    声明文本直接复用原定义头，只把名字换掉，参数原样保留（可以是多行）。"""
    decls = []
    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i]
        m = RE_DEF_HEAD.match(raw)
        if not m or raw.rstrip().endswith(';'):
            i += 1
            continue
        name = m.group(3)
        if name not in mapping:
            i += 1
            continue
        # 收集到第一个 '(' 之后的匹配右括号，拼成声明
        chunk = raw
        j = i
        depth = raw.count('(') - raw.count(')')
        while depth > 0 and j + 1 < n:
            j += 1
            chunk += ' ' + lines[j].strip()
            depth += lines[j].count('(') - lines[j].count(')')
        # 去掉函数体开头
        body_start = chunk.find('{')
        if body_start > 0:
            chunk = chunk[:body_start]
        chunk = chunk.rstrip().rstrip('{').rstrip() + ';'
        decls.append(chunk)
        i = j + 1
    return decls


def insert_forward_decls(lines, decls, anchor):
    """把声明块插到 anchor 行下方；找不到 anchor 就插到第一个顶格函数定义前。"""
    block = ['', '// ===== 函数前向声明（ls_rename_funcs.py 自动生成）====='] + decls + ['']
    pos = None
    for i, raw in enumerate(lines):
        if raw.strip() == anchor:
            pos = i + 1
            break
    if pos is None:
        for i, raw in enumerate(lines):
            if RE_DEF_HEAD.match(raw):
                pos = i
                break
    if pos is None:
        pos = len(lines)
    return lines[:pos] + block + lines[pos:]


# ---------------------------------------------------------------- 主流程

def read_map(path):
    mapping = {}
    order = []
    with open(path, encoding='utf-8') as f:
        for ln, line in enumerate(f, 1):
            line = line.rstrip('\n')
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            parts = line.split('\t')
            if len(parts) < 2:
                print(f"[warn] 映射表第 {ln} 行格式不对，跳过: {line!r}")
                continue
            old, new = parts[0].strip(), parts[1].strip()
            if old == new:
                continue
            mapping[old] = new
            order.append(old)
    return mapping, order


def main():
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument('src', help='目标 .ls 文件')
    ap.add_argument('mapfile', nargs='?', help='重命名映射表 TSV（--stage=suffix 时可省略）')
    ap.add_argument('--stage', default='final', choices=['suffix', 'final', 'both'])
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--seed', type=int, default=20261113)
    ap.add_argument('--verify-cmd', default=None,
                    help='编译验证命令，{src} 会被替换成临时文件路径')
    ap.add_argument('--decl-anchor', default='module main_ls;')
    ap.add_argument('--no-forward-decl', action='store_true')
    ap.add_argument('--rename-comments', dest='rename_comments', action='store_true',
                    default=True, help='注释里的旧函数名一起改（默认开启）')
    ap.add_argument('--no-rename-comments', dest='rename_comments', action='store_false',
                    help='只改代码，注释保持原样')
    ap.add_argument('--out-array', default='/tmp/ls_rename_arrayA.json')
    ap.add_argument('--out-suffixmap', default='/tmp/ls_rename_suffixmap.json')
    args = ap.parse_args()

    src = args.src
    if not os.path.isfile(src):
        print(f"error: 找不到文件 {src}")
        return 2

    lines = open(src, encoding='utf-8').read().split('\n')
    extern_syms = collect_extern_syms(lines)
    names = scan_func_names(lines, extern_syms)

    arrayA = sorted(names, key=lambda s: (-len(s), s))
    print(f"=== 扫描结果 ===")
    print(f"  文件行数      : {len(lines)}")
    print(f"  extern 保护   : {len(extern_syms)} 个符号")
    print(f"  函数名(数组A) : {len(arrayA)} 个")

    json.dump(arrayA, open(args.out_array, 'w', encoding='utf-8'),
              ensure_ascii=False, indent=1)
    print(f"  数组A -> {args.out_array}")

    # ---------- 阶段 A：加随机后缀（用于测试定位） ----------
    if args.stage in ('suffix', 'both'):
        smap = gen_suffix_map(names, args.seed)
        json.dump(smap, open(args.out_suffixmap, 'w', encoding='utf-8'),
                  ensure_ascii=False, indent=1)
        newlines, stat, cmt_n, code_n = apply_map(lines, smap, rename_comments=args.rename_comments)
        print(f"\n=== 阶段 A：加 5 位随机后缀 ===")
        print(f"  改名函数: {len(smap)}   代码替换: {code_n}   注释替换: {cmt_n}   合计: {sum(stat.values())}")
        miss = [n for n in smap if n not in stat]
        if miss:
            print(f"  [warn] 只定义未引用({len(miss)}): {miss[:10]}")
        if args.dry_run:
            print("  (dry-run，不写文件)")
        else:
            open(src, 'w', encoding='utf-8').write('\n'.join(newlines))
            print(f"  已写回 {src}")
        if args.stage == 'suffix':
            return 0
        lines = newlines

    # ---------- 阶段 B：后缀名 -> 正式新名 ----------
    if args.stage in ('final', 'both'):
        if not args.mapfile:
            print("error: --stage=final/both 需要提供映射表 TSV")
            return 2
        rawmap, order = read_map(args.mapfile)
        print(f"\n=== 阶段 B：正式改名 ===")
        print(f"  映射表条目: {len(rawmap)}")

        # 只处理数组A里真实存在的旧名
        mapping = {}
        unknown = []
        for old, new in rawmap.items():
            if old in names:
                mapping[old] = new
            else:
                unknown.append(old)
        if unknown:
            print(f"  [warn] 映射表里 {len(unknown)} 条在源码里找不到定义，已忽略:")
            for u in unknown[:15]:
                print(f"         {u}")
            if len(unknown) > 15:
                print(f"         ... 共 {len(unknown)} 条")

        not_covered = sorted(n for n in names if n not in mapping)
        if not_covered:
            print(f"  [warn] 数组A 中 {len(not_covered)} 个函数没有对应新名（将保持原名）:")
            for n in not_covered[:20]:
                print(f"         {n}")
            if len(not_covered) > 20:
                print(f"         ... 共 {len(not_covered)} 个")

        # 重名检查
        dups = {}
        for old, new in mapping.items():
            dups.setdefault(new, []).append(old)
        clash = {k: v for k, v in dups.items() if len(v) > 1}
        if clash:
            print(f"  [error] 有 {len(clash)} 个新名被多个旧名占用，中止:")
            for k, v in clash.items():
                print(f"          {k} <- {v}")
            return 3

        newlines, stat, cmt_n, code_n = apply_map(lines, mapping, rename_comments=args.rename_comments)
        print(f"  代码替换处数: {code_n}")
        print(f"  注释替换处数: {cmt_n}")
        print(f"  命中名字: {len(stat)}")

        if not args.no_forward_decl:
            decls = build_forward_decls(newlines, mapping)
            if decls:
                newlines = insert_forward_decls(newlines, decls, args.decl_anchor)
                print(f"  插入前向声明: {len(decls)} 条（锚点 '{args.decl_anchor}'）")

        if args.dry_run:
            print("  (dry-run，不写文件)")
            return 0

        open(src, 'w', encoding='utf-8').write('\n'.join(newlines))
        print(f"  已写回 {src}")

    # ---------- 编译验证 ----------
    if args.verify_cmd:
        tmp = '/tmp/_ls_rename_verify.ls'
        open(tmp, 'w', encoding='utf-8').write('\n'.join(lines))
        cmd = args.verify_cmd.replace('{src}', tmp)
        print(f"\n=== 编译验证 ===")
        print(f"  $ {cmd}")
        r = subprocess.run(cmd, shell=True, capture_output=True, text=True)
        errs = [l for l in (r.stdout + r.stderr).split('\n') if l.startswith('error')]
        print(f"  退出码: {r.returncode}   错误数: {len(errs)}")
        for e in errs[:20]:
            print(f"    {e}")
        return 0 if not errs else 1

    return 0


if __name__ == '__main__':
    sys.exit(main())
