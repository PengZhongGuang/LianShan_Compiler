// 测试：逻辑与 && 短路（a 为假，不执行 b）
// 期望退出码：0

module main;

ls_bit64 side_effect:(){
    return 1;
}

ls_bit64 main:(){
    ls_bit64 a = 0;
    ls_bit64 b = 1;
    or (a && b) {
        return 1;
    } or (1) {
        return 0;
    };
}
