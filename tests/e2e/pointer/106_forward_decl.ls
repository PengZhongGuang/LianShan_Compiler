// 测试：前向声明
// 期望退出码：42

module main;

bitGroup LS_Env;
bitGroup LS_Arena;

ls_bit64 main:(){
    /* 前向声明的结构体可以用作指针类型 */
    LS_Env *e = 0;
    LS_Arena *a = 0;

    or (e == 0) {
        or (a == 0) {
            return 42;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}