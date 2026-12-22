// 测试：非 void 函数可能走到函数尾 → 报错停止编译（非 void 必须全路径 return）
// 期望编译失败

module main;

ls_bit64 f:(ls_bit64)x {
    or (x == 1) {
        return 1;
    };
}

ls_bit64 main:(){
    return f:1;
}
