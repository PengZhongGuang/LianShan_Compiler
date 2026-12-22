// tests/protocol/49_colon_enum_param.ls
//
// 测试：新语法 `f:(类型)名` 的形参必须保留真实类型（2026-12-02 修复）
// 目的：regression —— parser.parse_func_colon 曾把形参类型硬编码成 ls_bit64，
//       导致枚举形参报「枚举数据类型不匹配」、结构体形参报「unknown struct 'ls_bit64'」
// 期望退出码：9
//
// 覆盖：
//   - 枚举形参 emit:(Kind)k
//   - 结构体形参 takePt:(Point)p
//   - 新语法调用点 emit:k, v:exp / takePt:q
module main;

open bitSort Kind { K_A = 0, K_B = 1 }

open bitGroup Point { ls_bit64 x; ls_bit64 y; }

open ls_bit64 emit:(Kind)k, v:(ls_bit64)v {
    ls_bit64 r = k;
    return r + v;
}

open ls_bit64 takePt:(Point)p {
    return p.x;
}

open ls_bit64 main:() {
    Point q;
    q.x = 3;
    q.y = 4;
    ls_bit64 a = emit:K_B,v:5;
    ls_bit64 b = takePt:q;
    return b + a;
}
