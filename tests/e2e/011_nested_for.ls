// 测试：嵌套 for
// 期望退出码：9

module main;

ls_bit64 main:(){
    ls_bit64 total = 0;
    loop (ls_bit64 i = 0; i < 3; i = i + 1; ;) {
        loop (ls_bit64 j = 0; j < 3; j = j + 1; ;) {
            total = total + 1;
        };
    };
    return total;
}
