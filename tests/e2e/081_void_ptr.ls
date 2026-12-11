// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/081_void_ptr.ls
// 测试：ls_mem* 指针
// 期望退出码：42

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

bitGroup Box {
    ls_bit64 val;
}

ls_bit64 get_val(ls_mem *p)
{
    or (p == 0) { return 0; };
    Box *bp = p;
    return bp.val;
}

ls_bit64 main(){
    Box b;
    b.val = 42;
    ls_mem *mp = &b;
    return get_val(mp);
}