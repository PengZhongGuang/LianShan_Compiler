// tests/e2e/0224_void_main_empty_exit_zero.ls
// 目的：空 body 的 ls_void main() 退出码也必须为 0（§7.3）
// 期望退出码：0

module main;

ls_void main:(){
}
