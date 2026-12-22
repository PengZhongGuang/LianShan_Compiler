// 测试：柔性数组隐式申领（路A，定 2026-11-30）
// 期望退出码：0
//
// 覆盖：ls_bit64 a[]; 未显式 ls_alloc，直接 a[i]=i 下标写 → **隐式申领**（链表式：确定一步加一步），
//       合法放行。旧语义「未申领就下标→报错」已作废（ 2026-11-30 改甲方案）。
//       ⚠️ 注意：循环里 a[i] 多次写，隐式申领只按首次下标定大小 —— 见任务备注，待完善增长逻辑。
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit16 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	ls_bit64 a[];
	loop (ls_bit64 i = 0; i < 10; i++ ; 0;){
		a[i] = i;
	};
	return 0;
}
