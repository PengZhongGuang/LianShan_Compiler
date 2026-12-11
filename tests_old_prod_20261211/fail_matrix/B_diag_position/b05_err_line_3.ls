// 期望编译失败：error
// EXPECT_LINE:4
module t;
ls_bit64 main(){ return 1 @ 2; }
