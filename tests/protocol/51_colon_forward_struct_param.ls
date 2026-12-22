// tests/protocol/51_colon_forward_struct_param.ls
//
// 测试：新语法形参里**前向引用尚未声明的结构体**要能解析（2026-12-02 修复）
// 目的：regression —— parse_func_colon 形态二 `(类型[*])名字` 曾用
//       is_builtin_type_name / parser_is_user_type 做闸门，类型没登记就判失败，
//       误报「形参必须是「类型 名字」形式」。括号写法本身已消歧义，
//       类型是否存在应交给 sema 查 —— 这里 SymTab 定义在函数**之后**。
// 期望退出码：7
// ★ 2026-12-07 新铁律：实参里禁止嵌套调用。本旧测试 `scout:&t,n:probe:1`
//   已非法（保留历史，标记 SKIP）。
// SKIP
//
// 覆盖：
//   - 只在文件末尾才定义的结构体，被前面的函数签名引用：scout:(SymTab*)st
//   - 同一条签名里混内置类型形参：n:(ls_bit64)
//   - 零参签名后紧跟引用：probe:(ls_bit64)x
module main;

// SymTab 此时尚未声明 —— 只允许出现在括号形参里
ls_bit64 scout:(SymTab*)st,n:(ls_bit64)n;

open ls_bit64 probe:(ls_bit64)x {
    return x + 1;
}

ls_bit64 probe:(ls_bit64)x;

open bitGroup SymTab { ls_bit64 b; }

open ls_bit64 scout:(SymTab*)st,n:(ls_bit64)n {
    return st.b + n;
}

open ls_bit64 main() {
    SymTab t;
    t.b = 5;
    return scout:&t,n:probe:1;
}
