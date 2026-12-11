// 期望编译失败：error
// EXPECT_LINE:8
module t;
ls_bit64 main(){
  ls_bit64 a = 1;
  ls_bit64 b = 2;
  ls_bit64 c = a + b;
  ls_bit64 d = ;
  return c;
}
