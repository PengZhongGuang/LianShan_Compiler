#!/usr/bin/env python3
# ============================================================
# fail_matrix/gen_cases.py —— 生成失败路径测试矩阵用例
# ============================================================
# 类别：
#   A_syntax_recover  语法错误：期望编译失败（报错即可，验证不崩溃 + 能报错）
#   B_diag_position   诊断行列：期望编译失败 + 报错行号正确（用 // EXPECT_LINE:N 标注）
#   C_robust_input    鲁棒输入：超长/深嵌套/畸形，期望要么正确编译运行，要么明确报错，
#                     绝不 SIGSEGV(139)/SIGBUS(138)/超时(142)
#   D_contract_runtime 契约运行期：违约调用必须退出码 1（拦住），合法调用退出码 0
#   E_semantic        语义错误：期望编译失败且报错含指定关键字
#
# 用例用注释约定：
#   // 期望编译失败：关键字   → 编译必须失败且输出含该关键字
#   // 期望退出码：N          → 编译成功且运行退出码 N
#   // 期望鲁棒               → 编译结果 rc∈{0,1}，但绝不能是 139/138/142
#   // EXPECT_LINE:N          → B 类：报错必须指向第 N 行（1-based）
#   // EXPECT_CODES:139,138   → 若以退出码 N 报错，验收（默认拒 139/138/142）
# ============================================================
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))

def w(cat, name, content):
    d = os.path.join(HERE, cat)
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, name + ".ls")
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)
    print("wrote", os.path.relpath(path, HERE))

# ---------- A_syntax_recover：编译必须失败（报错即可） ----------
A = {
 "a01_missing_rhs":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ ls_bit64 x = ; return 0; }\n",
 "a02_missing_semicolon":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ ls_bit64 x = 1 return 0; }\n",
 "a03_unclosed_brace":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return 0;\n",
 "a04_unclosed_paren":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return (1 + 2; }\n",
 "a05_bad_token":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return 0 @#%; }\n",
 "a06_double_operator":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return 1 + * 2; }\n",
 "a07_multi_errors":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ ls_bit64 x = ; ls_bit64 y = ; return 0; }\n",
 "a08_stray_brace":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return 0; } }\n",
 "a09_missing_return_type":
   "// 期望编译失败：error\nmodule t;\nmain(){ return 0; }\n",
 "a10_empty_expr_paren":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return (); }\n",
}

# ---------- B_diag_position：报错行号必须准确 ----------
# 每个用例把错误放在一个已知行，EXPECT_LINE 指向它（1-based）
B = {
 "b01_err_line_3":
   ("// 期望编译失败：error\n// EXPECT_LINE:3\n"
    "module t;\nls_bit64 main(){ ls_bit64 x = ; return 0; }\n"),
 "b02_err_line_5":
   ("// 期望编译失败：error\n// EXPECT_LINE:5\n"
    "module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n  return a;\n  ls_bit64 bad = ;\n}\n"),
 "b03_err_line_4":
   ("// 期望编译失败：error\n// EXPECT_LINE:4\n"
    "module t;\nls_bit64 main(){\n  return 1 + * 2;\n}\n"),
 "b04_err_line_6":
   ("// 期望编译失败：error\n// EXPECT_LINE:6\n"
    "module t;\nls_bit64 f(ls_bit64 a){\n  return a;\n}\nls_bit64 main(){\n  return f(; };\n}\n"),
 "b05_err_line_3":
   ("// 期望编译失败：error\n// EXPECT_LINE:3\n"
    "module t;\nls_bit64 main(){ return 1 @ 2; }\n"),
 "b06_err_line_7":
   ("// 期望编译失败：error\n// EXPECT_LINE:7\n"
    "module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n"
    "  ls_bit64 b = 2;\n  ls_bit64 c = a + b;\n"
    "  ls_bit64 d = ;\n  return c;\n}\n"),
 "b07_err_line_4":
   ("// 期望编译失败：error\n// EXPECT_LINE:4\n"
    "module t;\nls_bit64 main(){\n  ls_bit64 x = 1 */ 2;\n}\n"),
 "b08_err_line_2":
   ("// 期望编译失败：error\n// EXPECT_LINE:2\n"
    "module 123bad;\nls_bit64 main(){ return 0; }\n"),
 "b09_err_line_6":
   ("// 期望编译失败：error\n// EXPECT_LINE:6\n"
    "module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n  ls_bit64 b = 2;\n"
    "  return a + ;\n}\n"),
 "b10_err_line_3":
   ("// 期望编译失败：error\n// EXPECT_LINE:3\n"
    "module t;\nls_bit64 main(){ return 1 + ; }\n"),
}

# ---------- C_robust_input：不能崩（139/138/142） ----------
C = {
 "c01_long_id_500":
   "// 期望退出码：0\nmodule t;\nls_bit64 main(){ ls_bit64 " + "a"*500 + " = 1; return 0; }\n",
 "c02_long_id_5000":
   "// 期望退出码：0\nmodule t;\nls_bit64 main(){ ls_bit64 " + "a"*5000 + " = 1; return 0; }\n",
 "c03_deep_paren_80":
   "// 期望退出码：1\nmodule t;\nls_bit64 main(){ return " + "("*80 + "1" + ")"*80 + "; }\n",
 "c04_deep_paren_500":
   "// 期望退出码：1\nmodule t;\nls_bit64 main(){ return " + "("*500 + "1" + ")"*500 + "; }\n",
 "c05_long_string":
   "// 期望退出码：0\nmodule t;\nls_bit64 main(){ ls_bit8 *s = \"" + "x"*3000 + "\"; return 0; }\n",
 "c06_many_locals":
   "// 期望退出码：42\nmodule t;\nls_bit64 main(){ " + "".join(f"ls_bit64 v{i} = {i}; " for i in range(100)) + "return 42; }\n",
 "c07_many_stmts":
   "// 期望退出码：0\nmodule t;\nls_bit64 main(){ ls_bit64 x = 0; " + "".join("x = x + 1; " for _ in range(500)) + "return 0; }\n",
 "c08_big_hex_literal":
   "// 期望退出码：0\nmodule t;\nls_bit64 main(){ ls_bit64 x = 0xFFFFFFFFFFFFFFFF; return 0; }\n",
 "c09_empty_file":
   "// 期望编译失败：error\n",
 "c10_only_module":
   "// 期望编译失败：error\nmodule t;\n",
}

# ---------- D_contract_runtime：违约必须拦住（退出码 1） ----------
# 注意：REQUIRE 违约 → contract violation 退出 1；ENSURE 违约 → 退出 1
D = {
 "d01_require_violate":
   ("// 期望退出码：1\nmodule t;\n"
    "ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(x > 100) ls_bit64)x2){ return x + x2; }\n"
    "ls_bit64 main(){ return fun:5,p:5; }\n"),
 "d02_require_ok":
   ("// 期望退出码：110\nmodule t;\n"
    "ls_bit64 fun:(ls_bit64)x,p:(REQUIRE:(x > 100) ls_bit64)x2){ return x + x2; }\n"
    "ls_bit64 main(){ return fun:105,p:5; }\n"),
 "d03_ensure_violate":
   ("// 期望退出码：1\nmodule t;\n"
    "ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ ls_bit64 r = 0 - a; return r; }\n"
    "ls_bit64 main(){ return f(10); }\n"),
 "d04_ensure_ok":
   ("// 期望退出码：5\nmodule t;\n"
    "ENSURE:(r >= 0) ls_bit64 f(ls_bit64 a){ ls_bit64 r = a; return r; }\n"
    "ls_bit64 main(){ return f(5); }\n"),
 "d05_require_divzero_guard":
   ("// 期望退出码：1\nmodule t;\n"
    "ls_bit64 div:(ls_bit64)a,b:(REQUIRE:(b != 0) ls_bit64)b){ return a / b; }\n"
    "ls_bit64 main(){ return div:10,b:0; }\n"),
 "d06_require_divzero_ok":
   ("// 期望退出码：5\nmodule t;\n"
    "ls_bit64 div:(ls_bit64)a,b:(REQUIRE:(b != 0) ls_bit64)b){ return a / b; }\n"
    "ls_bit64 main(){ return div:10,b:2; }\n"),
 "d07_require_pos_ok":
   ("// 期望退出码：12\nmodule t;\n"
    "ls_bit64 add(ls_bit64 a, REQUIRE:(a > 0) ls_bit64 b){ return a + b; }\n"
    "ls_bit64 main(){ return add(7, 5); }\n"),
}

# ---------- E_semantic：语义错误拦截（关键字） ----------
E = {
 "e01_undeclared_var":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return undefined_xyz; }\n",
 "e02_dup_func":
   "// 期望编译失败：重复定义\nmodule t;\nls_bit64 g(){ return 1; }\nls_bit64 g(){ return 2; }\nls_bit64 main(){ return g(); }\n",
 "e03_dup_body_var":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ ls_bit64 q = 1; ls_bit64 q = 2; return q; }\n",
 "e04_call_undefined":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return nosuchfunc(1); }\n",
 "e05_arg_count":
   "// 期望编译失败：error\nmodule t;\nls_bit64 f(ls_bit64 a){ return a; }\nls_bit64 main(){ return f(1, 2, 3); }\n",
 "e06_void_return_val":
   "// 期望编译失败：error\nmodule t;\nls_void f(){ return 5; }\nls_bit64 main(){ f(); return 0; }\n",
 "e07_missing_return":
   "// 期望编译失败：error\nmodule t;\nls_bit64 f(ls_bit64 a){ or (a > 0) { return 1; } }\nls_bit64 main(){ return f(1); }\n",
 "e08_div_zero_const":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return 1 / 0; }\n",
 "e09_type_mismatch_str":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ return \"abc\"; }\n",
 "e10_redefine_param":
   "// 期望编译失败：error\nmodule t;\nls_bit64 f(ls_bit64 a){ ls_bit64 a = 2; return a; }\nls_bit64 main(){ return f(1); }\n",
 "e11_break_outside":
   "// 期望编译失败：error\nmodule t;\nls_bit64 main(){ break; return 0; }\n",
}

for cat, d in [("A_syntax_recover", A), ("B_diag_position", B),
               ("C_robust_input", C), ("D_contract_runtime", D),
               ("E_semantic", E)]:
    for name, content in d.items():
        w(cat, name, content)

print("\nDONE: A=%d B=%d C=%d D=%d E=%d" % (len(A), len(B), len(C), len(D), len(E)))
