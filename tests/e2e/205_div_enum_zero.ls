// 期望编译失败
// ★ 2026-11-25（§1.3）：枚举成员值为 0 当除数 → 编译期报错
module t205_div_enum_zero;

bitSort ls_bit32 E { EZ = 0, EA = 1 };

ls_bit64 main:() {
    return 5 / EZ;
}
