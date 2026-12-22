// fp_m2 — 指纹用例：与 fp_m1 同源（同 import fp_shared）
module fp_m2;

import fp_shared;

open ls_bit64 fp_m2_val:(ls_bit64)x {
    ls_bit64 r;
    r = fp_shared_add:x;
    return r;
}
