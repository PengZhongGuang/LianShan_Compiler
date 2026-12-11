// /Users/zihua/Desktop/LianShan_self_bootstrap/tests/e2e/127_or_comprehensive.ls
// 测试：or 语法全面测试
// 期望退出码：0（全部场景通过）
//
// 每个 test_* 函数返回 0（通过）或非 0（失败码）。
// main 累计失败数，退出码 = 失败数。

//
// 语法说明：类似 Objective-C 的函数声明与实现，函数声明与实现没有 `+` 和 `-` 号，
//           返回类型没有 `()` 括号。函数调用没有 `[]`。
//
module main;

// ============================================================
// 场景 1：or(){}; 等价 if(){};（独立块）
// x = 1 时，3 个独立 or 块都命中，result = 3
// ============================================================
ls_bit64 test_or_block(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) { result = result + 1; };
    or (x == 1) { result = result + 1; };
    or (x == 1) { result = result + 1; };
    or (result == 3) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 2：or(){}or(){}; 等价 switch（链，命中即跳出）
// x = 2 时，只有 or(x == 2) 命中，result = 2（不累加 or(x==3)）
// ============================================================
ls_bit64 test_or_chain(){
    ls_bit64 x = 2;
    ls_bit64 result = 0;
    or (x == 1) { result = 1; }
    or (x == 2) { result = 2; }
    or (x == 3) { result = 3; };
    or (result == 2) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 3：or 链命中即跳出（switch 语义）
// 多个条件都真时，只执行第一个命中的
// ============================================================
ls_bit64 test_or_chain_first_match(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) { result = result + 1; }
    or (x == 1) { result = result + 10; }
    or (x == 1) { result = result + 100; };
    // 只有第一个命中，result = 1
    or (result == 1) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 4：or 链无命中，不执行任何块
// ============================================================
ls_bit64 test_or_chain_no_match(){
    ls_bit64 x = 99;
    ls_bit64 result = 0;
    or (x == 1) { result = 1; }
    or (x == 2) { result = 2; }
    or (x == 3) { result = 3; };
    or (result == 0) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 5：多条件合并 or(a || b || c)
// x = 5 时，or(x==1 || x==5 || x==9) 命中
// ============================================================
ls_bit64 test_or_multi_cond(){
    ls_bit64 x = 5;
    ls_bit64 result = 0;
    or (x == 1 || x == 5 || x == 9) { result = 5; };
    or (result == 5) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 6：loopStop 在 or 里跳出 for
// i=5 时 or(i==5) 命中，loopStop 跳出 for，x = 5
// ============================================================
ls_bit64 test_break_in_or_for(){
    ls_bit64 x = 0;
    loop (ls_bit64 i = 0; i < 10; i = i + 1; ;) {
        x = x + 1;
        or (i == 5) {
            loopStop;
        };
    };
    or (x == 6) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 7：loopStop 只跳最内层 for（嵌套 for）
// 外层 i=0，内层 j=0..2，j=1 时 loopStop 只跳内层，外层继续
// ============================================================
ls_bit64 test_break_nested_for(){
    ls_bit64 count = 0;
    loop (ls_bit64 i = 0; i < 2; i = i + 1; ;) {
        loop (ls_bit64 j = 0; j < 3; j = j + 1; ;) {
            count = count + 1;
            or (j == 1) {
                loopStop;
            };
        };
    };
    // 外层 2 次，内层每次执行 j=0, j=1（loopStop），共 2 次，count = 4
    or (count == 4) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 8：orNext 语义（当前 or 命中时不跳出，继续下一个）
// x = 0，所有条件真
// or(x<1) 命中 orNext → 继续
// or(x<2) 命中 → 跳出整链
// result = 2
// ============================================================
ls_bit64 test_orNext(){
    ls_bit64 x = 0;
    ls_bit64 result = 0;
    or (x < 1) {
        result = result + 1;
        orNext;
    }
    or (x < 2) {
        result = result + 1;
    }
    or (x < 3) {
        result = result + 1;
    }
    or (x < 4) {
        result = result + 1;
    };
    // 期望 2
    or (result == 2) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 9：多个 orNext
// or(x<1) 命中 orNext → 继续
// or(x<2) 命中 orNext → 继续
// or(x<3) 命中 → 跳出
// result = 3
// ============================================================
ls_bit64 test_orNext_multi(){
    ls_bit64 x = 0;
    ls_bit64 result = 0;
    or (x < 1) {
        result = result + 1;
        orNext;
    }
    or (x < 2) {
        result = result + 1;
        orNext;
    }
    or (x < 3) {
        result = result + 1;
    }
    or (x < 4) {
        result = result + 1;
    };
    or (result == 3) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 10：return 在 or 里跳出函数
// x = 2，or(x==1) 不命中，or(x==2) 命中 return 2
// ============================================================
ls_bit64 test_return_in_or:(ls_bit64)x{
    or (x == 1) { return 1; }
    or (x == 2) { return 2; }
    or (x == 3) { return 3; };
    return 0;
}

ls_bit64 test_return(){
    or ((test_return_in_or:2) == 2) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 11：or 嵌套 or
// 外层 or(a) 命中后执行内层 or 链
// ============================================================
ls_bit64 test_or_nested(){
    ls_bit64 a = 1;
    ls_bit64 b = 2;
    ls_bit64 result = 0;
    or (a == 1) {
        or (b == 1) { result = 10; }
        or (b == 2) { result = 20; }
        or (b == 3) { result = 30; };
    };
    // 内层 b==2 命中，result = 20
    or (result == 20) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 12：嵌套 or 各自管跳出
// 内层 orNext 不影响外层
// ============================================================
ls_bit64 test_or_nested_stop(){
    ls_bit64 a = 1;
    ls_bit64 b = 1;
    ls_bit64 result = 0;
    or (a == 1) {
        or (b == 1) { result = result + 1; orNext; }
        or (b == 1) { result = result + 10; };
        result = result + 100;
    };
    // 内层 or(b==1) 第一次命中 orNext → 继续
    // 内层 or(b==1) 第二次命中 → 跳出内层链
    // result = 1 + 10 + 100 = 111
    or (result == 111) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 13：or 里赋值 + 后续语句
// 命中后跳出整链，不执行后续 or
// ============================================================
ls_bit64 test_or_chain_break(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) {
        result = 100;
    }
    or (x == 2) {
        result = 200;
    };
    or (result == 100) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 14：or 链 + += 复合赋值
// ============================================================
ls_bit64 test_or_compound_assign(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) { result += 1; }
    or (x == 2) { result += 10; }
    or (x == 3) { result += 100; };
    // x==1 命中，result = 1
    or (result == 1) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 15：or 链 + 多条件 + 复合赋值
// ============================================================
ls_bit64 test_or_multi_compound(){
    ls_bit64 x = 3;
    ls_bit64 result = 0;
    or (x == 1 || x == 2) { result += 1; }
    or (x == 3 || x == 4) { result += 10; }
    or (x == 5) { result += 100; };
    // x==3 命中，result = 10
    or (result == 10) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 16：or 链里 loopStop 在 for 里，or 外无 for 报错（规则 12）
// 这个场景是编译期检查，不能在运行时测，跳过
// ============================================================

// ============================================================
// 场景 17：or 独立块 + 链混合
// ============================================================
ls_bit64 test_or_mixed(){
    ls_bit64 x = 1;
    ls_bit64 result = 0;
    or (x == 1) { result = result + 1; };        // 独立块，result = 1
    or (x == 1) { result = result + 10; };       // 独立块，result = 11
    or (x == 2) { result = result + 100; }       // 链开始
    or (x == 1) { result = result + 1000; }
    or (x == 3) { result = result + 10000; };    // 链结束
    // 前两个独立块：result = 11
    // 链：or(x==2) 不命中，or(x==1) 命中，result = 11 + 1000 = 1011
    or (result == 1011) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 18：or 链无任何命中 + 复合赋值
// ============================================================
ls_bit64 test_or_no_match_compound(){
    ls_bit64 x = 99;
    ls_bit64 result = 0;
    or (x == 1) { result += 1; }
    or (x == 2) { result += 10; }
    or (x == 3) { result += 100; };
    or (result == 0) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 19：or + 函数调用
// ============================================================
ls_bit64 identity:(ls_bit64)x{
    return x;
}

ls_bit64 test_or_call(){
    ls_bit64 result = 0;
    or ((identity:1) == 1) { result = 1; }
    or ((identity:2) == 2) { result = 2; }
    or ((identity:3) == 3) { result = 3; };
    or (result == 1) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// 场景 20：or 链 + 逻辑运算
// ============================================================
ls_bit64 test_or_logic(){
    ls_bit64 a = 1;
    ls_bit64 b = 0;
    ls_bit64 result = 0;
    or (a == 1 && b == 0) { result = 1; }
    or (a == 1 && b == 1) { result = 2; }
    or (a == 0) { result = 3; };
    or (result == 1) {
        return 0;
    } or (1) {
        return 1;
    };
}

// ============================================================
// main：逐个跑，累计失败数
// ============================================================
ls_bit64 main(){
    ls_bit64 fails = 0;
    fails = fails + test_or_block();
    fails = fails + test_or_chain();
    fails = fails + test_or_chain_first_match();
    fails = fails + test_or_chain_no_match();
    fails = fails + test_or_multi_cond();
    fails = fails + test_break_in_or_for();
    fails = fails + test_break_nested_for();
    fails = fails + test_orNext();
    fails = fails + test_orNext_multi();
    fails = fails + test_return();
    fails = fails + test_or_nested();
    fails = fails + test_or_nested_stop();
    fails = fails + test_or_chain_break();
    fails = fails + test_or_compound_assign();
    fails = fails + test_or_multi_compound();
    fails = fails + test_or_mixed();
    fails = fails + test_or_no_match_compound();
    fails = fails + test_or_call();
    fails = fails + test_or_logic();
    return fails;
}