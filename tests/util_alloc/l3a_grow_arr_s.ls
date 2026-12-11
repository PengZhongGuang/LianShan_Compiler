// L3a: grow_arr_s 扩容语义——旧数据保留 + 新区域清零
// 期望输出：111 222 333 0 0 0
module main;
import util_alloc_t;
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
extern ls_bit64 ls_arena_init(ls_bit64 size);
ls_bit64 main(){
    ls_arena_init(1048576);
    // 初始 3 个: 111 222 333 (24 字节)
    ls_mem *blk = ls_alloc(24);
    ls_bit64 bv = blk;
    ls_bit64 *p[] = bv;
    p[0] = 111; p[1] = 222; p[2] = 333;
    // 扩到 6 个 (48 字节)
    ls_mem *nb = grow_arr_s(bv, 24, 48);
    ls_bit64 nv = nb;
    ls_bit64 *q[] = nv;
    // 打印 6 个：前3旧保留，后3新区域清零
    ls_print_int(q[0]); ls_print_ln();
    ls_print_int(q[1]); ls_print_ln();
    ls_print_int(q[2]); ls_print_ln();
    ls_print_int(q[3]); ls_print_ln();
    ls_print_int(q[4]); ls_print_ln();
    ls_print_int(q[5]); ls_print_ln();
    return 0;
}
