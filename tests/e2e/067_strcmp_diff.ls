// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/067_strcmp_diff.ls
// 测试：ls_plat_strcmp 不等
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_bit64 ls_plat_strcmp:(ls_bit8*)a,b:(ls_bit8*)b;

ls_bit64 main(){
    or ((ls_plat_strcmp:"abc",b:"abd") != 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
