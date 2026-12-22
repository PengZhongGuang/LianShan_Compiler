// 测试：LS_Hash 头文件
// 期望退出码：1

module main;

import ls_hash;

ls_bit64 main:(){
    ls_bit64 h1 = ls_hash_l1:"abc",3;
    ls_bit64 h2 = ls_hash_l2:"abc",3;

    or (h1 != 0) {
        or (h2 != 0) {
            return 1;
        } or (1) {
            return 2;
        };
    } or (1) {
        return 1;
    };
}