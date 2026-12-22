// 测试：for extra 为真，先执行一次（do-while）
// 期望退出码：10

module main;

ls_bit64 main:(){
    ls_bit64 i = 10;
    ls_bit64 sum = 0;
    loop (; i < 10; i = i + 1; 1;) {
        sum = sum + 10;   // 先执行一次，即使 cond 假
    };
    return sum;
}
