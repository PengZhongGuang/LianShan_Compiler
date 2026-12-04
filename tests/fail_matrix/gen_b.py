#!/usr/bin/env python3
# 重新生成 B_diag_position 用例：EXPECT_LINE 按物理行精确计算
import os
HERE = os.path.dirname(os.path.abspath(__file__))
B = os.path.join(HERE, "B_diag_position")

# (文件名, 期望错误物理行号(1-based), 文件正文(不含 EXPECT_LINE 注释))
# 注意：每个用例文件头是：第1行 期望编译失败注释、第2行 EXPECT_LINE注释；正文从第3行起。
# 这里给出「正文实际错误所在的行(相对正文)」，最终物理行 = 2 + 正文内相对行。
cases = {
 "b01_err_line_3": 2,   # 正文 line2: x = ;
 "b02_err_line_5": 5,   # 正文 line5: bad = ;
 "b03_err_line_4": 2,   # 正文 line2: 1 + * 2
 "b04_err_line_6": 6,   # 正文 line6: f(; }
 "b05_err_line_3": 1,   # 正文 line1: 1 @ 2
 "b06_err_line_7": 7,   # 正文 line7: d = ;
 "b07_err_line_4": 2,   # 正文 line2: 1 */ 2
 "b08_err_line_2": 1,   # 正文 line1: module 123bad;
 "b09_err_line_6": 6,   # 正文 line6: a + ;
 "b10_err_line_3": 1,   # 正文 line1: 1 + ;
}

bodies = {
 "b01_err_line_3": "module t;\nls_bit64 main(){ ls_bit64 x = ; return 0; }\n",
 "b02_err_line_5": ("module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n  return a;\n"
                    "  ls_bit64 bad = ;\n}\n"),
 "b03_err_line_4": "module t;\nls_bit64 main(){\n  return 1 + * 2;\n}\n",
 "b04_err_line_6": ("module t;\nls_bit64 f(ls_bit64 a){\n  return a;\n}\n"
                    "ls_bit64 main(){\n  return f(; };\n}\n"),
 "b05_err_line_3": "module t;\nls_bit64 main(){ return 1 @ 2; }\n",
 "b06_err_line_7": ("module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n"
                    "  ls_bit64 b = 2;\n  ls_bit64 c = a + b;\n"
                    "  ls_bit64 d = ;\n  return c;\n}\n"),
 "b07_err_line_4": "module t;\nls_bit64 main(){\n  ls_bit64 x = 1 */ 2;\n}\n",
 "b08_err_line_2": "module 123bad;\nls_bit64 main(){ return 0; }\n",
 "b09_err_line_6": ("module t;\nls_bit64 main(){\n  ls_bit64 a = 1;\n  ls_bit64 b = 2;\n"
                    "  return a + ;\n}\n"),
 "b10_err_line_3": "module t;\nls_bit64 main(){ return 1 + ; }\n",
}

for name, rel_line in cases.items():
    body = bodies[name]
    phys = 2 + rel_line  # 头两行注释 + 正文相对行
    content = f"// 期望编译失败：error\n// EXPECT_LINE:{phys}\n{body}"
    with open(os.path.join(B, name + ".ls"), "w", encoding="utf-8") as f:
        f.write(content)
    print(f"{name}: EXPECT_LINE={phys}")
