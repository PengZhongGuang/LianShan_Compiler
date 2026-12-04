// 期望编译失败：error
module t;
ls_void f(){ return 5; }
ls_bit64 main(){ f(); return 0; }
