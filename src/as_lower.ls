// ============================================================
// as_lower.ls —— 连山伪函数直编机器码 · 编译器侧「分流 + 打包」
//
// ★ 2026-12-20（搬运 C 版 src/ir/as_lower.c）：
//   边界（血泪铁律，2026-12-14 定）：本文件只做三件事：
//     1) 识别 `FALSE_FUNC_ASSEMBLER_*` 函数体里「顶层伪函数调用」是汇编指令还是伪指令；
//     2) 把每个操作数 AST（RAX / 5 / -8 / 符号）原样打包成 AsOperand；
//     3) 把整个函数体打包成 AsInst 数组，暂存到 IrFunc→asm_prog，交给 LAS 编码。
//
//   ★ 这里绝不拼任何机器码字节（ModRM/SIB/REX 全在 LAS 侧 as_encode）。
//   ★ 实参里嵌套调用一律拒绝 —— 要求「先落变量」。
//
// 数据布局（无 struct 数组 / 无全局变量 → 扁平 8 字节槽 + ls_alloc 块）：
//   AsInst 记录 = 46 槽 × 8 = 368 字节：
//     [0] kind        0=INST 1=DIR 2=RAW
//     [1] name_ptr    [2] name_len
//     [3] n_args      [4] line  [5] col
//     [6..] args[4]，每个操作数 10 槽：
//       +0 kind(0=NONE 1=REG 2=IMM 3=SYM 4=MEM)
//       +1 imm
//       +2 sym_ptr   +3 sym_len
//       +4 base(-1 无) +5 index(-1 无) +6 scale +7 disp
//       +8 rip_ptr   +9 rip_len
// ============================================================
module as_lower;

import ast_def;
import lexer;
import parser;
import util_pure;

// ★ 2026-12-20：ls_bit64 无符号，负一只能用 const 或 0-1；数组写入时
//   自举版 sema 会拒绝字面 0xFFFFFFFFFFFFFFFF 和 0-1，故用 const。
const ls_bit64 AL_NONE = 0xFFFFFFFFFFFFFFFF;


// ===== 运行时依赖 =====
extern ls_bit64 ls_plat_store1:(ls_bit64)p,(ls_bit64)v;
extern ls_bit64 ls_plat_load1:(ls_bit64)p;
// ★ 2026-12-24：ir.ls 的 asm_prog 内容哈希要读 8 字节槽（import as_lower 带过去）
extern ls_bit64 ls_plat_load64:(ls_bit64)p;

// AsInst 记录尺寸（槽数 / 字节数）
// 6 + 4*10 = 46 槽

// ============================================================
// §1 小工具：字符串（ptr,len）比较
// ============================================================

// ptr[0..len) 与字面量 lit 全等？（长度相等 + 逐字节相等）
ls_bit64  al_eq_lit:(ls_bit64)ptr,len:(ls_bit64)len,lit:(ls_bit64)lit,lit_len:(ls_bit64)lit_len{
    or (len != lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        ls_bit64 a = ls_plat_load1:(ptr + i);
        ls_bit64 b = ls_plat_load1:(lit + i);
        or ((a & 255) != (b & 255)) { return 0; };
    };
    return 1;
}

// ptr[0..len) 与字面量 lit 大小写不敏感相等？（ASCII）
ls_bit64  al_ieq_lit:(ls_bit64)ptr,len:(ls_bit64)len,lit:(ls_bit64)lit,lit_len:(ls_bit64)lit_len{
    or (len != lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        ls_bit64 a = ls_plat_load1:(ptr + i) & 255;
        ls_bit64 b = ls_plat_load1:(lit + i) & 255;
        or (a >= 65 && a <= 90) { a = a + 32; };
        or (b >= 65 && b <= 90) { b = b + 32; };
        or (a != b) { return 0; };
    };
    return 1;
}

// ============================================================
// §2 寄存器名 / 伪指令名判定（对齐 C 版 as_name_is_reg / as_name_is_dir）
// ============================================================

// 整数寄存器（含 8/16/32 名）+ xmm0~xmm15 + RIP。大小写不敏感。
open ls_bit64  as_name_is_reg:(ls_bit64)ptr,len:(ls_bit64)len{
    or (len < 2 || len > 5) { return 0; };
    ls_bit64 L = as_lit:"rax";
    ls_bit64 r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3;
    or (r == 1) { return 1; };
    L = as_lit:"rcx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rdx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rbx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rsp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rbp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rsi"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rdi"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"rip"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"eax"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"ecx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"edx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"ebx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"esp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"ebp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"esi"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"edi"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"eip"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    // 16 位
    L = as_lit:"ax"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"cx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"dx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"bx"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"sp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"bp"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"si"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"di"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"ip"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    // 8 位
    L = as_lit:"al"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"cl"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"dl"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"bl"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"spl"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"bpl"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"sil"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"dil"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    // r8..r15（64/32/16/8 位）
    L = as_lit:"r8"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"r9"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 1; };
    L = as_lit:"r10"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r11"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r12"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r13"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r14"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r15"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r8d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r9d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r10d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r11d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r12d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r13d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r14d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r15d"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r8w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r9w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r10w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r11w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r12w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r13w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r14w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r15w"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r8b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r9b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"r10b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r11b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r12b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r13b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r14b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"r15b"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    // xmm0~xmm15
    L = as_lit:"xmm0"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm1"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm2"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm3"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm4"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm5"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm6"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm7"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm8"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm9"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:4; or (r == 1) { return 1; };
    L = as_lit:"xmm10"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    L = as_lit:"xmm11"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    L = as_lit:"xmm12"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    L = as_lit:"xmm13"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    L = as_lit:"xmm14"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    L = as_lit:"xmm15"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:5; or (r == 1) { return 1; };
    return 0;
}

// 伪指令名判定（大小写敏感，对齐 C 版 as_name_is_dir）
open ls_bit64  as_name_is_dir:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 L = as_lit:"text";    ls_bit64 r = al_eq_lit:ptr,len:len,lit:L,lit_len:4;   or (r == 1) { return 1; };
    L = as_lit:"section"; r = al_eq_lit:ptr,len:len,lit:L,lit_len:7;  or (r == 1) { return 1; };
    L = as_lit:"globl";   r = al_eq_lit:ptr,len:len,lit:L,lit_len:5;  or (r == 1) { return 1; };
    L = as_lit:"p2align"; r = al_eq_lit:ptr,len:len,lit:L,lit_len:7;  or (r == 1) { return 1; };
    L = as_lit:"byte";    r = al_eq_lit:ptr,len:len,lit:L,lit_len:4;  or (r == 1) { return 1; };
    L = as_lit:"short";   r = al_eq_lit:ptr,len:len,lit:L,lit_len:5;  or (r == 1) { return 1; };
    L = as_lit:"long";    r = al_eq_lit:ptr,len:len,lit:L,lit_len:4;  or (r == 1) { return 1; };
    L = as_lit:"quad";    r = al_eq_lit:ptr,len:len,lit:L,lit_len:4;  or (r == 1) { return 1; };
    L = as_lit:"zero";    r = al_eq_lit:ptr,len:len,lit:L,lit_len:4;  or (r == 1) { return 1; };
    L = as_lit:"ascii";   r = al_eq_lit:ptr,len:len,lit:L,lit_len:5;  or (r == 1) { return 1; };
    L = as_lit:"asciz";   r = al_eq_lit:ptr,len:len,lit:L,lit_len:5;  or (r == 1) { return 1; };
    L = as_lit:"label";   r = al_eq_lit:ptr,len:len,lit:L,lit_len:5;  or (r == 1) { return 1; };
    return 0;
}

// 寄存器名 → 编号（RAX=0..R15=15），其余 -1
open ls_bit64  as_reg_num:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 L = as_lit:"RAX"; ls_bit64 r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 0; };
    L = as_lit:"RCX"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 1; };
    L = as_lit:"RDX"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 2; };
    L = as_lit:"RBX"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 3; };
    L = as_lit:"RSP"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 4; };
    L = as_lit:"RBP"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 5; };
    L = as_lit:"RSI"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 6; };
    L = as_lit:"RDI"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 7; };
    L = as_lit:"R8";  r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 8; };
    L = as_lit:"R9";  r = al_ieq_lit:ptr,len:len,lit:L,lit_len:2; or (r == 1) { return 9; };
    L = as_lit:"R10"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 10; };
    L = as_lit:"R11"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 11; };
    L = as_lit:"R12"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 12; };
    L = as_lit:"R13"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 13; };
    L = as_lit:"R14"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 14; };
    L = as_lit:"R15"; r = al_ieq_lit:ptr,len:len,lit:L,lit_len:3; or (r == 1) { return 15; };
    return 0 - 1;
}

// 编号 → 名字（JSON 写名字用）；返回 ptr，长度写进 *outlen_p
open ls_bit64  as_reg_name_by_num:(ls_bit64)n,outlen_p:(ls_bit64)outlen_p{
    or (n < 0 || n > 15) { return 0; };
    ls_bit64 s = as_lit:"RAX";
    or (n == 1)  { s = as_lit:"RCX"; };
    or (n == 2)  { s = as_lit:"RDX"; };
    or (n == 3)  { s = as_lit:"RBX"; };
    or (n == 4)  { s = as_lit:"RSP"; };
    or (n == 5)  { s = as_lit:"RBP"; };
    or (n == 6)  { s = as_lit:"RSI"; };
    or (n == 7)  { s = as_lit:"RDI"; };
    or (n == 8)  { s = as_lit:"R8"; };
    or (n == 9)  { s = as_lit:"R9"; };
    or (n == 10) { s = as_lit:"R10"; };
    or (n == 11) { s = as_lit:"R11"; };
    or (n == 12) { s = as_lit:"R12"; };
    or (n == 13) { s = as_lit:"R13"; };
    or (n == 14) { s = as_lit:"R14"; };
    or (n == 15) { s = as_lit:"R15"; };
    ls_bit64 ln = 3;
    or (n >= 8) { ln = 2; };
    or (n >= 10) { ln = 3; };
    or (outlen_p != 0) {
        ls_bit64 *op[] = outlen_p;
        op[0] = ln;
    };
    return s;
}

// ============================================================
// §3 AsOperand 打包（10 槽/操作数）
//   kind: 0=NONE 1=REG 2=IMM 3=SYM 4=MEM
// ============================================================
ls_bit64  al_op_set_default:(ls_bit64)op{
    ls_bit64 *o[] = op;
    o[0] = 0;          // kind NONE
    o[1] = 0;          // imm
    o[2] = 0;          // sym ptr
    o[3] = 0;          // sym len
    o[4] = AL_NONE;      // base -1
    o[5] = AL_NONE;      // index -1
    o[6] = 1;          // scale 1
    o[7] = 0;          // disp
    o[8] = 0;          // rip ptr
    o[9] = 0;          // rip len
    return 0;
}

// 把字符串 ptr/len 直接拷进 ls_alloc 块（sym 存的是借用原 AST 的指针也可，
ls_bit64  al_op_set_sym:(ls_bit64)op,ptr:(ls_bit64)ptr,len:(ls_bit64)len{
// 但 JSON 写时用 ptr/len，不依赖 NUL 结尾 → 直接借用即可，不拷贝）
    ls_bit64 *o[] = op;
    o[2] = ptr;
    o[3] = len;
    return 0;
}

// 从 AST 表达式取一个操作数 → 填进 op（10 槽），返回 0 成功 / 0-1 失败
ls_bit64  al_lower_operand:(Parser *)p,op:(ls_bit64)op,e:(ls_bit64)e{
    al_op_set_default:op;
    or (e == 0) { return 0; };
    ls_bit64 *o[] = op;
    ls_bit64 k = get_ast_kind:p,id:e;

    // ★ mem: 伪函数调用 → 内存操作数
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1:p,id:e;
        or (callee != 0 && (get_ast_kind:p,id:callee) == AST_IDENT) {
            ls_bit64 cnp = get_ast_name_ptr:p,id:callee;
            ls_bit64 cnl = get_ast_name_len:p,id:callee;
            ls_bit64 Lm = as_lit:"mem";
            ls_bit64 is_mem = al_eq_lit:cnp,len:cnl,lit:Lm,lit_len:3;
            or (is_mem == 1) { return al_lower_mem:p,op:op,e:e; };
        };
        return 0 - 1;
    };

    // IDENT → 寄存器 or 符号
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr:p,id:e;
        ls_bit64 nl = get_ast_name_len:p,id:e;
        ls_bit64 isr = as_name_is_reg:np,len:nl;
        or (isr == 1) {
            o[0] = 1;
            o[2] = np;
            o[3] = nl;
            return 0;
        };
        o[0] = 3;
        o[2] = np;
        o[3] = nl;
        return 0;
    };

    // INT_LIT → 立即数
    or (k == AST_INT_LIT) {
        o[0] = 2;
        ls_bit64 vv = get_ast_int:p,id:e;
        o[1] = vv;
        return 0;
    };

    // UNARY(- INT) → 负立即数
    or (k == AST_UNARY) {
        ls_bit64 operand = get_ast_child1:p,id:e;
        or (operand != 0 && (get_ast_kind:p,id:operand) == AST_INT_LIT) {
            ls_bit64 v2 = get_ast_int:p,id:operand;
            o[0] = 2;
            o[1] = 0 - v2;
            return 0;
        };
        return 0 - 1;
    };

    // STRING_LIT → 符号（ascii/asciz 文本）
    or (k == AST_STRING_LIT) {
        o[0] = 3;
        o[2] = get_ast_name_ptr:p,id:e;
        o[3] = get_ast_name_len:p,id:e;
        return 0;
    };

    return 0 - 1;
}

// mem: 伪函数 → AS_OP_MEM
ls_bit64  al_lower_mem:(Parser *)p,op:(ls_bit64)op,e:(ls_bit64)e{
//   AST_CALL(callee=IDENT"mem", args=..., arg_labels=child4/child5 of each arg)
    ls_bit64 *o[] = op;
    o[0] = 4;
    ls_bit64 na = ast_child_count:p,id:e;
    ls_bit64 k = 0;
    loop (; k < na ; k = k + 1 ;0;) {
        ls_bit64 arg = ast_child:p,id:e,i:k;
        ls_bit64 lbl = get_ast_child4:p,id:arg;
        ls_bit64 lbl_len = get_ast_child5:p,id:arg;
        or (lbl == 0 || lbl_len == 0) {
            // 位置式（无标签）：k==0 → 寄存器或 RIP 符号；k==1 → 位移
            or (k == 0 && arg != 0 && (get_ast_kind:p,id:arg) == AST_IDENT) {
                ls_bit64 pnp = get_ast_name_ptr:p,id:arg;
                ls_bit64 pnl = get_ast_name_len:p,id:arg;
                ls_bit64 pisr = as_name_is_reg:pnp,len:pnl;
                or (pisr == 1) {
                    ls_bit64 prn = as_reg_num:pnp,len:pnl;
                    o[4] = prn;
                } or (1) {
                    o[8] = pnp;
                    o[9] = pnl;
                };
            } or (k == 1 && arg != 0 && (get_ast_kind:p,id:arg) == AST_INT_LIT) {
                ls_bit64 pv = get_ast_int:p,id:arg;
                o[7] = pv;
            };
        } or (1) {
            // 命名式：base/index/idx/scale/disp/sym
            ls_bit64 LB = as_lit:"base";
            ls_bit64 LI = as_lit:"index";
            ls_bit64 LIDX = as_lit:"idx";
            ls_bit64 LS = as_lit:"scale";
            ls_bit64 LD = as_lit:"disp";
            ls_bit64 LSY = as_lit:"sym";
            ls_bit64 m1 = al_eq_lit:lbl,len:lbl_len,lit:LB,lit_len:4;
            ls_bit64 m2 = al_eq_lit:lbl,len:lbl_len,lit:LI,lit_len:5;
            ls_bit64 m3 = al_eq_lit:lbl,len:lbl_len,lit:LIDX,lit_len:3;
            ls_bit64 m4 = al_eq_lit:lbl,len:lbl_len,lit:LS,lit_len:5;
            ls_bit64 m5 = al_eq_lit:lbl,len:lbl_len,lit:LD,lit_len:4;
            ls_bit64 m6 = al_eq_lit:lbl,len:lbl_len,lit:LSY,lit_len:3;
            or (m1 == 1) {
                or (arg == 0 || (get_ast_kind:p,id:arg) != AST_IDENT) { return 0 - 1; };
                ls_bit64 bnp = get_ast_name_ptr:p,id:arg;
                ls_bit64 bnl = get_ast_name_len:p,id:arg;
                ls_bit64 brn = as_reg_num:bnp,len:bnl;
                or (brn < 0) { return 0 - 1; };
                o[4] = brn;
            } or (m2 == 1 || m3 == 1) {
                or (arg == 0 || (get_ast_kind:p,id:arg) != AST_IDENT) { return 0 - 1; };
                ls_bit64 inp = get_ast_name_ptr:p,id:arg;
                ls_bit64 inl = get_ast_name_len:p,id:arg;
                ls_bit64 irn = as_reg_num:inp,len:inl;
                or (irn < 0) { return 0 - 1; };
                o[5] = irn;
            } or (m4 == 1) {
                or (arg == 0) { return 0 - 1; };
                ls_bit64 ak4 = get_ast_kind:p,id:arg;
                or (ak4 == AST_INT_LIT) {
                    o[6] = get_ast_int:p,id:arg;
                } or (ak4 == AST_UNARY) {
                    ls_bit64 op4 = get_ast_child1:p,id:arg;
                    or (op4 == 0 || (get_ast_kind:p,id:op4) != AST_INT_LIT) { return 0 - 1; };
                    o[6] = 0 - (get_ast_int:p,id:op4);
                } or (1) {
                    return 0 - 1;
                };
            } or (m5 == 1) {
                or (arg == 0) { return 0 - 1; };
                ls_bit64 ak5 = get_ast_kind:p,id:arg;
                or (ak5 == AST_INT_LIT) {
                    o[7] = get_ast_int:p,id:arg;
                } or (ak5 == AST_UNARY) {
                    ls_bit64 op5 = get_ast_child1:p,id:arg;
                    or (op5 == 0 || (get_ast_kind:p,id:op5) != AST_INT_LIT) { return 0 - 1; };
                    o[7] = 0 - (get_ast_int:p,id:op5);
                } or (1) {
                    return 0 - 1;
                };
            } or (m6 == 1) {
                or (arg == 0) { return 0 - 1; };
                ls_bit64 ak6 = get_ast_kind:p,id:arg;
                or (ak6 == AST_IDENT) {
                    o[8] = get_ast_name_ptr:p,id:arg;
                    o[9] = get_ast_name_len:p,id:arg;
                } or (ak6 == AST_STRING_LIT) {
                    o[8] = get_ast_name_ptr:p,id:arg;
                    o[9] = get_ast_name_len:p,id:arg;
                } or (1) {
                    return 0 - 1;
                };
            } or (1) {
                return 0 - 1;
            };
        };
    };
    return 0;
}

// 字节拷贝：把 src 的 n 字节写进 dst
ls_bit64  al_copy_bytes:(ls_bit64)dst,src:(ls_bit64)src,n:(ls_bit64)n{
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(src + k);
        ls_plat_store1:(dst + k),v:(ch & 255);
    };
    return 0;
}

// 把 asm_text（含 '\n' 的整块文本）拆成 RAW 指令行？
//   C 版：反引号串在 AST 里是独立 AST_STRING_LIT 语句 → 每段一个 AsInst(RAW)。
//   本文件同样从 AST 取，无需拆。

// ============================================================
// §4 主入口：把一个汇编函数体 AST 打包成 AsInst[] → 写回 ib 的 SoA 槽
//   asm_prog_ptr / asm_prog_n 在 ir.ls 的 IrFuncSoA 里（见 ir.ls）
//   返回 0 成功 / 0-1 失败（错误已打到 stderr）
// ============================================================

// ★ 2026-12-20（立项 §4.1 走 A）：AST_JSON_OBJ → JSON 文本
//   child 交替存 (key_node, val_node)；key 为 AST_STRING_LIT（name=键内容）。
//   出参 buf2[0]=ptr / buf2[1]=len；返回 0 成功 / 0-1 失败。
ls_bit64  al_json_obj_text:(Parser *)p,id:(ls_bit64)id,out:(ls_bit64)out{
    or (id == 0) { return 0 - 1; };
    ls_bit64 *ob[] = out;
    ob[0] = 0;
    ob[1] = 0;
    ls_bit64 n = ast_child_count:p,id:id;
    ls_bit64 cap = 64 + n * 96;
    ls_bit64 ba = ls_alloc:cap;
    ls_bit64 wp = 0;
    ls_plat_store1:(ba + wp),v:123; wp = wp + 1;   // '{'
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1 ;0;) {
        ls_bit64 kn = ast_child:p,id:id,i:k;
        ls_bit64 vn = ast_child:p,id:id,i:(k + 1);
        ls_plat_store1:(ba + wp),v:34; wp = wp + 1;   // '"'
        ls_bit64 kp = get_ast_name_ptr:p,id:kn;
        ls_bit64 kl = get_ast_name_len:p,id:kn;
        ls_bit64 kk = 0;
        loop (; kk < kl ; kk = kk + 1 ;0;) {
            ls_bit64 kb = ls_char_at:kp,i:kk;
            ls_plat_store1:(ba + wp),v:kb; wp = wp + 1;
        };
        ls_plat_store1:(ba + wp),v:34; wp = wp + 1;   // '"'
        ls_plat_store1:(ba + wp),v:58; wp = wp + 1;   // ':'
        ls_bit64 vk = get_ast_kind:p,id:vn;
        or (vk == AST_STRING_LIT) {
            ls_plat_store1:(ba + wp),v:34; wp = wp + 1;
            ls_bit64 vp = get_ast_name_ptr:p,id:vn;
            ls_bit64 vl = get_ast_name_len:p,id:vn;
            ls_bit64 vv = 0;
            loop (; vv < vl ; vv = vv + 1 ;0;) {
                ls_bit64 vb = ls_char_at:vp,i:vv;
                ls_plat_store1:(ba + wp),v:vb; wp = wp + 1;
            };
            ls_plat_store1:(ba + wp),v:34; wp = wp + 1;
        } or (vk == AST_INT_LIT) {
            // 十进制写进 ba+wp（手写，避免再依赖外函数）
            ls_bit64 iv = get_ast_int:p,id:vn;
            ls_bit64 hi = 9223372036854775808;
            or (iv >= hi) {
                ls_plat_store1:(ba + wp),v:45; wp = wp + 1;
                iv = 0 - iv;
            };
            ls_bit64 tmp = ls_alloc:32;
            ls_bit64 di = 0;
            ls_bit64 dv = iv;
            or (dv == 0) {
                ls_plat_store1:(tmp + 0),v:48;
                di = 1;
            };
            loop (; dv > 0 ; ;) {
                ls_bit64 d = dv % 10;
                ls_plat_store1:(tmp + di),v:(d + 48);
                di = di + 1;
                dv = dv / 10;
            };
            ls_bit64 jj = di - 1;
            loop (; jj + 1 > 0 ; jj = jj - 1 ;0;) {
                ls_bit64 _ld = ls_plat_load1:(tmp + jj);
                ls_plat_store1:(ba + wp),v:(_ld & 255);
                wp = wp + 1;
            };
        } or (vk == 41) {
            // 嵌套对象
            ls_bit64 sub = ls_alloc:16;
            ls_bit64 rcs = al_json_obj_text:p,id:vn,out:sub;
            or (rcs < 0) { return 0 - 1; };
            ls_bit64 *sp2[] = sub;
            ls_bit64 sptr = sp2[0];
            ls_bit64 slen = sp2[1];
            ls_bit64 sb = 0;
            loop (; sb < slen ; sb = sb + 1 ;0;) {
                ls_bit64 _ld2 = ls_plat_load1:(sptr + sb);
                ls_bit64 sbyte = _ld2 & 255;
                ls_plat_store1:(ba + wp),v:sbyte; wp = wp + 1;
            };
        } or (1) {
            return 0 - 1;
        };
        ls_bit64 more = k + 2;
        or (more < n) {
            ls_plat_store1:(ba + wp),v:44; wp = wp + 1;   // ','
        };
        k = k + 1;
    };
    ls_plat_store1:(ba + wp),v:125; wp = wp + 1;   // '}'
    ls_plat_store1:(ba + wp),v:0;
    ob[0] = ba;
    ob[1] = wp;
    return 0;
}

// 分配一条 AsInst 记录（46 槽 × 8 = 368 字节），全清零
ls_bit64  al_inst_new:(){
    ls_bit64 m = ls_alloc:368;
    al_memzero:m,n:368;
    return m;
}

ls_bit64  al_memzero:(ls_bit64)m,n:(ls_bit64)n{
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1 ;0;) {
        ls_plat_store1:(m + k),v:0;
    };
    return 0;
}

// 十进制 uint 打印（简单实现）
ls_bit64  al_print_uint:(ls_bit64)fd,v0:(ls_bit64)v0{
    ls_bit64 v = v0;
    ls_bit64 z = as_lit:"0";
    or (v == 0) {
        ls_print_str_fd:fd,buf:z,len:1;
        return 0;
    };
    ls_bit64 buf = ls_alloc:32;
    ls_bit64 i = 0;
    loop (; v > 0 ; ;) {
        ls_bit64 d = v % 10;
        ls_plat_store1:(buf + i),v:(d + 48);
        i = i + 1;
        v = v / 10;
    };
    // 反转输出（ls_bit64 无符号 → j>=0 恒真，必须用 j+1>0 判）
    ls_bit64 j = i - 1;
    loop (; j + 1 > 0 ; j = j - 1 ;0;) {
        ls_print_str_fd:fd,buf:(buf + j),len:1;
    };
    return 0;
}

// 错误上报（对齐 C 版 as_err）："错误：line:col: msg"
ls_bit64  al_err:(ls_bit64)line,col:(ls_bit64)col,msg:(ls_bit64)msg{
    ls_bit64 e1 = as_lit:"错误：";
    ls_bit64 e2 = as_lit:":";
    ls_bit64 e3 = as_lit:": ";
    ls_bit64 e4 = as_lit:"\n";
    ls_print_str_fd:2,buf:e1,len:9;
    al_print_uint:2,v0:line;
    ls_print_str_fd:2,buf:e2,len:1;
    al_print_uint:2,v0:col;
    ls_print_str_fd:2,buf:e3,len:2;
    ls_bit64 mlen = ls_strlen:msg;
    ls_print_str_fd:2,buf:msg,len:mlen;
    ls_print_str_fd:2,buf:e4,len:1;
    return 0;
}

// 打包函数
//   参数：p, ast_id（FUNC 节点）, out_buf（2 槽：写 AsInst 数组指针 / 条数）
//   block_id = get_ast_child2(p, ast_id)   （FUNC 的 body）
open ls_bit64  as_lower_block:(Parser *)p,ast_id:(ls_bit64)ast_id,out_buf:(ls_bit64)out_buf{
    ls_bit64 *opp[] = out_buf;
    opp[0] = 0;
    opp[1] = 0;
    ls_bit64 block = get_ast_child2:p,id:ast_id;
    or (block == 0) { return 0; };
    ls_bit64 bk = get_ast_kind:p,id:block;
    or (bk != AST_BLOCK) {
        ls_bit64 ln = cur_line:p;
        ls_bit64 cw = cur_col:p;
        ls_bit64 _m1 = as_lit:"汇编函数体不是块";
        al_err:ln,col:cw,msg:_m1;
        return 0 - 1;
    };

    ls_bit64 n = ast_child_count:p,id:block;
    or (n <= 0) { return 0; };

    // 最多 n 条指令 → 每条 368 字节，直接一块分配，靠下标取
    ls_bit64 total = n * 368;
    ls_bit64 prog = ls_alloc:total;
    al_memzero:prog,n:total;
    ls_bit64 m = 0;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 s = ast_child:p,id:block,i:i;
        or (s == 0) { i = i + 0; } or (1) {
            ls_bit64 call = s;
            ls_bit64 sk = get_ast_kind:p,id:s;
            or (sk == AST_EXPR_STMT) {
                call = get_ast_child1:p,id:s;
            };
            ls_bit64 ins = prog + (m * 368);
            ls_bit64 *ip[] = ins;
            ls_bit64 ck = get_ast_kind:p,id:call;

            // ★ 2026-12-20（立项 §4.1 走 A）：JSON 对象字面量语句 → 拆成 JSON 文本
            //   再落成一条 RAW（不进编码器，原样吐 .s / JSON）
            or (ck == 41) {
                ls_bit64 jt = ls_alloc:16;
                ls_bit64 jrc = al_json_obj_text:p,id:call,out:jt;
                or (jrc < 0) {
                    ls_bit64 _mj = as_lit:"JSON 对象字面量序列化失败";
                    al_err:0,col:0,msg:_mj;
                    return 0 - 1;
                };
                ls_bit64 *jp[] = jt;
                ip[0] = 2;
                ip[1] = jp[0];
                ip[2] = jp[1];
                ip[3] = 0;
                ls_bit64 jl[] = p.ast_line;
                ls_bit64 jc[] = p.ast_col;
                ip[4] = jl[call];
                ip[5] = jc[call];
                m = m + 1;
            } or (ck == AST_STRING_LIT) {
                ip[0] = 2;
                ip[1] = get_ast_name_ptr:p,id:call;
                ip[2] = get_ast_name_len:p,id:call;
                ip[3] = 0;
                // ★ 2026-12-20（对齐 C 版 as_lower.c:222）：RAW 用语句节点 s 的行列
                ls_bit64 rl[] = p.ast_line;
                ls_bit64 rc[] = p.ast_col;
                ip[4] = rl[s];
                ip[5] = rc[s];
                m = m + 1;
            } or (1) {
                // 助记符伪函数调用
                ls_bit64 cl = 0;
                or (ck == AST_CALL) { cl = get_ast_child1:p,id:call; };
                ls_bit64 clk = 0;
                or (cl != 0) { clk = get_ast_kind:p,id:cl; };
                or (ck != AST_CALL || clk != AST_IDENT) {
                    ls_bit64 _m2 = as_lit:"汇编函数体只允许「助记符:操作数」伪函数语句";
                    al_err:0,col:0,msg:_m2;
                    return 0 - 1;
                };
                ls_bit64 np = get_ast_name_ptr:p,id:cl;
                ls_bit64 nl = get_ast_name_len:p,id:cl;
                ls_bit64 isdir = as_name_is_dir:np,len:nl;
                or (isdir == 1) { ip[0] = 1; } or (1) { ip[0] = 0; };
                ip[1] = np;
                ip[2] = nl;
                // ★ 2026-12-20（对齐 C 版 as_lower.c:240）：行列取 callee 的位置
                //   （C 版 ls_ast_call(callee, t.pos.line, t.pos.col) = callee token 的 pos）
                ls_bit64 al[] = p.ast_line;
                ls_bit64 ac[] = p.ast_col;
                ip[4] = al[cl];
                ip[5] = ac[cl];

                ls_bit64 na = ast_child_count:p,id:call;
                or (na > 4) {
                    ls_bit64 _m3 = as_lit:"汇编指令最多 4 个操作数";
                    al_err:ip[4],col:ip[5],msg:_m3;
                    return 0 - 1;
                };
                ls_bit64 k = 0;
                loop (; k < na ; k = k + 1 ;0;) {
                    ls_bit64 arg = ast_child:p,id:call,i:k;
                    // ★ mem: 是操作数伪函数，不是嵌套调用
                    or (arg != 0 && (get_ast_kind:p,id:arg) == AST_CALL) {
                        ls_bit64 ac2 = get_ast_child1:p,id:arg;
                        ls_bit64 is_mem = 0;
                        or (ac2 != 0 && (get_ast_kind:p,id:ac2) == AST_IDENT) {
                            ls_bit64 anp = get_ast_name_ptr:p,id:ac2;
                            ls_bit64 anl = get_ast_name_len:p,id:ac2;
                            ls_bit64 LM = as_lit:"mem";
                            is_mem = al_eq_lit:anp,len:anl,lit:LM,lit_len:3;
                        };
                        or (is_mem != 1) {
                            ls_bit64 _m4 = as_lit:"汇编指令实参里不允许再调用函数（先落变量）";
                            al_err:ip[4],col:ip[5],msg:_m4;
                            return 0 - 1;
                        };
                    };
                    ls_bit64 op = ins + ((6 + k * 10) * 8);
                    ls_bit64 lr = al_lower_operand:p,op:op,e:arg;
                    or (lr < 0) {
                        ls_bit64 _m5 = as_lit:"汇编指令操作数不合法（只支持 寄存器/整数/符号）";
                        al_err:ip[4],col:ip[5],msg:_m5;
                        return 0 - 1;
                    };
                };
                ip[3] = na;
                m = m + 1;
            };
        };
    };
    opp[0] = prog;
    opp[1] = m;
    return 0;
}

// ============================================================
// §5 as_emit_json —— 把 IrFuncSoA 里所有 asm_prog 序列化成 JSON
//   （对齐 C 版 as_lower.c:as_emit_json）
// ============================================================

// 写一段内存串（ptr,len）到 fd
ls_bit64  al_w:(ls_bit64)fd,ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    or (len <= 0) { return 0; };
    ls_print_str_fd:fd,buf:ptr,len:len;
    return 0;
}

// 写字面量串到 fd
ls_bit64  al_wlit:(ls_bit64)fd,lit:(ls_bit64)lit{
    ls_bit64 n = ls_strlen:lit;
    ls_print_str_fd:fd,buf:lit,len:n;
    return 0;
}

// JSON 字符串（NUL 结尾字面量，用于 arch/os/module）
ls_bit64  al_jlit:(ls_bit64)fd,lit:(ls_bit64)lit{
    ls_bit64 n = ls_strlen:lit;
    al_jstr:fd,ptr:lit,len:n;
    return 0;
}

// JSON 字符串（带转义）：写 "..."；ptr/len 来自已知长度（非 NUL 结尾安全）
ls_bit64  al_jstr:(ls_bit64)fd,ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 ls_lit0 = as_lit:"\"";
    ls_bit64 ls_lit1 = as_lit:"\\\"";
    ls_bit64 ls_lit2 = as_lit:"\\\\";
    ls_bit64 ls_lit3 = as_lit:"\\n";
    ls_bit64 ls_lit4 = as_lit:"\\r";
    ls_bit64 ls_lit5 = as_lit:"\\t";
    ls_bit64 ls_lit6 = as_lit:"\\u00";
    al_wlit:fd,lit:ls_lit0;
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(ptr + i) & 255;
        or (ch == 34) { al_wlit:fd,lit:ls_lit1; }
        or (ch == 92) { al_wlit:fd,lit:ls_lit2; }
        or (ch == 10) { al_wlit:fd,lit:ls_lit3; }
        or (ch == 13) { al_wlit:fd,lit:ls_lit4; }
        or (ch == 9) { al_wlit:fd,lit:ls_lit5; }
        or (ch < 32) { al_wlit:fd,lit:ls_lit6; }
        or (ch >= 32 && ch != 34 && ch != 92) {
            ls_print_str_fd:fd,buf:(ptr + i),len:1;
        };
    };
    al_wlit:fd,lit:ls_lit0;
    return 0;
}

// 写十进制 int（有符号，负号）
ls_bit64  al_wint:(ls_bit64)fd,v0:(ls_bit64)v0{
    ls_bit64 ls_lit0 = as_lit:"-";
    ls_bit64 v = v0;
    // ★ ls_bit64 无符号 → v<0 恒假；用最高位判负（v >= 2^63 = 9223372036854775808）
    ls_bit64 _hi = 9223372036854775808;
    or (v >= _hi) {
        al_wlit:fd,lit:ls_lit0;
        v = 0 - v;
    };
    al_print_uint:fd,v0:v;
    return 0;
}

// 一条操作数 → JSON
ls_bit64  al_json_operand:(ls_bit64)fd,op:(ls_bit64)op{
    ls_bit64 ls_lit0 = as_lit:"{\"kind\":\"";
    ls_bit64 ls_lit1 = as_lit:"reg";
    ls_bit64 ls_lit2 = as_lit:"imm";
    ls_bit64 ls_lit3 = as_lit:"sym";
    ls_bit64 ls_lit4 = as_lit:"mem";
    ls_bit64 ls_lit5 = as_lit:"none";
    ls_bit64 ls_lit6 = as_lit:"\"";
    ls_bit64 ls_lit7 = as_lit:", \"name\":";
    ls_bit64 ls_lit8 = as_lit:", \"value\":";
    ls_bit64 ls_lit9 = as_lit:", \"rip\":";
    ls_bit64 ls_lit10 = as_lit:", \"disp\":";
    ls_bit64 ls_lit11 = as_lit:", \"base\":\"";
    ls_bit64 ls_lit12 = as_lit:", \"index\":\"";
    ls_bit64 ls_lit13 = as_lit:", \"scale\":";
    ls_bit64 ls_lit14 = as_lit:"}";
    ls_bit64 *o[] = op;
    al_wlit:fd,lit:ls_lit0;
    ls_bit64 kd = o[0];
    or (kd == 1) { al_wlit:fd,lit:ls_lit1; };
    or (kd == 2) { al_wlit:fd,lit:ls_lit2; };
    or (kd == 3) { al_wlit:fd,lit:ls_lit3; };
    or (kd == 4) { al_wlit:fd,lit:ls_lit4; };
    or (kd == 0) { al_wlit:fd,lit:ls_lit5; };
    al_wlit:fd,lit:ls_lit6;

    or (kd == 1 || kd == 3) {
        al_wlit:fd,lit:ls_lit7;
        al_jstr:fd,ptr:o[2],len:o[3];
    };
    or (kd == 2) {
        al_wlit:fd,lit:ls_lit8;
        al_wint:fd,v0:o[1];
    };
    or (kd == 4) {
        or (o[8] != 0) {
            al_wlit:fd,lit:ls_lit9;
            al_jstr:fd,ptr:o[8],len:o[9];
            al_wlit:fd,lit:ls_lit10;
            al_wint:fd,v0:o[7];
        } or (1) {
            or (o[4] != 0 - 1) {
                ls_bit64 bl = 0;
                ls_bit64 bn = as_reg_name_by_num:o[4],outlen_p:0;
                // 简化：直接写名字（长度靠 NUL：字面量都是 ASCII，走 al_wlit）
                al_wlit:fd,lit:ls_lit11;
                al_wlit:fd,lit:bn;
                al_wlit:fd,lit:ls_lit6;
            };
            or (o[5] != 0 - 1) {
                ls_bit64 in2 = as_reg_name_by_num:o[5],outlen_p:0;
                al_wlit:fd,lit:ls_lit12;
                al_wlit:fd,lit:in2;
                al_wlit:fd,lit:ls_lit6;
            };
            al_wlit:fd,lit:ls_lit13;
            al_wint:fd,v0:o[6];
            al_wlit:fd,lit:ls_lit10;
            al_wint:fd,v0:o[7];
        };
    };
    al_wlit:fd,lit:ls_lit14;
    return 0;
}

// 整个 JSON 出口：遍历 SoA 平行数组，写 out_path。
//   参数：app（asm_prog_ptr[]）、apn（asm_prog_n[]）、fnp（name_ptr[]）、fnl（name_len[]）、
//         n_total（函数总数）、arch、os、module_name（NUL 结尾串）、out_path
//   返回 0 成功 / 1 无可写 / 0-1 失败
open ls_bit64  as_emit_json:(ls_bit64 *)app,apn:(ls_bit64 *)apn,fnp:(ls_bit64 *)fnp,fnl:(ls_bit64 *)fnl,bhp:(ls_bit64 *)bhp,n_total:(ls_bit64)n_total,arch:(ls_bit64)arch,os:(ls_bit64)os,module_name:(ls_bit64)module_name,out_path:(ls_bit64)out_path{
    ls_bit64 ls_lit0 = as_lit:"{\n";
    ls_bit64 ls_lit1 = as_lit:"  \"format\": \"ls-asm-json\",\n";
    ls_bit64 ls_lit2 = as_lit:"  \"version\": 1,\n";
    ls_bit64 ls_lit3 = as_lit:"  \"arch\": ";
    ls_bit64 ls_lit4 = as_lit:",\n  \"os\": ";
    ls_bit64 ls_lit5 = as_lit:",\n  \"module\": ";
    ls_bit64 ls_lit6 = as_lit:",\n  \"functions\": [\n";
    ls_bit64 ls_lit7 = as_lit:",\n";
    ls_bit64 ls_lit8 = as_lit:"    {\n      \"name\": ";
    ls_bit64 ls_lit9 = as_lit:",\n      \"exported\": true,\n";
    ls_bit64 ls_lit9h = as_lit:"      \"hash\": ";
    ls_bit64 ls_lit9h2 = as_lit:",\n";
    ls_bit64 ls_lit10 = as_lit:"      \"insts\": [\n";
    ls_bit64 ls_lit11 = as_lit:"        { \"op\": \"raw\", \"kind\": \"raw\", \"text\": ";
    ls_bit64 ls_lit12 = as_lit:", \"line\": ";
    ls_bit64 ls_lit13 = as_lit:", \"col\": ";
    ls_bit64 ls_lit14 = as_lit:" }";
    ls_bit64 ls_lit15 = as_lit:"        { \"op\": ";
    ls_bit64 ls_lit16 = as_lit:", \"kind\": ";
    ls_bit64 ls_litD = as_lit:"\"dir\"";
    ls_bit64 ls_litI = as_lit:"\"inst\"";
    ls_bit64 ls_lit17 = as_lit:", \"args\": [";
    ls_bit64 ls_lit18 = as_lit:", ";
    ls_bit64 ls_lit19 = as_lit:"], \"line\": ";
    ls_bit64 ls_lit20 = as_lit:",";
    ls_bit64 ls_lit21 = as_lit:"\n";
    ls_bit64 ls_lit22 = as_lit:"      ]\n    }";
    ls_bit64 ls_lit23 = as_lit:"\n  ]\n}\n";

    ls_bit64 *appp[] = app;
    ls_bit64 *apnp[] = apn;
    ls_bit64 *fnpp[] = fnp;
    ls_bit64 *fnlp[] = fnl;
    ls_bit64 *bhpp[] = bhp;

    // 先数带 asm_prog 的函数
    ls_bit64 n_asm = 0;
    ls_bit64 i = 0;
    loop (; i < n_total ; i = i + 1 ;0;) {
        or (appp[i] != 0) { n_asm = n_asm + 1; };
    };
    or (n_asm == 0) { return 0; };

    ls_bit64 fd = ls_open:out_path,flags:0x601,mode:420;
    or (fd < 0) { return 0 - 1; };
    al_wlit:fd,lit:ls_lit0;
    al_wlit:fd,lit:ls_lit1;
    al_wlit:fd,lit:ls_lit2;
    al_wlit:fd,lit:ls_lit3;
    al_jlit:fd,lit:arch;
    al_wlit:fd,lit:ls_lit4;
    al_jlit:fd,lit:os;
    al_wlit:fd,lit:ls_lit5;
    al_jlit:fd,lit:module_name;
    al_wlit:fd,lit:ls_lit6;

    ls_bit64 first_fn = 1;
    ls_bit64 fi = 0;
    loop (; fi < n_total ; fi = fi + 1 ;0;) {
        or (appp[fi] != 0) {
            or (first_fn == 0) { al_wlit:fd,lit:ls_lit7; };
            first_fn = 0;
            al_wlit:fd,lit:ls_lit8;
            al_jstr:fd,ptr:fnpp[fi],len:fnlp[fi];
            al_wlit:fd,lit:ls_lit9;
            al_wlit:fd,lit:ls_lit9h;
            al_wint:fd,v0:bhpp[fi];
            al_wlit:fd,lit:ls_lit9h2;
            al_wlit:fd,lit:ls_lit10;
            ls_bit64 prog = appp[fi];
            ls_bit64 nn = apnp[fi];
            ls_bit64 j = 0;
            loop (; j < nn ; j = j + 1 ;0;) {
                ls_bit64 ins = prog + (j * 368);
                ls_bit64 *ip[] = ins;
                ls_bit64 kd = ip[0];
                or (kd == 2) {
                    al_wlit:fd,lit:ls_lit11;
                    al_jstr:fd,ptr:ip[1],len:ip[2];
                    al_wlit:fd,lit:ls_lit12;
                    al_wint:fd,v0:ip[4];
                    al_wlit:fd,lit:ls_lit13;
                    al_wint:fd,v0:ip[5];
                    al_wlit:fd,lit:ls_lit14;
                } or (1) {
                    al_wlit:fd,lit:ls_lit15;
                    al_jstr:fd,ptr:ip[1],len:ip[2];
                    al_wlit:fd,lit:ls_lit16;
                    or (kd == 1) { al_wlit:fd,lit:ls_litD; } or (1) { al_wlit:fd,lit:ls_litI; };
                    al_wlit:fd,lit:ls_lit17;
                    ls_bit64 k = 0;
                    loop (; k < ip[3] ; k = k + 1 ;0;) {
                        or (k > 0) { al_wlit:fd,lit:ls_lit18; };
                        ls_bit64 op = ins + ((6 + k * 10) * 8);
                        al_json_operand:fd,op:op;
                    };
                    al_wlit:fd,lit:ls_lit19;
                    al_wint:fd,v0:ip[4];
                    al_wlit:fd,lit:ls_lit13;
                    al_wint:fd,v0:ip[5];
                    al_wlit:fd,lit:ls_lit14;
                };
                or (j + 1 < nn) { al_wlit:fd,lit:ls_lit20; };
                al_wlit:fd,lit:ls_lit21;
            };
            al_wlit:fd,lit:ls_lit22;
        };
    };
    al_wlit:fd,lit:ls_lit23;
    ls_close:fd;
    return 0;
}

// ============================================================
// §6 as_emit_lsa —— 定案 B（2026-12-23）：把 asm_prog 序列化成 .lsa 文本
//   （连山汇编源码：普通连山函数 + 指令调用语句，定案 D/G/I/J）
//   写出的文本交给 LSA（.lsa 吃法 或 stdin 管道吃法）
// ============================================================

// 写 64 位无符号十进制到 fd（0 -> "0"）
ls_bit64  al_wu64:(ls_bit64)fd,v0:(ls_bit64)v0{
    or (v0 == 0) { ls_bit64 zz = as_lit:"0"; al_wlit:fd,lit:zz; return 0; };
    ls_bit64 tb = ls_alloc:32;
    ls_bit64 n = 0;
    ls_bit64 v = v0;
    loop (; v > 0 ; ; ;) {
        ls_bit64 dd = v % 10;
        ls_bit64 cv = 48 + dd;
        ls_plat_store1:(tb + n),v:cv;
        n = n + 1;
        v = v / 10;
    };
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 idx = n - 1 - i;
        ls_print_str_fd:fd,buf:(tb + idx),len:1;
    };
    return 0;
}

// 写有符号立即数（负号 + 十进制）
ls_bit64  al_wint_lsa:(ls_bit64)fd,v0:(ls_bit64)v0{
    ls_bit64 v = v0;
    ls_bit64 _hi = 9223372036854775808;
    or (v >= _hi) {
        ls_bit64 mns = as_lit:"-"; al_wlit:fd,lit:mns;
        v = 0 - v;
    };
    al_wu64:fd,v0:v;
    return 0;
}

// 一个操作数 → .lsa 片段（- 记：label:val 绑定式 / 裸操作数）
//   返回 0 成功
ls_bit64  al_lsa_operand:(ls_bit64)fd,op:(ls_bit64)op,label:(ls_bit64)lbl{
    ls_bit64 ls_c1 = as_lit:"a:";
    ls_bit64 ls_c2 = as_lit:"b:";
    ls_bit64 *o[] = op;
    ls_bit64 kd = o[0];
    al_wlit:fd,lit:lbl;
    or (kd == 1) {
        // o[2]/o[3] 是寄存器名 ptr/len（同 JSON 路线；不是编号）
        al_w:fd,ptr:o[2],len:o[3];
        return 0;
    };
    or (kd == 2) {
        al_wint_lsa:fd,v0:o[1];
        return 0;
    };
    or (kd == 3) {
        // 符号：原样写名字（.Lxxx / _xxx）
        al_w:fd,ptr:o[2],len:o[3];
        return 0;
    };
    or (kd == 4) {
        // mem:base:XX, idx:YY, scale:8, disp:16  （或 mem:sym:xxx）
        ls_bit64 mms = as_lit:"mem:"; al_wlit:fd,lit:mms;
        or (o[8] != 0) {
            ls_bit64 syms = as_lit:"sym:"; al_wlit:fd,lit:syms;
            al_w:fd,ptr:o[8],len:o[9];
            return 0;
        };
        ls_bit64 bsx = as_lit:"base:"; al_wlit:fd,lit:bsx;
        or (o[4] != AL_NONE) {
            ls_bit64 bn = as_reg_name_by_num:o[4],outlen_p:0;
            al_wlit:fd,lit:bn;
        };
        or (o[5] != AL_NONE) {
            ls_bit64 ixs = as_lit:", idx:"; al_wlit:fd,lit:ixs;
            ls_bit64 in2 = as_reg_name_by_num:o[5],outlen_p:0;
            al_wlit:fd,lit:in2;
            ls_bit64 scs = as_lit:", scale:"; al_wlit:fd,lit:scs;
            al_wint_lsa:fd,v0:o[6];
        };
        ls_bit64 dps = as_lit:", disp:"; al_wlit:fd,lit:dps;
        al_wint_lsa:fd,v0:o[7];
        return 0;
    };
    return 0;
}

// 整个 .lsa 出口：把带 asm_prog 的函数写成连山汇编源码
//   out_path 为 0 时写 stdout(fd 1)（管道吃法）
//   返回 0 成功 / 0-1 失败
open ls_bit64  as_emit_lsa:(ls_bit64 *)app,apn:(ls_bit64 *)apn,fnp:(ls_bit64 *)fnp,fnl:(ls_bit64 *)fnl,n_total:(ls_bit64)n_total,module_name:(ls_bit64)module_name,out_path:(ls_bit64)out_path,bhp:(ls_bit64 *)bhp,out_fd:(ls_bit64)out_fd{
    ls_bit64 *appp[] = app;
    ls_bit64 *apnp[] = apn;
    ls_bit64 *fnpp[] = fnp;
    ls_bit64 *fnlp[] = fnl;
    ls_bit64 *bhpp[] = bhp;

    ls_bit64 reflow = 0;
    ls_bit64 n_asm = 0;
    ls_bit64 i = 0;
    loop (; i < n_total ; i = i + 1 ;0;) {
        or (appp[i] != 0) { n_asm = n_asm + 1; };
    };
    or (n_asm == 0) { return 0; };

    ls_bit64 fd = 1;
    or (out_fd != 0) {
        // ★ 2026-12-23（定案 E/F）：直接写给定 fd（管道写端）——不落文件
        fd = out_fd;
        or (fd < 0) { return 0 - 1; };
    } or (out_path != 0) {
        fd = ls_open:out_path,flags:0x601,mode:420;
        or (fd < 0) { return 0 - 1; };
    };

    ls_bit64 mds = as_lit:"module "; al_wlit:fd,lit:mds;
    al_wlit:fd,lit:module_name;
    ls_bit64 eos = as_lit:";\n"; al_wlit:fd,lit:eos;

    ls_bit64 fi = 0;
    loop (; fi < n_total ; fi = fi + 1 ;0;) {
        or (appp[fi] != 0) {
            // ★ 2026-12-23（定案 K）：函数体指纹（body_hash）走注释带过去
            //   LSA 侧 as_lsa.ls:lsa_scan_hashes 按顺序认 `// @hash <十进制>`
            ls_bit64 hs0 = as_lit:"// @hash "; al_wlit:fd,lit:hs0;
            al_wu64:fd,v0:bhpp[fi];
            ls_bit64 hse = as_lit:"\n"; al_wlit:fd,lit:hse;
            ls_bit64 ots = as_lit:"open ls_bit64 "; al_wlit:fd,lit:ots;
            // ★ 2026-12-23（定案 D）：.lsa 里函数名去掉 `FALSE_FUNC_ASSEMBLER_` 前缀
            //   （.lsa 整份文件都是汇编函数，不需要前缀区分）
            ls_bit64 _dnm = fnpp[fi];
            ls_bit64 _dnl = fnlp[fi];
            ls_bit64 _dpfx = as_lit:"FALSE_FUNC_ASSEMBLER_";
            ls_bit64 _dis = 0;
            or (_dnl >= 21) {
                _dis = 1;
                ls_bit64 _di = 0;
                loop (; _di < 21 ; _di = _di + 1 ;0;) {
                    ls_bit64 _d1 = ls_plat_load1:(_dnm + _di);
                    ls_bit64 _d2 = ls_plat_load1:(_dpfx + _di);
                    or ((_d1 & 255) != (_d2 & 255)) { _dis = 0; };
                };
            };
            or (_dis == 1) { _dnm = _dnm + 21; _dnl = _dnl - 21; };
            al_w:fd,ptr:_dnm,len:_dnl;
            ls_bit64 obs = as_lit:":(){\n"; al_wlit:fd,lit:obs;
            ls_bit64 prog = appp[fi];
            ls_bit64 nn = apnp[fi];
            ls_bit64 j = 0;
            loop (; j < nn ; j = j + 1 ;0;) {
                ls_bit64 ins = prog + (j * 368);
                ls_bit64 *ip[] = ins;
                ls_bit64 kd = ip[0];
                ls_bit64 sps = as_lit:"    "; al_wlit:fd,lit:sps;
                or (kd == 2) {
                    al_wlit:fd,lit:ip[1];
                    ls_bit64 ins_semi = as_lit:";\n"; al_wlit:fd,lit:ins_semi;
                } or (1) {
                    // 助记符名（ip[1]=name_ptr ip[2]=name_len）
                    al_w:fd,ptr:ip[1],len:ip[2];
                    ls_bit64 cmc = as_lit:":"; al_wlit:fd,lit:cmc;
                    ls_bit64 k = 0;
                    loop (; k < ip[3] ; k = k + 1 ;0;) {
                        or (k > 0) { ls_bit64 cms = as_lit:", "; al_wlit:fd,lit:cms; };
                        ls_bit64 op = ins + ((6 + k * 10) * 8);
                        or (k == 0) {
                            ls_bit64 la = as_lit:"a:"; al_lsa_operand:fd,op:op,label:la;
                        } or (1) {
                            ls_bit64 lbb = as_lit:"b:"; al_lsa_operand:fd,op:op,label:lbb;
                        };
                    };
                    ls_bit64 st_semi = as_lit:";\n"; al_wlit:fd,lit:st_semi;
                };
            };
            ls_bit64 cbs = as_lit:"}\n"; al_wlit:fd,lit:cbs;
        };
    };
    or (out_path != 0) { ls_close:fd; };
    return 0;
}
