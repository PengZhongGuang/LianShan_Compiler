// KNOWN_ISSUE 除零常量应编译期拦截(C版有,生产版漏) // 期望编译失败：error
module t;
ls_bit64 main(){ return 1 / 0; }
