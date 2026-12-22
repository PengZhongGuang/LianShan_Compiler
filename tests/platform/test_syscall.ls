// tests/platform/test_syscall.ls
// S8.12：syscall / mmap / 文件 IO / 对齐 四族实测
//
// 期望退出码：0
//
// 注意：本测试**不 import ls_platform**，而是自己 extern 声明用到的
// 几个函数和常量。原因：ls_platform 门面 + 生成模块已经提供实现，
// 测试再 import 一次会重复定义 ls_plat_syscallN 等符号（连山没有
// 弱符号，直接链接报 duplicate symbol）。
//
// 链接时由 Makefile 的 platform-test-syscall 目标把生成的平台模块 .o 一起链上。

module test;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_mem* ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_print_str:(ls_bit8 *)s,(ls_bit64)n;

// ---- syscall ----
extern ls_bit64 ls_plat_syscall0:(ls_bit64)nr;
extern ls_bit64 ls_plat_syscall3:(ls_bit64)nr,(ls_bit64)a1,(ls_bit64)a2,(ls_bit64)a3;
extern ls_bit64 ls_plat_close:(ls_bit64)fd;

// ---- mmap ----
extern ls_bit64 ls_plat_mmap:(ls_bit64)addr,(ls_bit64)len,(ls_bit64)prot,(ls_bit64)flags,(ls_bit64)fd,(ls_bit64)off;
extern ls_bit64 ls_plat_munmap:(ls_bit64)addr,(ls_bit64)len;

// ---- 字节访问 ----
extern ls_bit64 ls_plat_load1:(ls_bit64)p;
extern ls_bit64 ls_plat_store1:(ls_bit64)p,(ls_bit64)v;
extern ls_bit64 ls_plat_loadu8:(ls_bit64)p;
extern ls_bit64 ls_plat_storeu8:(ls_bit64)p,(ls_bit64)v;
extern ls_bit64 ls_plat_loadu16:(ls_bit64)p;
extern ls_bit64 ls_plat_storeu16:(ls_bit64)p,(ls_bit64)v;
extern ls_bit64 ls_plat_loadu32:(ls_bit64)p;
extern ls_bit64 ls_plat_storeu32:(ls_bit64)p,(ls_bit64)v;
extern ls_bit64 ls_plat_loadu64:(ls_bit64)p;
extern ls_bit64 ls_plat_storeu64:(ls_bit64)p,(ls_bit64)v;

// ---- 文件 IO ----
extern ls_bit64 ls_plat_open:(ls_bit64)path,(ls_bit64)flags,(ls_bit64)mode;
extern ls_bit64 ls_plat_read:(ls_bit64)fd,(ls_bit64)buf,(ls_bit64)n;
extern ls_bit64 ls_plat_write:(ls_bit64)fd,(ls_bit64)buf,(ls_bit64)n;

// ---- 对齐 ----
extern ls_bit64 ls_plat_is_aligned:(ls_bit64)p,(ls_bit64)a;
extern ls_bit64 ls_plat_align_up:(ls_bit64)v,(ls_bit64)a;

// 常量（值与生成器/门面一致）
open const ls_bit64 PROT_READ   = 1;
open const ls_bit64 PROT_WRITE  = 2;
open const ls_bit64 MAP_PRIVATE = 2;
open const ls_bit64 MAP_ANON    = 4096;
open const ls_bit64 O_WRONLY    = 1;
open const ls_bit64 O_CREAT     = 512;
open const ls_bit64 O_TRUNC     = 1024;
open const ls_bit64 O_RDONLY    = 0;

ls_bit64 main:(){
    ls_arena_init:8388608;
    ls_bit64 fail = 0;

    // ---- 1. syscall 基本通路 ----
    // getpid 必须 > 0
    ls_bit64 pid = ls_plat_syscall0:20;
    or (pid <= 0) { ls_print_str:"FAIL getpid", 11; fail = fail + 1; };

    // 失败路径必须返回负 errno：close(-1) → -EBADF
    // ⚠️ ls_bit64 按 include/lianshan.h 是【无符号】，`bad >= 0` 恒真。
    //    要判「负值」必须转成有符号类型（C 里就是 ssize_t/int）。
    ls_bit64_symbol bad = (ls_bit64_symbol)ls_plat_close:(0 - 1);
    or (bad >= 0) { ls_print_str:"FAIL errno", 10; fail = fail + 1; };

    // ---- 2. mmap / munmap ----
    ls_bit64 p = ls_plat_mmap:0, 1048576, (PROT_READ | PROT_WRITE), (MAP_PRIVATE | MAP_ANON), (0 - 1), 0;
    or (p <= 0) {
        ls_print_str:"FAIL mmap", 9;
        fail = fail + 1;
    };
    or (p > 0) {
        // 按各种宽度写读回，验证字节访问族
        ls_plat_store1:p, 171;
        ls_plat_storeu8:(p + 4), 205;
        ls_plat_storeu16:(p + 8), 48879;
        ls_plat_storeu32:(p + 16), 305419896;
        ls_plat_storeu64:(p + 24), 81985529216486895;

        or (((ls_plat_load1:p) & 255) != 171) { ls_print_str:"FAIL load1", 10; fail = fail + 1; };
        ls_bit64 _t1 = ls_plat_loadu8:(p + 4);
        or (_t1 != 205) { ls_print_str:"FAIL loadu8", 11; fail = fail + 1; };
        ls_bit64 _t2 = ls_plat_loadu16:(p + 8);
        or (_t2 != 48879) { ls_print_str:"FAIL loadu16", 12; fail = fail + 1; };
        ls_bit64 _t3 = ls_plat_loadu32:(p + 16);
        or (_t3 != 305419896) { ls_print_str:"FAIL loadu32", 12; fail = fail + 1; };
        ls_bit64 _t4 = ls_plat_loadu64:(p + 24);
        or (_t4 != 81985529216486895) { ls_print_str:"FAIL loadu64", 12; fail = fail + 1; };

        ls_bit64 mu = ls_plat_munmap:p, 1048576; or (mu != 0) { ls_print_str:"FAIL munmap", 11; fail = fail + 1; };
    };

    // ---- 3. 对齐辅助 ----
    ls_bit64 al1 = ls_plat_is_aligned:4096, 4096; or (al1 != 1) { ls_print_str:"FAIL al1", 8; fail = fail + 1; };
    ls_bit64 _t5 = ls_plat_is_aligned:4097, 4096;
    or (_t5 != 0) { ls_print_str:"FAIL al2", 8; fail = fail + 1; };
    ls_bit64 _t6 = ls_plat_align_up:4097, 4096;
    or (_t6 != 8192) { ls_print_str:"FAIL au1", 8; fail = fail + 1; };
    ls_bit64 _t7 = ls_plat_align_up:4096, 4096;
    or (_t7 != 4096) { ls_print_str:"FAIL au2", 8; fail = fail + 1; };
    ls_bit64 _t8 = ls_plat_align_up:1, 8;
    or (_t8 != 8) { ls_print_str:"FAIL au3", 8; fail = fail + 1; };

    // ---- 4. 文件 IO：写 → 关 → 开 → 读 → 比对 ----
    ls_bit64 path = ls_alloc:64;
    // "/tmp/ls_plat_syscall_test.txt"
    ls_plat_store1:path, 47;
    ls_plat_store1:(path + 1), 116;
    ls_plat_store1:(path + 2), 109;
    ls_plat_store1:(path + 3), 112;
    ls_plat_store1:(path + 4), 47;
    ls_plat_store1:(path + 5), 108;
    ls_plat_store1:(path + 6), 115;
    ls_plat_store1:(path + 7), 95;
    ls_plat_store1:(path + 8), 112;
    ls_plat_store1:(path + 9), 108;
    ls_plat_store1:(path + 10), 97;
    ls_plat_store1:(path + 11), 116;
    ls_plat_store1:(path + 12), 95;
    ls_plat_store1:(path + 13), 115;
    ls_plat_store1:(path + 14), 121;
    ls_plat_store1:(path + 15), 115;
    ls_plat_store1:(path + 16), 99;
    ls_plat_store1:(path + 17), 97;
    ls_plat_store1:(path + 18), 108;
    ls_plat_store1:(path + 19), 108;
    ls_plat_store1:(path + 20), 95;
    ls_plat_store1:(path + 21), 116;
    ls_plat_store1:(path + 22), 101;
    ls_plat_store1:(path + 23), 115;
    ls_plat_store1:(path + 24), 116;
    ls_plat_store1:(path + 25), 46;
    ls_plat_store1:(path + 26), 116;
    ls_plat_store1:(path + 27), 120;
    ls_plat_store1:(path + 28), 116;
    ls_plat_store1:(path + 29), 0;

    ls_bit64 fd = ls_plat_open:path, (O_WRONLY | O_CREAT | O_TRUNC), 420;
    or (fd < 0) {
        ls_print_str:"FAIL open-w", 10;
        fail = fail + 1;
    };
    or (fd >= 0) {
        ls_bit64 buf = ls_alloc:32;
        ls_plat_store1:buf, 72;      // 'H'
        ls_plat_store1:(buf + 1), 105; // 'i'
        ls_plat_store1:(buf + 2), 10;  // '\n'
        ls_bit64 w = ls_plat_write:fd, buf, 3;
        or (w != 3) { ls_print_str:"FAIL write", 10; fail = fail + 1; };
        ls_bit64 _t9 = ls_plat_close:fd;
        or (_t9 != 0) { ls_print_str:"FAIL close", 10; fail = fail + 1; };
    };

    ls_bit64 fd2 = ls_plat_open:path, O_RDONLY, 0;
    or (fd2 < 0) {
        ls_print_str:"FAIL open-r", 10;
        fail = fail + 1;
    };
    or (fd2 >= 0) {
        ls_bit64 b2 = ls_alloc:32;
        ls_bit64 r = ls_plat_read:fd2, b2, 3;
        ls_plat_close:fd2;
        or (r != 3) { ls_print_str:"FAIL read", 9; fail = fail + 1; };
        ls_bit64 _t10 = ls_plat_load1:b2;
        or (_t10 != 72) { ls_print_str:"FAIL rd1", 8; fail = fail + 1; };
        ls_bit64 _t11 = ls_plat_load1:(b2 + 1);
        or (_t11 != 105) { ls_print_str:"FAIL rd2", 8; fail = fail + 1; };
        ls_bit64 _t12 = ls_plat_load1:(b2 + 2);
        or (_t12 != 10) { ls_print_str:"FAIL rd3", 8; fail = fail + 1; };
    };

    or (fail == 0) {
        ls_print_str:"PASS syscall/mmap/io/align", 26;
        return 0;
    };
    ls_print_str:"  failures=", 11;
    ls_print_int:fail;
    return 1;
}
