// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/126_struct_entity_null.ls
// 测试：结构体实体参数的自动 NULL 契约（规则 2）
// 期望退出码：7

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Point {
    ls_bit64 x;
    ls_bit64 y;
}

ls_bit64 sum_point:(Point)point{
    return point.x + point.y;
}

ls_bit64 main(){
    Point p;
    p.x = 3;
    p.y = 4;
    return sum_point:p;   /* 传结构体实体，地址非空 → 通过，但是消耗了很多时间，说明编译逻辑有问题，需要进一步排查 */
}