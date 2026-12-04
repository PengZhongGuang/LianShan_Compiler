// 期望编译失败：error
module t;
ls_bit64 main(){ ls_bit64 q = 1; ls_bit64 q = 2; return q; }
