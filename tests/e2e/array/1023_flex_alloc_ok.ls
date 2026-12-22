// 测试：柔性数组显式申领内存后正常读写
// 期望退出码：45
//
// 覆盖：ls_bit64 a[]; a = ls_alloc(80); 写 0..9 后求和 = 45
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_mem * ls_alloc:(ls_bit64)size;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 a[];
	a = ls_alloc:80;
	loop (ls_bit64 i = 0; i < 10; i++ ; 0;){
		a[i] = i;
	};
	ls_bit64 sum = 0;
	loop (ls_bit64 j = 0; j < 10; j++ ; 0;){
		sum = sum + a[j];
	};
	return sum;
}
