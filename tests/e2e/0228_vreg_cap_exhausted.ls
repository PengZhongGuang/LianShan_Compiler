// tests/e2e/0228_vreg_cap_exhausted.ls
// 目的：函数规模正常时不误报（缺陷表 A/B/D 回归保护）
//   真正耗尽的分支靠 tests/e2e/run_tests.sh 外的 big4200 探针验证，
//   这里锁定「正常大函数仍能编译并返回正确值」。
// 期望退出码：0

module main;

ls_bit64 main:(){
    ls_bit64 a = 0;
    a = a + 1;
    a = a + 2;
    a = a + 3;
    return a - 6;
}
