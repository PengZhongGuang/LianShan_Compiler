// 测试：or 链有 loopStop，命中后跳过（for 语义）
// 期望退出码：6

module main;

ls_bit64 main:(){
    ls_bit64 x = 0;
    loop (ls_bit64 i = 0; i < 10; i = i + 1; ;) {
        x = x + 1;
        or (i == 5) {
            loopStop;
        };
    };
    return x;
}