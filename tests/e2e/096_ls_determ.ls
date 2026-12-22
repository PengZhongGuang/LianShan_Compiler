// 测试：LS_Determ 头文件
// 期望退出码：42

module main;

import ls_determ;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 main:(){
    ls_arena_init:1048576;

    /* RNG */
    LS_DetermRng *r = ls_determ_rng_new:1;
    ls_bit64 v1 = ls_determ_rng_next:r;
    ls_bit64 v2 = ls_determ_rng_next:r;

    /* 确定性：相同 seed，相同序列 */
    LS_DetermRng *r2 = ls_determ_rng_new:1;
    ls_bit64 w1 = ls_determ_rng_next:r2;
    ls_bit64 w2 = ls_determ_rng_next:r2;

    or (v1 != w1) {
        return 1;
    } or (1) {
        or (v2 != w2) {
            return 2;
        } or (1) {
            /* 时钟 */
            LS_DetermClock *c = ls_determ_clock_new:0;
            ls_determ_clock_tick:c;
            ls_determ_clock_tick:c;
            ls_bit64 t = ls_determ_clock_now:c;

            or (t == 2) {
                return 42;
            } or (1) {
                return 3;
            };
        };
    };
}