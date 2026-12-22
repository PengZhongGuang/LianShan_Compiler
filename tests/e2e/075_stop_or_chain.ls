// 测试：or 链 + orNext（只停 or 链，for 继续）
// 期望退出码：6

module main;

ls_bit64 main:(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 9; i = i + 1; ;) {
        sum = sum + 1;
        or (i == 5) {
            or (i == 5) {
                or (i == 5) {
                    loopStop;
                };
            };
        };
    };
    return sum;
}