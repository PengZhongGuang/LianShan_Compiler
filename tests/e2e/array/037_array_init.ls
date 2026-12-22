// 测试：数组默认初始化为 0
// 期望退出码：0

module main;

ls_bit64 main:(){
    ls_bit64 arr[5];
    return arr[0] + arr[4];
}
