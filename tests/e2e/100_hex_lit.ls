// 测试：十六进制字面量
// 期望退出码：42

module main;

ls_bit64 main:(){
    ls_bit64 a = 0x2A;       /* 42 */
    ls_bit64 b = 0X2a;       /* 42 */
    or (a == b) {
        return a;
    } or (1) {
        return 0;
    };
}