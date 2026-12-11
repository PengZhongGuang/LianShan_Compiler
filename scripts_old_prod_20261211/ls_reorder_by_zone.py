#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
ls_reorder_by_zone.py —— 步骤2：按 17 区重排，生成目标布局

输入：/tmp/current_layout.json（步骤1产物）
输出：/tmp/target_layout.json

规则（爸爸 2026-11-13 12:44 定）：
- 区 0：文件头 + module + const + 8 个全局枚举 —— 不动（原位文件头部）
- 结构体 13 个 —— 不动（保持原位，紧跟区 0 之后）
- extern —— 不动
- 前向声明：**方案 A** —— 每条跟着它的定义一起搬（同一组：声明行在前，定义在后）
- 函数：按 zone 1..17 分组，组内按名字字母序
- main：区 17 最后
- 区首插入 4 行注释（含区号/职责/边界/前缀）
- 区之间空 2 行
"""
import argparse
import json
import re
import sys

ZONE_TITLES = {
    1: ("工具", "字符串缓冲、字符串比较、哈希、字符判断、数组扩容、浮点文本转位模式",
        "util_", "无（纯函数，不依赖任何层）"),
    2: ("抽象语法树", "AST 节点创建、字段读写、子节点数组、通用存取（数组维度存取已移到区 8）",
        "ast_", "无"),
    3: ("词法记号", "Token SoA 读写、当前/前瞻记号访问、前进/期望",
        "tok_", "无"),
    4: ("词法扫描", "字符流扫描成记号、关键字分类、token 数组扩容、契约守门员（字符层）",
        "lex_", "lex_contract_scan_at_guard（词法+契约）"),
    5: ("符号表", "符号表扩容、符号作用域栈、插入、查找、符号种类名、IrBuilder 变量作用域栈",
        "symtab_", "symtab_var_scope_*（符号表机制，服务变量层）"),
    6: ("类型", "类型构造、类型相等/兼容、类型位宽、类型符号性、内置类型判定",
        "type_", "type_parse_decl（类型+语法解析）"),
    7: ("变量", "变量声明解析/检查/构建、变量查找、变量类型登记、var_map（局部变量 → vreg 映射）",
        "var_", "var_array_struct_*（变量+数组+结构体）"),
    8: ("数组", "数组维度存取、下标解析/检查/构建、数组元素地址、数组赋值",
        "array_", "array_expr_*（数组+表达式）、array_assign_*（数组+赋值）"),
    9: ("结构体与枚举", "bitGroup/bitSort 解析、字段访问、成员地址、枚举值、类型别名",
        "struct_ / enum_", "struct_expr_*（结构体+表达式）、struct_typedef_*（类型别名）"),
    10: ("函数", "函数声明解析/检查/构建、参数处理、函数签名、函数调用、协议调用、穿透扫描",
         "func_", "func_expr_*（函数+表达式）"),
    11: ("表达式", "表达式优先级链解析、表达式类型推导、表达式 IR 构建、表达式转文本",
         "expr_", "expr_operator_*（表达式+运算）、expr_build_call_contract（表达式+契约）"),
    12: ("运算", "运算符名表、常量折叠、运算符 → IR 映射、符号性判定、谓词形态判定",
         "operator_", "无（被 expr_/contract_ 调用）"),
    13: ("控制流", "or 链/loop/if/return/loopStop/orNext 的解析/检查/构建、语句分发、赋值语句、块结构",
         "control_", "control_assign_*（控制流+赋值）、control_or_chain_*（控制流+or 链）、"
                     "control_switch_*（控制流+switch 态）"),
    14: ("契约", "契约解析/检查/构建、契约开关、契约谓词、契约扫描、契约 .proof 输出",
         "contract_", "contract_func_*（契约+函数）、contract_var_*（契约+变量）"),
    15: ("中间表示发射", "IrBuilder 生命周期、SoA 扩容、vreg/label 分配、指令发射、IR dump、模块级变量登记",
         "ir_", "无（IR 层内部，被 flow_ 调用）"),
    16: ("诊断", "Parser 错误、Sema 错误、错误消息构造、诊断报警、AST/符号表 dump",
         "err_ / diag_", "无"),
    17: ("主流程", "Loader 收集模块、Parser 构造、Sema 构造、编译流程、clang 调用、代码生成、main",
         "flow_ / loader_ / parser_ / sema_ / codegen_", "无"),
}


def zone_header(z):
    title, boundary, prefix, cross = ZONE_TITLES[z]
    bar = "// " + "=" * 60
    return [
        bar,
        f"// 区 {z}：{title}",
        f"// 边界：{boundary}",
        f"// 前缀：{prefix}，跨类：{cross}",
        bar,
    ]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("layout", nargs="?", default="/tmp/current_layout.json")
    ap.add_argument("--out", default="/tmp/target_layout.json")
    args = ap.parse_args()

    d = json.load(open(args.layout, encoding="utf-8"))
    fs = d["functions"]

    # 区 0 边界：第一个结构体之前（含 module/const/枚举） + 结构体整块
    structs = sorted(d["structs"], key=lambda x: x["start"])
    zone0_end = max(s["end"] for s in structs)

    # ★ 模块级全局变量组（爸爸 2026-11-13 12:50 裁决）
    #   无名语言设计禁止全局变量，现在的都是临时品 → 统一搬到区 0 末尾、
    #   函数前向声明上方。每组带自己的上方注释块。
    #   格式：(起行, 止行)，起止均为 1-based，含注释。
    GLOBAL_GROUPS = [
        (3032, 3038),   # g_contract_emit / g_contract_check
        (3066, 3069),   # g_protocol_print
        (3085, 3092),   # g_contract_strict
        (5679, 5686),   # VREG_CAP / VREG_BLOCK_BYTES
        (11979, 11986), # g_trav_*
        (12298, 12323), # g_diag_* / DIAG_CAP（L12296-12297 是上函数尾注释，不搬）
    ]
    glob_moved = set()
    for a, b in GLOBAL_GROUPS:
        for i in range(a, b + 1):
            glob_moved.add(i)
    plan_globals = [{"start": a, "end": b} for a, b in GLOBAL_GROUPS]

    # 前向声明：方案 A —— 按名字挂到对应函数
    fwd_by_name = {}
    for f in d["forward_decls"]:
        fwd_by_name.setdefault(f["name"], []).append(f["line"])

    # 按区+字母序排函数
    by_zone = {}
    for f in fs:
        by_zone.setdefault(f["zone"], []).append(f)

    plan = {
        "zone0": {"start": 1, "end": zone0_end},
        "global_groups": plan_globals,
        "zones": [],
        "orphan_fwd": [],   # 挂不上函数的前向声明（需人工看）
    }

    for z in range(1, 18):
        items = by_zone.get(z, [])
        # main 永远最后
        items.sort(key=lambda x: (x["name"] == "main", x["name"]))
        zf = []
        for f in items:
            fwds = fwd_by_name.pop(f["name"], [])
            zf.append({
                "name": f["name"],
                "start": f["start"],
                "end": f["end"],
                "fwd_lines": sorted(fwds),
            })
        plan["zones"].append({
            "zone": z,
            "title": ZONE_TITLES[z][0],
            "header": zone_header(z),
            "functions": zf,
        })

    # 剩下的前向声明 = 挂不上任何函数定义的孤儿
    for nm, lines in fwd_by_name.items():
        plan["orphan_fwd"].append({"name": nm, "lines": sorted(lines)})

    json.dump(plan, open(args.out, "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

    # 报告
    print(f"区 0: L1 ~ L{zone0_end}（文件头 + const + 枚举 + 13 结构体）")
    total_f = 0
    for z in plan["zones"]:
        n = len(z["functions"])
        nf = sum(len(f["fwd_lines"]) for f in z["functions"])
        total_f += n
        print(f"  区 {z['zone']:>2} {z['title']:<10} 函数 {n:>3}  前向声明 {nf:>2}")
    print(f"\n函数合计: {total_f}")
    print(f"全局变量组: {len(plan['global_groups'])}（搬到区 0 末尾）")
    for g in plan["global_groups"]:
        print(f"  L{g['start']}-L{g['end']}")

    if plan["orphan_fwd"]:
        print(f"\n⚠️ 孤儿前向声明 {len(plan['orphan_fwd'])} 条（无对应定义）:")
        for o in plan["orphan_fwd"]:
            print(f"  {o['name']}  行 {o['lines']}")
    else:
        print("\n✅ 所有前向声明都挂上了定义")

    print(f"\n已写 {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
