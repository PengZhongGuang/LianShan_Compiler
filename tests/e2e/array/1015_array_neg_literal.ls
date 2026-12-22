// 测试：数组声明的类型与写入类型不匹配（A-15，2026-11-28 定）
// 期望编译失败
//
// 负数/小数是有符号的，写进无符号数组元素必须先强转。
//   arr[1] = -1;        ← 本用例：报错
//   arr[1] = (ls_bit8)-1;  ← 合法（见 array/035_array.ls 类用例）

module main;

ls_bit64 main:(){
    ls_bit64 arr[5];
    arr[1] = -1;
    return (ls_bit64)arr[1];
}
