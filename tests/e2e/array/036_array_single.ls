// 测试：单元素数组
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit64 a[1];
    a[0] = 42;
    return a[0];
}
