// 期望编译失败：error
// EXPECT_LINE:7
module t;
ls_bit64 main(){
  ls_bit64 a = 1;
  ls_bit64 b = 2;
  return a + ;
}
