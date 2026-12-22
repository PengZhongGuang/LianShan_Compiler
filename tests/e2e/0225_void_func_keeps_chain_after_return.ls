// tests/e2e/0225_void_func_keeps_chain_after_return.ls
// 目的：有原型的函数内 or 链 + 链后 return 不丢代码（§2.8 / §7.4）
//   f(0)=100, f(1)=200, f(5)=6 → 306
//   注：进程退出码上限 255，306 & 0xFF = 50，这里直接比 50
// 期望退出码：50

module main;

ls_bit64 f:(ls_bit64)x;
open ls_bit64 f:(ls_bit64)x {
    or (x == 0) { return 100; };
    or (x == 1) { return 200; };
    return x + 1;
}

ls_bit64 main:(){
    return (f:0) + (f:1) + f:5;
}
