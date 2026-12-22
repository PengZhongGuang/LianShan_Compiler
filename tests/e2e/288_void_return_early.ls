// 测试：ls_void 函数内裸 return; 早退
// 期望退出码：7

module main;

ls_bit64 g = 0;

ls_void add:(ls_bit64)x {
    or (x == 0) {
        return;
    };
    g = g + x;
    return;
}

ls_bit64 main:(){
    add:3;
    add:0;
    add:4;
    return g;
}
