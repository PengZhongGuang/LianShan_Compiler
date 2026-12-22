// 测试：柔性数组重复申领报错（路A，定 2026-11-30）
// 期望编译失败
//
// 覆盖：ls_bit64 arr[]; arr = ls_alloc(24); arr = ls_alloc(48);
//       第二次 ls_alloc → 报「柔性数组 'arr' 已申领内存，不能再用 ls_alloc 重复申领」
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit64 * ls_alloc:(ls_bit64)size;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 arr[];
	arr = ls_alloc:24;
	arr = ls_alloc:48;
	return 0;
}
