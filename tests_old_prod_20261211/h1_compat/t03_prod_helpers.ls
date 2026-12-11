module main;
// ============================================================
// h1_compat/t03_prod_helpers.ls —— 生产版 ast_load_at/ast_store_at 同形实现
// ============================================================
// 目的：与 src/main.ls 里 ast_load_at/ast_store_at 完全同形的实现
//   （b[k] / b[0] 解引用），验证下标 k 在各位置指向各自单元而非第 0 项。
// 注意：ast_load_at 是 `*b[]=base; return b[k];`（保留下标表达式），
//        这正是「h1 折叠时最易出错」的写法，必须锁住。
// 取值设计：> 255 的值（如 1000/2000/3000）杜绝退出码截断造成的假通过。
// ============================================================
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();

// 与 src/main.ls:1421 同形
ls_bit64 ast_load_at(ls_bit64 base, ls_bit64 k){
    ls_bit64 *b[] = base;
    return b[k];
}
// 与 src/main.ls:1537 同形
ls_bit64 ast_store_at(ls_bit64 base, ls_bit64 k, ls_bit64 v){
    ls_bit64 *b[] = base;
    b[k] = v;
    return 0;
}

ls_bit64 main(){
    ls_bit64 a[12];

    // 写三处互异的大值
    ast_store_at(&a, 0, 1000);
    ast_store_at(&a, 4, 4000);
    ast_store_at(&a, 11, 11000);

    // 读回：若发生折叠（全部读第 0 项），后两项会变成 1000
    ls_print_int(ast_load_at(&a, 0));  ls_print_ln();  // 1000
    ls_print_int(ast_load_at(&a, 4));  ls_print_ln();  // 4000
    ls_print_int(ast_load_at(&a, 11)); ls_print_ln();  // 11000

    // 全填 + 求和校验（顺序和 = 0+1+...+11 = 66），再放大防截断
    ls_bit64 i = 0;
    loop (; i < 12 ; i = i + 1 ; ;) {
        ast_store_at(&a, i, i);
    };
    ls_bit64 sum = 0;
    i = 0;
    loop (; i < 12 ; i = i + 1 ; ;) {
        sum = sum + ast_load_at(&a, i);
    };
    ls_print_int(sum); ls_print_ln();  // 66

    return 0;
}
