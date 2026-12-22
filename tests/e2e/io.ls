// 模块 io（供 import 测试使用，不是独立测试）
module io;

open ls_bit64 add:(ls_bit64)x,(ls_bit64)y{
    return x + y;
}

open ls_bit64 mul:(ls_bit64)x,(ls_bit64)y{
    return x * y;
}

open ls_bit32 helper:(){
    return 999;
}
