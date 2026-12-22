// tests/e2e/294_func_body_dup_name_err.ls
// 目的：函数体内命名必须唯一，无论多少层嵌套（2026-11-22 定，§4.5 收紧）
//       与形参重名 / 与其它局部变量重名，一律编译报错。
// 期望编译失败

module main;

ls_bit64 func:(ls_bit16)a {
    ls_bit64 b = 5;          /* 合法：本函数体内第一次出现 b */

    or (a > 0) {
        ls_bit64 a = 8;      /* 非法：与形参 a 重名 */
        ls_bit64 b = 5;      /* 非法：函数体内已有 b */
    };

    or (a > 1) {
        or (a > 2) {
            loop (ls_bit64 i = 0; i < 1; i = i + 1; ;) {
                ls_bit16 a = 1;   /* 非法：与形参 a 重名（三层嵌套也要抓） */
                ls_bit16 b = 2;   /* 非法：函数体内已有 b */
            };
        };
    };

    return b;
}

ls_bit64 main:() {
    return func:1;
}
