// tests/e2e/001_return.ls
// 目的：验证 _start → main → exit 流程
// 期望退出码：42

module main;

ls_bit64 main:(){
    return 42;
}