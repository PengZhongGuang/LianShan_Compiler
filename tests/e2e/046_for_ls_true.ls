// 测试：for extra 为 LS_TRUE
// 期望退出码：45

module main;

ls_bit64 main:(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 10; i = i + 1; LS_TRUE ;) {
        sum = sum + i;
    };
    return sum;
}
