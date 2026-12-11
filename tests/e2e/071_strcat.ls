// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/071_strcat.ls
// 测试：字符串拼接（ls_strcat = 把 src 追加到 dst 末尾，返回 dst）
// 期望退出码：11
//
// 说明：lslib 的 ls_strcat(dst,src) 是"追加到 dst"，dst 必须可写。
//       这里 ls_alloc 一块 buffer，先写入 "hello"，再把 " world" 追加，测总长=11。
//
module main;

extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_bit8 *ls_strcat:(ls_bit8*)dst,src:(ls_bit8*)src;
extern ls_bit64 ls_strlen:(ls_bit8*)s;
extern ls_bit64 ls_plat_strcpy:(ls_bit8*)dst,src:(ls_bit8*)src;

ls_bit64 main(){
    ls_arena_init:8388608;
    ls_bit8 *buf = ls_alloc(64);
    ls_plat_strcpy:buf,src:"hello";
    ls_bit8 *p = ls_strcat:buf,src:" world";
    return ls_strlen:p;
}
