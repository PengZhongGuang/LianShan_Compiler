// tests/runtime/test_string2.ls
// 目的：strlen / strcmp / char_at 的极端输入（空串、长串、高位字符、跨字边界）
// 用法：bash tests/runtime/run_diff.sh string
// 期望：两侧输出逐字节一致

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_strlen(ls_bit64 s);
extern ls_bit64 ls_strcmp(ls_bit64 a, ls_bit64 b);
extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
extern ls_bit64 ls_strcpy(ls_bit64 dst, ls_bit64 src);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

ls_bit64 main(){
    ls_arena_init(65536);

    // 长度 0..20 全部过一遍
    ls_bit64 i = 0;
    loop (; i <= 20 ; ; ;) {
        ls_bit64 n = len_of(i);
        ls_print_int(ls_strlen(sbuf(i)));
        ls_print_ln();
        i = i + 1;
    };

    // 高位字符（>= 128）比较：单字节无符号语义
    ls_print_int(sgn(ls_char_at("\xff", 0)));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("\xff", "a")));
    ls_print_ln();

    // 跨字边界处的 \0
    ls_bit64 p = ls_alloc(32);
    ls_strcpy(p, "0123456789abcdef");
    ls_strcpy(p + 8, "xyz");
    ls_print_int(ls_strlen(p));
    ls_print_int(ls_char_at(p, 11));
    ls_print_ln();

    // 前缀关系
    ls_print_int(sgn(ls_strcmp("abcdef", "abc")));
    ls_print_ln();
    ls_print_int(sgn(ls_strcmp("abc", "abcdef")));
    ls_print_ln();
    return 0;
}


// 造一个长度 n 的字符串（ASCII 'a'..'z' 循环），已清零
ls_bit64 sbuf(ls_bit64 len){
    ls_bit64 p = ls_alloc(32);
    ls_bit64 i = 0;
    loop (; i < len ; ; ;) {
        ls_putb(p, i, 97 + (i - (i / 26) * 26));
        i = i + 1;
    };
    return p;
}

ls_bit64 len_of(ls_bit64 n){
    return n;
}

ls_bit64 sgn(ls_bit64 x){
    or (x > 0) { return 1; };
    or (x < 0) { return -1; };
    return 0;
}

ls_bit64 ls_putb(ls_bit64 s, ls_bit64 i, ls_bit64 c){
    ls_bit64 *pp[] = s + i;
    ls_bit64 w = pp[0];
    ls_bit64 mask = 255 << 0;
    pp[0] = (w & (~mask)) | (c & 255);
    return 0;
}
