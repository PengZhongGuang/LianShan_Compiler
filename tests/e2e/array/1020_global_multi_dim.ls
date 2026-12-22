// 测试：全局多维数组下标访问（§8.5 全局多维 BUG 回归）
// 期望退出码：42
//
// 覆盖：全局 g[2][3]，最后一维下标 2 == 第一维长度 2（曾经被误判越界 abort）
//       全局三维 g2[2][3][4]，最后一维下标 3 > 第一维长度 2
module main;

extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 g[2][3];
ls_bit64 g2[2][3][4];

ls_bit64 main:(){
	ls_bit64 _ar = ls_arena_init:1048576;
	g[1][2] = 40;
	g2[1][2][3] = 2;
	return g[1][2] + g2[1][2][3];
}
