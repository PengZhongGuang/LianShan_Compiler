// 数据类型指针 · 指针作数组元素 T *arr[N]
module main;
ls_bit64 main(){
    ls_bit32 x = 7; ls_bit32 y = 8;
    ls_bit32 *t[2];
    t[0] = &x;
    t[1] = &y;
    return t[0][0] + t[1][0];  // 15
}
