// 回归：指针形参下标必须取「值」，不能取「地址」
// 缺陷（2026-12-02）：parse_func_colon 里新语法形参误置 n_ptr_dims = 星号层数，
//   导致 `ls_bit64 *p` 形参被 ir_builder 当成二维数组（n_dims=t_ptr+1=2），
//   指针下标 p[i] 走「部分下标」分支返回行地址而非 LOAD 元素值。
//   修复：n_ptr_dims 恒为 0（新语法 '*' 记在 ptr_depth，不产生数组维度）。
// 期望退出码：42
module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)s;
extern ls_mem * ls_alloc:(ls_bit64)s;

// 函数内对「指针形参」做下标取值：必须是元素值
ls_bit64 via_param:(ls_bit64*)p{
    return p[1];
}

// 指针形参写 + 读回，确认按值存取
ls_bit64 write_read:(ls_bit64*)p{
    p[2] = 88;
    return p[2];
}

ls_bit64 main:(){
    ls_arena_init:1048576;

    ls_bit64 *a = ls_alloc:64;
    a[0] = 7;
    a[1] = 8;
    a[2] = 99;

    // 局部指针下标正确（一直是好的）
    ls_bit64 local = a[1];

    // 指针形参下标必须等于元素值（旧 bug 这里返回地址）
    ls_bit64 param = via_param:a;

    // 指针形参写读往返
    ls_bit64 wr = write_read:a;

    // 7 + 8 + 8 + 88 = 111 → 取模到一个可识别的退出码
    // 期望：local==8、param==8、wr==88
    or (local != 8) { return 1; };
    or (param != 8) { return 2; };
    or (wr != 88) { return 3; };

    return 42;
}
