// src/main_ls/util_alloc_t.ls
//
// A-6 第二刀-①：TRANSIENT 层分配工具抽出
//
// 【模块边界】
//   grow_arr_s —— 只在 TRANSIENT 层（ls_alloc）用的数组扩容。
//   不依赖任何结构体，裸 ls_bit64 参数。
//
// 【已知约定】
//   被 import 模块的 extern 是模块私有的，不继承主文件 → 自带 extern。
//   extern 返回类型原样搬（ls_mem *），不改写。
//
// 【注意】PERSISTENT 层扩容是 grow_arr_p（util_alloc_p.ls），不要混用：
//   TRANSIENT 的块不能给 PERSISTENT 数据用，生命周期会错乱。

module util_alloc_t;

extern ls_mem *ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_memcpy:(ls_bit64)dst,src:(ls_bit64)src,n:(ls_bit64)n;
extern ls_bit64 ls_memset:(ls_bit64)dst,val:(ls_bit64)val,n:(ls_bit64)n;

// 把数组从 old_bytes 扩到 new_bytes（TRANSIENT 层）；旧数据拷贝，新增区域清零
open ls_mem *grow_arr_s:(ls_bit64)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_mem *np = ls_alloc:new_bytes;
    ls_bit64 npv = np;
    or (old != 0 && old_bytes > 0) {
        ls_memcpy:npv,src:old,n:old_bytes;
    };
    or (new_bytes > old_bytes) {
        ls_memset:(npv + old_bytes),val:0,n:(new_bytes - old_bytes);
    };
    return np;
}
