// tests/runtime/test_arena.ls
// 目的：ls_alloc / ls_arena_reset / ls_arena_cap / ls_arena_used / ls_realloc
//       行为对照（C 版 runtime/arena.s vs 连山版 src/runtime_ls/arena.ls）
// 用法：bash tests/runtime/run_diff.sh arena
// 期望：两侧输出逐字节一致（退出码 0）
//
// ⚠️ 这里只写 rt_ar_* 一份声明：
//   C 侧：run_diff.sh 用 sed 把 rt_ar_* 改写成 ls_*（.s 版实现）
//   LS 侧：连山版 runtime_arena.o 用 rt_ar_* 原名进链接空间
//   两种声明都写会触发 sema「返回类型歧义」。

module main;

extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

extern ls_bit64 rt_ar_alloc(ls_bit64 n);
extern ls_bit64 rt_ar_reset();
extern ls_bit64 rt_ar_cap();
extern ls_bit64 rt_ar_used();
extern ls_bit64 rt_ar_realloc(ls_bit64 p, ls_bit64 n);

ls_bit64 loadw(ls_bit64 addr){
    ls_bit64 *pp[] = addr;
    return pp[0];
}

ls_bit64 nz(ls_bit64 p){
    or (p != 0) { return 1; };
    return 0;
}

ls_bit64 sum_n(ls_bit64 p, ls_bit64 n){
    ls_bit64 i = 0;
    ls_bit64 acc = 0;
    loop (; i < n ; ; ;) {
        acc = acc + loadw(p + i);
        i = i + 8;
    };
    return acc;
}

ls_bit64 main(){
    // 容量 / 初始状态（init 之前）
    ls_print_int(rt_ar_cap());
    ls_print_int(rt_ar_used());
    ls_print_ln();

    ls_arena_init(4096);
    ls_print_int(rt_ar_cap());
    ls_print_int(rt_ar_used());
    ls_print_ln();

    // alloc 连续三块，检查相对偏移
    ls_bit64 p1 = rt_ar_alloc(16);
    ls_bit64 p2 = rt_ar_alloc(24);
    ls_bit64 p3 = rt_ar_alloc(1);
    ls_print_int(nz(p1));
    ls_print_int(p2 - p1);
    ls_print_int(p3 - p1);
    ls_print_int(rt_ar_used());
    ls_print_ln();

    // 分配后必须清零
    ls_print_int(sum_n(p2, 24));
    ls_print_ln();

    // 写点数据再 reset
    ls_memcpy(p2, "hello", 6);
    ls_print_int(sum_n(p2, 8));
    ls_print_ln();
    rt_ar_reset();
    ls_print_int(rt_ar_used());
    ls_print_ln();

    // realloc：旧块内容前 min(old,new) 字节应保留
    rt_ar_reset();
    ls_bit64 a = rt_ar_alloc(16);
    ls_memcpy(a, "0123456789abcdef", 16);
    ls_bit64 b = rt_ar_realloc(a, 16);
    ls_print_int(nz(b));
    ls_print_int(sum_n(b, 16));
    ls_print_int(rt_ar_used());
    ls_print_ln();

    // realloc(0, n) → 新块
    ls_bit64 c = rt_ar_realloc(0, 8);
    ls_print_int(nz(c));
    ls_print_int(sum_n(c, 8));
    ls_print_ln();

    // 容量耗尽 → alloc 返回 0
    ls_bit64 big = rt_ar_alloc(100000);
    ls_print_int(big);
    ls_print_ln();

    // 正好用满容量 → 成功
    rt_ar_reset();
    ls_bit64 full = rt_ar_alloc(4096);
    ls_print_int(nz(full));
    ls_print_int(rt_ar_used());
    ls_print_ln();
    ls_print_int(rt_ar_alloc(1));
    ls_print_ln();
    return 0;
}
