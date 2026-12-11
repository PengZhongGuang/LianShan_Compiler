// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/072_strcat_cmp.ls
// 测试：拼接后比较（ls_strcat 追加到可写 dst + ls_plat_strcmp）
// 期望退出码：1
//
// 说明：ls_strcat(dst,src) 追加，dst 必须可写。ls_alloc 一块 buffer，写 "foo"，
//       追加 "bar"，与 "foobar" 比较应相等 → 返回 1。
//
module main;

extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit8 *ls_strcat:(ls_bit8*)dst,src:(ls_bit8*)src;
extern ls_bit64 ls_plat_strcmp:(ls_bit8*)a,b:(ls_bit8*)b;
extern ls_bit64 ls_plat_strcpy:(ls_bit8*)dst,src:(ls_bit8*)src;

ls_bit64 main(){
    ls_arena_init:8388608;
    ls_bit8 *buf = ls_alloc(64);
    ls_plat_strcpy:buf,src:"foo";
    ls_bit8 *p = ls_strcat:buf,src:"bar";
    or ((ls_plat_strcmp:p,b:"foobar") == 0) {
        return 1;
    } or (1) {
        return 0;
    };
}
