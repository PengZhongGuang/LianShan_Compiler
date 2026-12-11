// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/ls_determ.ls
// 连山底层库 —— 确定性执行

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module ls_determ;

extern ls_mem *ls_alloc (ls_bit64 n);

open bitGroup LS_DetermRng {
    ls_bit64 state;
    ls_bit64 counter;
}

open bitGroup LS_DetermClock {
    ls_bit64 tick;
    ls_bit64 base;
}

open bitGroup LS_ExecTrace {
    ls_bit64 entries;
    ls_bit64 count;
    ls_bit64 cap;
}

open LS_DetermRng *ls_determ_rng_new(ls_bit64 seed){
    LS_DetermRng *r = ls_alloc(16);
    r.state = seed;
    r.counter = 0;
    return r;
}

/* 线性同余：state = state * a + c（用小的 a / c） */
open ls_bit64 ls_determ_rng_next(LS_DetermRng *r)
// [v3.1 已废弃 EnterMust] 原消息：rng cannot be NULL
{
    or (r == 0) { return 0; };
    r.state = r.state * 6364136223 + 1442695040;
    r.counter = r.counter + 1;
    return r.state;
}

open LS_DetermClock *ls_determ_clock_new(ls_bit64 base){
    LS_DetermClock *c = ls_alloc(16);
    c.tick = 0;
    c.base = base;
    return c;
}

open ls_bit64 ls_determ_clock_tick(LS_DetermClock *c)
// [v3.1 已废弃 EnterMust] 原消息：clock cannot be NULL
{
    or (c == 0) { return 0; };
    c.tick = c.tick + 1;
    return c.tick;
}

open ls_bit64 ls_determ_clock_now(LS_DetermClock *c)
// [v3.1 已废弃 EnterMust] 原消息：clock cannot be NULL
{
    or (c == 0) { return 0; };
    return c.tick;
}