// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/078_struct_addr.ls
// 测试：结构体字段连续
// 期望退出码：1

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 main(){
    Point p;
    p.x = 100;
    p.y = 200;
    ls_bit64 q = p.x + p.y;
    or (q == 300) {
        return 1;
    } or (1) {
        return 0;
    };
}