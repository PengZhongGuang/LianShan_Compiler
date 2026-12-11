// 显式强转 (ls_bit64)a：codegen_ls 的 build_expr 无 AST_CAST 分支
module main;
ls_bit64 main(){
    ls_bit1_bit11_bit52 a = 1.6666666;
    ls_bit64 ia = (ls_bit64)a;
    return ia;
}
