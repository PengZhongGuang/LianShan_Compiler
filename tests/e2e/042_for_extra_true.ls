// 测试：for extra 为真（先执行后判断）
// 期望退出码：45

module main;

ls_bit64 main:(){
    ls_bit64 sum = 0;
    loop (ls_bit64 i = 0; i < 10; i = i + 1; 1;) {
        sum = sum + i;
    };
    return sum;
}
