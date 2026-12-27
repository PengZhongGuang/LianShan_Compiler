module lsa_out;

// ============================================================
// lsa_out.ls —— 2026-12-26（A 方案 A3）：AT&T 文本 → 连山语法（.lsa）转写层
//
//   背景：codegen 里 413 处 cg_puts 全是 AT&T 语法，且一条指令常被拆成
//   多次 cg_puts 拼（"    mov $" + int + ", %rax\n"）。所以转写必须在
//   **整行** 层面做：cg_puts 收字节 → 攒进行缓冲 → 遇 '\n' 时把整行
//   翻成 .lsa 语法行再输出。
//
//   .lsa 行格式（LSA 吃这个）：
//     指令   <mn>:a:<src>, b:<dst>;
//     无参   <mn>:;
//     标签   label:name:"<name>";
//     段     text:;   /  section:a:"<段名>";
//     导出   globl:name:<name>;
//     对齐   p2align:n:<k>;
//     数据   quad:v:<n>;  long:v:..;  short:v:..;  byte:v:..;  zero:v:..;
//     字符串 ascii:s:"...";  asciz:s:"...";
//
//   说明：.lsa 里带 '.' 的符号必须加引号（".L_skip"）；带点的都必须加。
//   寄存器名不带 %（连山汇编器不要 %）。
// ============================================================

extern ls_bit64 ls_print_str_fd:(ls_bit64)fd,buf:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_plat_load1:(ls_bit64)p;
extern ls_bit64 ls_plat_store1:(ls_bit64)p,v:(ls_bit64)v;
ls_mem * ls_alloc:(ls_bit64)n;

ls_bit64 lo_lit_ptr:(ls_bit8 *)s{
    ls_bit64 sv = s;
    return sv;
}

ls_bit64 g_lsa_mode = 0;       // 1 = 走 .lsa 转写（默认 0）
ls_bit64 g_lsa_buf = 0;        // 行缓冲（ls_alloc）
ls_bit64 g_lsa_blen = 0;       // 行缓冲已用
ls_bit64 g_lsa_bcap = 0;       // 行缓冲容量
ls_bit64 g_lsa_out_fd = 1;     // 真输出 fd

open ls_bit64 lsa_out_set:(ls_bit64)v{
    g_lsa_mode = v;
    return 0;
}
open ls_bit64 lsa_out_is_on:(){
    return g_lsa_mode;
}
open ls_bit64 lsa_out_init:(ls_bit64)fd{
    g_lsa_out_fd = fd;
    g_lsa_bcap = 4096;
    g_lsa_buf = ls_alloc:4096;
    g_lsa_blen = 0;
    g_lsa_mode = 1;
    return 0;
}

// ---- 基础 ----
open ls_bit64 lo_lb:(ls_bit64)i{
    or (i < 0) { return 0; };
    or (i >= g_lsa_blen) { return 0; };
    return ls_plat_load1:(g_lsa_buf + i) & 255;
}

open ls_bit64 lo_slen:(ls_bit64)p{
    ls_bit64 n = 0;
    loop (; ; ;) {
        ls_bit64 c = ls_plat_load1:(p + n) & 255;
        or (c == 0) { loopStop; };
        n = n + 1;
    };
    return n;
}

open ls_bit64 lo_w1:(ls_bit64)fd,(ls_bit64)ch{
    ls_bit64 b = ls_alloc:8;
    ls_plat_store1:b,v:(ch & 255);
    ls_print_str_fd:fd,buf:b,len:1;
    return 0;
}

open ls_bit64 lo_wlit:(ls_bit64)fd,(ls_bit64)p{
    ls_bit64 n = lo_slen:p;
    ls_print_str_fd:fd,buf:p,len:n;
    return 0;
}

// 输出行缓冲 [s, e) 区间
open ls_bit64 lo_wrange:(ls_bit64)fd,(ls_bit64)s,(ls_bit64)e{
    ls_print_str_fd:fd,buf:(g_lsa_buf + s),len:(e - s);
    return 0;
}

// 行缓冲偏移 r 起是否以字面 lit 开头（不依赖 strlen 的 lit 长度参数）
open ls_bit64 lo_starts:(ls_bit64)r,(ls_bit64)lit,(ls_bit64)ll{
    or (g_lsa_blen - r < ll) { return 0; };
    ls_bit64 i = 0;
    loop (; i < ll ; i = i + 1 ;0;) {
        ls_bit64 cb = lo_lb:(r + i);
        ls_bit64 cl = ls_plat_load1:(lit + i) & 255;
        or (cb != cl) { return 0; };
    };
    return 1;
}

// ---- 段切换 ----
open ls_bit64 lo_emit_section:(ls_bit64)fd,(ls_bit64)r{
    ls_bit64 i = r;
    ls_bit64 comma = 0 - 1;
    loop (; i < g_lsa_blen ; i = i + 1 ;0;) {
        ls_bit64 ch = lo_lb:i;
        or (ch == 44) { comma = i; loopStop; };
    };
    or (comma == 0 - 1) { return 0; };
    ls_bit64 s = comma + 1;
    ls_bit64 e = s;
    loop (; e < g_lsa_blen ; e = e + 1 ;0;) {
        ls_bit64 ch2 = lo_lb:e;
        or (ch2 == 44) { loopStop; };
        or (ch2 == 32) { loopStop; };
    };
    ls_bit64 w1 = lo_lit_ptr:"section:a:\"";
    lo_wlit:fd,lit:w1;
    lo_wrange:fd,s:s,e:e;
    ls_bit64 w2 = lo_lit_ptr:"\";\n";
    lo_wlit:fd,lit:w2;
    return 0;
}

// ---- 伪指令行 ----
open ls_bit64 lo_emit_dir2:(ls_bit64)fd,(ls_bit64)r,(ls_bit64)keylen,(ls_bit64)outkey{
    // keylen: AT&T 伪指令名长（含 ".xxx "），outkey: 输出的 .lsa 前缀
    ls_bit64 p = r + keylen;
    lo_wlit:fd,lit:outkey;
    lo_wrange:fd,s:p,e:g_lsa_blen;
    ls_bit64 w = lo_lit_ptr:";\n";
    lo_wlit:fd,lit:w;
    return 0;
}

// 找行内 " - " 位置（返回 r 起的偏移+1；0=没找到）
open ls_bit64 lo_find_sub:(ls_bit64)r{
    ls_bit64 i = r;
    loop (; i + 3 < g_lsa_blen ; ; ;) {
        ls_bit64 c0 = lo_lb:i;
        ls_bit64 c1 = lo_lb:(i + 1);
        ls_bit64 c2 = lo_lb:(i + 2);
        or (c0 == 32 && c1 == 45 && c2 == 32) { return (i - r) + 1; };
        i = i + 1;
    };
    return 0;
}

//   .quad A - B  →       quad:a:"A", b:"B";
open ls_bit64 lo_emit_quad_diff:(ls_bit64)fd,(ls_bit64)r,(ls_bit64)dpos{
    // dpos: " - " 的 ' ' 相对 r 的偏移+1 → 减号位置 = r + dpos（指向 '-'）
    //   .quad A - B   →   quad:a:"A", b:"B";
    ls_bit64 dash = r + dpos;
    // A 段: 从 r+6（".quad " 之后）到 dash 前（去空格）
    ls_bit64 as_ = r + 6;
    ls_bit64 ae = dash;
    loop (; ae > as_ ; ; ;) {
        ls_bit64 ca = lo_lb:(ae - 1);
        or (ca != 32) { loopStop; };
        ae = ae - 1;
    };
    // B 段: dash+2 到行尾（去空格/分号/换行）
    ls_bit64 bs = dash + 2;
    ls_bit64 be = g_lsa_blen;
    loop (; be > bs ; ; ;) {
        ls_bit64 cb = lo_lb:(be - 1);
        or (cb != 32 && cb != 10 && cb != 13 && cb != 59) { loopStop; };
        be = be - 1;
    };
    ls_bit64 w0 = lo_lit_ptr:"    quad:a:\"";
    lo_wlit:fd,lit:w0;
    lo_wrange:fd,s:as_,e:ae;
    ls_bit64 w1 = lo_lit_ptr:"\", b:\"";
    lo_wlit:fd,lit:w1;
    lo_wrange:fd,s:bs,e:be;
    ls_bit64 w2 = lo_lit_ptr:"\";\n";
    lo_wlit:fd,lit:w2;
    return 0;
}

open ls_bit64 lo_emit_directive:(ls_bit64)fd,(ls_bit64)r{
    // 伪指令表：AT&T 关键字 + 输出前缀（每项单独调用 lo_emit_dir2）
    ls_bit64 a = lo_lit_ptr:".globl ";
    ls_bit64 b = lo_lit_ptr:"    globl:name:";
    ls_bit64 st = lo_starts:r,lit:a,ll:7;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:7,outkey:b; };

    a = lo_lit_ptr:".private_extern ";
    st = lo_starts:r,lit:a,ll:16;
    or (st == 1) {
        // .lsa 没有 private_extern；导出与否不影响正确性 → 不发
        return 0;
    };

    a = lo_lit_ptr:".p2align ";
    b = lo_lit_ptr:"    p2align:n:";
    st = lo_starts:r,lit:a,ll:9;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:9,outkey:b; };

    a = lo_lit_ptr:".quad ";
    b = lo_lit_ptr:"    quad:v:";
    st = lo_starts:r,lit:a,ll:6;
    or (st == 1) {
        // ★ 2026-12-26：跳转表 .quad A - B → quad:a:"A", b:"B";
        //   （连山表达式不认 `A - B`，LSA dir_quad 需要两个 sym 操作数）
        ls_bit64 dpos = lo_find_sub:r;
        or (dpos != 0) { return lo_emit_quad_diff:fd,r:r,dpos:dpos; };
        return lo_emit_dir2:fd,r:r,keylen:6,outkey:b;
    };

    a = lo_lit_ptr:".long ";
    b = lo_lit_ptr:"    long:v:";
    st = lo_starts:r,lit:a,ll:6;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:6,outkey:b; };

    a = lo_lit_ptr:".short ";
    b = lo_lit_ptr:"    short:v:";
    st = lo_starts:r,lit:a,ll:7;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:7,outkey:b; };

    a = lo_lit_ptr:".byte ";
    b = lo_lit_ptr:"    byte:v:";
    st = lo_starts:r,lit:a,ll:6;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:6,outkey:b; };

    a = lo_lit_ptr:".zero ";
    b = lo_lit_ptr:"    zero:v:";
    st = lo_starts:r,lit:a,ll:6;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:6,outkey:b; };

    a = lo_lit_ptr:".ascii ";
    b = lo_lit_ptr:"    ascii:s:";
    st = lo_starts:r,lit:a,ll:7;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:7,outkey:b; };

    a = lo_lit_ptr:".asciz ";
    b = lo_lit_ptr:"    asciz:s:";
    st = lo_starts:r,lit:a,ll:7;
    or (st == 1) { return lo_emit_dir2:fd,r:r,keylen:7,outkey:b; };

    // 未知伪指令 → 注释掉（不弄坏 .lsa 解析）
    ls_bit64 wc = lo_lit_ptr:"        // UNHANDLED: ";
    lo_wlit:fd,lit:wc;
    lo_wrange:fd,s:r,e:g_lsa_blen;
    lo_w1:fd,ch:10;
    return 0;
}

// ---- 纯符号：带 '.' 加引号 ----
open ls_bit64 lo_emit_sym:(ls_bit64)fd,(ls_bit64)s,(ls_bit64)e{
    ls_bit64 c0 = lo_lb:s;
    or (c0 == 46) {
        ls_bit64 q = lo_lit_ptr:"\"";
        lo_wlit:fd,lit:q;
        lo_wrange:fd,s:s,e:e;
        lo_wlit:fd,lit:q;
        return 0;
    };
    lo_wrange:fd,s:s,e:e;
    return 0;
}

// ---- 操作数 ----
//   %rax          → rax
//   $5            → 5
//   -8(%rbp)      → mem:base:rbp, disp:-8
//   (%rbp)        → mem:base:rbp
//   Lstr_0(%rip)  → mem:sym:"Lstr_0"  /  sym(%rip) 不加点 → mem:sym:sym
//   (%rcx,%rax,8) → mem:base:rcx, index:rax, scale:8
//   8(%r11)       → mem:base:r11, disp:8
//   .L_xxx        → ".L_xxx"
open ls_bit64 lo_emit_op:(ls_bit64)fd,(ls_bit64)s0,(ls_bit64)e0{
    ls_bit64 e = e0;
    loop (; e > s0 ; e = e - 1 ;0;) {
        ls_bit64 tch = lo_lb:(e - 1);
        or (tch != 32) { loopStop; };
    };
    ls_bit64 s = s0;
    or (e <= s) { return 0; };
    ls_bit64 c0 = lo_lb:s;

    // 寄存器
    or (c0 == 37) {
        ls_print_str_fd:fd,buf:(g_lsa_buf + s + 1),len:(e - s - 1);
        return 0;
    };
    // 立即数
    or (c0 == 36) {
        ls_print_str_fd:fd,buf:(g_lsa_buf + s + 1),len:(e - s - 1);
        return 0;
    };
    // 间接跳转 *%rax → 去掉 * 与 % → rax（LSA do_jmp 支持 OK_REG）
    or (c0 == 42) {
        ls_bit64 rs = s + 1;
        ls_bit64 rsc = lo_lb:rs;
        or (rsc == 37) { rs = rs + 1; };
        ls_print_str_fd:fd,buf:(g_lsa_buf + rs),len:(e - rs);
        return 0;
    };
    // 找 '(' （必须先在数字判断之前：-8(%rbp) 也是 '-' 开头）
    ls_bit64 par = 0 - 1;
    ls_bit64 i = s;
    loop (; i < e ; i = i + 1 ;0;) {
        ls_bit64 pch = lo_lb:i;
        or (pch == 40) { par = i; loopStop; };
    };
    or (par == 0 - 1) {
        // 纯数字（立即数）
        or (c0 == 45 || (c0 >= 48 && c0 <= 57)) {
            lo_wrange:fd,s:s,e:e;
            return 0;
        };
        return lo_emit_sym:fd,s:s,e:e;
    };

    // 右括号必须在末尾
    ls_bit64 rch = lo_lb:(e - 1);
    or (rch != 41) {
        return lo_emit_sym:fd,s:s,e:e;
    };
    ls_bit64 pref_s = s;
    ls_bit64 pref_e = par;
    ls_bit64 b_s = par + 1;
    ls_bit64 b_e = e - 1;

    // 括号内切逗号
    ls_bit64 c1 = 0 - 1;
    ls_bit64 c2 = 0 - 1;
    ls_bit64 j = b_s;
    loop (; j < b_e ; j = j + 1 ;0;) {
        ls_bit64 jch = lo_lb:j;
        or (jch == 44) {
            or (c1 == 0 - 1) { c1 = j; } or (1) {
                or (c2 == 0 - 1) { c2 = j; };
            };
        };
    };
    ls_bit64 base_s = b_s;
    ls_bit64 base_e = b_e;
    ls_bit64 idx_s = 0;
    ls_bit64 idx_e = 0;
    ls_bit64 scl_s = 0;
    ls_bit64 scl_e = 0;
    or (c1 != 0 - 1) {
        base_e = c1;
        idx_s = c1 + 1;
        idx_e = b_e;
        or (c2 != 0 - 1) {
            idx_e = c2;
            scl_s = c2 + 1;
            scl_e = b_e;
        };
    };

    // 是不是 rip（允许带 % 前缀：%rip）
    ls_bit64 isrip = 0;
    ls_bit64 rs0 = base_s;
    ls_bit64 rc0 = lo_lb:rs0;
    or (rc0 == 37) { rs0 = rs0 + 1; };
    or (base_e - rs0 == 3) {
        ls_bit64 rb0 = lo_lb:rs0;
        ls_bit64 rb1 = lo_lb:(rs0 + 1);
        ls_bit64 rb2 = lo_lb:(rs0 + 2);
        or (rb0 == 114 && rb1 == 105 && rb2 == 112) { isrip = 1; };
    };

    ls_bit64 wm = lo_lit_ptr:"mem:";
    lo_wlit:fd,lit:wm;

    or (isrip == 1) {
        ls_bit64 ws = lo_lit_ptr:"sym:";
        lo_wlit:fd,lit:ws;
        or (pref_e > pref_s) {
            ls_bit64 c0s = lo_lb:pref_s;
            or (c0s == 46) {
                ls_bit64 q = lo_lit_ptr:"\"";
                lo_wlit:fd,lit:q;
                lo_wrange:fd,s:pref_s,e:pref_e;
                lo_wlit:fd,lit:q;
            } or (1) {
                lo_wrange:fd,s:pref_s,e:pref_e;
            };
        };
        return 0;
    };

    or (base_e > base_s) {
        ls_bit64 wb = lo_lit_ptr:"base:";
        lo_wlit:fd,lit:wb;
        ls_bit64 bc0 = lo_lb:base_s;
        or (bc0 == 37) {
            ls_print_str_fd:fd,buf:(g_lsa_buf + base_s + 1),len:(base_e - base_s - 1);
        } or (1) {
            lo_wrange:fd,s:base_s,e:base_e;
        };
    };
    or (idx_e > idx_s) {
        ls_bit64 wi = lo_lit_ptr:", index:";
        lo_wlit:fd,lit:wi;
        ls_bit64 ic0 = lo_lb:idx_s;
        or (ic0 == 37) {
            ls_print_str_fd:fd,buf:(g_lsa_buf + idx_s + 1),len:(idx_e - idx_s - 1);
        } or (1) {
            lo_wrange:fd,s:idx_s,e:idx_e;
        };
    };
    or (scl_e > scl_s) {
        ls_bit64 wsc = lo_lit_ptr:", scale:";
        lo_wlit:fd,lit:wsc;
        lo_wrange:fd,s:scl_s,e:scl_e;
    };
    or (pref_e > pref_s) {
        ls_bit64 wd = lo_lit_ptr:", disp:";
        lo_wlit:fd,lit:wd;
        lo_wrange:fd,s:pref_s,e:pref_e;
    };
    return 0;
}

// ---- 指令行 ----
// ★ 2026-12-26：助记符与连山关键字冲突时的改名
//   `or`（连山 TOK_KW_OR）→ `orq`（LSA 同一编码，64 位 or）
//   （连山 parser 把 `or:a:...` 当分支语句 → 报「期待 '('」）
open ls_bit64 lo_emit_mnem:(ls_bit64)fd,(ls_bit64)r,(ls_bit64)n{
    or (n == 2) {
        ls_bit64 m0 = lo_lb:r;
        ls_bit64 m1 = lo_lb:(r + 1);
        or (m0 == 111 && m1 == 114) {
            ls_bit64 wq = lo_lit_ptr:"orq";
            lo_wlit:fd,lit:wq;
            return 0;
        };
    };
    lo_wrange:fd,s:r,e:(r + n);
    return 0;
}

open ls_bit64 lo_emit_inst_line:(ls_bit64)fd,(ls_bit64)r0{
    // 助记符 = 到第一个空格
    ls_bit64 sp = r0;
    loop (; sp < g_lsa_blen ; sp = sp + 1 ;0;) {
        ls_bit64 sch = lo_lb:sp;
        or (sch == 32) { loopStop; };
    };
    ls_bit64 mnl = sp - r0;
    or (mnl == 0) { return 0; };

    ls_bit64 os = sp + 1;
    loop (; os < g_lsa_blen ; os = os + 1 ;0;) {
        ls_bit64 och = lo_lb:os;
        or (och != 32) { loopStop; };
    };
    ls_bit64 oe = g_lsa_blen;

    ls_bit64 spc = lo_lit_ptr:"    ";
    lo_wlit:fd,lit:spc;

    or (os >= oe) {
        lo_emit_mnem:fd,r:r0,n:mnl;
        ls_bit64 ws = lo_lit_ptr:":;\n";
        lo_wlit:fd,lit:ws;
        return 0;
    };

    // 顶层逗号（括号外）
    ls_bit64 comma = 0 - 1;
    ls_bit64 depth = 0;
    ls_bit64 i = os;
    loop (; i < oe ; i = i + 1 ;0;) {
        ls_bit64 ch = lo_lb:i;
        or (ch == 40) { depth = depth + 1; };
        or (ch == 41) { or (depth > 0) { depth = depth - 1; }; };
        or (ch == 44 && depth == 0) { comma = i; loopStop; };
    };

    lo_emit_mnem:fd,r:r0,n:mnl;
    ls_bit64 wa = lo_lit_ptr:":a:";
    lo_wlit:fd,lit:wa;
    or (comma == 0 - 1) {
        lo_emit_op:fd,s:os,e:oe;
        ls_bit64 wse = lo_lit_ptr:";\n";
        lo_wlit:fd,lit:wse;
        return 0;
    };
    lo_emit_op:fd,s:os,e:comma;
    ls_bit64 wb = lo_lit_ptr:", b:";
    lo_wlit:fd,lit:wb;
    ls_bit64 bs = comma + 1;
    loop (; bs < oe ; bs = bs + 1 ;0;) {
        ls_bit64 bch = lo_lb:bs;
        or (bch != 32) { loopStop; };
    };
    lo_emit_op:fd,s:bs,e:oe;
    ls_bit64 wse2 = lo_lit_ptr:";\n";
    lo_wlit:fd,lit:wse2;
    return 0;
}

// ---- 单行转写 ----
open ls_bit64 lo_emit_line:(ls_bit64)fd{
    ls_bit64 r = 0;
    loop (; r < g_lsa_blen ; r = r + 1 ;0;) {
        ls_bit64 ch = lo_lb:r;
        or (ch != 32 && ch != 9) { loopStop; };
    };
    or (r >= g_lsa_blen) { return 0; };
    ls_bit64 c0 = lo_lb:r;

    // AT&T 注释 '#' → .lsa //
    or (c0 == 35) {
        ls_bit64 wc = lo_lit_ptr:"        //";
        lo_wlit:fd,lit:wc;
        lo_wrange:fd,s:(r + 1),e:g_lsa_blen;
        lo_w1:fd,ch:10;
        return 0;
    };
    // 已是 // 注释 → 原样
    or (c0 == 47 && r + 1 < g_lsa_blen && lo_lb:(r + 1) == 47) {
        ls_bit64 wc2 = lo_lit_ptr:"        ";
        lo_wlit:fd,lit:wc2;
        lo_wrange:fd,s:r,e:g_lsa_blen;
        lo_w1:fd,ch:10;
        return 0;
    };

    ls_bit64 ksec = lo_lit_ptr:".section ";
    ls_bit64 _st9 = lo_starts:r,lit:ksec,ll:9;
    or (_st9 == 1) {
        // .lsa 顶层不允许 section → 若不在函数里，先开 dummy 函数
        or (g_lsa_in_fn == 0) { lsa_out_open_dummy:; };
        return lo_emit_section:fd,r:r;
    };

    ls_bit64 ktxt = lo_lit_ptr:".text";
    ls_bit64 _st5 = lo_starts:r,lit:ktxt,ll:5;
    or (_st5 == 1) {
        or (g_lsa_blen - r <= 7) {
            or (g_lsa_in_fn == 1) {
                ls_bit64 wt = lo_lit_ptr:"    text:;\n";
                lo_wlit:fd,lit:wt;
            };
            return 0;
        };
    };

    // 行尾 ':' → 标签
    ls_bit64 lch = lo_lb:(g_lsa_blen - 1);
    or (lch == 58) {
        ls_bit64 nl = g_lsa_blen - 1 - r;
        ls_bit64 wl1 = lo_lit_ptr:"    label:name:\"";
        lo_wlit:fd,lit:wl1;
        ls_print_str_fd:fd,buf:(g_lsa_buf + r),len:nl;
        ls_bit64 wl2 = lo_lit_ptr:"\";\n";
        lo_wlit:fd,lit:wl2;
        return 0;
    };

    // 伪指令
    or (c0 == 46) {
        return lo_emit_directive:fd,r:r;
    };

    // 指令
    return lo_emit_inst_line:fd,r0:r;
}

// .lsa 顶层不允许指令/伪指令（只能 open 函数）—— 数据段这类顶层内容
//   自动包进一个 dummy 函数体里（__lsdata_dummy__）
ls_bit64 g_lsa_dummy_n = 0;

open ls_bit64 lsa_out_open_dummy:(){
    ls_bit64 fd = g_lsa_out_fd;
    // ★ 2026-12-26：不能清 g_lsa_blen（调用时正在处理当前行）
    //   ★ 名字必须唯一（.lsa 同名函数只能一份，会互相覆盖）
    ls_bit64 dn = g_lsa_dummy_n;
    g_lsa_dummy_n = dn + 1;
    ls_bit64 w0 = lo_lit_ptr:"open ls_bit64 __lsdata_dummy__";
    lo_wlit:fd,lit:w0;
    ls_bit64 dbuf = ls_alloc:16;
    ls_bit64 dlen = lsa_out_itoa:dbuf,x:dn;
    ls_print_str_fd:fd,buf:dbuf,len:dlen;
    ls_bit64 w1 = lo_lit_ptr:":(){\n";
    lo_wlit:fd,lit:w1;
    g_lsa_in_fn = 1;
    return 0;
}
open ls_bit64 lsa_out_close_dummy:(){
    ls_bit64 fd = g_lsa_out_fd;
    ls_bit64 w2 = lo_lit_ptr:"}\n";
    lo_wlit:fd,lit:w2;
    g_lsa_in_fn = 0;
    return 0;
}

// ---- cg_puts 的 .lsa 入口：收字节 → 攒行 → 遇 '\n' 整行转写 ----
open ls_bit64 lsa_out_put:(ls_bit64)fd,(ls_bit64)p,(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(p + i) & 255;
        or (ch == 10) {
            g_lsa_out_fd = fd;
            lo_emit_line:fd;
            g_lsa_blen = 0;
        } or (1) {
            or (g_lsa_blen < g_lsa_bcap) {
                ls_plat_store1:(g_lsa_buf + g_lsa_blen), v:ch;
                g_lsa_blen = g_lsa_blen + 1;
            };
        };
    };
    return 0;
}

// ---- itoa：x → buf，返回长度 ----
open ls_bit64 lsa_out_itoa:(ls_bit64)buf,(ls_bit64)x{
    or (x == 0) {
        ls_plat_store1:buf,v:48;
        return 1;
    };
    ls_bit64 neg = 0;
    ls_bit64 v = x;
    or (v < 0) { neg = 1; v = 0 - v; };
    ls_bit64 tmp = ls_alloc:32;
    ls_bit64 n = 0;
    loop (; v > 0 ; ; ;) {
        ls_bit64 d = v % 10;
        ls_plat_store1:(tmp + n),v:(48 + d);
        n = n + 1;
        v = v / 10;
    };
    ls_bit64 i = 0;
    or (neg == 1) {
        ls_plat_store1:buf,v:45;
        i = 1;
    };
    ls_bit64 j = 0;
    loop (; j < n ; j = j + 1 ;0;) {
        ls_bit64 tv = ls_plat_load1:(tmp + n - 1 - j) & 255;
        ls_plat_store1:(buf + i + j),v:tv;
    };
    return i + n;
}

// ---- 文件头：module <名>;\n ----
ls_bit64 g_lsa_mptr = 0;
ls_bit64 g_lsa_mlen = 0;

open ls_bit64 lsa_out_header:(){
    ls_bit64 fd = g_lsa_out_fd;
    ls_bit64 ws = lo_lit_ptr:"module ";
    lo_wlit:fd,lit:ws;
    or (g_lsa_mlen > 0) {
        ls_print_str_fd:fd,buf:g_lsa_mptr,len:g_lsa_mlen;
    };
    ls_bit64 we = lo_lit_ptr:";\n";
    lo_wlit:fd,lit:we;
    return 0;
}

open ls_bit64 lsa_out_setmod:(ls_bit64)modptr,(ls_bit64)modlen{
    g_lsa_mptr = modptr;
    g_lsa_mlen = modlen;
    return 0;
}

// ---- 函数体开关：open ls_bit64 <名>(){ ... } ----
//   name 取 cg.current_func_ptr/len（.s 里函数名是 <mod>_<fn> 或 main）
//   ★ 用 lsa_out_fn_open/close 包住 codegen 的函数体
ls_bit64 g_lsa_in_fn = 0;

open ls_bit64 lsa_out_fn_open:(ls_bit64)np,(ls_bit64)nl{
    ls_bit64 fd = g_lsa_out_fd;
    // 先把已攒的半行冲掉
    or (g_lsa_blen > 0) { g_lsa_blen = 0; };
    // ★ 2026-12-26：之前开过 dummy 函数（数据段）→ 先关上
    or (g_lsa_in_fn == 1) {
        ls_bit64 wc0 = lo_lit_ptr:"}\n";
        lo_wlit:fd,lit:wc0;
        g_lsa_in_fn = 0;
    };
    ls_bit64 ws = lo_lit_ptr:"open ls_bit64 ";
    lo_wlit:fd,lit:ws;
    // 函数名：<mod>_<fn>（或 main）→ .lsa 里名字可带下划线
    ls_print_str_fd:fd,buf:np,len:nl;
    ls_bit64 ws2 = lo_lit_ptr:":(){\n";
    lo_wlit:fd,lit:ws2;
    g_lsa_in_fn = 1;
    return 0;
}

open ls_bit64 lsa_out_fn_close:(){
    ls_bit64 fd = g_lsa_out_fd;
    or (g_lsa_blen > 0) { g_lsa_blen = 0; };
    ls_bit64 we = lo_lit_ptr:"}\n";
    lo_wlit:fd,lit:we;
    g_lsa_in_fn = 0;
    return 0;
}
