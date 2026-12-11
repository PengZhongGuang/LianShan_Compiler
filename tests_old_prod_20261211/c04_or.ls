// ============================================================
// c04_or.ls —— or 组合与使用
// ============================================================
// 覆盖：
//   1. 简单 or 单分支
//   2. or 链（多分支，命中不同位置）
//   3. or (1) 兜底（等于 else）
//   4. or 嵌套（or 里再 or）
//   5. or 与 loop 结合（循环内 or 提前返回）
//   6. or 条件为复合表达式（&& / ||）
//   7. or 无命中时继续执行后续语句
//   8. if / else 与 or 混用
// 期望退出码：78
//   逐项：11+22+33+0+11+99+2+1+0+30+7+8+8 = 232 → 232-154 = 78
// ============================================================

module main;

ls_bit64 pick(ls_bit64 x){
    or (x == 1) {
        return 11;
    }
    or (x == 2) {
        return 22;
    }
    or (x == 3) {
        return 33;
    };
    return 0;
}

ls_bit64 pick_else(ls_bit64 x){
    or (x == 1) {
        return 11;
    } or (1) {
        return 99;
    };
}

// or 嵌套
ls_bit64 nested(ls_bit64 a, ls_bit64 b){
    or (a > 10) {
        or (b > 10) {
            return 2;
        } or (1) {
            return 1;
        };
    } or (1) {
        return 0;
    };
}

// 循环内 or 提前返回
ls_bit64 find_first(ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ; ;) {
        or (i == 3) {
            return i * 10;
        };
    };
    return 0;
}

// 复合条件
ls_bit64 mixed(ls_bit64 a, ls_bit64 b){
    or (a > 5 && b < 5) {
        return 7;
    }
    or (a < 5 || b > 5) {
        return 8;
    };
    return 0;
}

ls_bit64 main(){
    ls_bit64 s = 0;
    s = s + pick(1);        // 11
    s = s + pick(2);        // 33
    s = s + pick(3);        // 66
    s = s + pick(9);        // 66
    s = s + pick_else(1);   // 77
    s = s + pick_else(5);   // 176
    s = s + nested(20, 20); // 178
    s = s + nested(20, 5);  // 179
    s = s + nested(5, 20);  // 179
    s = s + find_first(9);  // 209
    s = s + mixed(9, 1);    // 216
    s = s + mixed(1, 9);    // 224
    s = s + mixed(1, 1);    // 224

    // or 无命中继续
    or (s > 10000) {
        return 1;
    };
    s = s - 154;            // 78
    return s;
}
