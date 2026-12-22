// 测试：1.3a 形式 —— ls_bit64 a[] = ls_alloc(24) 是【定长数组】不是柔性数组
// 期望退出码：24
//
// 宽度有（ls_bit64=8），总字节有（24），步长=24/8=3。sizeByte(a) 应=24（编译期即知）。
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 * ls_alloc:(ls_bit64)size;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 a[] = ls_alloc:24;   // 定长：24字节 = 3 个 ls_bit64
	a[0] = 5;
	a[1] = 6;
	a[2] = 7;
	ls_bit64 sum = a[0] + a[1] + a[2];   // = 18
	ls_bit64 n = sizeByte(a);            // 应 = 24
	return sum + n - 18;                 // 18 + 24 - 18 = 24
}
