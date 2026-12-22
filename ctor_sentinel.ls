// ctor_sentinel.ls —— 构造器段哨兵（连山汇编伪函数版）
//   原 ctor_sentinel.s（AT&T）:
//     .section __DATA,__ls_ctor
//     .p2align 3
//     .globl __ls_ctor_begin
//   __ls_ctor_begin:
//     .quad 0
//     .globl __ls_ctor_end
//   __ls_ctor_end:
//     .quad 0
//     .subsections_via_symbols
//
//   ⚠️ 说明：「.subsections_via_symbols」LSA 没有对应伪指令（LSA 不认该汇编指令），已略。
//      它对链接器的作用是「按符号切分节」—— 本文件节内只有两个零哨兵，无引用需要切分。
module asm_prog;

open ls_bit64 FALSE_FUNC_ASSEMBLER_ctor_sentinel:(){
    section:seg:__DATA, sect:__ls_ctor;
    p2align:n:3;
    globl:x:__ls_ctor_begin;
    label:name:__ls_ctor_begin;
    quad:v:0;
    globl:x:__ls_ctor_end;
    label:name:__ls_ctor_end;
    quad:v:0;
}
