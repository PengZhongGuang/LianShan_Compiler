// tests/runtime/test_link_sanity.ls
// 目的：验证「.ls 模块编译成 .o 后，用连山版 runtime .o 替换 C 版链接」的通路
// 期望退出码：0

module main;

ls_bit64 rt_helper(ls_bit64 x){
    return x + 1;
}

ls_bit64 main(){
    return rt_helper(41) - 42;
}
