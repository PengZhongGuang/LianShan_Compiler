// L3a: grow_arr_p 扩容语义（PERSISTENT）
// 路径1: old=0 起步 grow_arr_p(0,0,24) → 全清零
// 路径2: 写入后再扩 24→48，旧保留新清零
// 期望输出：0 0 0 / 111 222 333 0 0 0
module main;
import util_alloc_p;
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
extern ls_bit64 ls_arena_init(ls_bit64 size);
ls_bit64 main(){
    ls_arena_init(1048576);
    // 路径1: 从 0 扩到 24，新区域全清零
    ls_mem *b1 = grow_arr_p(0, 0, 24);
    ls_bit64 b1v = b1;
    ls_bit64 *q1[] = b1v;
    ls_print_int(q1[0]); ls_print_ln();
    ls_print_int(q1[1]); ls_print_ln();
    ls_print_int(q1[2]); ls_print_ln();
    // 写 111 222 333
    q1[0] = 111; q1[1] = 222; q1[2] = 333;
    // 路径2: 扩 24→48
    ls_bit64 *op[] = b1v;
    ls_mem *b2 = grow_arr_p(op, 24, 48);
    ls_bit64 b2v = b2;
    ls_bit64 *q2[] = b2v;
    ls_print_int(q2[0]); ls_print_ln();
    ls_print_int(q2[1]); ls_print_ln();
    ls_print_int(q2[2]); ls_print_ln();
    ls_print_int(q2[3]); ls_print_ln();
    ls_print_int(q2[4]); ls_print_ln();
    ls_print_int(q2[5]); ls_print_ln();
    return 0;
}
