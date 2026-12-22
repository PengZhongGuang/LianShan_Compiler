// a.ls —— a.s 的连山汇编伪函数版本
//   汇编语言源码 a.s（AT&T）:
//     .text
//     # function main
//     .private_extern _main
//     _main:
//         push %rbp
//         mov %rsp, %rbp
//         sub $16, %rsp
//         movq $42, %rax
//         mov %rax, -16(%rbp)
//         mov -16(%rbp), %rax
//         leave
//         ret
//   连山写法：FALSE_FUNC_ASSEMBLER_<name> 函数体里逐条伪函数调用 → 编译器打 JSON → LSA 编机器码
//   伪函数调用格式：伪函数名：FALSE_FUNC_ASSEMBLER_*   固定函数名前缀，编译器将识别并交给LSA汇编器解码。
//   因此：伪函数等效汇编语言，伪函数调用的"mov:b:"等字符为真实内部函数。换言之连山用伪函数+函数实现了汇编语言及汇编器功能。语言统一，无需再去单独学习晦涩难懂的汇编语言。
module asm_prog;

open ls_bit64 FALSE_FUNC_ASSEMBLER_main:(){
    push:a:RBP;
    mov:a:RSP, b:RBP;
    sub:a:16, b:RSP;
    movq:a:42, b:RAX;
    movq:a:RAX, b:mem:base:RBP, disp:-16;
    movq:a:mem:base:RBP, disp:-16, b:RAX;
    leave:;
    ret:;
}
