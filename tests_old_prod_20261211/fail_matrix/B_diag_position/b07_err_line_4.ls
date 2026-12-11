// 期望编译失败：error
// EXPECT_LINE:5
module t;
ls_bit64 main(){
  ls_bit64 x = 1 */ 2;
}
