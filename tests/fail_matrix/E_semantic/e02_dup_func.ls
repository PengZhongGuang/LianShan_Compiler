// 期望编译失败：重复定义
module t;
ls_bit64 g(){ return 1; }
ls_bit64 g(){ return 2; }
ls_bit64 main(){ return g(); }
