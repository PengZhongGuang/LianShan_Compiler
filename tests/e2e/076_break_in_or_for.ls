// 测试：or 链 + loopStop（跳出 for）
// 期望退出码：3

module main;

ls_bit64 main:(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 100; i = i + 1; ;) {
        or (i == 3) {
            loopStop;
        };
        sum = sum + i;
    };
    return sum;
}