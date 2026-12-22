// ============================================================
// ast_def.ls —— AST / 语义 领域枚举的唯一定义中心
//   AstKind / AstOp / AstFlags / SymbolKind 全 open 导出，
//   供 parser、sema 等模块 import 引用。
//   TokenKind 属词法概念，保留在 lexer 模块。
// ============================================================
module ast_def;


// ============================================================
// AstFlags（AST 节点标志位；取 sema 11 项全集，parser 9 项为子集）
// ============================================================
open bitSort AstFlags {
    /* AST_TYPE */
    AST_FLAG_TYPE_PTR_DEPTH_MASK    = 15,       /* bit 0-3：指针层数掩码（0x0F） */
    AST_FLAG_TYPE_IS_CONST          = 16,       /* bit 4：const 修饰（1<<4） */

    /* AST_VAR_DECL */
    AST_FLAG_VAR_IS_CONST           = 1,        /* bit 0：const 修饰（1<<0） */
    AST_FLAG_VAR_IS_OPEN            = 8,        /* bit 3：open 导出（1<<3） */

    /* AST_FUNC_DECL */
    AST_FLAG_FUNC_IS_FORWARD        = 2,        /* bit 1：前向声明（1<<1） */
    AST_FLAG_FUNC_IS_EXTERN         = 4,        /* bit 2：extern（1<<2） */
    AST_FLAG_FUNC_IS_OPEN           = 8,        /* bit 3：open 导出（1<<3） */
    AST_FLAG_FUNC_IS_FALSE_FUNC     = 16,       /* bit 4：伪函数 FALSE_FUNC_*（1<<4，2026-12-14） */
    AST_FLAG_FUNC_IS_ASSEMBLER      = 32,       /* bit 5：后汇编伪函数 FALSE_FUNC_ASSEMBLER_*（1<<5，2026-12-14） */

    /* AST_STRUCT_DECL / AST_ENUM_DECL / AST_TYPEDEF_DECL 共用 */
    AST_FLAG_OPEN_IS_OPEN           = 1,        /* bit 0：open 导出（1<<0） */

    /* AST_STRUCT_DECL 额外 */
    AST_FLAG_STRUCT_IS_FORWARD      = 2,        /* bit 1：前向声明（1<<1） */

    /* AST_CALL_CONTRACT（v3.0） */
    AST_FLAG_CONTRACT_RUNTIME       = 1024,     /* bit 10：谓词折叠不了，需运行期守卫 */
    AST_FLAG_CONTRACT_HAS_EXPR      = 2048      /* bit 11：协议传参中有表达式（全无 → 打印+穿透） */
}


// ============================================================
// SymbolKind（与 C 版 src/sema/symbol.h 逐项对齐）
// ============================================================
open bitSort SymbolKind {
    SYM_NONE            = 0,    /* NONE：空 */
    SYM_VAR             = 1,    /* VAR：变量 */
    SYM_PARAM           = 2,    /* PARAM：参数 */
    SYM_FUNC            = 3,    /* FUNC：函数 */
    SYM_TYPE            = 4,    /* TYPE：类型 */
    SYM_CONST           = 5     /* CONST：常量 */
}


// ============================================================
// AstKind（与 C 版 src/parser/ast.h 逐项对齐）
// ============================================================
open bitSort AstKind {
    /* ===== 特殊 ===== */
    AST_NONE            = 0,    /* NONE */

    /* ===== 顶层 ===== */
    AST_MODULE          = 1,    /* MODULE */
    AST_IMPORT          = 2,    /* IMPORT */
    AST_FUNC_DECL       = 3,    /* FUNC */

    /* ===== 声明 ===== */
    AST_VAR_DECL        = 4,    /* VAR */
    AST_PARAM           = 5,    /* PARAM */

    /* ===== 语句 ===== */
    AST_BLOCK           = 6,    /* BLOCK */
    AST_RETURN          = 7,    /* RETURN */
    AST_IF              = 8,    /* IF */
    AST_FOR             = 9,    /* FOR */
    AST_OR_CHAIN        = 10,   /* OR_CHAIN */
    AST_OR_BRANCH       = 11,   /* OR_BRANCH */
    AST_ASSIGN          = 12,   /* ASSIGN */
    AST_EXPR_STMT       = 13,   /* EXPR_STMT */
    AST_BREAK           = 14,   /* BREAK */
    AST_STOP_OR         = 15,   /* STOP_OR */
    AST_STRUCT_DECL     = 16,   /* STRUCT */
    AST_ENUM_DECL       = 17,   /* ENUM_DECL */
    AST_TYPEDEF_DECL    = 18,   /* TYPEDEF_DECL */
    AST_MEMBER_ACCESS   = 19,   /* MEMBER */
    AST_ADDR            = 20,   /* ADDR */
    AST_DEREF           = 21,   /* DEREF */
    AST_ARRAY_SUBSCRIPT = 22,   /* SUBSCRIPT */

    /* ===== 表达式 ===== */
    AST_BINARY          = 23,   /* BINARY */
    AST_UNARY           = 24,   /* UNARY */
    AST_CALL            = 25,   /* CALL */
    AST_IDENT           = 26,   /* IDENT */
    AST_INT_LIT         = 27,   /* INT */
    AST_FLOAT_LIT       = 28,   /* FLOAT_LIT */

    /* ===== 类型 / 字符串 ===== */
    AST_TYPE            = 29,   /* TYPE */
    AST_STRING_LIT      = 30,   /* STRING */

    /* ===== 契约 ===== */
    AST_REQUIRES        = 31,   /* REQUIRES */
    AST_ENSURES         = 32,   /* ENSURES */

    AST_CAST            = 33,   /* CAST：显式强转 (T)x */
    AST_CALL_CONTRACT   = 34,   /* CALL_CONTRACT：@fun(cond) 调用点契约 */
    AST_RETURN_CONTRACT = 35,   /* RETURN_CONTRACT：return @(P); 返回契约 */
    AST_VAR_CONTRACT    = 36,   /* VAR_CONTRACT：T x = @(P)(E); 变量契约 */
    AST_SIZE_OF         = 37,   /* sizeof(T)：编译期常量，child1 = AST_TYPE */
    AST_INIT_LIST       = 38,   /* ★ 2026-12-16：初始化列表 {e0, e1, ...}（对齐 C 版 AST_INIT_LIST=38）
                                   child 表交替存 (index, elem)：index=0 顺序 / AST_INT_LIT [i] / AST_IDENT .field */
    AST_ENSURE_COND     = 40,   /* ★ 2026-12-02：伪节点，child1=cond，挂 ENSURE: 条件（child4/func） */
    /* ★ 2026-12-20（立项 FALSE_FUNC_ASSEMBLER_JSON结构体 §4.1 · 走 A 通用语法）：
     *   JSON 对象字面量 {"k": v, ...}；child 表交替存 (key_node, val_node)，
     *   key_node 为 AST_STRING_LIT（键名），val_node 为任意表达式 / 嵌套 AST_JSON_OBJ。 */
    AST_JSON_OBJ        = 41,
    AST_KIND_COUNT      = 42    /* 哨兵：AstKind 总数 */
}


// ============================================================
// AstOp（与 C 版 src/parser/ast.h 逐项对齐）
// ============================================================
open bitSort AstOp {
    AST_OP_NONE         = 0,    /* NONE */

    /* ===== 算术 ===== */
    AST_OP_ADD          = 1,    /* "+" */
    AST_OP_SUB          = 2,    /* "-" */
    AST_OP_MUL          = 3,    /* "*" */
    AST_OP_DIV          = 4,    /* "/" */
    AST_OP_MOD          = 5,    /* "%" */
    AST_OP_NEG          = 6,    /* "-"（一元负号） */

    /* ===== 位运算 ===== */
    AST_OP_AND          = 7,    /* "&" */
    AST_OP_OR           = 8,    /* "|" */
    AST_OP_XOR          = 9,    /* "^" */
    AST_OP_NOT          = 10,   /* "~" */
    AST_OP_SHL          = 11,   /* "<<" */
    AST_OP_SHR          = 12,   /* ">>" */

    /* ===== 逻辑 ===== */
    AST_OP_LAND         = 13,   /* "&&" */
    AST_OP_LOR          = 14,   /* "||" */
    AST_OP_LNOT         = 15,   /* "!" */

    /* ===== 比较 ===== */
    AST_OP_EQ           = 16,   /* "==" */
    AST_OP_NE           = 17,   /* "!=" */
    AST_OP_LT           = 18,   /* "<" */
    AST_OP_GT           = 19,   /* ">" */
    AST_OP_LE           = 20,   /* "<=" */
    AST_OP_GE           = 21,   /* ">=" */

    /* ===== 赋值 ===== */
    AST_OP_ASSIGN       = 22,   /* "=" */
    AST_OP_ADD_ASSIGN   = 23,   /* "+=" */
    AST_OP_SUB_ASSIGN   = 24,   /* "-=" */
    AST_OP_MUL_ASSIGN   = 25,   /* "*=" */
    AST_OP_DIV_ASSIGN   = 26,   /* "/=" */
    AST_OP_MOD_ASSIGN   = 27,   /* "%=" */
    AST_OP_AND_ASSIGN   = 28,   /* "&=" */
    AST_OP_OR_ASSIGN    = 29,   /* "|=" */
    AST_OP_XOR_ASSIGN   = 30,   /* "^=" */
    AST_OP_SHL_ASSIGN   = 31,   /* "<<=" */
    AST_OP_SHR_ASSIGN   = 32,   /* ">>=" */
    AST_OP_PRE_INC      = 33,   /* "++x" */
    AST_OP_PRE_DEC      = 34,   /* "--x" */
    AST_OP_POST_INC     = 35,   /* "x++" */
    AST_OP_POST_DEC     = 36,   /* "x--" */
    AST_OP_REQUIRE      = 99    /* 形参 REQUIRE 契约 */
}

/*
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0
*/
open bitSort FINGERPRINT {

}

