// tests/protocol/50_colon_user_type_param.ls
//
// 测试：新语法 `f:标签:(用户类型*)名, 标签2:(类型)名;` 的**前向声明**要能解析
// 目的：regression —— parse_func_colon 形态一吃到括号里的类型名后，
//       若「不保存类型」+ 不 advance，会把 cur 停在类型名上、到不了 '*'
//       → match(')') 失败 → 误报「形参必须是「类型 名字」形式」
// 期望退出码：6
//
// 覆盖：
//   - 用户类型形参在前向声明里：symtab_lookup:(SymTab*)st
//   - 同一条声明里混内置类型形参：name_ptr:(ls_bit64)
//   - 调用点用绑定式传参：symtab_lookup:&t,name_ptr:2,name_len:3
module main;

open bitGroup SymTab { ls_bit64 b; }

ls_bit64 symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;

open ls_bit64 symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len {
    return st.b + name_ptr + name_len;
}

open ls_bit64 main:() {
    SymTab t;
    t.b = 1;
    return symtab_lookup:&t,name_ptr:2,name_len:3;
}
