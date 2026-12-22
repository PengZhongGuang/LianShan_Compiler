// src/main_ls/util_alloc_p.ls
//
// A-6 第二刀-②：PERSISTENT 层分配工具抽出
//
// 【模块边界】
//   grow_arr_p —— 只在 PERSISTENT 层（ls_alloc_p）用的数组扩容。
//   不依赖任何结构体；old 按 ls_bit64 *（指针）传入，与 grow_arr_s 签名不同。
//
// 【已知约定】
//   被 import 模块的 extern 是模块私有的 → 自带 extern。
//   extern 返回类型原样搬（ls_mem *），不改写。
//
// 【★ 生命周期铁律】
//   PERSISTENT 层（AST/SymTab/IR/Loader）的数组扩容必须走 grow_arr_p。
//   若误用 grow_arr_s（TRANSIENT/ls_alloc）会悄悄掉到 TRANSIENT 层，
//   生命周期错乱（实测：type_name_ptrs 扩容后成 0，tns_add 写 0x1 段错误）。

module util_alloc_p;

extern ls_mem *ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_memcpy:(ls_bit64)dst,src:(ls_bit64)src,n:(ls_bit64)n;
extern ls_bit64 ls_memset:(ls_bit64)dst,val:(ls_bit64)val,n:(ls_bit64)n;

// 把数组从 old_bytes 扩到 new_bytes（PERSISTENT 层）；旧数据拷贝，新增区域清零
open ls_mem *grow_arr_p:(ls_bit64 *)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_bit64 ov = old;
    ls_mem *np = ls_alloc:new_bytes;
    ls_bit64 npv = np;
    or (ov != 0 && old_bytes > 0) {
        ls_memcpy:npv,src:ov,n:old_bytes;
    };
    or (new_bytes > old_bytes) {
        ls_memset:(npv + old_bytes),val:0,n:(new_bytes - old_bytes);
    };
    return np;
}
