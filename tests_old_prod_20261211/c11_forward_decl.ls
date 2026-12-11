module main;
// 前向声明 + 定义（同一函数）→ 合法，不得报重名
// 期望退出码：2
ls_bit64 helper(ls_bit64 x);
ls_bit64 helper(ls_bit64 x) {
    return x + 1;
}
ls_bit64 main() { return helper(1); }
