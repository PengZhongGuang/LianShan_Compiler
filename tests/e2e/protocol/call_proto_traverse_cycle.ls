module main;
// 防递归：穿透链在「带表达式」处停住，不继续往下穿
//   funA 内 return @funB(a)      → 显式 @，穿透
//   funB 内 return funC(a + 5)   → 传参带表达式 → 不穿透（自动补齐不生效）
//   所以只打印 funA#0 / funB#0，funC 不打印
//   结果：x=5 → funB 得 5+5=10 → funC(10) 返回 11
// 期望退出码：11
// 期望编译参数：--protocol-print
// 期望 stderr：[proto] funB#0 = 5
open ls_bit64 funC(ls_bit64 a) { return a + 1; }
open ls_bit64 funB(ls_bit64 a) { return funC(a + 5); }
open ls_bit64 funA(ls_bit64 a) { return @funB(a); }
ls_bit64 main() {
    ls_bit64 x = 5;
    ls_bit64 V = @funA(x);
    return V;
}
