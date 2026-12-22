// 测试：柔性数组 header —— sizeByte(柔性数组) 走运行期读 header
// 期望退出码：24（3 个 ls_bit64 元素 * 8 = 24 字节）
//
// 覆盖：手工用 ls_array_alloc 建带 header 数组，赋值给柔性数组变量 a[]，
//       sizeByte(a) 应等于 header 里记录的 total_bytes。
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 * ls_array_alloc:(ls_bit64)nbytes;
extern ls_bit64 ls_array_set_len:(ls_bit64*)p,(ls_bit64)len;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 a[];
	// 3 个元素，24 字节数据区
	a = ls_array_alloc:24;
	a[0] = 10;
	a[1] = 20;
	a[2] = 30;
	ls_bit64 n = sizeByte(a);   // 运行期读 header：应得 24
	return n;
}
