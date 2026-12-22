// 测试：柔性数组隐式申领（路A）—— 下标写自动申领，sizeByte 读 header
// 期望退出码：16
//
// 覆盖：ls_bit64 arr[]; arr[1] = 9; 未显式 ls_alloc，隐式申领 2 格（下标1 → 0,1）
//       = 16 字节；sizeByte(arr) 应=16。
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 arr[];
	arr[1] = 9;                  // 隐式申领：下标1 → 2 格 = 16 字节 + header
	ls_bit64 n = sizeByte(arr);  // 读 header：16
	return n;
}
