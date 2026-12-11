module main;
// ============================================================
// h1_compat/t02_struct_array.ls —— h1 兼容层：结构体数组下标
// ============================================================
// 目的：结构体数组成员的下标读写不被折叠成 0。
// 断言：member_array[i] 写到不同 i 位置后，逐个读回各自值。
// 覆盖：结构体内数组下标读/写、跨槽位（不连续 i）、循环填写。
// ============================================================
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

bitGroup Buf {
    ls_bit64 data[8];
    ls_bit64 tag;
}

ls_bit64 main(){
    Buf b;

    // --- 结构体内数组下标写 [0..3]，隔离不同的值 ---
    b.data[0] = 5000;
    b.data[1] = 5001;
    b.data[2] = 5002;
    b.data[3] = 5003;
    ls_print_int(b.data[0]); ls_print_ln();   // 5000
    ls_print_int(b.data[1]); ls_print_ln();   // 5001
    ls_print_int(b.data[2]); ls_print_ln();   // 5002
    ls_print_int(b.data[3]); ls_print_ln();   // 5003

    // --- 跨槽位：写 [0]/[5]/[7] ---
    b.data[0] = 60;
    b.data[5] = 65;
    b.data[7] = 67;
    ls_print_int(b.data[0]); ls_print_ln();   // 60
    ls_print_int(b.data[5]); ls_print_ln();   // 65
    ls_print_int(b.data[7]); ls_print_ln();   // 67

    // --- 循环填写：data[i] = i*100 + 7 ---
    ls_bit64 i = 0;
    loop (; i < 8 ; i = i + 1 ; ;) {
        b.data[i] = i * 100 + 7;
    };
    i = 0;
    loop (; i < 8 ; i = i + 1 ; ;) {
        ls_print_int(b.data[i]); ls_print_ln();   // 7 107 207 ... 707
    };

    // --- 结构体其它字段不受数组影响 ---
    b.tag = 424242;
    ls_print_int(b.tag); ls_print_ln();        // 424242
    ls_print_int(b.data[4]); ls_print_ln();    // 407（未被 tag 串改）

    return 0;
}
