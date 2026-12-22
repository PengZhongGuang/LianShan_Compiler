module main;
// 期望：编译失败
// 对照表 §4.22 / §4.23：窄标量（ls_bit8/16/32）接字符串字面量必须报错
// （旧行为静默取地址低 N 位垃圾值；对齐 C：char 装不下串 → 编译失败）
ls_bit8 gc = "hello";
ls_bit64 main() {
    ls_bit8 c = "A";
    ls_bit16 d = "A";
    ls_bit32 e = "hello";
    return 0;
}
