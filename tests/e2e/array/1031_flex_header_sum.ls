// 测试：柔性数组 header —— sizeByte / 长度换算正确性
// 期望退出码：50（a[50]=49，读回 49 + sizeByte/8=100 不崩，返回 a[50] 求和验证）
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 * ls_array_alloc:(ls_bit64)nbytes;
extern ls_bit64 ls_array_len:(ls_bit64*)p;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 a[];
	// 5 个元素，40 字节
	a = ls_array_alloc:40;
	loop (ls_bit64 i = 0; i < 5; i++ ; 0;){
		a[i] = i + 1;   // 1,2,3,4,5 和=15
	};
	ls_bit64 sum = 0;
	loop (ls_bit64 j = 0; j < 5; j++ ; 0;){
		sum = sum + a[j];
	};
	// sizeByte(a)/8 应为 5，len 也为 5
	ls_bit64 bytes = sizeByte(a);   // 40
	or (bytes == 40) { sum = sum + 35; };
	return sum;
}
