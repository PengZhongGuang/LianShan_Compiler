// fp_m1 — 指纹用例：import fp_shared，自身带一个 open 函数
module fp_m1;

import fp_shared;

open ls_bit64 fp_m1_val:(ls_bit64)x {
    ls_bit64 r;
    r = fp_shared_add:x;
    return r;
}
