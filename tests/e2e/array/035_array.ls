// 测试：数组
// 期望退出码：60

module main;

ls_bit64 main:(){
    ls_bit64 arr[3];
    arr[0] = 10;
    arr[1] = 20;
    arr[2] = 30;
    return arr[0] + arr[1] + arr[2];
}
