// 期望编译失败：error
// EXPECT_LINE:none  (已知缺陷：编译器对角操作数报错不带行号)
module t;
ls_bit64 main(){
  return 1 + * 2;
}
