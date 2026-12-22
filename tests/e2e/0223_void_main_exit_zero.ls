// tests/e2e/0223_void_main_exit_zero.ls
// 目的：验证 ls_void main() 的进程退出码恒为 0（§7.3 / §2.9）
//   修复前 rax 是最后一条指令的残留值（空 body 得 16、a=3 得 3）
// 期望退出码：0

module main;

ls_void main:(){
    ls_bit64 a = 3;
    ls_bit64 b = 4;
    a = a + b;
    return;
}
