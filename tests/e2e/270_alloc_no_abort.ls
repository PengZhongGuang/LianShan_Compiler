// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/270_alloc_no_abort.ls
// 阶段 0 验收：v2.0 起 ls_alloc 失败直接 abort，正常路径永远返回非 0
// 期望退出码: 0
//
// 覆盖三种分配：小（走已有 chunk）/ 中（触发扩容）/ 大（单次巨块）
// 以及 TRANSIENT 临时缓冲（ls_ar_alloc_t，v2.0 新增跳板）

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_mem *ls_ar_alloc_t(ls_bit64 n);

ls_bit64 main(){
    ls_mem *p = ls_alloc(64);
    or (p == 0) { return 1; };      // 不应触发

    ls_mem *q = ls_alloc(33554432);  // 32MB：必然触发一次扩容
    or (q == 0) { return 2; };

    ls_mem *t = ls_ar_alloc_t(128);  // TRANSIENT 临时缓冲
    or (t == 0) { return 3; };

    // 写入即验证可写（不清零语义下也是可写内存）
    ls_bit64 *wp[] = p;
    wp[0] = 2026;
    or (wp[0] != 2026) { return 4; };

    return 0;
}
