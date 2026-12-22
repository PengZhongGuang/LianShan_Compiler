// tests/e2e/pointer/probe_double_ptr_member.ls
// 目的：复现 docs/指针能力_连山vsC对照表.md §7.1
// 期望退出码：10（2026-11-28 复核：ppp.x 仍静默无操作，BUG 未修）
//   T **ppp 用 ppp.x 访问成员 —— 连山不报错也不生效（静默无操作）
// C：ppp->x 是 Pt*，需 (*ppp)->x 才合法；写成 ppp->x 会编译报错
// 现状：编译通过、运行 rc=10（ppp.x 被静默忽略）→ 一过就说明 BUG 还在
// 修好后本行改为 10→99（ppp.x 生效）或改成编译报错用例
module main;

extern ls_void ls_print_int:(ls_bit64)x;

bitGroup Pt { ls_bit64 x; ls_bit64 y; }

ls_bit64 main:() {
    Pt p;
    p.x = 3;
    p.y = 4;
    Pt *pp = &p;
    Pt **ppp = &*pp;   // 第二铁律：&pp 会造出两个指针指向同一地址
    pp.x = 10;      // 合法：一层指针 → p.x = 10
    ppp.x = 99;     // 目前静默无操作
    ls_print_int:p.x;
    return p.x;     // 期望 10；若 ppp.x 生效则为 99
}
