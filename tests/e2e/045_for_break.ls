// 测试：for 里 loopStop
// 期望退出码：10

module main;

ls_bit64 main:(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 100; i = i + 1; ;) {
        or (i >= 5) {
            loopStop;
        };
        sum = sum + i;
    };
    return sum;   // 0+1+2+3+4 = 10
}
