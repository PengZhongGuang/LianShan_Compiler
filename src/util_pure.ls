// src/main_ls/util_pure.ls
//
// A-6 多文件自举 · 第一刀：纯工具块抽出
//
// 【模块边界】
//   只含三个零内部依赖的纯工具函数（只依赖 ls_char_at extern），
//   不碰 Parser / SymTab / AST 任何结构体。
//
// 【已知约定（必读）】
//   被 import 模块的 extern 是「模块私有」的，不继承主文件 extern。
//   所以本模块必须自带它用到的 extern 声明（ls_char_at）。
//
// 【L3 基线边界】
//   str_eq   : ("abc","abc")=1、("abc","abd")=0、长度不等=0
//   str_prefix: 前缀命中=1、len<lit_len 返回0、等长返回1
//   (match_kw 边界：只比前 n 字节，命中/不命中；长度边界由 n 控制)

module util_pure;

extern ls_bit64 ls_char_at:(ls_bit64)s,i:(ls_bit64)i;
extern ls_bit64 ls_print_str_fd:(ls_bit64)fd,buf:(ls_bit64)buf,len:(ls_bit64)len;

// 从 src 的偏移 s 起，与 kw 前缀比较 n 个字节；全等返回 1，否则 0
// （只比前 n 字节，长度边界由调用方控制的 n 决定）
open ls_bit64 match_kw:(ls_bit64)src,s:(ls_bit64)s,kw:(ls_bit64)kw,n:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 a = ls_char_at:src,i:(s + i);
        ls_bit64 b = ls_char_at:kw,i:i;
        or (a != b) { return 0; };
    };
    return 1;
}

// 字符串相等：长度必须相等且逐字节相等
open ls_bit64 str_eq:(ls_bit64)sp,len:(ls_bit64)len,lit:(ls_bit64)lit,lit_len:(ls_bit64)lit_len{
    or (len != lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        ls_bit64 a = ls_char_at:sp,i:i;
        ls_bit64 b = ls_char_at:lit,i:i;
        or (a != b) { return 0; };
    };
    return 1;
}

// 前缀判断：sp 的前 lit_len 字节是否等于 lit；len<lit_len 返回 0
open ls_bit64 str_prefix:(ls_bit64)sp,len:(ls_bit64)len,lit:(ls_bit64)lit,lit_len:(ls_bit64)lit_len{
    or (len < lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < lit_len ; i = i + 1 ;0;) {
        or ((ls_char_at:sp,i:i) != (ls_char_at:lit,i:i)) { return 0; };
    };
    return 1;
}
