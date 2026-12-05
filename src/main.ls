// unknown_Compiler/src/main.ls
// 本文件是“生产侧”的主文件生产文件。

module main_ls;

// ============================================================
// 自举过渡期错误哨兵
//
// 无名语言没有 NULL，0 是合法值，不能当错误返回：
// - 用 0 当哨兵 → 合法值 0 和错误返回 0 撞车，且写进缓冲区后
//   在 8 字节对齐处呈现为 "0/" 残留
// - 用 0 - 1 当哨兵 → ls_bit64 无符号，`x < 0` 恒假，
//   expr_build 的数百条错误返回路径全部静默失效
//
// 现方案：全 1 位模式当哨兵，判断一律 `x == BUILD_ERR`。
// 合法值域（vreg 0..1023 / 各种索引）远小于它，不会撞车。
//
// ⚠️ 协议功能落地后，错误返回改走协议报错。
// 再删除本常量定义。
// ============================================================
const ls_bit64 BUILD_ERR = 0xFFFFFFFFFFFFFFFF;


bitSort IbStatus {
    IB_OK                     = 0,
    IB_ERR_BUILD_IDENT        = 1,          /* = 1 << 0 */
    IB_ERR_BUILD_BINARY       = 2,          /* = 1 << 1 */
    IB_ERR_BUILD_UNARY        = 4,          /* = 1 << 2 */
    IB_ERR_BUILD_CALL         = 8,          /* = 1 << 3 */
    IB_ERR_BUILD_MEMBER       = 16,         /* = 1 << 4 */
    IB_ERR_BUILD_SUBSCRIPT    = 32,         /* = 1 << 5 */
    IB_ERR_BUILD_ASSIGN       = 64,         /* = 1 << 6 */
    IB_ERR_BUILD_RETURN       = 128,        /* = 1 << 7 */
    IB_ERR_BUILD_VAR_DECL     = 256,        /* = 1 << 8 */
    IB_ERR_BUILD_STMT         = 512,        /* = 1 << 9 */
    IB_ERR_BUILD_FUNC         = 1024,       /* = 1 << 10 */
    IB_ERR_BUILD_MODULE       = 2048,       /* = 1 << 11 */
    IB_ERR_BUILD_ADDR         = 4096,       /* = 1 << 12 */
    IB_ERR_BUILD_DEREF        = 8192,       /* = 1 << 13 */
    IB_ERR_BUILD_FLOAT_LIT    = 16384,      /* = 1 << 14 */
    IB_ERR_BUILD_STRING_LIT   = 32768       /* = 1 << 15 */
}

// ============================================================
// AstFlags（与 C 版 src/parser/ast_flags.h 逐项对齐）
//
// ⚠️ flags 语义按 AST kind 区分——同一个 bit 位置在不同 kind 上含义不同。
// 宏名按 AST kind 前缀区分：
//   - AST_FLAG_TYPE_*      → AST_TYPE
//   - AST_FLAG_VAR_*       → AST_VAR_DECL
//   - AST_FLAG_FUNC_*      → AST_FUNC_DECL
//   - AST_FLAG_OPEN_*      → AST_STRUCT_DECL / AST_ENUM_DECL / AST_TYPEDEF_DECL（共用）
//   - AST_FLAG_STRUCT_*    → AST_STRUCT_DECL 额外
// ============================================================
bitSort AstFlags {
    /* AST_TYPE */
    AST_FLAG_TYPE_PTR_DEPTH_MASK    = 15,       /* bit 0-3：指针层数掩码（0x0F） */
    AST_FLAG_TYPE_IS_CONST          = 16,       /* bit 4：const 修饰（1<<4） */

    /* AST_VAR_DECL */
    AST_FLAG_VAR_IS_CONST           = 1,        /* bit 0：const 修饰（1<<0） */
    AST_FLAG_VAR_IS_OPEN            = 8,        /* bit 3：open 导出（1<<3） */
    AST_FLAG_VAR_IS_ENSURE_RET      = 16,       /* bit 4：ENSURE 隐式返回值变量（1<<4） */

    /* AST_FUNC_DECL */
    AST_FLAG_FUNC_IS_FORWARD        = 2,        /* bit 1：前向声明（1<<1） */
    AST_FLAG_FUNC_IS_EXTERN         = 4,        /* bit 2：extern（1<<2） */
    AST_FLAG_FUNC_IS_OPEN           = 8,        /* bit 3：open 导出（1<<3） */
    AST_FLAG_FUNC_HAS_ENSURE_RET    = 4096,     /* bit 12：ENSURE 声明了返回值名（1<<12） */
    /* ★ 2026-12-05（爸爸定的 ENSURE 语义）：ENSURE 条件首个标识符 = 返回值变量名。
       编译器自动在函数作用域**最前**给它建一个同返回类型的变量（不声明也可见），
       函数体里直接赋值；`return 必须返回 r`。
       与 C 版差异：C 版 ret_type 是 AST_TYPE、进不了 is_void 判断 → 重复报
       「函数可能未返回值」。这里先标 void 消掉误报，真实返回类型逻辑不变。 */
    AST_FLAG_FUNC_ENSURE_RET_IMPLICIT = 8192,   /* bit 13（1<<13） */

    /* AST_STRUCT_DECL / AST_ENUM_DECL / AST_TYPEDEF_DECL 共用 */
    AST_FLAG_OPEN_IS_OPEN           = 1,        /* bit 0：open 导出（1<<0） */

    /* AST_STRUCT_DECL 额外 */
    AST_FLAG_STRUCT_IS_FORWARD      = 2,        /* bit 1：前向声明（1<<1） */

    /* or 链 → switch 分派（bit 8/9） */
    AST_FLAG_OR_SWITCH              = 256,      /* 链级：1<<8，可分派 */
    AST_FLAG_OR_DEAD                = 512,      /* 臂级：1<<9，顺序不可达（诊断） */

    /* AST_CALL_CONTRACT（函数协议 @名(...)） */
    AST_FLAG_CONTRACT_HAS_EXPR      = 1024,     /* bit 10：@fun 传参中含表达式 */
    AST_FLAG_CONTRACT_RUNTIME       = 2048      /* bit 11：谓词折叠不了，需运行期守卫 */
}

// ============================================================
// IrOp（与 C 版 src/ir/ir.h 逐项对齐）
// ============================================================
bitSort IrOp {
    IR_NOP              = 0,
    IR_MOV              = 1,
    IR_LOAD             = 2,
    IR_STORE            = 3,
    IR_ADDR             = 4,
    IR_ADD              = 5,
    IR_SUB              = 6,
    IR_MUL              = 7,
    IR_DIV              = 8,
    IR_MOD              = 9,
    IR_NEG              = 10,
    IR_MOV_F            = 11,
    IR_ADD_F            = 12,
    IR_SUB_F            = 13,
    IR_MUL_F            = 14,
    IR_DIV_F            = 15,
    IR_F2I              = 16,
    IR_CMP_EQ_F         = 17,
    IR_CMP_NE_F         = 18,
    IR_CMP_LT_F         = 19,
    IR_CMP_GT_F         = 20,
    IR_CMP_LE_F         = 21,
    IR_CMP_GE_F         = 22,
    IR_AND              = 23,
    IR_OR               = 24,
    IR_XOR              = 25,
    IR_NOT              = 26,
    IR_SHL              = 27,
    IR_SHR              = 28,
    IR_CMP_EQ           = 29,
    IR_CMP_NE           = 30,
    IR_CMP_LT           = 31,
    IR_CMP_GT           = 32,
    IR_CMP_LE           = 33,
    IR_CMP_GE           = 34,
    IR_LABEL            = 35,
    IR_JUMP             = 36,
    IR_JUMP_IF          = 37,
    IR_JUMP_IF_NOT      = 38,
    IR_PARAM            = 39,
    IR_CALL             = 40,
    IR_RET              = 41,
    IR_STR              = 42,

    /* or 链分派（switch 态），与 C 版 ir.h 逐项对齐 */
    IR_SWITCH           = 43,
    IR_CASE             = 44,
    IR_DEFAULT          = 45,
    IR_END_SWITCH       = 46,
    IR_GLOBAL           = 47,   /* GLOBAL：dst = &label（模块级变量） */
    IR_I2F              = 48,   /* I2F：dst = (double)src1，整数→浮点 */

    IR_TRUNC            = 49,   /* TRUNC：dst = 按宽度截断/扩展 src1（imm=宽度, src2=有符号） */
    IR_CONTRACT_CHECK   = 50,   /* CONTRACT_CHECK：调用点契约守卫（src1=条件, src2=传参, label=函数名, imm=谓词hash） */

    IR_PROTOCOL_PRINT   = 51,   /* PROTOCOL_PRINT：协议打印（src1=传参值, label=被调函数名, imm=序号） */

    IR_OP_COUNT         = 52
}

// ============================================================
// IrContractType（与 C 版 src/ir/ir.h 逐项对齐）
// ============================================================
bitSort IrContractType {
    IR_CONTRACT_GUARD       = 0,
    IR_CONTRACT_ENSURE      = 1
}

// ============================================================
// SymbolKind（与 C 版 src/sema/symbol.h 逐项对齐，从 sema.ls 复制）
// ============================================================
bitSort SymbolKind {
    SYM_NONE            = 0,
    SYM_VAR             = 1,
    SYM_PARAM           = 2,
    SYM_FUNC            = 3,
    SYM_TYPE            = 4,
    SYM_CONST           = 5
}
// ============================================================
// TokenKind（与 C 版 src/lexer/token.h 逐项对齐）
// ============================================================
// ⚠️ 技术债：
//   本 bitSort 的 TOK_AT = 37，
//   而 C 侧 src/lexer/token.h 的 TOK_AT = 38。
//   自举侧内部自洽（lex_contract_scan_at_guard 产出 37，control_parse_stmt 匹配 37），
//   C 侧内部也自洽（lexer 产出 38，parser 匹配 38），
//   但跨侧比较 token 数值会错位。
//   将来若做「C 侧 token 与自举侧 token 对拍」或跨侧传递 token 值，
//   必须先统一枚举值。
//   当前不影响功能，登记为技术债。
bitSort TokenKind {
    /* ===== 特殊 ===== */
    TOK_EOF             = 0,    /* EOF */
    TOK_ERROR           = 1,    /* ERROR */

    /* ===== 字面量 ===== */
    TOK_IDENT           = 2,    /* IDENT：标识符 */
    TOK_INT_LIT         = 3,    /* INT_LIT：整数常量 */
    TOK_STRING_LIT      = 4,    /* STRING_LIT：字符串常量 */
    TOK_FLOAT_LIT       = 5,    /* FLOAT_LIT：浮点常量 */

    /* ===== 关键字 ===== */
    TOK_KW_LS_VOID      = 6,    /* "ls_void" */
    TOK_KW_LS_MEM       = 7,    /* "ls_mem" */
    TOK_KW_STRUCT       = 8,    /* "struct" */
    TOK_KW_ENUM         = 9,   /* "enum" */
    TOK_KW_RESERVED     = 10,   /* 保留：原 "static"（已废弃，占位防止数值漂移） */
    TOK_KW_TYPEDEF      = 11,   /* "typedef" */
    TOK_KW_CONST        = 12,   /* "const" */
    TOK_KW_BREAK        = 13,   /* loopStop */
    TOK_KW_RETURN       = 14,   /* "return" */
    TOK_KW_SIZEOF       = 15,   /* "sizeof"（保留未实现） */
    TOK_KW_EXTERN       = 16,   /* "extern" */
    TOK_KW_INLINE       = 17,   /* "inline"（保留未实现） */
    TOK_KW_IF           = 18,   /* "if" */
    TOK_KW_ELSE         = 19,   /* "else" */
    TOK_KW_FOR          = 20,   /* loop */
    TOK_KW_OR           = 21,   /* "or" */
    TOK_KW_OR_NEXT      = 22,   /* "orNext"（原 stop_or，无名语言侧改名） */
    TOK_KW_MODULE       = 23,   /* "module" */
    TOK_KW_IMPORT       = 24,   /* "import" */
    TOK_KW_OPEN         = 25,   /* "open" */

    /* ===== 分隔符 ===== */
    TOK_LPAREN          = 26,   /* "(" */
    TOK_RPAREN          = 27,   /* ")" */
    TOK_LBRACE          = 28,   /* "{" */
    TOK_RBRACE          = 29,   /* "}" */
    TOK_LBRACKET        = 30,   /* "[" */
    TOK_RBRACKET        = 31,   /* "]" */
    TOK_SEMI            = 32,   /* ";" */
    TOK_COMMA           = 33,   /* "," */
    TOK_DOT             = 34,   /* "." */
    TOK_ARROW           = 35,   /* "->" */
    TOK_COLON           = 36,   /* ":" */
    TOK_AT              = 37,   /* "@" */

    /* ===== 运算符 ===== */
    TOK_PLUS            = 38,   /* "+" */
    TOK_MINUS           = 39,   /* "-" */
    TOK_STAR            = 40,   /* "*" */
    TOK_SLASH           = 41,   /* "/" */
    TOK_PERCENT         = 42,   /* "%" */
    TOK_ASSIGN          = 43,   /* "=" */
    TOK_EQ              = 44,   /* "==" */
    TOK_NE              = 45,   /* "!=" */
    TOK_LT              = 46,   /* "<" */
    TOK_GT              = 47,   /* ">" */
    TOK_LE              = 48,   /* "<=" */
    TOK_GE              = 49,   /* ">=" */
    TOK_AMP             = 50,   /* "&" */
    TOK_PIPE            = 51,   /* "|" */
    TOK_CARET           = 52,   /* "^" */
    TOK_TILDE           = 53,   /* "~" */
    TOK_SHL             = 54,   /* "<<" */
    TOK_SHR             = 55,   /* ">>" */
    TOK_AND             = 56,   /* "&&" */
    TOK_OR              = 57,   /* "||" */
    TOK_NOT             = 58,   /* "!" */
    TOK_QUESTION        = 59,   /* "?" */

    /* ===== 复合赋值 ===== */
    TOK_PLUS_ASSIGN     = 60,   /* "+=" */
    TOK_MINUS_ASSIGN    = 61,   /* "-=" */
    TOK_STAR_ASSIGN     = 62,   /* "*=" */
    TOK_SLASH_ASSIGN    = 63,   /* "/=" */
    TOK_PERCENT_ASSIGN  = 64,   /* "%=" */

    TOK_AMP_ASSIGN      = 65,   /* "&=" */
    TOK_PIPE_ASSIGN     = 66,   /* "|=" */
    TOK_CARET_ASSIGN    = 67,   /* "^=" */
    TOK_SHL_ASSIGN      = 68,   /* "<<=" */
    TOK_SHR_ASSIGN      = 69,   /* ">>=" */

    /* ===== 契约关键字 v2===== */
    TOK_KW_REQUIRE      = 70,   /* "REQUIRE"：传参契约前缀 */
    TOK_KW_ENSURE       = 71,   /* "ENSURE"：返回契约前缀 */

    TOK_KIND_COUNT      = 72    /* 哨兵：TokenKind 总数 */
}

// ============================================================
// AstKind（与 C 版 src/parser/ast.h 逐项对齐）
// ============================================================
bitSort AstKind {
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
    AST_CALL_CONTRACT   = 34,   /* 函数契约 @funA(a, b)   —— 语句开头 */
    AST_RETURN_CONTRACT = 35,   /* 返回契约 return @(P); —— return 后 */
    AST_VAR_CONTRACT    = 36,   /* 变量契约 T x = @(P)E; —— '=' 后 */
    AST_PSEUDO_FUNC     = 38,   /* 伪函数 FALSE_FUNC_xxx_topN */
    AST_KIND_COUNT      = 39    /* 哨兵：AstKind 总数 */
}

// ============================================================
// VarDeclKind（变量声明分类，不影响 AstKind 数值）
// ============================================================
bitSort VarDeclKind {
    VAR_KIND_NONE           = 0,
    VAR_KIND_DYNAMIC_ARRAY  = 1,    /* T x[] */
    VAR_KIND_STATIC_ARRAY   = 2,    /* T x[N] / T x[N][M] */
    VAR_KIND_STRUCT_PTR     = 3,    /* T *p（T 是结构体） */
    VAR_KIND_STRUCT_VAL     = 4,    /* T p（T 是结构体） */
    VAR_KIND_SCALAR         = 5     /* 标量（含指针标量、浮点、无符号、窄类型） */
}

// ============================================================
// AstOp（与 C 版 src/parser/ast.h 逐项对齐）
// ============================================================
bitSort AstOp {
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
    AST_OP_SHR_ASSIGN   = 32    /* ">>=" */
}
// ===== 运行时依赖 =====
extern ls_mem *ls_alloc(ls_bit64 n);
extern ls_bit64 ls_ar_alloc_t(ls_bit64 n);   // v2.0：hint 缓冲（TRANSIENT 层）
extern ls_mem *ls_alloc_p(ls_bit64 n);   // PERSISTENT 层（AST/SymTab/IR/Loader）
extern ls_mem *ls_realloc(ls_bit64 p, ls_bit64 n);
extern ls_bit64 ls_arena_used_p();
extern ls_bit64 ls_arena_used_t();
extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_memset(ls_bit64 dst, ls_bit64 val, ls_bit64 n);
extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
extern ls_bit64 ls_strlen(ls_bit64 s);
extern ls_bit64 ls_strcpy(ls_bit64 dst, ls_bit64 src);
extern ls_bit64 ls_strcat(ls_bit64 a, ls_bit64 b);
extern ls_bit64 ls_strncpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_print_str(ls_bit64 buf, ls_bit64 len);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
extern ls_bit64 ls_open(ls_bit64 path, ls_bit64 flags, ls_bit64 mode);
extern ls_bit64 ls_read(ls_bit64 fd, ls_bit64 buf, ls_bit64 len);
extern ls_bit64 ls_close(ls_bit64 fd);
extern ls_bit64 ls_argv_at(ls_bit64 argv, ls_bit64 i);
extern ls_bit64 ls_arena_init(ls_bit64 size);
extern ls_bit64 ls_arena_reset_t(); 
extern ls_bit64 ls_print_uint(ls_bit64 x);
extern ls_bit64 ls_emit_print_str(ls_bit64 s_ptr);
extern ls_bit64 ls_print_str_fd(ls_bit64 fd, ls_bit64 p, ls_bit64 n);
extern ls_bit64 ls_print_int_fd(ls_bit64 fd, ls_bit64 x);
extern ls_bit64 ls_nprint_uint_to(ls_bit64 fd, ls_bit64 x);



extern ls_bit64 ls_fork();
extern ls_bit64 ls_execve(ls_bit64 path, ls_bit64 argv, ls_bit64 envp);
extern ls_bit64 ls_waitpid(ls_bit64 pid, ls_bit64 status_ptr, ls_bit64 options);
extern ls_bit64 ls_exit(ls_bit64 code);

extern ls_bit64 ls_dup(ls_bit64 fd);
extern ls_bit64 ls_dup2(ls_bit64 oldfd, ls_bit64 newfd);


// ===== Parser 结构体 =====
open bitGroup Parser {
    ls_bit64 src;
    ls_bit64 src_len;
    ls_bit64 pos;
    ls_bit64 tok_pos;
    ls_bit64 line;
    ls_bit64 col;

    ls_bit64 *tok_kind;
    ls_bit64 *tok_offset;
    ls_bit64 *tok_line;
    ls_bit64 *tok_col;
    ls_bit64 *tok_int;
    ls_bit64 *tok_str_ptr;
    ls_bit64 *tok_str_len;
    ls_bit64 tok_count;
    ls_bit64 tok_cap;

    ls_bit64 err_line;
    ls_bit64 err_col;
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
    ls_bit64 err_hint_ptr;   // v2.0：正确写法示例（0 = 无）
    ls_bit64 err_hint_len;
    ls_bit64 status;
    // ★ 2026-12-04（移植自举版 2830c4c）：`loop (...) { ... };` 尾部多余 ';' 精准定位标志
    ls_bit64 just_closed_loop;

    ls_bit64 *ast_kind;
    ls_bit64 *ast_line;
    ls_bit64 *ast_col;
    ls_bit64 *ast_name_ptr;
    ls_bit64 *ast_name_len;
    ls_bit64 *ast_child1;
    ls_bit64 *ast_child2;
    ls_bit64 *ast_child3;
    ls_bit64 *ast_child4;
    ls_bit64 *ast_child5;   // extra（第 4 段表达式）/ 其它需要 5 个槽的节点
    ls_bit64 *ast_int;
    ls_bit64 *ast_op;
    ls_bit64 *ast_flags;
    ls_bit64 *ast_children_start;
    ls_bit64 *ast_children_count;
    ls_bit64 *ast_children_cap_per;
    ls_bit64 ast_count;
    ls_bit64 ast_cap;
    ls_bit64 ast_children_count_total;
    ls_bit64 ast_children_cap;

    // 新增：AST 数组维度（每节点 1 块，块内 8 个 ls_bit64）
    ls_bit64 *ast_array_dims_start;   // 每节点块地址（0 = 无）
    ls_bit64 *ast_n_dims;             // 每节点维度数
    ls_bit64 *ast_array_size;         // 每节点各维乘积

    ls_bit64 *type_name_ptrs;
    ls_bit64 *type_name_lens;
    ls_bit64 n_type_names;
    ls_bit64 cap_type_names;

    // FUNC 契约存储
    ls_bit64 *func_req_start;    // 每个 FUNC 的契约起始索引（按 ast_id）
    ls_bit64 *func_req_count;    // 每个 FUNC 的契约数量
    ls_bit64 *req_cond;          // cond 的 AST id
    ls_bit64 *req_msg_ptr;       // msg ptr（0 = 无）
    ls_bit64 *req_msg_len;
    ls_bit64 *req_is_pre;        // v3.0 函数契约：1 = 入口检查（保留槽位）
    ls_bit64 n_reqs;
    ls_bit64 cap_reqs;
    // v2.0：契约类型声明形态（与 C 侧 u.contract.child2 / name_ptr / name_len 对齐）
    ls_bit64 *req_is_type_form;  // 1 = 类型声明形态
    ls_bit64 *req_type_ast;      // dtype 的 AST id（AST_TYPE）或 0
    ls_bit64 *req_init_ast;      // init 的 AST id 或 0
    ls_bit64 *req_name_ptr;      // 声明名 ptr（0 = 无）
    ls_bit64 *req_name_len;

    // ------------------------------------------------------------
    // 语法 v2 伪函数状态
    // ------------------------------------------------------------
    ls_bit64 pseudo_top_found;        // 找到的伪函数位掩码：bit0=top1 bit1=top2 bit2=top3 bit3=top4
    ls_bit64 pseudo_top_n;            // 找到的伪函数个数
    ls_bit64 pseudo_top_error;        // 1 = 已报错，不再重复报
    ls_bit64 *pseudo_top_idx;         // 每个伪函数的 token 下标（按 top1..top4）
    ls_bit64 *pseudo_top_ast;         // 每个伪函数的 AST id（按 top1..top4）
    // top1 声明的类型名
    ls_bit64 *decl_type_ptrs;
    ls_bit64 *decl_type_lens;
    ls_bit64 n_decl_types;
    ls_bit64 cap_decl_types;
    // top3 open 函数名 / top4 私有函数名
    ls_bit64 *open_func_ptrs;
    ls_bit64 *open_func_lens;
    ls_bit64 n_open_funcs;
    ls_bit64 cap_open_funcs;
    ls_bit64 *priv_func_ptrs;
    ls_bit64 *priv_func_lens;
    ls_bit64 n_priv_funcs;
    ls_bit64 cap_priv_funcs;
    // top2 前置声明名 → 主体解析后回填 func_is_local
    ls_bit64 *fwd_func_ptrs;
    ls_bit64 *fwd_func_lens;
    ls_bit64 *fwd_func_local;
    ls_bit64 n_fwd_funcs;
    ls_bit64 cap_fwd_funcs;
    // 主体定义的函数名（两阶段回填用）
    ls_bit64 *def_func_ptrs;
    ls_bit64 *def_func_lens;
    ls_bit64 n_def_funcs;
    ls_bit64 cap_def_funcs;
    // ENSURE: 出现在 module 之前（延迟校验）
    ls_bit64 ensure_before_module;
    // 伪函数收集临时计数器（1 个 ls_bit64 槽，避免在收集时 ls_alloc）
    ls_bit64 *pseudo_tmp_n;

}
// ===== Loader 结构体（模块加载器）=====
open bitGroup Loader {
    // dump 顺序（DFS 后序，依赖在前、入口在后）
    ls_bit64 *parsers;        // Parser* 地址数组
    ls_bit64 *mod_asts;       // module AST id
    ls_bit64 *mod_names;      // 模块名 ptr
    ls_bit64 *mod_name_lens;
    ls_bit64 *mod_paths;      // 文件路径 ptr
    ls_bit64 *mod_path_lens;
    ls_bit64 n_mods;
    ls_bit64 cap_mods;

    // 已访问（防循环 + 重名检测）
    ls_bit64 *visited_names;
    ls_bit64 *visited_name_lens;
    ls_bit64 *visited_paths;
    ls_bit64 *visited_path_lens;
    ls_bit64 n_visited;
    ls_bit64 cap_visited;
}

// ============================================================
// SymTab（与 sema.ls 逐项对齐；只用查符号 + 插符号）
// ============================================================
open bitGroup SymTab {
    ls_bit64 *scope_start;
    ls_bit64 *scope_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    ls_bit64 *sym_kind;
    ls_bit64 *sym_name_ptr;
    ls_bit64 *sym_name_len;
    ls_bit64 *sym_node;
    ls_bit64 *sym_type_node;
    ls_bit64 *sym_scope;
    ls_bit64 n_syms;
    ls_bit64 cap_syms;

    ls_bit64 *sym_const_val;
    ls_bit64 *sym_has_const;

    // S3（从 sema.ls 移植）：类型字符串
    ls_bit64 *sym_type_str_ptr;   // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 *sym_type_str_len;   // 类型名 len
    ls_bit64 *sym_type_depth;     // 指针层数
    ls_bit64 *sym_type_is_float;  // 是否浮点
    ls_bit64 *sym_type_is_struct; // 是否结构体

    ls_bit64 cur_depth;

    // 当前正在插入符号的 Parser（跨模块需要）。
    //   插符号前由调用方设好，symtab_insert / symtab_insert5 写进 sym_parser[idx]。
    //   放这里（非 SoA 数组）不影响任何数组字段偏移。
    ls_bit64 cur_parser;

    // 模块级数组维度（仅 SYM_VAR 且声明为数组时有效）
    ls_bit64 *sym_dims_n;
    ls_bit64 *sym_dims;      // 每符号 8 个 int

    // 每个符号属于哪个 Parser（跨模块需要）。
    //   背景：每个模块 parser_new() 一个独立 Parser，但符号表**跨模块共用一张**。
    //   符号里存的 sym_node 是「那个模块 Parser 的 AST id」，
    //   必须配合同一个 Parser 才能 ast_child / ast_child_count。
    //   用当前模块的 p 去数别的模块的 node → id 空间错位 → 参数个数变垃圾
    //   → 报 "function argument count mismatch"（基础库 import ls_platform 全挂）。
    // ★ 与 sym_dims 一样放最末尾，避免改动前面字段偏移。
    ls_bit64 *sym_parser;

    // 每个作用域是否「函数体根作用域」（唯一性检查的边界）。
    //   与 C 版 Scope.func_body 对齐：从最内层往外查，查到函数体根就停。
    //   ★ 放最末尾，避免改动前面字段偏移。
    ls_bit64 *scope_func_body;
}

// ============================================================
// S3（从 sema.ls 移植）：Sema / ErrMsg / TypeStr / EvalCtx
// ============================================================
open bitGroup Sema {
    SymTab *st;

    // 错误数组
    ls_bit64 *err_line;
    ls_bit64 *err_col;
    ls_bit64 *err_msg_ptr;
    ls_bit64 *err_msg_len;
    ls_bit64 *err_hint_ptr;   /* v2.0：正确写法示例（0 = 无）*/
    ls_bit64 *err_hint_len;
    ls_bit64 n_errors;
    ls_bit64 cap_errors;
    ls_bit64 in_or_chain;   // 当前是否在 or 链内（orNext 检查）
    // v2.0 契约开关：与 C 侧 ls_sema_set_contract_flags 对齐
    //   check_contract : 1 = @yes（默认），0 = @no
    //   emit_contract  : 1 = @yes_bin（默认），0 = @no_bin
    ls_bit64 check_contract;
    ls_bit64 emit_contract;
    // v2.0：当前正在检查的函数节点 id（规则 18 用）
    //   与 C 侧 ls_sema_set_current_func / get_current_func 对齐
    //   0 = 不在函数体内
    ls_bit64 cur_func;
    // 当前函数体的符号起点（= 进入函数作用域那一刻的 st.n_syms）
    //   唯一性检查只在这个下标之后查，天然不会串到上一个函数。
    //   -1 = 不在函数体内
    ls_bit64 func_sym_start;
}
open bitGroup ErrMsg {
    ls_bit64 ptr;
    ls_bit64 len;
}
open bitGroup TypeStr {
    ls_bit64 ptr;        // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 len;        // 类型名 len
    ls_bit64 depth;      // 指针层数（用 flags 近似）
    ls_bit64 is_float;
    ls_bit64 is_struct;
}
open bitGroup EvalCtx {
    ls_bit64 *param_names;
    ls_bit64 *param_name_lens;
    ls_bit64 *param_const_vals;
    ls_bit64 n_params;
}

// ============================================================
// IR SoA 池（照 parser.ls / sema.ls 的 SoA 风格）
//
// 命名约定：
//   - *_ptr / *_len        ：Arena 里的字符串（0 = NULL）
//   - *_start              ：每实体独立块地址（如 vreg_sizes 块）
//   - head / tail / next   ：inst 或 func 的索引（0 = NULL）
//   - n_xxx / cap_xxx      ：已用 / 容量
//
// 索引约定：
//   - func 索引从 0 起（IrFunc 没有 NULL 语义）
//   - inst 索引从 1 起（0 保留 = NULL，和 C 版 IrInst* next = NULL 对齐）
//   - module 索引从 0 起
// ============================================================

// ============================================================
// IrModuleSoA（每模块一行）
// ============================================================
open bitGroup IrModuleSoA {
    ls_bit64 *name_ptr;
    ls_bit64 *name_len;
    ls_bit64 *funcs_start;       // 本模块 func 索引区间起点
    ls_bit64 *funcs_count;       // 本模块 func 个数
    ls_bit64 n_modules;
    ls_bit64 cap_modules;

    // 模块级变量（.data）：每模块一段
    ls_bit64 *g_names_ptr;       // 每模块指针数组起始
    ls_bit64 *g_names_len;
    ls_bit64 *g_sizes;
    ls_bit64 *g_has_init;
    ls_bit64 *g_init_vals;
    ls_bit64 *g_counts;
}

// ============================================================
// IrFuncSoA（每函数一行）——PERSISTENT 池，所有函数共享
//   附属表契约：
//     - vreg_sizes / vreg_is_float / vreg_is_unsigned 三张表的有效长度恒为 VREG_CAP，
//       由 vreg_sizes_cap 记录（三表同步扩容，改一处必须三处一起改）。
//     - 懒分配：首次写入某函数时才分配，省掉「万函数 × 192KB」的巨额浪费。
//     - 写入入口 vreg_set_* / ir_new_vreg 内部先 ensure，越界即 err_parser_set。
//     - 读取入口 vreg_get_* 对未初始化的函数返回默认 0，越界返回 0。
//   历史上这里写死 1024，超出部分整段跳过 → codegen 静默算错（已修）。
// ============================================================
open bitGroup IrFuncSoA {
    ls_bit64 *name_ptr;
    ls_bit64 *name_len;
    ls_bit64 *n_params;
    ls_bit64 *n_locals;          // 只清零，后续使用
    ls_bit64 *next_vreg;
    ls_bit64 *next_label;
    ls_bit64 *head;
    ls_bit64 *tail;
    ls_bit64 *n_contracts;
    ls_bit64 *func_sig_hash;
    ls_bit64 *vreg_sizes_start;      // 每函数指向 VREG_BLOCK_BYTES 块（VREG_CAP * 8）
    ls_bit64 *vreg_is_float_start;   // 同上
    ls_bit64 *vreg_is_unsigned_start;  // 同上
    ls_bit64 *vreg_width_start;      // 同上（窄类型宽度 1/2/4，0=8 宽）
    ls_bit64 *contracts_start;       // 每函数指向 2048 字节块（32 * 64）
    ls_bit64 n_funcs;
    ls_bit64 cap_funcs;
    ls_bit64 vreg_sizes_cap;         // 上面三张附属表的有效长度（= VREG_CAP，启动时定）
}

// ============================================================
// IrInstSoA（全局池，所有函数共享；索引从 1 起，0 = NULL）
// 语义照 C 版 IrInst：
//   dst/src1/src2 = -1 表示无
//   label_ptr/len = CALL 函数名 / STR 字符串 / MOV_F 浮点文本
//   next          = 下一条 inst 索引（0 = 尾）
// ============================================================
open bitGroup IrInstSoA {
    ls_bit64 *op;
    ls_bit64 *dst;
    ls_bit64 *src1;
    ls_bit64 *src2;
    ls_bit64 *imm;
    ls_bit64 *label_ptr;
    ls_bit64 *label_len;
    ls_bit64 *next;
    ls_bit64 n_insts;            // 已用（从 1 起；0 = 空）
    ls_bit64 cap_insts;
}

// ============================================================
// IrBuilder（池管理器；建池 + 扩容，起由 ir_* 系列填充）
//
// 槽位：
//   st                     = SymTab
//   current_func           = 当前 func 索引（0xFFFF = 无）
//   current_func_node      = 当前 FUNC AST id（0 = 无）
//   current_label          = 当前标签（备用，暂未使用）
//   or_chain_end_label     = 最内层 or 链结束标签（0xFFFF = 无）
//   or_chain_next_label    = 当前 or 分支的 next label（orNext 用）
//   loop_end_label         = 最内层 loop 的结束标签（loopStop 用）
//   status                 = 0 = OK，非 0 = 错误
//   err_msg_ptr / err_len  = 错误消息
// ============================================================
open bitGroup IrBuilder {
    IrModuleSoA *modules;
    IrFuncSoA   *funcs;
    IrInstSoA   *insts;
    ls_bit64     init_cap;

    // AST + 符号表
    Parser      *p;
    SymTab      *st;

    // 局部变量 → vreg 映射（SoA，作用域链）
    ls_bit64 *var_name_ptr;
    ls_bit64 *var_name_len;
    ls_bit64 *var_vreg;
    ls_bit64 *var_struct_sym;   // 结构体变量指向 SymTab 的 type sym 索引（0 = 非结构体）
    ls_bit64 *var_is_pointer;   // 1 = 指针变量（T* 或 T[]）
    ls_bit64 *var_n_dims;       // 数组维度数（0 = 非数组）
    ls_bit64 *var_dims_start;   // 每变量一块 64 字节（8 维 × 8）
    ls_bit64 *var_elem_size;
    ls_bit64 n_vars;
    ls_bit64 cap_vars;

    // 作用域链
    ls_bit64 *scope_var_start;
    ls_bit64 *scope_var_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    // 上下文
    ls_bit64 current_func;
    ls_bit64 current_func_node;
    ls_bit64 current_label;
    ls_bit64 or_chain_end_label;
    ls_bit64 or_chain_next_label;
    ls_bit64 loop_end_label;
    ls_bit64 status;
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
}
// ============================================================
// Codegen 结构（照 C 版 ls_codegen）
// ============================================================
open bitGroup Codegen {
    // 输出 / 选项
    ls_bit64 verbose;
    ls_bit64 emit_comments;
    ls_bit64 stack_align;
    ls_bit64 out_fd;

    // 状态
    ls_bit64 label_counter;
    ls_bit64 current_func_ptr;
    ls_bit64 current_func_len;
    ls_bit64 current_fn_idx;

    // 字符串常量表（SoA）
    ls_bit64 *str_ptr;
    ls_bit64 *str_len;
    ls_bit64 n_strings;
    ls_bit64 cap_strings;

    // regalloc（SoA，vreg → 栈槽偏移 / 大小）
    ls_bit64 *ra_slot;
    ls_bit64 *ra_size;
    ls_bit64 ra_frame_size;
    ls_bit64 ra_max_vreg;

    // 错误
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
}
open bitGroup StrBuf {
    ls_bit64 ptr;
    ls_bit64 len;
    ls_bit64 cap;
}
/*
 * 区 0.5：模块级全局变量
 * 说明：历史遗留的全局状态，未来都应收敛进结构体，统一前置便于清理。
 */

// ============================================================
// v2.0 契约开关
//   语义检查 @yes/@no + 是否编进二进制 @yes_bin/@no_bin
//   g_contract_emit 是模块级镜像，供 IR 阶段查询（那层拿不到 Sema）
// ============================================================
ls_bit64 g_contract_emit = 1;
ls_bit64 g_contract_check = 1;

// --protocol-print：协议打印开关（默认 0）
//   开：全无表达式的协议调用点会把「调用方@被调方(传参值...)」打印到 stderr
//   关：完全不打印（穿透照旧）
ls_bit64 g_protocol_print = 0;

// 严格契约模式（--strict-contract），默认 0
//   1 = 强制「必须写」类规则：
//       open + 有参数      → 必须写函数契约 @被调函数(传参)
//       open + 非 ls_void  → 必须写返回契约 return @(条件);
//   ⚠️ 默认关的理由：存量 open 函数契约未补齐（platform 52 + arena 16 + print 8 = 76 处），
//      默认开会让依赖模块全工程编不过。需要时显式传 --strict-contract 开启。
//   ⚠️ 三侧统一：C 侧 g_contract_strict 默认 0、自举侧 main_ls/sema_ls 默认 0。
ls_bit64 g_contract_strict = 0;

/* 当前函数 ENSURE 返回值名（AST_IDENT 节点 id，0 = 无）
   parser 在进入函数体前设置，出体后清 0。
   用于变量声明时重名早报（不等于 IR 阶段的 var_insert）。 */
/* 2026-12-05：g_cur_ensure_ret 已废弃删除 —— C 版 ENSURE 无「返回值名变量」概念 */

// ------------------------------------------------------------
// 语法 v2 伪函数 5 段结构
//   文件头必须按顺序出现 4 个伪函数定义：
//     FALSE_FUNC_this_document_all_data_types_top1()
//     FALSE_FUNC_this_document_front_statement_functions_top2()
//     FALSE_FUNC_this_document_open_or_header_functions_list_top3()
//     FALSE_FUNC_this_document_remaining_functions_list_top4()
//   ★ 顺序 = top1 → top2 → top3 → top4（编号与位置一致）
//   ★ 长度按 ASCII 实测：44 / 55 / 59 / 54
//
//   pseudo_top_required = 1 → 强制要求 4 伪函数（默认 1）
// ------------------------------------------------------------

// 伪函数扫描的 token 上限（4096 不够，用 16384）
// ⚠️ 不能写成 open const 字符串常量（连山不支持，报 IB_ERR_BUILD_IDENT），
//    一律用字面量 + 精确长度。

// ------------------------------------------------------------
// ------------------------------------------------------------
// 每函数 vreg 上限（main.ls 自身单个函数远小于此，留足余量的同时避开 1MB 大块分配）
// 超过即编译期报错，绝不静默生成错误代码（旧实现 `v < 1024` 会把超限 vreg
// 的栈槽分配整段跳过，codegen 侧 ra_slot 越界读 0 → 静默算错，实测 300 个变量返回 43）
// ------------------------------------------------------------
open const ls_bit64 VREG_CAP = 8192;
open const ls_bit64 VREG_BLOCK_BYTES = 65536;   // VREG_CAP * 8

// ---- 穿透扫描（方案 B：先扫后编）----
// 模块级表：哪些函数需要「返回值穿透」
// ★ 必须是模块级数组，不能用 ls_bit64 标量 + 下标（标量不可下标）
ls_bit64 g_trav_ptrs[1024];
ls_bit64 g_trav_lens[1024];
ls_bit64 g_trav_init = 0;
ls_bit64 g_trav_n = 0;
ls_bit64 g_trav_cap = 0;

// 临时类型表（诊断用，不参与代码生成）
//
// 目的：在 expr_operator_build_binary 里判断「左侧标识符是不是无符号类型」，
// 从而在 `x < 0` 这种几乎一定是 bug 的写法上报警。
//
// 为什么不用 ir_vreg_get_unsigned：自举版 main.ls 的
// type_name_is_unsigned 只按名字里是否含 "uint" 判断，`ls_bit64` 没有 "uint"
// 前缀 → 被当成有符号，所以 vreg_is_unsigned 在自举版里
// 对 ls_bit64 恒为 0，不能用来判类型。
//
// 为什么不加进 var_map：var_map 是 SoA，加列要改 var_insert 的 8 个参数
// 和所有调用点。独立的诊断表更安全，且只在诊断模式下有开销。
//
// 生命周期：func_build 开头 diag_reset()，函数内每遇到变量声明/参数就
// diag_record()。expr_operator_build_binary 查 diag_lookup_type()。
// ============================================================
// 用 ls_alloc 分配的裸内存当表：既避免「模块级数组裸名赋给局部指针」
// 的生成缺陷，又避免「全局数组下标赋值」不支持（IB_ERR_BUILD_SUBSCRIPT）。
// 地址一律手算 ptr + idx * 8。
ls_bit64 g_diag_name_ptr = 0;
ls_bit64 g_diag_name_len = 0;
ls_bit64 g_diag_type_ptr = 0;
ls_bit64 g_diag_type_len = 0;
ls_bit64 g_diag_n = 0;

const ls_bit64 DIAG_CAP = 2048;


/*
 * 区 1：工具
 * 边界：字符串缓冲、字符串比较、哈希、字符判断、数组扩容、浮点文本转位模式
 * 前缀：util_，跨类：无（纯函数，不依赖任何层）
 */

// 扩容
ls_mem *util_arr_grow(ls_bit64 old, ls_bit64 old_bytes, ls_bit64 new_bytes){
    ls_mem *np = ls_alloc(new_bytes);
    or (old != 0 && old_bytes > 0) {
        ls_memcpy(np, old, old_bytes);
    };
    or (new_bytes > old_bytes) {
        ls_memset(np + old_bytes, 0, new_bytes - old_bytes);
    };
    return np;
}

// util_arr_grow_persistent —— PERSISTENT 层版本的 util_arr_grow（P2 逐层切换）
//   util_arr_grow 内部用 ls_alloc（TRANSIENT），PERSISTENT 层的数组扩容
//   若走它就会悄悄掉到 TRANSIENT 层，生命周期立刻错乱
//   （实测：type_name_ptrs 扩容后成 0，tns_add 写 0x1 段错误）
// ------------------------------------------------------------
ls_mem *util_arr_grow_persistent(ls_bit64 old, ls_bit64 old_bytes, ls_bit64 new_bytes){
    ls_mem *np = ls_alloc_p(new_bytes);
    or (old != 0 && old_bytes > 0) {
        ls_memcpy(np, old, old_bytes);
    };
    or (new_bytes > old_bytes) {
        ls_memset(np + old_bytes, 0, new_bytes - old_bytes);
    };
    return np;
}
ls_bit64 util_char_is_alnum(ls_bit64 c){
    or (util_char_is_alpha(c)) { return 1; };
    or (util_char_is_digit(c)) { return 1; };
    return 0;
}
ls_bit64 util_char_is_alpha(ls_bit64 c){
    or (c >= 97 && c <= 122) { return 1; };  /* 'a'-'z' */
    or (c >= 65 && c <= 90)  { return 1; };  /* 'A'-'Z' */
    or (c == 95)             { return 1; };  /* '_' */
    return 0;
}
// 字符判断（参数 c 是 ASCII 字符码，不是 TokenKind）
ls_bit64 util_char_is_digit(ls_bit64 c){
    or (c >= 48 && c <= 57) { return 1; };   /* '0'-'9' */
    return 0;
}
ls_bit64 util_char_is_hex_digit(ls_bit64 c){
    or (c >= 48 && c <= 57) { return 1; };   /* '0'-'9' */
    or (c >= 97 && c <= 102) { return 1; };  /* 'a'-'f' */
    or (c >= 65 && c <= 70) { return 1; };   /* 'A'-'F' */
    return 0;
}
ls_bit64 util_char_is_space(ls_bit64 c){
    or (c == 32) { return 1; };   /* ' '  */
    or (c == 9)  { return 1; };   /* '\t' */
    or (c == 13) { return 1; };   /* '\r' */
    or (c == 10) { return 1; };   /* '\n' */
    return 0;
}
ls_bit64 util_hash_fnv1a_64(ls_bit64 s_ptr, ls_bit64 s_len){
    ls_bit64 h = 14695981039346656037;
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        h = h ^ c;
        h = h * 1099511628211;
        i = i + 1;
    }
    return h;
}
ls_bit64 util_int_to_dec_digits(ls_bit64 dst, ls_bit64 v);


// 把十进制数写进缓冲（返回字节数），用于编译期生成静态文本
ls_bit64 util_int_to_dec_digits(ls_bit64 dst, ls_bit64 v){
    ls_bit8 *d = dst;
    or (v == 0) { d[0] = 48; return 1; };
    ls_bit64 n = 0;
    ls_bit64 tmp_arr[24];
    ls_bit64 t = v;
    loop (; t > 0 ; ; ;) {
        tmp_arr[n] = 48 + (t - (t / 10) * 10);
        t = t / 10;
        n = n + 1;
    }
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        d[i] = tmp_arr[n - 1 - i];
        i = i + 1;
    }
    return n;
}
ls_bit64 util_print_name(Parser *p, ls_bit64 id);

ls_bit64 util_print_name(Parser *p, ls_bit64 id){
    ls_bit64 ptr = ast_get_name_ptr(p, id);
    ls_bit64 len = ast_get_name_len(p, id);
    ls_bit64 i = 0;
    loop (; i < len ; ; ;) {
        ls_print_str(ptr + i, 1);
        i = i + 1;
    }
    return 0;
}

ls_bit64 util_str_eq(ls_bit64 sp, ls_bit64 len, ls_bit64 lit, ls_bit64 lit_len){
    or (len != lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < len ; ; ;) {
        ls_bit64 a = ls_char_at(sp, i);
        ls_bit64 b = ls_char_at(lit, i);
        or (a != b) { return 0; };
        i = i + 1;
    }
    return 1;
}
// ============================================================
// 关键字识别
// ============================================================
ls_bit64 util_str_match_kw(ls_bit64 src, ls_bit64 s, ls_bit64 kw, ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 a = ls_char_at(src, s + i);
        ls_bit64 b = ls_char_at(kw, i);
        or (a != b) { return 0; };
        i = i + 1;
    }
    return 1;
}

// 前缀比较：sp[0..lit_len] == lit[0..lit_len]（不要求 len 相等）
ls_bit64 util_str_prefix(ls_bit64 sp, ls_bit64 len, ls_bit64 lit, ls_bit64 lit_len){
    or (len < lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < lit_len ; ; ;) {
        or (ls_char_at(sp, i) != ls_char_at(lit, i)) { return 0; };
        i = i + 1;
    }
    return 1;
}

// ============================================================
// util_str_to_double_bits —— 十进制文本 → IEEE 754 double 位模式
//
// 纯整数算法，不依赖 libc strtod：
//   1. 解析 neg / mant（尾数整数）/ exp10（十进制指数）
//   2. 不变式 value = m * 2^e2，逐步调整得到 m ∈ [2^52, 2^53)
//   3. E = 1023 + e2 + 52
//
// 精度：尾数取前 18 位十进制（< 2^60），常见字面量末位误差 ≤ 1 ULP。
// 已验证：3.25 / 3.14 / 1.5 / 2.5 / 1.0 / 0.5 / 1e3 / 1.5e10 /
//         4.64 / 123.456 / -2.5 / 0.1 / 1e-3 / 123456789.123 /
//         3.14159265358979 / 12.5 / 250.75 / 1e6 / 0.001 共 19 例通过
// ============================================================
ls_bit64 util_str_to_double_bits(ls_bit64 s_ptr, ls_bit64 s_len){
    or (s_len <= 0) { return 0; };

    ls_bit64 i = 0;
    ls_bit64 neg = 0;
    ls_bit64 c0 = ls_char_at(s_ptr, 0);
    or (c0 == 45) { neg = 1; i = 1; };
    or (c0 == 43) { i = 1; };

    ls_bit64 mant = 0;
    ls_bit64 ndig = 0;
    // ⚠️⚠️⚠️ 以下 4 个变量必须是 ls_bit64_symbol（有符号），不要「统一」成 ls_bit64！
    //
    // exp10 会变负（十进制负指数：小数位每消费一位 -1，"1e-3" 再加 -3），
    // m / e2 通过 exp10 的调整循环间接取负，ex 由 e2 推导。
    // 用 ls_bit64（无符号）会让 `exp10 < 0` 恒假 →
    // `loop (; exp10 < 0 ; ;)` 条件退化成 `exp10 != 0` →
    // 循环体 m*2 与 m/10 来回震荡 → 运行时死循环（commit 7971968）。
    //
    // 边界：本修复只覆盖这个函数。ls_bit64 做负数比较的全局隐患仍在，
    // 见 diag_check_cmp_neg。
    ls_bit64_symbol exp10 = 0;
    ls_bit64 seen_dot = 0;
    ls_bit64 stopped = 0;

    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 46) {
            seen_dot = 1;
            i = i + 1;
        };
        or (c != 46) {
            or (c >= 48 && c <= 57) {
                or (ndig < 18) {
                    mant = mant * 10 + (c - 48);
                    or (ndig > 0 || c != 48) { ndig = ndig + 1; };
                    or (seen_dot == 1) { exp10 = exp10 - 1; };
                    i = i + 1;
                };
                or (ndig >= 18) {
                    or (seen_dot == 0) { exp10 = exp10 + 1; };
                    i = i + 1;
                };
            };
            or (c < 48 || c > 57) {
                stopped = 1;
                i = i + 1000000;
            };
        };
    }
    or (i >= 1000000) { i = i - 1000000; };

    or (stopped == 1) {
        ls_bit64 ce0 = 0;
        or (i < s_len) { ce0 = ls_char_at(s_ptr, i); };
        or (ce0 == 101) { i = i + 1; };
        or (ce0 == 69)  { i = i + 1; };

        ls_bit64 eneg = 0;
        ls_bit64 ce = 0;
        or (i < s_len) { ce = ls_char_at(s_ptr, i); };
        or (ce == 45) { eneg = 1; i = i + 1; };
        or (ce == 43) { i = i + 1; };

        ls_bit64 ev = 0;
        loop (; i < s_len ; ; ;) {
            ls_bit64 ce2 = ls_char_at(s_ptr, i);
            or (ce2 >= 48 && ce2 <= 57) {
                ev = ev * 10 + (ce2 - 48);
                i = i + 1;
            };
            or (ce2 < 48 || ce2 > 57) { i = i + 1000000; };
        }
        or (eneg == 1) { ev = 0 - ev; };
        exp10 = exp10 + ev;
    };

    or (mant == 0) { return 0; };

    ls_bit64_symbol m  = mant;
    ls_bit64_symbol e2 = 0;

    loop (; exp10 > 0 ; ; ;) {
        or (m > 922337203685477580) {
            m = m / 2;
            e2 = e2 + 1;
        };
        or (m <= 922337203685477580) {
            m = m * 10;
            exp10 = exp10 - 1;
        };
    }
    loop (; exp10 < 0 ; ; ;) {
        or (m < 4611686018427387904) {
            m = m * 2;
            e2 = e2 - 1;
        };
        or (m >= 4611686018427387904) {
            m = m / 10;
            exp10 = exp10 + 1;
        };
    }
    loop (; m >= 9007199254740992 ; ; ;) {
        m = m / 2;
        e2 = e2 + 1;
    }
    loop (; m < 4503599627370496 ; ; ;) {
        m = m * 2;
        e2 = e2 - 1;
    }

    ls_bit64_symbol ex = 1023 + e2 + 52;
    or (ex <= 0) { return 0; };
    or (ex >= 2047) { return 0; };

    ls_bit64 frac = m - 4503599627370496;
    ls_bit64 bits = (ex << 52) | frac;
    or (neg == 1) {
        ls_bit64 sbit = 1;
        sbit = sbit << 63;
        bits = bits | sbit;
    };
    return bits;
}
ls_bit64 util_strbuf_append(ls_bit64 sb, ls_bit64 ptr, ls_bit64 len){
    ls_bit64 *sbp[] = sb;
    ls_bit64 old_len = sbp[1];
    ls_bit64 new_len = old_len + len;
    ls_bit64 cap = sbp[2];
    or (new_len > cap) {
        ls_bit64 new_cap = cap * 2;
        or (new_cap < new_len) { new_cap = new_len + 64; };
        ls_bit64 np = ls_alloc(new_cap);   // ls_bit64
        or (old_len > 0) {
            ls_memcpy(np, sbp[0], old_len);
        };
        sbp[0] = np;
        sbp[2] = new_cap;
    };
    ls_memcpy(sbp[0] + old_len, ptr, len);
    sbp[1] = new_len;
    return 0;
}
ls_bit64 util_strbuf_new(){
    ls_mem *sbm = ls_alloc(32);
    ls_bit64 sb = sbm;
    ls_bit64 *sbp[] = sb;
    sbp[0] = 0;   // ptr
    sbp[1] = 0;   // len
    sbp[2] = 0;   // cap
    return sb;
}
ls_bit64 util_token_ensure_cap(Parser *p){
    or (p.tok_count < p.tok_cap) { return 0; };
    ls_bit64 old_cap = p.tok_cap;
    ls_bit64 new_cap = old_cap * 2;
    ls_bit64 old_bytes = old_cap * 8;
    ls_bit64 new_bytes = new_cap * 8;

    // 自举坑：p.f = util_arr_grow(p.f,..) 在 h1→h2 会算错源地址（取到成员槽位地址）。
    // 先把成员地址落到局部变量，再逐个扩容。
    ls_bit64 oldp[] = ls_alloc(64);
    oldp[0] = p.tok_kind;
    oldp[1] = p.tok_offset;
    oldp[2] = p.tok_line;
    oldp[3] = p.tok_col;
    oldp[4] = p.tok_int;
    oldp[5] = p.tok_str_ptr;
    oldp[6] = p.tok_str_len;
    ls_bit64 *newp[] = ls_alloc(64);
    newp[0] = util_arr_grow(oldp[0], old_bytes, new_bytes);
    newp[1] = util_arr_grow(oldp[1], old_bytes, new_bytes);
    newp[2] = util_arr_grow(oldp[2], old_bytes, new_bytes);
    newp[3] = util_arr_grow(oldp[3], old_bytes, new_bytes);
    newp[4] = util_arr_grow(oldp[4], old_bytes, new_bytes);
    newp[5] = util_arr_grow(oldp[5], old_bytes, new_bytes);
    newp[6] = util_arr_grow(oldp[6], old_bytes, new_bytes);
    p.tok_kind    = newp[0];
    p.tok_offset  = newp[1];
    p.tok_line    = newp[2];
    p.tok_col     = newp[3];
    p.tok_int     = newp[4];
    p.tok_str_ptr = newp[5];
    p.tok_str_len = newp[6];
    p.tok_cap = new_cap;
    return 0;
}


/*
 * 区 2：抽象语法树
 * 边界：AST 节点创建、字段读写、子节点数组、通用存取（数组维度存取已移到区 8）
 * 前缀：ast_，跨类：无
 */


ls_bit64 ast_add_child(Parser *p, ls_bit64 id, ls_bit64 child){
    ls_bit64 *acs[] = p.ast_children_start;
    ls_bit64 *acc[] = p.ast_children_count;
    ls_bit64 *acp[] = p.ast_children_cap_per;

    or (acp[id] == 0) {
        ls_mem *np = ls_alloc(64);
        acs[id] = np;
        acp[id] = 8;
    };

    or (acc[id] >= acp[id]) {
        ls_bit64 new_cap = acp[id] * 2;
        ls_mem *np__2 = ls_alloc(new_cap * 8);
        ls_memcpy(np__2, acs[id], acc[id] * 8);
        acs[id] = np__2;
        acp[id] = new_cap;
    };

    ls_bit64 *ptr[] = acs[id];
    ptr[acc[id]] = child;
    acc[id] = acc[id] + 1;
    return 0;
}
ls_bit64 ast_child(Parser *p, ls_bit64 id, ls_bit64 i);
ls_bit64 ast_child(Parser *p, ls_bit64 id, ls_bit64 i){
    ls_bit64 *acs[] = p.ast_children_start;
    ls_bit64 *acc[] = p.ast_children_count;
    or (i >= acc[id]) { return 0; };
    ls_bit64 *ptr[] = acs[id];
    return ptr[i];
}
ls_bit64 ast_child_count(Parser *p, ls_bit64 id);
ls_bit64 ast_child_count(Parser *p, ls_bit64 id){
    ls_bit64 *acc[] = p.ast_children_count;
    return acc[id];
}

// AST 扩容
ls_bit64 ast_ensure_cap(Parser *p){
    or (p.ast_count < p.ast_cap) { return 0; };
    ls_bit64 ncap = p.ast_cap * 2;
    ls_bit64 old_bytes = p.ast_cap * 8;
    ls_bit64 nbytes = ncap * 8;

    p.ast_kind       = util_arr_grow_persistent(p.ast_kind,       old_bytes, nbytes);
    p.ast_line       = util_arr_grow_persistent(p.ast_line,       old_bytes, nbytes);
    p.ast_col        = util_arr_grow_persistent(p.ast_col,        old_bytes, nbytes);
    p.ast_name_ptr   = util_arr_grow_persistent(p.ast_name_ptr,   old_bytes, nbytes);
    p.ast_name_len   = util_arr_grow_persistent(p.ast_name_len,   old_bytes, nbytes);
    p.ast_child1     = util_arr_grow_persistent(p.ast_child1,     old_bytes, nbytes);
    p.ast_child2     = util_arr_grow_persistent(p.ast_child2,     old_bytes, nbytes);
    p.ast_child3     = util_arr_grow_persistent(p.ast_child3,     old_bytes, nbytes);
    p.ast_child4     = util_arr_grow_persistent(p.ast_child4,     old_bytes, nbytes);
    p.ast_child5     = util_arr_grow_persistent(p.ast_child5,     old_bytes, nbytes);
    p.ast_int        = util_arr_grow_persistent(p.ast_int,        old_bytes, nbytes);
    p.ast_op         = util_arr_grow_persistent(p.ast_op,         old_bytes, nbytes);
    p.ast_flags      = util_arr_grow_persistent(p.ast_flags,      old_bytes, nbytes);

    p.ast_children_start = util_arr_grow_persistent(p.ast_children_start, old_bytes, nbytes);
    p.ast_children_count = util_arr_grow_persistent(p.ast_children_count, old_bytes, nbytes);
    p.ast_children_cap_per = util_arr_grow_persistent(p.ast_children_cap_per, old_bytes, nbytes);

    p.ast_array_dims_start = util_arr_grow_persistent(p.ast_array_dims_start, old_bytes, nbytes);
    p.ast_n_dims = util_arr_grow_persistent(p.ast_n_dims, old_bytes, nbytes);
    p.ast_array_size = util_arr_grow_persistent(p.ast_array_size, old_bytes, nbytes);

    p.func_req_start = util_arr_grow_persistent(p.func_req_start, old_bytes, nbytes);
    p.func_req_count = util_arr_grow_persistent(p.func_req_count, old_bytes, nbytes);
    p.ast_cap = ncap;
    return 0;
}
ls_bit64 ast_get_child1(Parser *p, ls_bit64 id);
ls_bit64 ast_get_child1(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child1;
    return a[id];
}
ls_bit64 ast_get_child2(Parser *p, ls_bit64 id);
ls_bit64 ast_get_child2(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child2;
    return a[id];
}
ls_bit64 ast_get_child3(Parser *p, ls_bit64 id);
ls_bit64 ast_get_child3(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child3;
    return a[id];
}
ls_bit64 ast_get_child4(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child4;
    return a[id];
}
ls_bit64 ast_get_child5(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child5;
    return a[id];
}
ls_bit64 ast_get_col(Parser *p, ls_bit64 id){
    ls_bit64 a[] = p.ast_col;
    return a[id];
}
ls_bit64 ast_get_flags(Parser *p, ls_bit64 id);
ls_bit64 ast_get_flags(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_flags;
    return a[id];
}
ls_bit64 ast_get_int(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_int;
    return a[id];
}
ls_bit64 ast_get_kind(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_kind;
    ls_bit64 v = @(v < 39)(a[id]);
    return v;
}

// AST getter
ls_bit64 ast_get_line(Parser *p, ls_bit64 id){
    ls_bit64 a[] = p.ast_line;
    return a[id];
}
ls_bit64 ast_get_name_len(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_name_len;
    return a[id];
}
ls_bit64 ast_get_name_ptr(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_name_ptr;
    return a[id];
}
ls_bit64 ast_get_op(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_op;
    ls_bit64 v = @(v < 33)(a[id]);
    return v;
}
ls_bit64 ast_load_at(ls_bit64 base, ls_bit64 k){
    ls_bit64 *b[] = base;
    return b[k];
}

// AST 节点创建 / 填充
ls_bit64 ast_new(Parser *p, ls_bit64 kind, ls_bit64 line, ls_bit64 col){
    ast_ensure_cap(p);
    ls_bit64 id = p.ast_count;
    ls_bit64 *ak[] = p.ast_kind;
    ls_bit64 *al[] = p.ast_line;
    ls_bit64 *ac[] = p.ast_col;
    ls_bit64 *anp[] = p.ast_name_ptr;
    ls_bit64 *anl[] = p.ast_name_len;
    ls_bit64 *a1[] = p.ast_child1;
    ls_bit64 *a2[] = p.ast_child2;
    ls_bit64 *a3[] = p.ast_child3;
    ls_bit64 *a4[] = p.ast_child4;
    ls_bit64 *a5[] = p.ast_child5;
    ls_bit64 *ai[] = p.ast_int;
    ls_bit64 *ao[] = p.ast_op;
    ls_bit64 *af[] = p.ast_flags;
    ls_bit64 *acs[] = p.ast_children_start;
    ls_bit64 *acc[] = p.ast_children_count;
    ls_bit64 *acp[] = p.ast_children_cap_per;

    ak[id] = kind;
    al[id] = line;
    ac[id] = col;
    anp[id] = 0;
    anl[id] = 0;
    a1[id] = 0;
    a2[id] = 0;
    a3[id] = 0;
    a4[id] = 0;
    a5[id] = 0;
    ai[id] = 0;
    ao[id] = 0;
    af[id] = 0;

    acs[id] = 0;
    acc[id] = 0;
    acp[id] = 0;

    ls_bit64 *aads[] = p.ast_array_dims_start;
    ls_bit64 *ands[] = p.ast_n_dims;
    ls_bit64 *asz[] = p.ast_array_size;
    aads[id] = 0;
    ands[id] = 0;
    asz[id] = 0;


    ls_bit64 *frs[] = p.func_req_start;
    ls_bit64 *frc[] = p.func_req_count;
    frs[id] = 0;
    frc[id] = 0;

    p.ast_count = id + 1;
    return id;
}
ls_bit64 ast_set_child1(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a1[] = p.ast_child1;
    a1[id] = c;
    return 0;
}
ls_bit64 ast_set_child2(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a2[] = p.ast_child2;
    a2[id] = c;
    return 0;
}
ls_bit64 ast_set_child3(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a3[] = p.ast_child3;
    a3[id] = c;
    return 0;
}
ls_bit64 ast_set_child4(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a4[] = p.ast_child4;
    a4[id] = c;
    return 0;
}
ls_bit64 ast_set_child5(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a5[] = p.ast_child5;
    a5[id] = c;
    return 0;
}
ls_bit64 ast_set_flags(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *af[] = p.ast_flags;
    af[id] = v;
    return 0;
}
ls_bit64 ast_set_int(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *ai[] = p.ast_int;
    ai[id] = v;
    return 0;
}
ls_bit64 ast_set_name(Parser *p, ls_bit64 id, ls_bit64 ptr, ls_bit64 len){
    ls_bit64 *anp[] = p.ast_name_ptr;
    ls_bit64 *anl[] = p.ast_name_len;
    anp[id] = ptr;
    anl[id] = len;
    return 0;
}
ls_bit64 ast_set_op(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *ao[] = p.ast_op;
    ao[id] = v;
    return 0;
}

// AST 数组维度读写
// 设置节点第 k 维大小（k = 0..7）
// 如果块未分配，分配 64 字节并清零
// 自举坑：这里必须用真实的指针形参接收基址再下标记。
//   写 `ls_bit64 aads[] = p.ast_array_dims_start;` 在 h1 里编译出的地址算式是
//   imul(0, id) + base，永远落在 ast_array_dims_start[0]；
//   写 `array_set_dim(p, id, k, 0)` 这种字面量下标时同样会被常量折叠成 0，
//   于是数组名指针下标记一路退化成「永远第 0 项」。
ls_bit64 ast_store_at(ls_bit64 base, ls_bit64 k, ls_bit64 v){
    ls_bit64 *b[] = base;
    b[k] = v;
    return 0;
}


/*
 * 区 3：词法记号
 * 边界：Token SoA 读写、当前/前瞻记号访问、前进/期望
 * 前缀：tok_，跨类：无
 */


ls_bit64 tok_advance(Parser *p){
    or (p.tok_pos < p.tok_count) { p.tok_pos = p.tok_pos + 1; };
    return 0;
}
ls_bit64 tok_cur_col(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return tok_get_col(p, p.tok_pos);
}
ls_bit64 tok_cur_int(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return tok_get_int(p, p.tok_pos);
}

// Token 当前 / 前进
ls_bit64 tok_cur_kind(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return tok_get_kind(p, p.tok_pos);
}
ls_bit64 tok_cur_line(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return tok_get_line(p, p.tok_pos);
}
ls_bit64 tok_cur_str_len(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return tok_get_str_len(p, p.tok_pos);
}
ls_bit64 tok_cur_str_ptr(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };

    return tok_get_str_ptr(p, p.tok_pos);
}
ls_bit64 tok_expect(Parser *p, ls_bit64 kind, ls_bit64 msg, ls_bit64 msglen){
    or (tok_cur_kind(p) != kind) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), msg, msglen);
        return 0;
    };
    tok_advance(p);
    return 1;
}
ls_bit64 tok_get_col(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_col[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_col, i);
}
ls_bit64 tok_get_int(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_int[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_int, i);
}
ls_bit64 tok_get_kind(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_kind[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    ls_bit64 v = @(v < 72)(tok_load_at(p.tok_kind, i));
    return v;
}
ls_bit64 tok_get_line(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_line[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_line, i);
}
ls_bit64 tok_get_str_len(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_str_len[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_str_len, i);
}
ls_bit64 tok_get_str_ptr(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_str_ptr[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_str_ptr, i);
}
ls_bit64 tok_load_at(ls_bit64 base, ls_bit64 i){
    ls_bit64 cur = base + i * 8;
    ls_bit64 *pp[] = cur;
    return pp[0];
}
ls_bit64 tok_peek_kind(Parser *p, ls_bit64 off){
    ls_bit64 idx = p.tok_pos + off;
    or (idx >= p.tok_count) { return 0; };
    return tok_get_kind(p, idx);
}

// 追加 Token（8 参数）
ls_bit64 tok_push(Parser *p, ls_bit64 kind, ls_bit64 offset,
                    ls_bit64 line, ls_bit64 col, ls_bit64 int_val){
    util_token_ensure_cap(p);

    // 自举坑（h1→h2 崩溃根因）：
    //   `ls_bit64 tk[] = p.tok_kind;` 这种「不带 * 的成员数组局部变量」，
    //   在 h1 里绑定是「按值自增的拷贝」：每次用 tk 都会重新读 p.tok_kind，
    //   再加 8。所以 tk[count] 实际写成 ptr + 8*(count+1)*count ——
    //   count 一大就写飞（实测 address=0x1b5800）。
    // 修法：不带 * 的写法保留（AST 数组名节点），但基址先落一个普通局部变量，
    //   下标记里改用这个局部变量，h1/h2 都只自增一次。
    // 自举坑 2：h1 的 `arr[i]` 生成代码把 i 折叠成 0，
    // 所以下面不能写 tk[p.tok_count]，只能走 tok_store_at（指针自增）。
    ls_bit64 cnt = p.tok_count;
    tok_store_at(p.tok_kind,     cnt, kind);
    tok_store_at(p.tok_offset,   cnt, offset);
    tok_store_at(p.tok_line,     cnt, line);
    tok_store_at(p.tok_col,      cnt, col);
    tok_store_at(p.tok_int,      cnt, int_val);
    tok_store_at(p.tok_str_ptr,  cnt, 0);
    tok_store_at(p.tok_str_len,  cnt, 0);
    p.tok_count = cnt + 1;
    return 0;
}
ls_bit64 tok_set_str(Parser *p, ls_bit64 idx, ls_bit64 str_ptr, ls_bit64 str_len){
    // 同上：走指针自增，避开 h1 下标折叠
    tok_store_at(p.tok_str_ptr, idx, str_ptr);
    tok_store_at(p.tok_str_len, idx, str_len);
    return 0;
}
// Token SoA getter
// 自举坑：`ls_bit64 *tk[] = p.tok_kind; return tk[i];` 在 h1 里会把
// 数组名当「值」用（tk 自增 0 次没问题，但下标记常量折叠会出错），
// 生成的机器码是 imul $0, i 再 add base → 永远读 tk[0]。
// 所以这里一律直接写 p.tok_xxx[i]，不要再经过数组局部变量。
// 指针算术取值：base + i*8 再解引用。
// 自举坑：无名语言 h1 的 `arr[i]` 生成代码会把 i 折叠成 0，
// 这里用指针自增循环（i 次 +8）绕开下标运算。
// O(1) 指针寻址（原 O(i) 步进循环导致 lex_tokenize/parse O(n^2)）
// 依据：/tmp/mt/t1、t2 在 L0/L1 均验证 base + i*8 的 imul 不被折叠
ls_bit64 tok_store_at(ls_bit64 base, ls_bit64 i, ls_bit64 v){
    ls_bit64 cur = base + i * 8;
    ls_bit64 *pp[] = cur;
    pp[0] = v;
    return 0;
}

/*
 * 区 4：词法扫描
 * 边界：字符流扫描成记号、关键字分类、token 数组扩容、契约守门员（字符层）
 * 前缀：lex_，跨类：lex_contract_scan_at_guard（词法+契约）
 */


// lex_classify_word：根据标识符长度和内容分类
// 参数 n 是标识符长度（字符数），不是 TokenKind
ls_bit64 lex_classify_word(ls_bit64 src, ls_bit64 s, ls_bit64 n){
    or (n == 2) {                                  /* 2 字符：if / or */
        or (util_str_match_kw(src, s, "if", 2)) { return TOK_KW_IF; };
        or (util_str_match_kw(src, s, "or", 2)) { return TOK_KW_OR; };
    };
    or (n == 4) {                                  /* 4 字符：open / else / void  / loop */
        or (util_str_match_kw(src, s, "open", 4)) { return TOK_KW_OPEN; };
        or (util_str_match_kw(src, s, "else", 4)) { return TOK_KW_ELSE; };
        or (util_str_match_kw(src, s, "loop", 4)) { return TOK_KW_FOR; };
    };
    or (n == 5) {                                  /* 5 字符：const */
        or (util_str_match_kw(src, s, "const", 5)) { return TOK_KW_CONST; };
    };
    or (n == 6) {                                  /* 6 字符：ls_mem / module / return / extern / sizeof / import / ENSURE */
        or (util_str_match_kw(src, s, "ls_mem", 6)) { return TOK_KW_LS_MEM; };
        or (util_str_match_kw(src, s, "orNext", 6)) { return TOK_KW_OR_NEXT; };
        or (util_str_match_kw(src, s, "module", 6)) { return TOK_KW_MODULE; };
        or (util_str_match_kw(src, s, "return", 6)) { return TOK_KW_RETURN; };
        or (util_str_match_kw(src, s, "extern", 6)) { return TOK_KW_EXTERN; };
        or (util_str_match_kw(src, s, "sizeof", 6)) { return TOK_KW_SIZEOF; };
        or (util_str_match_kw(src, s, "import", 6)) { return TOK_KW_IMPORT; };
        or (util_str_match_kw(src, s, "ENSURE", 6)) { return TOK_KW_ENSURE; };
    };
    or (n == 7) {                                  /* 7 字符：bitSort / ls_void / REQUIRE */
        or (util_str_match_kw(src, s, "bitSort", 7)) { return TOK_KW_ENUM; };
        or (util_str_match_kw(src, s, "ls_void", 7)) { return TOK_KW_LS_VOID; };
        or (util_str_match_kw(src, s, "REQUIRE", 7)) { return TOK_KW_REQUIRE; };
    };
    or (n == 8) {                                  /* 8 字符：bitGroup / loopStop */
        or (util_str_match_kw(src, s, "bitGroup", 8)) { return TOK_KW_STRUCT; };
        or (util_str_match_kw(src, s, "loopStop", 8)) { return TOK_KW_BREAK; };
    };
    or (n == 11) {                                 /* 11 字符：bitNickName */
        or (util_str_match_kw(src, s, "bitNickName", 11)) { return TOK_KW_TYPEDEF; };
    };
    return TOK_IDENT;
}
ls_bit64 lex_contract_scan_at_guard(Parser *p, ls_bit64 start, ls_bit64 sline, ls_bit64 scol);


// ============================================================
// 契约守门员：只放行三种契约写法，其余一律报错
//
// 前字符（@ 前一字节）：
//   ' '        空格  → 契约开始，合法
//   '\'       '\'   → 转义，跳过，不是契约
//   '/'         '/'   → 注释，跳过，不是契约
//   字母/下划线/数字 → 非法（无名语言没有用 @ 命名变量的习惯）
//   其它（'(' ',' '=' ';' 等）→ 也按非法处理（保守策略）
//
// 后字符（@ 后一字节）：
//   '@('                      → 变量契约
//   '@return' + 空白/结束      → 返回契约
//   '@名字(' （字母/下划线开头 + 字母数字下划线 + '('）→ 函数契约
//   其余                      → 报错
//
// 通过守门员的 '@' 才产出 TOK_AT，之后交给契约解析区，常规函数碰不到。
// ============================================================
ls_bit64 lex_contract_scan_at_guard(Parser *p, ls_bit64 start, ls_bit64 sline, ls_bit64 scol){
    ls_bit64 src = p.src;
    ls_bit64 pos = p.pos;

    // ------------------------------------------------------------
    // 契约守门员
    //   ★ 只有「空格@」或「换行@」才算呼叫契约，其余一律跳过当普通语法。
    //   理由：a@ / \@ / /@ / _@ / 1@ 可能是正则、邮箱等，不是契约。
    // ------------------------------------------------------------

    // ---- 前字符：必须紧跟空格或换行（文件开头也视为换行）----
    ls_bit64 prev = 10;   // 文件开头视为换行
    or (pos > 0) { prev = ls_char_at(src, pos - 1); };
    or (prev != 32 && prev != 10 && prev != 13 && prev != 9) {
        // 紧贴字母 / 数字 / 下划线 / 反斜杠 / 斜杠 / 其它 → 不是契约，跳过这个 '@'
        p.pos = pos + 1; p.col = p.col + 1;
        return 0;
    };

    // ---- 后字符：三种合法形态 ----
    ls_bit64 n1 = ls_char_at(src, pos + 1);

    // 1、@( → 变量契约谓词
    or (n1 == 40) {
        tok_push(p, TOK_AT, start, sline, scol, 0);
        p.pos = pos + 1; p.col = p.col + 1;
        return 0;
    };

    // 2、@(字母|下划线) → 继续判 return / 函数契约
    or (util_char_is_alpha(n1)) {
        // 取名字（字母/数字/下划线）
        ls_bit64 j = pos + 1;
        loop (; util_char_is_alnum(ls_char_at(src, j)) ; ; ;) { j = j + 1; }
        ls_bit64 nlen = j - (pos + 1);
        ls_bit64 after = ls_char_at(src, j);

        // 2a、@return + 空白/结束 → 返回契约
        or (util_str_eq(src + pos + 1, nlen, "return", 6) == 1 && nlen == 6) {
            or (util_char_is_space(after) || after == 0) {
                tok_push(p, TOK_AT, start, sline, scol, 0);
                p.pos = pos + 1; p.col = p.col + 1;
                return 0;
            };
        };

        // 2b、@名字( → 函数契约
        or (after == 40) {
            tok_push(p, TOK_AT, start, sline, scol, 0);
            p.pos = pos + 1; p.col = p.col + 1;
            return 0;
        };
    };

    // 3、其余形态（@后是数字/符号/空白等）→ 不是契约，跳过当普通语法
    p.pos = pos + 1; p.col = p.col + 1;
    return 0;
}
// ============================================================
// 扫描标识符
// ============================================================
ls_bit64 lex_scan_ident(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;

    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (!util_char_is_alnum(c)) { loopStop; };
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    }
    ls_bit64 n = p.pos - start;

    ls_mem *buf = ls_alloc(n + 1);
    ls_memcpy(buf, p.src + start, n);

    ls_bit64 k = lex_classify_word(p.src, start, n);
    tok_push(p, k, start, sline, scol, 0);
    tok_set_str(p, p.tok_count - 1, buf, n);
    return 0;
}

// ============================================================
// 扫描数字（字符码判断）
// ============================================================
ls_bit64 lex_scan_number(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;
    ls_bit64 val = 0;

    ls_bit64 c0 = ls_char_at(p.src, p.pos);
    or (c0 == 48) {                    /* '0' */
        ls_bit64 c1 = ls_char_at(p.src, p.pos + 1);
        or (c1 == 120) {               /* 'x' */
            p.pos = p.pos + 2;
            p.col = p.col + 2;
            loop (; p.pos < p.src_len ; ; ;) {
                ls_bit64 cc = ls_char_at(p.src, p.pos);
                or (!util_char_is_hex_digit(cc)) { loopStop; };
                ls_bit64 d = 0;
                or (cc >= 48 && cc <= 57) { d = cc - 48; };      /* '0'-'9' */
                or (cc >= 97 && cc <= 102) { d = cc - 97 + 10; }; /* 'a'-'f' */
                or (cc >= 65 && cc <= 70) { d = cc - 65 + 10; };  /* 'A'-'F' */
                val = val * 16 + d;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            }
            tok_push(p, TOK_INT_LIT, start, sline, scol, val);
            return 0;
        };
        or (c1 == 88) {                /* 'X' */
            p.pos = p.pos + 2;
            p.col = p.col + 2;
            loop (; p.pos < p.src_len ; ; ;) {
                ls_bit64 cc__2 = ls_char_at(p.src, p.pos);
                or (!util_char_is_hex_digit(cc__2)) { loopStop; };
                ls_bit64 d__2 = 0;
                or (cc__2 >= 48 && cc__2 <= 57) { d__2 = cc__2 - 48; };
                or (cc__2 >= 97 && cc__2 <= 102) { d__2 = cc__2 - 97 + 10; };
                or (cc__2 >= 65 && cc__2 <= 70) { d__2 = cc__2 - 65 + 10; };
                val = val * 16 + d__2;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            }
            tok_push(p, TOK_INT_LIT, start, sline, scol, val);
            return 0;
        };
    };

    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 cc__3 = ls_char_at(p.src, p.pos);
        or (!util_char_is_digit(cc__3)) { loopStop; };
        val = val * 10 + (cc__3 - 48);    /* '0' */
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    }

    ls_bit64 is_float = 0;
    ls_bit64 cn = ls_char_at(p.src, p.pos);
    or (cn == 46) {                    /* '.' */
        ls_bit64 cn2 = ls_char_at(p.src, p.pos + 1);
        or (util_char_is_digit(cn2)) {
            is_float = 1;
            p.pos = p.pos + 1;
            p.col = p.col + 1;
            loop (; p.pos < p.src_len ; ; ;) {
                ls_bit64 cf = ls_char_at(p.src, p.pos);
                or (!util_char_is_digit(cf)) { loopStop; };
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            }
        };
    };

    ls_bit64 ce = ls_char_at(p.src, p.pos);
    or (ce == 101 || ce == 69) {       /* 'e' / 'E' */
        is_float = 1;
        p.pos = p.pos + 1;
        p.col = p.col + 1;
        ls_bit64 cs = ls_char_at(p.src, p.pos);
        or (cs == 43 || cs == 45) {    /* '+' / '-' */
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
        loop (; p.pos < p.src_len ; ; ;) {
            ls_bit64 cd = ls_char_at(p.src, p.pos);
            or (!util_char_is_digit(cd)) { loopStop; };
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        }
    };

    or (is_float == 1) {
        ls_bit64 n = p.pos - start;
        ls_mem *buf = ls_alloc(n + 1);
        ls_memcpy(buf, p.src + start, n);
        tok_push(p, TOK_FLOAT_LIT, start, sline, scol, 0);
        tok_set_str(p, p.tok_count - 1, buf, n);
    };
    or (is_float == 0) {
        tok_push(p, TOK_INT_LIT, start, sline, scol, val);
    };
    return 0;
}
ls_bit64 lex_scan_operator(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;


    ls_bit64 c = ls_char_at(p.src, p.pos);
    ls_bit64 c2 = ls_char_at(p.src, p.pos + 1);

    or (c == 40)  { tok_push(p, TOK_LPAREN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '(' */
    or (c == 41)  { tok_push(p, TOK_RPAREN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* ')' */
    or (c == 123) { tok_push(p, TOK_LBRACE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '{' */
    or (c == 125) { tok_push(p, TOK_RBRACE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '}' */
    or (c == 91)  { tok_push(p, TOK_LBRACKET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* '[' */
    or (c == 93)  { tok_push(p, TOK_RBRACKET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* ']' */
    or (c == 59)  { tok_push(p, TOK_SEMI, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* ';' */
    or (c == 44)  { tok_push(p, TOK_COMMA, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ',' */
    or (c == 46)  { tok_push(p, TOK_DOT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };      /* '.' */
    or (c == 58)  { tok_push(p, TOK_COLON, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ':' */
    or (c == 64)  { return lex_contract_scan_at_guard(p, start, sline, scol); };                                                        /* '@' */
    or (c == 43)  {                                                                                                        /* '+' */
        or (c2 == 61) { tok_push(p, TOK_PLUS_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        tok_push(p, TOK_PLUS, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 42)  {                                                                                                        /* '*' */
        or (c2 == 61) { tok_push(p, TOK_STAR_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        tok_push(p, TOK_STAR, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 47)  {                                                                                                        /* '/' */
        or (c2 == 61) { tok_push(p, TOK_SLASH_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        tok_push(p, TOK_SLASH, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 37)  {                                                                                                        /* '%' */
        or (c2 == 61) { tok_push(p, TOK_PERCENT_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        tok_push(p, TOK_PERCENT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 94)  { tok_push(p, TOK_CARET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '^' */
    or (c == 126) { tok_push(p, TOK_TILDE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '~' */

    or (c == 45) {                                                                                                         /* '-' */
        or (c2 == 62) { tok_push(p, TOK_ARROW, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };         /* '>' */
        or (c2 == 61) { tok_push(p, TOK_MINUS_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        tok_push(p, TOK_MINUS, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 61) {                                                                                                         /* '=' */
        or (c2 == 61) { tok_push(p, TOK_EQ, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        tok_push(p, TOK_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 33) {                                                                                                         /* '!' */
        or (c2 == 61) { tok_push(p, TOK_NE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        tok_push(p, TOK_NOT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 60) {                                                                                                         /* '<' */
        or (c2 == 61) { tok_push(p, TOK_LE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 60) { tok_push(p, TOK_SHL, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '<' */
        tok_push(p, TOK_LT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 62) {                                                                                                         /* '>' */
        or (c2 == 61) { tok_push(p, TOK_GE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 62) { tok_push(p, TOK_SHR, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '>' */
        tok_push(p, TOK_GT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 38) {                                                                                                         /* '&' */
        or (c2 == 38) { tok_push(p, TOK_AND, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '&' */
        tok_push(p, TOK_AMP, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 124) {                                                                                                        /* '|' */
        or (c2 == 124) { tok_push(p, TOK_OR, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '|' */
        tok_push(p, TOK_PIPE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };

    err_parser_set(p, sline, scol, "unexpected character", 20);
    p.pos = p.pos + 1;
    p.col = p.col + 1;
    return 0;
}
// ============================================================
// 扫描字符串（字符码判断）
// ============================================================
ls_bit64 lex_scan_string(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;

    p.pos = p.pos + 1;
    p.col = p.col + 1;

    ls_bit64 content_start = p.pos;
    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (c == 34) { loopStop; };
        or (c == 92) {
            p.pos = p.pos + 2;
            p.col = p.col + 2;
        };
        or (c != 92 && c != 34) {
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
    }
    ls_bit64 content_len = p.pos - content_start;

    p.pos = p.pos + 1;
    p.col = p.col + 1;

    // 逐字节写 buffer（转义展开，对齐 C 版 lexer）
    ls_mem *buf = ls_alloc(content_len + 1);
    ls_bit64 si = 0;
    ls_bit64 di = 0;
    loop (; si < content_len ; ; ;) {
        ls_bit64 c__2 = ls_char_at(p.src, content_start + si);
        ls_bit64 known = 0;
        or (c__2 == 92) {
            or (si + 1 < content_len) {
                ls_bit64 nc = ls_char_at(p.src, content_start + si + 1);
                or (nc == 110) {
                    // \n → 0x0A
                    ls_mem *tmp = ls_alloc(8);
                    ls_bit64 *tp[] = tmp;
                    tp[0] = 10;
                    ls_memcpy(buf + di, tmp, 1);


                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 116) {
                    // \t → 0x09
                    ls_mem *tmp__2 = ls_alloc(8);
                    ls_bit64 *tp__2[] = tmp__2;
                    tp__2[0] = 9;
                    ls_memcpy(buf + di, tmp__2, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 114) {
                    // \r → 0x0D
                    ls_mem *tmp__3 = ls_alloc(8);
                    ls_bit64 *tp__3[] = tmp__3;
                    tp__3[0] = 13;
                    ls_memcpy(buf + di, tmp__3, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 34) {
                    // \" → 0x22
                    ls_mem *tmp__4 = ls_alloc(8);
                    ls_bit64 *tp__4[] = tmp__4;
                    tp__4[0] = 34;
                    ls_memcpy(buf + di, tmp__4, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 92) {
                    // \\ → 0x5C
                    ls_mem *tmp__5 = ls_alloc(8);
                    ls_bit64 *tp__5[] = tmp__5;
                    tp__5[0] = 92;
                    ls_memcpy(buf + di, tmp__5, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
            };
            or (known == 0) {
                ls_memcpy(buf + di, p.src + content_start + si, 1);
                di = di + 1;
                si = si + 1;
            };
        };
        or (c__2 != 92) {
            ls_memcpy(buf + di, p.src + content_start + si, 1);
            di = di + 1;
            si = si + 1;
        };
    }

    tok_push(p, TOK_STRING_LIT, start, sline, scol, 0);
    tok_set_str(p, p.tok_count - 1, buf, di);
    return 0;
}

// ============================================================
// 跳过空白和注释（字符码判断，不是 TokenKind）
// ============================================================
ls_bit64 lex_skip_ws_comments(Parser *p){
    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (util_char_is_space(c)) {
            or (c == 10) {                     /* '\n' */
                p.line = p.line + 1;
                p.col = 1;
            };
            or (c != 10) {
                p.col = p.col + 1;
            };
            p.pos = p.pos + 1;
        };

        or (!util_char_is_space(c)) {
            or (c == 47) {                     /* '/' */
                ls_bit64 c2 = ls_char_at(p.src, p.pos + 1);
                or (c2 == 47) {                /* '/' ：行注释 */
                    p.pos = p.pos + 2;
                    p.col = p.col + 2;
                    loop (; p.pos < p.src_len ; ; ;) {
                        ls_bit64 cc = ls_char_at(p.src, p.pos);
                        or (cc == 10) { loopStop; };   /* '\n' */
                        p.pos = p.pos + 1;
                        p.col = p.col + 1;
                    }
                };
                or (c2 == 42) {                /* '*' ：块注释 */
                    p.pos = p.pos + 2;
                    p.col = p.col + 2;
                    loop (; p.pos < p.src_len ; ; ;) {
                        ls_bit64 cc__2 = ls_char_at(p.src, p.pos);
                        or (cc__2 == 10) {        /* '\n' */
                            p.pos = p.pos + 1;
                            p.line = p.line + 1;
                            p.col = 1;
                        };
                        or (cc__2 != 10) {
                            or (cc__2 == 42) {    /* '*' */
                                ls_bit64 cn = ls_char_at(p.src, p.pos + 1);
                                or (cn == 47) {   /* '/' */
                                    p.pos = p.pos + 2;
                                    p.col = p.col + 2;
                                    loopStop;
                                };
                            };
                            p.pos = p.pos + 1;
                            p.col = p.col + 1;
                        };
                    }
                };
                or (c2 != 47 && c2 != 42) {
                    loopStop;
                };
            };
            or (c != 47) {
                loopStop;
            };
        };
    }
    return 0;
}
// ============================================================
// lex_tokenize 主循环
// ============================================================
ls_bit64 lex_tokenize(Parser *p){
    loop (; p.pos < p.src_len ; ; ;) {
        lex_skip_ws_comments(p);
        or (p.pos >= p.src_len) { loopStop; };
        or (p.status != 0) { loopStop; };

        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (util_char_is_alpha(c)) { lex_scan_ident(p); };
        or (util_char_is_digit(c)) { lex_scan_number(p); };
        or (c == 34)     { lex_scan_string(p); };            /* '"' */
        or (!util_char_is_alpha(c) && !util_char_is_digit(c) && c != 34) { lex_scan_operator(p); };
    }
    return 0;
}

/*
 * 区 5：符号表
 * 边界：符号表扩容、符号作用域栈、插入、查找、符号种类名、IrBuilder 变量作用域栈
 * 前缀：symtab_，跨类：symtab_var_scope_*（符号表机制，服务变量层）
 */


ls_bit64 symtab_ensure_scope_cap(SymTab *st){
    or (st.n_scopes < st.cap_scopes) { return 0; };
    ls_bit64 new_cap = st.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = st.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.scope_start = util_arr_grow_persistent(st.scope_start, old_bytes, new_bytes);
    st.scope_end   = util_arr_grow_persistent(st.scope_end,   old_bytes, new_bytes);
    st.scope_func_body = util_arr_grow_persistent(st.scope_func_body, old_bytes, new_bytes);
    st.cap_scopes = new_cap;
    return 0;
}
ls_bit64 symtab_ensure_sym_cap(SymTab *st){
    or (st.n_syms < st.cap_syms) { return 0; };
    ls_bit64 new_cap = st.cap_syms * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = st.cap_syms * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.sym_kind       = util_arr_grow_persistent(st.sym_kind,       old_bytes, new_bytes);
    st.sym_name_ptr   = util_arr_grow_persistent(st.sym_name_ptr,   old_bytes, new_bytes);
    st.sym_name_len   = util_arr_grow_persistent(st.sym_name_len,   old_bytes, new_bytes);
    st.sym_node       = util_arr_grow_persistent(st.sym_node,       old_bytes, new_bytes);
    st.sym_type_node  = util_arr_grow_persistent(st.sym_type_node,  old_bytes, new_bytes);
    st.sym_scope      = util_arr_grow_persistent(st.sym_scope,      old_bytes, new_bytes);
    st.sym_const_val  = util_arr_grow_persistent(st.sym_const_val,  old_bytes, new_bytes);
    st.sym_has_const  = util_arr_grow_persistent(st.sym_has_const,  old_bytes, new_bytes);
    st.sym_type_str_ptr   = util_arr_grow_persistent(st.sym_type_str_ptr,   old_bytes, new_bytes);
    st.sym_type_str_len   = util_arr_grow_persistent(st.sym_type_str_len,   old_bytes, new_bytes);
    st.sym_type_depth     = util_arr_grow_persistent(st.sym_type_depth,     old_bytes, new_bytes);
    st.sym_type_is_float  = util_arr_grow_persistent(st.sym_type_is_float,  old_bytes, new_bytes);
    st.sym_type_is_struct = util_arr_grow_persistent(st.sym_type_is_struct, old_bytes, new_bytes);
    ls_bit64 dim_old_bytes = st.cap_syms * 64;
    ls_bit64 dim_new_bytes = new_cap * 64;
    st.sym_dims_n = util_arr_grow_persistent(st.sym_dims_n, dim_old_bytes, dim_new_bytes);
    st.sym_dims   = util_arr_grow_persistent(st.sym_dims,   dim_old_bytes, dim_new_bytes);
    st.sym_parser = util_arr_grow_persistent(st.sym_parser, old_bytes, new_bytes);
    st.cap_syms = new_cap;
    return 0;
}
ls_bit64 symtab_insert(SymTab *st,
                       ls_bit64 kind,
                       ls_bit64 name_ptr, ls_bit64 name_len,
                       ls_bit64 node,
                       ls_bit64 type_node,
                       ls_bit64 const_val, ls_bit64 has_const){
    symtab_ensure_sym_cap(st);
    ls_bit64 idx = st.n_syms;
    ls_bit64 *sk[]  = st.sym_kind;
    ls_bit64 *snp[] = st.sym_name_ptr;
    ls_bit64 *snl[] = st.sym_name_len;
    ls_bit64 *sn[]  = st.sym_node;
    ls_bit64 *stn[] = st.sym_type_node;
    ls_bit64 *ss[]  = st.sym_scope;
    ls_bit64 *scv[] = st.sym_const_val;
    ls_bit64 *shc[] = st.sym_has_const;
    ls_bit64 *sdn[] = st.sym_dims_n;
    sk[idx]  = kind;
    snp[idx] = name_ptr;
    snl[idx] = name_len;
    ls_bit64 *sp[] = st.sym_parser;
    sn[idx]  = node;
    stn[idx] = type_node;
    ss[idx]  = st.cur_depth - 1;
    scv[idx] = const_val;
    shc[idx] = has_const;
    sdn[idx] = 0;
    sp[idx]  = st.cur_parser;   // ★ 跨模块修复：记住符号属于哪个 Parser
    st.n_syms = idx + 1;
    return idx;
}
// ============================================================
// symtab_insert5：5 参数版本（过多实参走栈传递，拆成少量参数更稳）
// 只插 kind / name / node，其余字段用 setter 补
// ============================================================
ls_bit64 symtab_insert5(SymTab *st,
                        ls_bit64 kind,
                        ls_bit64 name_ptr, ls_bit64 name_len,
                        ls_bit64 node){
    symtab_ensure_sym_cap(st);
    ls_bit64 idx = st.n_syms;
    ls_bit64 *sk[]  = st.sym_kind;
    ls_bit64 *snp[] = st.sym_name_ptr;
    ls_bit64 *snl[] = st.sym_name_len;
    ls_bit64 *sn[]  = st.sym_node;
    ls_bit64 *sdn5[] = st.sym_dims_n;
    ls_bit64 *sp5[] = st.sym_parser;
    sk[idx]  = kind;
    snp[idx] = name_ptr;
    snl[idx] = name_len;
    sn[idx]  = node;
    sdn5[idx] = 0;
    sp5[idx] = st.cur_parser;   // ★ 跨模块修复：记住符号属于哪个 Parser
    st.n_syms = idx + 1;
    return idx;
}

// ============================================================
// SymTab 操作
// KIND 编号用 enum SymbolKind（SYM_NONE / SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST）
// ============================================================
// 插入符号。返回插入的 sym 索引。
// kind 是 SymbolKind：SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST
// 查全局 scope（scope 0）。返回 sym 索引；未找到返回 st.n_syms。
// 从内层到外层查符号。返回 sym 索引；未找到返回 st.n_syms。
// KIND 名（对齐 C 版 ls_symbol_kind_name）
ls_bit64 symtab_kind_name(ls_bit64 kind){
    or (kind == SYM_NONE)  { return "NONE"; };
    or (kind == SYM_VAR)   { return "VAR"; };
    or (kind == SYM_PARAM) { return "PARAM"; };
    or (kind == SYM_FUNC)  { return "FUNC"; };
    or (kind == SYM_TYPE)  { return "TYPE"; };
    or (kind == SYM_CONST) { return "CONST"; };
    return "UNKNOWN";
}
ls_bit64 symtab_kind_name_len(ls_bit64 kind){
    or (kind == SYM_NONE)  { return 4; };   // NONE
    or (kind == SYM_VAR)   { return 3; };   // VAR
    or (kind == SYM_PARAM) { return 5; };   // PARAM
    or (kind == SYM_FUNC)  { return 4; };   // FUNC
    or (kind == SYM_TYPE)  { return 4; };   // TYPE
    or (kind == SYM_CONST) { return 5; };   // CONST
    return 7;   // UNKNOWN
}
ls_bit64 symtab_lookup(SymTab *st, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 d = st.cur_depth;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = st.n_syms;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 *ss[] = st.sym_scope;
            or (ss[j] == d) {
                ls_bit64 *snl[] = st.sym_name_len;
                or (snl[j] == name_len) {
                    ls_bit64 *snp[] = st.sym_name_ptr;
                    // or (util_str_eq(snp[j], name_len, name_ptr, name_len) == 1) {
                    or (@util_str_eq(snp[j], name_len, name_ptr, name_len) == 1) {//契约自举优化
                        return j;
                    };
                };
            };
        }
    }
    return st.n_syms;
}

ls_bit64 symtab_lookup_global(SymTab *st, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 j = 0;
    loop (; j < st.n_syms ; ; ;) {
        ls_bit64 *ss[] = st.sym_scope;
        or (ss[j] == 0) {
            ls_bit64 *snl[] = st.sym_name_len;
            or (snl[j] == name_len) {
                ls_bit64 *snp[] = st.sym_name_ptr;
                or (util_str_eq(snp[j], name_len, name_ptr, name_len) == 1) {
                    return j;
                };
            };
        };
        j = j + 1;
    }

    return st.n_syms;
}

// ============================================================
// SymTab 操作（从 sema.ls 复制）
// ============================================================
SymTab *symtab_new(){
    ls_mem *sm = ls_alloc_p(256);
    SymTab *st = sm;
    st.n_scopes = 0;
    st.cap_scopes = 0;
    st.cur_depth = 0;
    st.n_syms = 0;
    st.cap_syms = 0;
    st.scope_start = 0;
    st.scope_end = 0;
    st.sym_kind = 0;
    st.sym_name_ptr = 0;
    st.sym_name_len = 0;
    st.sym_node = 0;
    st.sym_type_node = 0;
    st.sym_scope = 0;
    st.sym_const_val = 0;
    st.sym_has_const = 0;
    st.sym_dims_n = 0;
    st.sym_dims = 0;
    st.sym_parser = 0;
    st.scope_func_body = 0;
    st.sym_type_str_ptr = 0;
    st.sym_type_str_len = 0;
    st.sym_type_depth = 0;
    st.sym_type_is_float = 0;
    st.sym_type_is_struct = 0;
    return st;
}
ls_bit64 symtab_pop_scope(SymTab *st){
    or (st.n_scopes == 0) { return 0; };
    ls_bit64 idx = st.n_scopes - 1;
    ls_bit64 *se[] = st.scope_end;
    se[idx] = st.n_syms;
    st.cur_depth = st.cur_depth - 1;
    return 0;
}

ls_bit64 symtab_push_scope(SymTab *st){
    symtab_ensure_scope_cap(st);
    ls_bit64 idx = st.n_scopes;
    ls_bit64 *ss[] = st.scope_start;
    ls_bit64 *se[] = st.scope_end;
    ss[idx] = st.n_syms;
    se[idx] = st.n_syms;
    ls_bit64 *sfb[] = st.scope_func_body;
    sfb[idx] = 0;
    st.n_scopes = idx + 1;
    st.cur_depth = st.cur_depth + 1;
    return 0;
}

// 标记第 idx 个作用域为「函数体根作用域」（唯一性检查边界）
ls_bit64 symtab_mark_func_body(SymTab *st, Sema *s){
    or (st.n_scopes == 0) { return 0; };
    ls_bit64 idx = st.n_scopes - 1;
    ls_bit64 *sfb[] = st.scope_func_body;
    sfb[idx] = 1;
    // 记录本次函数体的符号起点（此时形参已插入，所以起点要往前回退到形参首）
    ls_bit64 *chk[] = st.scope_start;
    s.func_sym_start = chk[idx];
    return 0;
}

// 在「当前作用域 → 函数体根作用域（含）」范围内按名字查符号
//   返回符号索引；未找到返回 -1
//   skip_node：跳过这个 AST 节点自己（调用方通常刚 insert 过，避免匹配到自己）
//   ⚠️ 作用域模型：pop_scope 只减 cur_depth、不回收 n_scopes；
//      所以同一个 depth 号会被**后面的函数重复使用**。
//      因此这里不能按 depth 逐层比，必须先定位「当前函数体根作用域」的符号起点，
//      只在这个下标之后查，才不会串到上一个函数的符号。
ls_bit64 symtab_lookup_in_func_body(SymTab *st, Sema *s, ls_bit64 name_ptr, ls_bit64 name_len,
                                    ls_bit64 skip_node){
    // func_sym_start 由 symtab_mark_func_body 在进入函数作用域时记下，
    //   只在这个下标之后查 → 天然不会串到上一个函数。
    ls_bit64 start = s.func_sym_start;
    or (start < 0) { return st.n_syms; };

    ls_bit64 *snn[] = st.sym_node;
    ls_bit64 *snl[] = st.sym_name_len;
    ls_bit64 *snp[] = st.sym_name_ptr;
    ls_bit64 found_idx = st.n_syms;
    ls_bit64 j = st.n_syms;
    ls_bit64 jj = 0;
    ls_bit64 hit1 = 0;
    ls_bit64 hit2 = 0;
    loop (; j > start ; j = j - 1 ; ;) {
        jj = j - 1;
        hit1 = 0;
        hit2 = 0;
        or (snn[jj] != skip_node) { hit1 = 1; };
        or (snl[jj] == name_len) { hit2 = 1; };
        or (hit1 == 1 && hit2 == 1) { or (util_str_eq(snp[jj], name_len, name_ptr, name_len) == 1) { found_idx = jj; }; };
        jj = jj + 0;
    }
    return found_idx;
}

// 补 const_val / has_const（4 参数，全寄存器传）
ls_bit64 symtab_set_const(SymTab *st, ls_bit64 idx,
                          ls_bit64 const_val, ls_bit64 has_const){
    ls_bit64 *scv[] = st.sym_const_val;
    ls_bit64 *shc[] = st.sym_has_const;
    scv[idx] = const_val;
    shc[idx] = has_const;
    return 0;
}

// 写模块级数组维度数（3 参数；0 = 非数组）
ls_bit64 symtab_set_dims_n(SymTab *st, ls_bit64 idx, ls_bit64 ndn){
    ls_bit64 *sdn[] = st.sym_dims_n;
    sdn[idx] = ndn;
    return 0;
}

// 补 scope（3 参数）
ls_bit64 symtab_set_scope(SymTab *st, ls_bit64 idx, ls_bit64 scope){
    ls_bit64 *ss[] = st.sym_scope;
    ss[idx] = scope;
    return 0;
}

// 补 type_node（3 参数，全寄存器传）
ls_bit64 symtab_set_type(SymTab *st, ls_bit64 idx, ls_bit64 type_node){
    ls_bit64 *stn[] = st.sym_type_node;
    stn[idx] = type_node;
    return 0;
}

ls_bit64 symtab_var_scope_ensure_cap(IrBuilder *ib){
    or (ib.n_scopes < ib.cap_scopes) { return 0; };
    ls_bit64 new_cap = ib.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = ib.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.scope_var_start = util_arr_grow_persistent(ib.scope_var_start, old_bytes, new_bytes);
    ib.scope_var_end   = util_arr_grow_persistent(ib.scope_var_end,   old_bytes, new_bytes);
    ib.cap_scopes = new_cap;
    return 0;
}

ls_bit64 symtab_var_scope_pop(IrBuilder *ib){
    or (ib.n_scopes == 0) { return 0; };
    ls_bit64 idx = ib.n_scopes - 1;
    ls_bit64 *se[] = ib.scope_var_end;
    se[idx] = ib.n_vars;
    ib.n_scopes = ib.n_scopes - 1;
    return 0;
}

ls_bit64 symtab_var_scope_push(IrBuilder *ib){
    symtab_var_scope_ensure_cap(ib);
    ls_bit64 idx = ib.n_scopes;
    ls_bit64 *ss[] = ib.scope_var_start;
    ls_bit64 *se[] = ib.scope_var_end;
    ss[idx] = ib.n_vars;
    se[idx] = ib.n_vars;
    ib.n_scopes = idx + 1;
    return 0;
}


/*
 * 区 6：类型
 * 边界：类型构造、类型相等/兼容、类型位宽、类型符号性、内置类型判定
 * 前缀：type_，跨类：type_parse_decl（类型+语法解析）
 */



ls_bit64 type_bits(TypeStr *t){
    or (t == 0) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_int_lit", 10) == 1) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_bit8", 7) == 1) { return 8; };
    or (util_str_eq(t.ptr, t.len, "ls_bit8_symbol", 14) == 1) { return 8; };
    or (util_str_eq(t.ptr, t.len, "ls_bit16", 8) == 1) { return 16; };
    or (util_str_eq(t.ptr, t.len, "ls_bit16_symbol", 15) == 1) { return 16; };
    or (util_str_eq(t.ptr, t.len, "ls_bit32", 8) == 1) { return 32; };
    or (util_str_eq(t.ptr, t.len, "ls_bit32_symbol", 15) == 1) { return 32; };
    or (util_str_eq(t.ptr, t.len, "ls_bit64", 8) == 1) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_bit64_symbol", 15) == 1) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_bit16_bit16", 14) == 1) { return 32; };
    or (util_str_eq(t.ptr, t.len, "ls_bit32_bit32", 14) == 1) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_bit1_bit8_bit23", 18) == 1) { return 32; };
    or (util_str_eq(t.ptr, t.len, "ls_bit1_bit11_bit52", 19) == 1) { return 64; };
    or (util_str_eq(t.ptr, t.len, "ls_bit64_bit64", 14) == 1) { return 64; };
    return 64;
}

ls_bit64 type_compat(TypeStr *a, TypeStr *b){
    or (a == 0 || b == 0) { return 1; };
    or (type_eq(a, b) == 1) { return 1; };

    /* ★ 与 C 版对齐：INT_LIT 和任何类型都兼容（C: if (a||b is ls_int_lit) return TRUE） */
    ls_bit64 a_intlit = util_str_eq(a.ptr, a.len, "ls_int_lit", 10);
    ls_bit64 b_intlit = util_str_eq(b.ptr, b.len, "ls_int_lit", 10);
    or (a_intlit == 1 || b_intlit == 1) { return 1; };

    ls_bit64 a_mem = (util_str_eq(a.ptr, a.len, "ls_mem", 6) == 1 && a.depth > 0);
    ls_bit64 b_mem = (util_str_eq(b.ptr, b.len, "ls_mem", 6) == 1 && b.depth > 0);
    or (a_mem == 1 && b.depth > 0) { return 1; };
    or (b_mem == 1 && a.depth > 0) { return 1; };
    or (a_mem == 1 && b_mem == 1) { return 1; };

    // 指针 vs 非指针：非指针是 ls_bit* 兼容（C 版 types_compatible 同款）
    or (a.depth > 0 && b.depth == 0) {
        or (b.len >= 6 && util_str_prefix(b.ptr, b.len, "ls_bit", 6) == 1) { return 1; };
    };
    or (b.depth > 0 && a.depth == 0) {
        or (a.len >= 6 && util_str_prefix(a.ptr, a.len, "ls_bit", 6) == 1) { return 1; };
    };

    or (a.depth > 0 && b.depth > 0) { return 1; };

    /* 整型之间兼容（含 ls_bool —— 变量初始化/赋值时 bool 与整数互通，
     * 与 C 版一致：C 侧根本不对 init/assign 做类型检查）。
     * ⚠️ ls_bool 不许当函数实参传给 ls_bit* 形参 —— 那条在 check_call_t
     *    里用 type_compat_strict 单独把关，不走这里。 */
    ls_bit64 a_int = (a.len >= 6 && util_str_prefix(a.ptr, a.len, "ls_bit", 6) == 1 &&
                      a.depth == 0 && a.is_float == 0);
    ls_bit64 b_int = (b.len >= 6 && util_str_prefix(b.ptr, b.len, "ls_bit", 6) == 1 &&
                      b.depth == 0 && b.is_float == 0);
    or (a_int == 1 && b_int == 1) { return 1; };

    /* ★ 2026-12-04：ls_bool 与整数互通（C 版能编 `return 1 > 0;`） */
    ls_bit64 a_boolv = (a.depth == 0 && a.is_float == 0 && util_str_eq(a.ptr, a.len, "ls_bool", 7) == 1);
    ls_bit64 b_boolv = (b.depth == 0 && b.is_float == 0 && util_str_eq(b.ptr, b.len, "ls_bool", 7) == 1);
    or (a_boolv == 1 && b_int == 1) { return 1; };
    or (b_boolv == 1 && a_int == 1) { return 1; };

    or (a.is_float == 1 && b.is_float == 1) { return 1; };

    // 浮点和整数兼容（C 版 F2I 允许）
    or (a.is_float == 1 && b.depth == 0 && b.len >= 6 && util_str_prefix(b.ptr, b.len, "ls_bit", 6) == 1) { return 1; };
    or (b.is_float == 1 && a.depth == 0 && a.len >= 6 && util_str_prefix(a.ptr, a.len, "ls_bit", 6) == 1) { return 1; };

    return 0;
}
ls_bit64 type_compat_strict(TypeStr *a, TypeStr *b);


/* 
 * 函数实参用：比 type_compat 严格 —— ls_bool 不能当数值实参传
 * 对齐 C 版 types_compatible 对 "ls_bool" vs "ls_bit64" 返回 false。 
 */


ls_bit64 type_compat_strict(TypeStr *a, TypeStr *b){
    or (a == 0 || b == 0) { return 1; };
    or (type_compat(a, b) != 1) { return 0; };
    /* 只有一侧是 ls_bool、另一侧是普通 ls_bitN 时禁止 */
    ls_bit64 a_bool = (a.depth == 0 && a.is_float == 0 &&
                       util_str_eq(a.ptr, a.len, "ls_bool", 7) == 1);
    ls_bit64 b_bool = (b.depth == 0 && b.is_float == 0 &&
                       util_str_eq(b.ptr, b.len, "ls_bool", 7) == 1);
    or (a_bool == 1 && b_bool == 1) { return 1; };
    or (a_bool == 1) {
        or (b.depth > 0) { return 0; };
        or (util_str_eq(b.ptr, b.len, "ls_int_lit", 10) == 1) { return 1; };
        return 0;
    };
    or (b_bool == 1) {
        or (a.depth > 0) { return 0; };
        or (util_str_eq(a.ptr, a.len, "ls_int_lit", 10) == 1) { return 1; };
        return 0;
    };
    return 1;
}

ls_bit64 type_eq(TypeStr *a, TypeStr *b){
    or (a == 0 || b == 0) { return 0; };
    or (a.depth != b.depth) { return 0; };
    or (a.len != b.len) { return 0; };
    or (util_str_eq(a.ptr, a.len, b.ptr, b.len) != 1) { return 0; };
    return 1;
}

TypeStr *type_from_ast(Parser *p, SymTab *st, ls_bit64 type_node){
    or (type_node == 0) {
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    or (ast_get_kind(p, type_node) != AST_TYPE) {
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    ls_bit64 name_ptr = ast_get_name_ptr(p, type_node);
    ls_bit64 name_len = ast_get_name_len(p, type_node);

    /* ← 新增：归一化（保留类型 → 基础类型） */
    or (util_str_eq(name_ptr, name_len, "ls_bit128", 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit128_symbol", 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit256", 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit256_symbol", 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit512", 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit512_symbol", 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit64_bit64", 14) == 1) {
        name_ptr = "ls_bit32_bit32"; name_len = 14;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit1_bit8_bit23", 18) == 1) {
        name_ptr = "ls_bit16_bit16"; name_len = 14;
    };
    or (util_str_eq(name_ptr, name_len, "ls_bit1_bit11_bit52", 19) == 1) {
        name_ptr = "ls_bit32_bit32"; name_len = 14;
    };
    
    ls_bit64 flags = ast_get_flags(p, type_node);
    ls_bit64 depth = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;    /* bit 0-3 = ptr_depth */

    
    // 如果 name 是 typedef，穿透到 base_type
    ls_bit64 tsym0 = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym0 < st.n_syms) {
        ls_bit64 tk0[] = st.sym_kind;
        or (tk0[tsym0] == SYM_TYPE) {
            ls_bit64 sn0[] = st.sym_node;
            ls_bit64 node0 = sn0[tsym0];
            or (node0 != 0 && ast_get_kind(p, node0) == AST_TYPEDEF_DECL) {
                ls_bit64 base_type = ast_get_child1(p, node0);
                TypeStr *base_ts = type_from_ast(p, st, base_type);
                or (base_ts != 0) {
                    return type_make(base_ts.ptr, base_ts.len,
                                         base_ts.depth + depth,
                                         base_ts.is_float, base_ts.is_struct);
                };
            };
        };
    };

    ls_bit64 is_float = 0;
    or (util_str_eq(name_ptr, name_len, "ls_bit16_bit16", 14) == 1 ||
        util_str_eq(name_ptr, name_len, "ls_bit32_bit32", 14) == 1) {
        is_float = 1;
    };

    ls_bit64 is_struct = 0;
    ls_bit64 tsym = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym < st.n_syms) {
        ls_bit64 tk[] = st.sym_kind;
        or (tk[tsym] == SYM_TYPE) {
            ls_bit64 sn2[] = st.sym_node;
            ls_bit64 node2 = sn2[tsym];
            or (node2 != 0 && ast_get_kind(p, node2) == AST_STRUCT_DECL) {
                is_struct = 1;
            };
        };
    };



    return type_make(name_ptr, name_len, depth, is_float, is_struct);
}


ls_bit64 type_is_builtin_name(ls_bit64 sp, ls_bit64 len){
    or (util_str_eq(sp, len, "ls_bit8", 7)) { return 1; };
    or (util_str_eq(sp, len, "ls_bool", 7)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit16", 8)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit32", 8)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64", 8)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit8_symbol", 14)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit16_symbol", 15)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit32_symbol", 15)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_symbol", 15)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit16_bit16", 14)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit32_bit32", 14)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_size", 13)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_symbol_size", 20)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_symbol_ptrdiff", 23)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_uintptr", 16)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_uint", 13)) { return 1; };   // 无符号 64 位
    or (util_str_eq(sp, len, "ls_bit64_symbol_intptr", 22)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit128", 9)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit128_symbol", 16)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit256", 9)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit256_symbol", 16)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit512", 9)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit512_symbol", 16)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit64_bit64", 14)) { return 1; };
    // 归一化别名（type_from_ast 会把它们归到上面这些，本身也属已知类型）
    or (util_str_eq(sp, len, "ls_bit1_bit8_bit23", 18)) { return 1; };
    or (util_str_eq(sp, len, "ls_bit1_bit11_bit52", 19)) { return 1; };
    // ls_mem：内存类型（type_parse_decl 有专门分支），也是已知类型
    or (util_str_eq(sp, len, "ls_mem", 6)) { return 1; };
    return 0;
}

// 类型名是否「已知」：内建/别名 OR 符号表里注册为 SYM_TYPE（struct/enum/typedef）
ls_bit64 type_name_is_known(Parser *p, SymTab *st, ls_bit64 name_ptr, ls_bit64 name_len){
    or (type_is_builtin_name(name_ptr, name_len) == 1) { return 1; };
    or (st == 0) { return 1; };   // 无符号表不校验（避免误报）
    ls_bit64 sj = symtab_lookup_global(st, name_ptr, name_len);
    or (sj < st.n_syms) {
        ls_bit64 *sk[] = st.sym_kind;
        or (sk[sj] == SYM_TYPE) { return 1; };
    };
    return 0;
}

// 类型名是否「无符号整数」——语义与 C 版 type_name_is_unsigned 一致。
// 与 main.ls 里 type_name_is_unsigned（只认名字含 "uint"）刻意不同。
ls_bit64 type_is_unsigned_strict(ls_bit64 tp, ls_bit64 tl){
    or (tl <= 0) { return 0; };
    // 1. 名字里带 "_symbol" → 有符号，排除
    ls_bit64 i = 0;
    loop (; i + 7 <= tl ; ; ;) {
        or (ls_char_at(tp, i) == 95 &&
            ls_char_at(tp, i + 1) == 115 &&
            ls_char_at(tp, i + 2) == 121 &&
            ls_char_at(tp, i + 3) == 109 &&
            ls_char_at(tp, i + 4) == 98 &&
            ls_char_at(tp, i + 5) == 111 &&
            ls_char_at(tp, i + 6) == 108) { return 0; };
        i = i + 1;
    }
    // 2. 浮点 / bool 不算无符号整数
    or (util_str_eq(tp, tl, "ls_bit16_bit16", 14) == 1)    { return 0; };
    or (util_str_eq(tp, tl, "ls_bit32_bit32", 14) == 1)    { return 0; };
    or (util_str_eq(tp, tl, "ls_bit1_bit8_bit23", 18) == 1)  { return 0; };
    or (util_str_eq(tp, tl, "ls_bit1_bit11_bit52", 19) == 1) { return 0; };
    or (util_str_eq(tp, tl, "ls_bit64_bit64", 14) == 1)    { return 0; };
    or (util_str_eq(tp, tl, "ls_bool", 7) == 1)            { return 0; };
    // 3. 无符号清单
    or (util_str_eq(tp, tl, "ls_bit8", 7) == 1)            { return 1; };
    or (util_str_eq(tp, tl, "ls_bit16", 8) == 1)           { return 1; };
    or (util_str_eq(tp, tl, "ls_bit32", 8) == 1)           { return 1; };
    or (util_str_eq(tp, tl, "ls_bit64", 8) == 1)           { return 1; };
    or (util_str_eq(tp, tl, "ls_bit64_uint", 13) == 1)     { return 1; };
    or (util_str_eq(tp, tl, "ls_bit64_uintptr", 16) == 1)  { return 1; };
    or (util_str_eq(tp, tl, "ls_bit64_size", 13) == 1)     { return 1; };
    or (util_str_eq(tp, tl, "ls_uint64", 9) == 1)          { return 1; };
    return 0;
}

// ============================================================
// 类型构造 / 判断
// ============================================================
TypeStr *type_make(ls_bit64 ptr, ls_bit64 len,
                       ls_bit64 depth, ls_bit64 is_float, ls_bit64 is_struct){
    ls_mem *tm = ls_alloc(40);
    TypeStr *t = tm;
    t.ptr = ptr;
    t.len = len;
    t.depth = depth;
    t.is_float = is_float;
    t.is_struct = is_struct;
    return t;
}

ls_bit64 type_name_is_unsigned(ls_bit64 tp, ls_bit64 tl){
    or (tl <= 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i + 3 < tl ; ; ;) {
        or (ls_char_at(tp, i) == 117 &&
            ls_char_at(tp, i + 1) == 105 &&
            ls_char_at(tp, i + 2) == 110 &&
            ls_char_at(tp, i + 3) == 116) { return 1; };
        i = i + 1;
    }
    return 0;
}

// 按类型名判断是否无符号整数（名字里带 uint）
// 类型名 → 位宽（字节）：1/2/4/8。非整数类型返回 0。
ls_bit64 type_name_width(ls_bit64 tp, ls_bit64 tl){
    or (tl <= 0) { return 0; };
    or (util_str_eq(tp, tl, "ls_bit8", 7) == 1)          { return 1; };
    or (util_str_eq(tp, tl, "ls_bit8_symbol", 14) == 1)  { return 1; };
    or (util_str_eq(tp, tl, "ls_bit16", 8) == 1)         { return 2; };
    or (util_str_eq(tp, tl, "ls_bit16_symbol", 15) == 1) { return 2; };
    or (util_str_eq(tp, tl, "ls_bit32", 8) == 1)         { return 4; };
    or (util_str_eq(tp, tl, "ls_bit32_symbol", 15) == 1) { return 4; };
    or (util_str_eq(tp, tl, "ls_bit64", 8) == 1)         { return 8; };
    or (util_str_eq(tp, tl, "ls_bit64_symbol", 15) == 1) { return 8; };
    or (util_str_eq(tp, tl, "ls_bit64_uint", 13) == 1)   { return 8; };
    or (util_str_eq(tp, tl, "ls_bit64_uintptr", 16) == 1){ return 8; };
    or (util_str_eq(tp, tl, "ls_bit64_size", 13) == 1)   { return 8; };
    or (util_str_eq(tp, tl, "ls_uint64", 9) == 1)        { return 8; };
    return 0;
}
ls_bit64 type_parse_decl(Parser *p);


// ============================================================
// 类型解析
// ============================================================
ls_bit64 type_parse_decl(Parser *p){

    ls_bit64 t = tok_cur_kind(p);

    /* const 前缀（唯一合法位置） */
    ls_bit64 is_const = 0;
    or (t == TOK_KW_CONST) {
        tok_advance(p);
        is_const = 1;
        t = tok_cur_kind(p);
    };

    /* void / ls_void：不能有 * 和 const */
    or (t == TOK_KW_LS_VOID) {
        or (is_const == 1) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "void/ls_void 不能有 const", 28);
            return 0;
        };
        tok_advance(p);
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        ls_bit64 tid = ast_new(p, AST_TYPE, line, col);
        ast_set_name(p, tid, "ls_void", 7);
        or (tok_cur_kind(p) == TOK_STAR) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "void/ls_void 不能有指针", 28);
            return 0;
        };
        or (tok_cur_kind(p) == TOK_LBRACKET) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "void/ls_void 不能是数组", 28);
            return 0;
        };
        return tid;
    };

    /* ls_mem：至少一个 * */
    or (t == TOK_KW_LS_MEM) {
        ls_bit64 line__2 = tok_cur_line(p);
        ls_bit64 col__2 = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 tid__2 = ast_new(p, AST_TYPE, line__2, col__2);
        ast_set_name(p, tid__2, "ls_mem", 6);
        ls_bit64 flags = 0;
        or (is_const == 1) { flags = flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
        ls_bit64 depth = 0;

        loop (; tok_cur_kind(p) == TOK_STAR ; ; ;) {
            tok_advance(p);
            depth = depth + 1;
        }
        or (depth == 0) {
            err_parser_set(p, line__2, col__2,
                      "ls_mem 后必须跟至少一个 '*'", 35);
            return 0;
        };
        ast_set_flags(p, tid__2, flags + depth);   // ← ptr_depth 在 bit 0-3
        return tid__2;
    };

    or (t != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected type name", 17);
        return 0;
    };
    ls_bit64 line__3 = tok_cur_line(p);
    ls_bit64 col__3 = tok_cur_col(p);
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);
    ls_bit64 tid__3 = ast_new(p, AST_TYPE, line__3, col__3);
    ast_set_name(p, tid__3, name_ptr, name_len);
    ls_bit64 base_flags = 0;
    or (is_const == 1) { base_flags = base_flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
    ast_set_flags(p, tid__3, base_flags);

    /* 禁止 const 出现在类型名后 */
    or (tok_cur_kind(p) == TOK_KW_CONST) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                  "const 必须出现在声明第一位（'const T ...'），不能出现在类型名后", 85);
        return 0;
    };

    /* 指针：* / ** / ... */
    loop (; tok_cur_kind(p) == TOK_STAR ; ; ;) {
        tok_advance(p);
        ls_bit64 f0 = ast_get_flags(p, tid__3);
        ast_set_flags(p, tid__3, f0 + 1);   // ← ptr_depth++，bit 0-3
    }

    /* 数组 */
    ls_bit64 dims[8];
    ls_bit64 di = 0;
    loop (; di < 8 ; di = di + 1; ;) {
        dims[di] = 0;
        di = di + 1;
    }
    ls_bit64 n_dims = 0;
    ls_bit64 array_size = 0;

    loop (; tok_cur_kind(p) == TOK_LBRACKET ; ; ;) {
        tok_advance(p);
        or (tok_cur_kind(p) == TOK_RBRACKET) {
            tok_advance(p);
            // 动态数组 []：n_dims = 0，array_size = -1（哨兵）
            array_size = 0 - 1;
            loopStop;
        };
        or (tok_cur_kind(p) == TOK_INT_LIT) {
            ls_bit64 sz = tok_cur_int(p);
            tok_advance(p);
            tok_expect(p, TOK_RBRACKET, "expected ']'", 10);
            or (n_dims < 8) {
                dims[n_dims] = sz;
                n_dims = n_dims + 1;
            };
        };
    }

    // 计算 array_size（各维乘积）
    or (n_dims > 0 && array_size != 0 - 1) {
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < n_dims ; ; ;) {
            total = total * dims[k];
            k = k + 1;
        }
        array_size = total;
    };

    array_set_n_dims(p, tid__3, 0);
    array_set_size(p, tid__3, 0);
    or (n_dims > 0) {
        ls_bit64 k__2 = 0;
        loop (; k__2 < n_dims ;; ;) {
            array_set_dim(p, tid__3, k__2, dims[k__2]);
            k__2 = k__2 + 1;
        }
        array_set_n_dims(p, tid__3, n_dims);
        array_set_size(p, tid__3, array_size);
    };
    return tid__3;
}


/*
 * 区 7：变量
 * 边界：变量声明解析/检查/构建、变量查找、变量类型登记、var_map（局部变量 → vreg 映射）
 * 前缀：var_，跨类：var_array_struct_*（变量+数组+结构体）
 */

ls_bit64 var_array_struct_build_decl(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：顶层分发（分类 → 分流到 5 个分支实现）
ls_bit64 var_array_struct_build_decl(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);
    ls_bit64 vtype_saved = vtype;
    
    ls_bit64 n_dims = 0;
    ls_bit64 is_ptr = 0;
    ls_bit64 array_size = 0;

    or (vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        n_dims = array_get_n_dims(p, vtype);
        array_size = array_get_size(p, vtype);
        ls_bit64 flags = ast_get_flags(p, vtype);
        or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };

    };

    // 登记「变量名 → 声明类型名」，供 expr_operator_build_binary 判断无符号
    or (vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE && is_ptr == 0) {
        ls_bit64 dtp = ast_get_name_ptr(p, vtype);
        ls_bit64 dtl = ast_get_name_len(p, vtype);
        diag_record(name_ptr, name_len, dtp, dtl);
    };

    // 动态数组 T x[]（array_size == -1）：对齐 C 版，
    // 先 vreg = 0，有初值再 vreg = init，然后 push_pointer

    ls_bit64 vkind = var_classify_decl_kind(ib, ast_id);
    or (vkind == VAR_KIND_DYNAMIC_ARRAY) { return array_build_dynamic(ib, ast_id); };
    or (vkind == VAR_KIND_STATIC_ARRAY)  { return array_build_static(ib, ast_id); };
    or (vkind == VAR_KIND_STRUCT_PTR)    { return struct_build_var_pointer(ib, ast_id); };
    or (vkind == VAR_KIND_STRUCT_VAL)    { return struct_build_var_entity(ib, ast_id); };
    return var_build_scalar(ib, ast_id);
}
ls_bit64 var_classify_decl_kind(IrBuilder *ib, ls_bit64 ast_id);

// 变量声明分类：返回 VAR_KIND_*（-1 表示非类型声明）
ls_bit64 var_classify_decl_kind(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    or (vtype == 0 || ast_get_kind(p, vtype) != AST_TYPE) { return VAR_KIND_SCALAR; };

    ls_bit64 n_dims = array_get_n_dims(p, vtype);
    ls_bit64 array_size = array_get_size(p, vtype);
    ls_bit64 flags = ast_get_flags(p, vtype);
    ls_bit64 is_ptr = 0;
    or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };

    or (array_size == 0 - 1) { return VAR_KIND_DYNAMIC_ARRAY; };
    or (array_size > 0) { return VAR_KIND_STATIC_ARRAY; };

    // 是结构体？（查全局符号表，typedef 穿透）
    ls_bit64 tname_ptr = ast_get_name_ptr(p, vtype);
    ls_bit64 tname_len = ast_get_name_len(p, vtype);
    SymTab *st = ib.st;
    ls_bit64 is_struct = 0;
    or (st != 0) {
        ls_bit64 sj = symtab_lookup_global(st, tname_ptr, tname_len);
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == SYM_TYPE) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 *stn4[] = st.sym_type_node;
                ls_bit64 snode = sn[sj];
                Parser *sp4 = p;
                ls_bit64 sp4v = stn4[sj];
                or (sp4v != 0) { sp4 = sp4v; };
                or (snode != 0 && ast_get_kind(sp4, snode) == AST_STRUCT_DECL) {
                    is_struct = 1;
                };
            };
        };
    };

    or (is_struct == 1 && is_ptr == 1) { return VAR_KIND_STRUCT_PTR; };
    or (is_struct == 1) { return VAR_KIND_STRUCT_VAL; };
    return VAR_KIND_SCALAR;
}
ls_bit64 var_lookup_struct_sym(IrBuilder *ib, ls_bit64 vtype);


// 查 vtype 指向的结构体符号索引（1-based；0 = 非结构体）
ls_bit64 var_lookup_struct_sym(IrBuilder *ib, ls_bit64 vtype){
    Parser *p = ib.p;
    or (vtype == 0 || ast_get_kind(p, vtype) != AST_TYPE) { return 0; };
    ls_bit64 tname_ptr = ast_get_name_ptr(p, vtype);
    ls_bit64 tname_len = ast_get_name_len(p, vtype);
    SymTab *st = ib.st;
    or (st == 0) { return 0; };
    ls_bit64 sj = symtab_lookup_global(st, tname_ptr, tname_len);
    or (sj >= st.n_syms) { return 0; };
    ls_bit64 *sk[] = st.sym_kind;
    or (sk[sj] != SYM_TYPE) { return 0; };
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 *stn4[] = st.sym_type_node;
    ls_bit64 snode = sn[sj];
    Parser *sp4 = p;
    ls_bit64 sp4v = stn4[sj];
    or (sp4v != 0) { sp4 = sp4v; };
    or (snode == 0 || ast_get_kind(sp4, snode) != AST_STRUCT_DECL) { return 0; };
    return sj;
}
ls_bit64 array_build_dynamic(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：动态数组 T x[]（array_size == -1）
ls_bit64 array_build_dynamic(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);

    ls_bit64 dvreg = ir_new_vreg(ib, ib.current_func);
    ir_emit_mov_imm(ib, ib.current_func, dvreg, 0);
    or (init != 0) {
        ls_bit64_symbol dinit = expr_build(ib, init);
        or (dinit >= 0) {
            ir_emit_mov(ib, ib.current_func, dvreg, dinit);
        };
    };
    var_insert(ib, name_ptr, name_len, dvreg, 1, 8, 0, 0);
    return 0;
}
ls_bit64 array_build_static(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：静态数组 T x[N] / T x[N][M]
ls_bit64 array_build_static(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);
    ls_bit64 n_dims = 0;
    ls_bit64 array_size = 0;
    or (vtype != 0 && ast_get_kind(p, vtype) == AST_TYPE) {
        n_dims = array_get_n_dims(p, vtype);
        array_size = array_get_size(p, vtype);
    };

    // 分配连续块
    ls_bit64 vreg_block = ir_new_vreg(ib, ib.current_func);
    ir_set_vreg_size(ib, ib.current_func, vreg_block, array_size * 8);
    ls_bit64 vreg_ptr = ir_new_vreg(ib, ib.current_func);
    ir_emit_addr(ib, ib.current_func, vreg_ptr, vreg_block);

    // 清零
    ls_bit64 ci = 0;
    loop (; ci < array_size ; ; ;) {
        ls_bit64 addr_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_add_imm(ib, ib.current_func, addr_v, vreg_ptr, ci * 8);
        ls_bit64 zero = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, zero, 0);
        ir_emit_store(ib, ib.current_func, addr_v, zero);
        ci = ci + 1;
    }

    // 维度块
    ls_mem *dblk = ls_alloc(64);
    ls_bit64 *dblk_arr[] = dblk;
    ls_bit64 di = 0;
    loop (; di < 8 ; ; ;) {
        ls_bit64 val = 0;
        or (di < n_dims) { val = array_get_dim(p, vtype, di); };
        dblk_arr[di] = val;
        di = di + 1;
    }

    // var_insert 返回 var_idx，再 var_set_array 补充维度
    ls_bit64 vidx = var_insert(ib, name_ptr, name_len, vreg_ptr, 0, 8, 0, 0);
    var_set_array(ib, vidx, n_dims, dblk);

    return 0;
}
ls_bit64 struct_build_var_pointer(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：结构体指针 T *p
ls_bit64 struct_build_var_pointer(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);
    ls_bit64 struct_sym = var_lookup_struct_sym(ib, vtype);

    // 对齐 C 版：有 init 时不预先清零（少一条 MOV_imm，寄存器分配才一致）
    ls_bit64 pv = ir_new_vreg(ib, ib.current_func);
    or (init == 0) {
        ir_emit_mov_imm(ib, ib.current_func, pv, 0);
    };
    ls_bit64 vidx2 = var_insert(ib, name_ptr, name_len, pv, 1, 8, 0, 0);
    ls_bit64 *vip2[] = ib.var_is_pointer;
    ls_bit64 *vvr2[] = ib.var_vreg;
    vvr2[vidx2] = pv;
    vip2[vidx2] = 1;
    // init 表达式（如 ls_env_create(1)）在下面通用流程里赋值
    or (init != 0) {
        ls_bit64_symbol iv = expr_build(ib, init);
        or (iv >= 0) { ir_emit_mov(ib, ib.current_func, pv, iv); };
    };
    var_set_struct(ib, vidx2, struct_sym);
    return 0;
}
ls_bit64 struct_build_var_entity(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：结构体实体 T p
ls_bit64 struct_build_var_entity(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);
    ls_bit64 struct_sym = var_lookup_struct_sym(ib, vtype);

        // 结构体：分配数据块，块大小 = struct_size
    SymTab *st2 = ib.st;
    ls_bit64 *sn2[] = st2.sym_node;
    ls_bit64 *stn5[] = st2.sym_type_node;
    ls_bit64 s_ast = 0;
    or (1) { s_ast = sn2[struct_sym]; };
    Parser *sp5 = p;
    ls_bit64 sp5v = stn5[struct_sym];
    or (sp5v != 0) { sp5 = sp5v; };
    ls_bit64 struct_size = 0;
    ls_bit64 nf = ast_child_count(sp5, s_ast);
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 fld = ast_child(sp5, s_ast, fi);
        or (ast_get_kind(sp5, fld) == AST_VAR_DECL) {
            // 字段是定长数组 a[N] 时，占 N*8 字节（维度存在 ftype 上）
            ls_bit64 fsz = 8;
            ls_bit64 ftype_id = ast_get_child1(sp5, fld);
            or (ftype_id != 0) {
                ls_bit64 asz = array_get_size(sp5, ftype_id);
                or (asz > 0) { fsz = asz * 8; };
            };
            struct_size = struct_size + fsz;
        };
        fi = fi + 1;
    }
    or (struct_size == 0) { struct_size = 8; };

    ls_bit64 vreg_block = ir_new_vreg(ib, ib.current_func);
    ir_set_vreg_size(ib, ib.current_func, vreg_block, struct_size);
    ls_bit64 vreg_ptr = ir_new_vreg(ib, ib.current_func);
    ir_emit_addr(ib, ib.current_func, vreg_ptr, vreg_block);

    ls_bit64 vidx = var_insert(ib, name_ptr, name_len, vreg_ptr, 0, 8, 0, 0);
    var_set_struct(ib, vidx, struct_sym);
    return 0;

}
ls_bit64 var_build_scalar(IrBuilder *ib, ls_bit64 ast_id);


// 变量声明：标量（含指针标量 / 浮点 / 无符号 / 窄类型 / 变量契约）
ls_bit64 var_build_scalar(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 vtype = ast_get_child1(p, ast_id);
    ls_bit64 init  = ast_get_child2(p, ast_id);
    ls_bit64 vtype_saved = vtype;
    ls_bit64 is_ptr = 0;
    or (vtype != 0 && ast_get_kind(p, vtype) == AST_TYPE) {
        ls_bit64 flags = ast_get_flags(p, vtype);
        or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };
    };

    // 判断类型是否浮点
    ls_bool is_float = LS_FALSE;
    or (vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        ls_bit64 tname_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 tname_len = ast_get_name_len(p, vtype);
        or (util_str_eq(tname_ptr, tname_len, "ls_bit16_bit16", 14) == 1 ||
            util_str_eq(tname_ptr, tname_len, "ls_bit32_bit32", 14) == 1 ||
            util_str_eq(tname_ptr, tname_len, "ls_bit1_bit8_bit23", 18) == 1 ||
            util_str_eq(tname_ptr, tname_len, "ls_bit1_bit11_bit52", 19) == 1 ||
            util_str_eq(tname_ptr, tname_len, "ls_bit64_bit64", 14) == 1) {
            is_float = LS_TRUE;
        };
    };


    // 变量契约初始化：init 是 AST_VAR_CONTRACT 节点，不能直接 expr_build
    ls_bit64 init_is_contract = 0;
    or (init != 0) {
        or (ast_get_kind(p, init) == AST_VAR_CONTRACT) { init_is_contract = 1; };
    };

    // 普通变量（含指针变量）
    ls_bit64 vreg = ir_new_vreg(ib, ib.current_func);
    or (init != 0 && init_is_contract == 0) {
        ls_bit64_symbol src = expr_build(ib, init);
        or (src >= 0) {
            or (is_float == 1) {
                ir_emit_float_mov(ib, ib.current_func, vreg, src);
                ir_vreg_set_float(ib, ib.current_func, vreg);
            };
            or (is_float == 0) {
                // ★ 浮点初值赋给整数变量必须 F2I，否则搬的是位模式
                or (ir_vreg_get_float(ib, ib.current_func, src) == 1) {
                    ir_emit_float_to_int(ib, ib.current_func, vreg, src);
                };
                or (ir_vreg_get_float(ib, ib.current_func, src) == 0) {
                    ir_emit_mov(ib, ib.current_func, vreg, src);
                    or (ir_vreg_get_unsigned(ib, ib.current_func, src) == 1) {
                        ir_vreg_set_unsigned(ib, ib.current_func, vreg, 1);
                    };
                };
            };
        };
    };
    or (init == 0 || init_is_contract == 1) {
        ir_emit_mov_imm(ib, ib.current_func, vreg, 0);
    };
    // 无论有没有 init，都要写入浮点标记（否则读到未初始化块）
    or (is_float == 1) { ir_vreg_set_float_v(ib, ib.current_func, vreg, 1); };
    or (is_float == 0) { ir_vreg_set_float_v(ib, ib.current_func, vreg, 0); };

    // 无符号类型标记
    // ★ 必须用 type_is_unsigned_strict（与 C 版 type_name_is_unsigned 语义一致）：
    //   旧的 type_name_is_unsigned 只认名字里含 "uint"，而无名语言的无符号类型叫
    //   ls_bit8/16/32/64（没有 "uint"）→ 自举版里这些全被当成有符号，
    //   生成的比较变成 setg/setl、除法变成 idivq，与 C 版不一致，
    //   导致第 1 层自举产物和 C 版编出来的二进制行为不同（层 1 跑挂）。
    or (is_float == 0 && is_ptr == 0 &&
        vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        ls_bit64 un_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 un_len = ast_get_name_len(p, vtype);
        or (type_is_unsigned_strict(un_ptr, un_len) == 1) {
            ir_vreg_set_unsigned(ib, ib.current_func, vreg, 1);
        };
    };

    // ★ 窄整数类型（ls_bit8/16/32）必须按声明宽度截断/扩展。
    //   否则 `ls_bit8 t = 300;` 会原样存 300，与 C 的 (uint8_t)300=44 不符。
    //   浮点和指针不做（指针宽度恒 8，浮点是另一套寄存器语义）。
    or (is_float == 0 && is_ptr == 0 &&
        vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        ls_bit64 w_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 w_len = ast_get_name_len(p, vtype);
        ls_bit64 dw = type_name_width(w_ptr, w_len);
        or (dw > 0 && dw < 8) {
            ls_bit64 is_uns = 1;
            or (type_is_unsigned_strict(w_ptr, w_len) == 1) { is_uns = 0; };
            ir_emit_trunc(ib, ib.current_func, vreg, vreg, dw, is_uns);
            // 登记宽度：后续 `t = 300` 也要截断
            ir_vreg_set_width(ib, ib.current_func, vreg, dw);
        };
    };

    // 查类型是不是 struct（指针或值类型）
    ls_bit64 var_struct_sym = 0;
    or (vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        ls_bit64 tn_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 tn_len = ast_get_name_len(p, vtype);
        SymTab *st_v = ib.st;
        or (st_v != 0) {
            ls_bit64 sj = symtab_lookup_global(st_v, tn_ptr, tn_len);
            or (sj < st_v.n_syms) {
                ls_bit64 *sk_v[] = st_v.sym_kind;
                or (sk_v[sj] == SYM_TYPE) {
                    ls_bit64 *sn_v[] = st_v.sym_node;
                    ls_bit64 snode = sn_v[sj];
                    or (snode != 0 && ast_get_kind(p, snode) == AST_STRUCT_DECL) {
                        var_struct_sym = sj + 1;
                    };
                };
            };
        };
    };
    ls_bit64 is_ptr_saved = is_ptr;
    ls_bit64 var_struct_sym_saved = var_struct_sym;

    /* 按类型算 elem_size */
    ls_bit64 elem_size = 8;
    or (is_ptr_saved == 1 && vtype != 0 && ast_get_kind(p, vtype_saved) == AST_TYPE) {
        ls_bit64 t_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 t_len = ast_get_name_len(p, vtype);
        or (util_str_eq(t_ptr, t_len, "ls_bit8", 7) == 1 ||
            util_str_eq(t_ptr, t_len, "ls_bit8_symbol", 14) == 1) { elem_size = 1; };
        or (util_str_eq(t_ptr, t_len, "ls_bit16", 8) == 1 ||
            util_str_eq(t_ptr, t_len, "ls_bit16_symbol", 15) == 1) { elem_size = 2; };
        or (util_str_eq(t_ptr, t_len, "ls_bit32", 8) == 1 ||
            util_str_eq(t_ptr, t_len, "ls_bit32_symbol", 15) == 1) { elem_size = 4; };
    };

    var_insert8(ib, name_ptr, name_len, vreg, is_ptr_saved, var_struct_sym_saved, elem_size, 0);

    /* 变量契约 T x = @(P)(E);
       ★ 顺序：先登记 vreg（上面已做）→ 再求初始值写回 → 最后求谓词（谓词可引用 x） */
    or (init_is_contract == 1) {
        ls_bit64 vc_init = ast_child(p, init, 1);
        or (vc_init != 0) {
            ls_bit64_symbol iv = expr_build(ib, vc_init);
            or (iv >= 0) {
                or (is_ptr_saved == 1) {
                    ir_emit_mov(ib, ib.current_func, vreg, iv);
                };
                or (is_ptr_saved == 0) {
                    ir_emit_mov(ib, ib.current_func, vreg, iv);
                };
            };
        };
        contract_var_build(ib, init, name_ptr, name_len);
    };
    return 0;
}


// 把「前缀 + 变量名 + 后缀」拼成一条错误消息，再登记（err_sema_add 只收一段）
//   pre / suf 是字面量（带 '\0'，按 strlen 取长度）；
//   name_ptr 是源码里的标识符（不带 '\0'，**必须按 name_len 取**）。
//
//   ⚠️ 两个坑（都踩过）：
//   1) ls_alloc 的块按「8 字节步进」索引，不能 buf[i]=字节 拼字符（会留 '\0' 截断）；
//   2) ls_strcat 不保证写回原指针，这里一律用 ls_memcpy 按字节拼。
ls_bit64 symtab_err_with_name(Sema *s, Parser *p, ls_bit64 line, ls_bit64 col,
                              ls_bit64 pre_ptr, ls_bit64 pre_len,
                              ls_bit64 name_ptr, ls_bit64 name_len,
                              ls_bit64 suf_ptr, ls_bit64 suf_len){
    ls_bit64 pre_l = ls_strlen(pre_ptr);
    ls_bit64 suf_l = ls_strlen(suf_ptr);
    ls_bit64 total = pre_l + name_len + suf_l;

    ls_bit64 mb = ls_alloc(1024);
    ls_memcpy(mb, pre_ptr, pre_l);
    ls_memcpy(mb + pre_l, name_ptr, name_len);
    ls_memcpy(mb + pre_l + name_len, suf_ptr, suf_l);
    ls_bit64 *raw[] = mb;
    raw[total] = 0;

    err_sema_add(s, line, col, mb, total);
    return 0;
}

// 函数体内命名唯一性检查（与 C 版 sema.c 对齐）
//   规则：形参 / 局部变量 / 常量，无论嵌套多少层都不许重名；也不许与全局同名。
ls_bit64 symtab_check_redecl_local(Sema *s, Parser *p, ls_bit64 stmt,
                                   ls_bit64 name_ptr, ls_bit64 name_len,
                                   ls_bit64 vtype, ls_bit64 kind){
    SymTab *st = s.st;
    or (st == 0) { return 0; };
    or (st.cur_depth == 0) { return 0; };   // 模块级不走这里

    ls_bit64 line = ast_get_line(p, stmt);
    ls_bit64 col = ast_get_col(p, stmt);

    // 1) 与全局同名 → 报错（连山不做遮蔽）
    ls_bit64 gj = symtab_lookup_global(st, name_ptr, name_len);
    or (gj < st.n_syms) {
        ls_bit64 *gn[] = st.sym_node;
        or (gn[gj] != stmt) {
            err_sema_add(s, line, col, "全局、局部变量名有重名", 33);
        };
    };

    // 2) 函数体内（形参 + 任意层局部）同名 → 报错
    // ⚠️ ls_bit64 是无符号，不能用 < 0 判失败 → 失败统一返回 n_syms
    ls_bit64 pj = symtab_lookup_in_func_body(st, s, name_ptr, name_len, stmt);
    or (pj >= st.n_syms) { return 0; };
    ls_bit64 *pn[] = st.sym_node;
    or (pn[pj] == stmt) { return 0; };
    ls_bit64 *pk[] = st.sym_kind;

    or (pk[pj] == SYM_PARAM) {
        symtab_err_with_name(s, p, line, col,
                             "局部变量 '", 14,
                             name_ptr, name_len,
                             "' 与形参名字相同（无论在那一层，必须保障命名的唯一性）", 80);
        return 0;
    };

    // 数组重名专门文案
    ls_bit64 is_arr = 0;
    or (ast_get_kind(p, vtype) == AST_TYPE) {
        or (array_get_n_dims(p, vtype) > 0) { is_arr = 1; };
    };
    or (is_arr == 1) {
        err_sema_add(s, line, col, "数组名重名", 15);
        return 0;
    };
    symtab_err_with_name(s, p, line, col,
                         "函数体内有重名 '", 23,
                         name_ptr, name_len,
                         "'（无论在那一层，必须保障命名的唯一性）", 58);
    return 0;
}

ls_bit64 var_array_struct_check_decl_local(Sema *s, Parser *p, ls_bit64 stmt){
    ls_bit64 name_ptr = ast_get_name_ptr(p, stmt);
    ls_bit64 name_len = ast_get_name_len(p, stmt);
    ls_bit64 vtype = ast_get_child1(p, stmt);
    ls_bit64 init = ast_get_child2(p, stmt);
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or (ast_get_kind(p, init) == AST_INT_LIT) {
            const_val = ast_get_int(p, init);
            has_const = 1;
        };
    };

    // 初始化类型匹配
    //   ⚠️ 与 C 版对齐：C 侧 sema.c 对变量初始化**不做**类型检查
    //   （大量历史写法如 ls_bit64 x = bool_expr、ls_bit64 *arr[] = struct.ptr_field 会误报）。
    //   函数实参检查仍保留（见 func_expr_check_call）。
    //   仍然调用 expr_check，保证 init 表达式本身被检查、副作用类型不被跳过。
    or (init != 0) {
        expr_check(s, p, init);
    };

    ls_bit64 flags = ast_get_flags(p, stmt);
    ls_bit64 is_const = flags & AST_FLAG_VAR_IS_CONST;    /* bit 0 = is_const（VAR_DECL 的 flags） */
    ls_bit64 kind = SYM_VAR;
    or (is_const == 1) { kind = SYM_CONST; };

    // 函数体内命名必须唯一（与 C 版 sema 对齐）：
    //   形参 / 局部变量 / 常量，无论嵌套多少层都不许重名；也不许与全局同名。
    symtab_check_redecl_local(s, p, stmt, name_ptr, name_len, vtype, kind);

    // ★ 未定义类型拦截（对齐 C 版 sema.c resolve_type 返回 NULL → "声明没有找到"）
    or (vtype != 0 && ast_get_kind(p, vtype) == AST_TYPE) {
        ls_bit64 tn_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 tn_len = ast_get_name_len(p, vtype);
        or (type_name_is_known(p, s.st, tn_ptr, tn_len) == 0) {
            ls_bit64 mb = ls_alloc(512);
            ls_memcpy(mb, "声明没有找到 '", 20);
            ls_memcpy(mb + 20, tn_ptr, tn_len);
            ls_memcpy(mb + 20 + tn_len, "'", 1);
            ls_bit64 *raw[] = mb;
            raw[21 + tn_len] = 0;
            err_sema_add(s, ast_get_line(p, vtype), ast_get_col(p, vtype),
                           mb, 21 + tn_len);
        };
    };

    symtab_insert(s.st, kind, name_ptr, name_len, stmt, vtype, const_val, has_const);

    /* 变量契约 T x = @(P)(E);
       ★ 必须登记完 x 再检查谓词（谓词会引用 x 自己） */
    or (init != 0) {
        or (ast_get_kind(p, init) == AST_VAR_CONTRACT) {
            contract_var_check(s, p, init, name_ptr, name_len);
        };
    };
    return 0;
}


ls_bit64 var_array_struct_check_decl_s1(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = ast_get_name_ptr(p, d);
    ls_bit64 name_len = ast_get_name_len(p, d);
    ls_bit64 init = ast_get_child2(p, d);
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or (ast_get_kind(p, init) == AST_INT_LIT) {
            const_val = ast_get_int(p, init);
            has_const = 1;
        };
    };
    /* v2.0 修：原来一律插 SYM_CONST，导致普通变量也被判
     *   「不可赋值」。按 flags 的 bit0（AST_FLAG_VAR_IS_CONST）区分。 */
    ls_bit64 flags = ast_get_flags(p, d);
    ls_bit64 kind = SYM_VAR;
    or ((flags & AST_FLAG_VAR_IS_CONST) != 0) { kind = SYM_CONST; };
    /* v2.0 修：type_node 必须传 child1（AST_TYPE 节点），
     *   否则 check_member_t 拿不到变量类型 → 全部误报
     *   "member access on non-struct"。 */
    ls_bit64 vtype = ast_get_child1(p, d);
    // ★ 未定义类型拦截（对齐 C 版 sema.c resolve_type 返回 NULL → "声明没有找到"）
    //   类型节点名既非内建/别名、也不在符号表注册为 SYM_TYPE → 报错
    or (vtype != 0 && ast_get_kind(p, vtype) == AST_TYPE) {
        ls_bit64 tn_ptr = ast_get_name_ptr(p, vtype);
        ls_bit64 tn_len = ast_get_name_len(p, vtype);
        or (type_name_is_known(p, st, tn_ptr, tn_len) == 0) {
            ls_bit64 mb = ls_alloc(512);
            ls_memcpy(mb, "声明没有找到 '", 20);
            ls_memcpy(mb + 20, tn_ptr, tn_len);
            ls_memcpy(mb + 20 + tn_len, "'", 1);
            ls_bit64 *raw[] = mb;
            raw[21 + tn_len] = 0;
            err_parser_set(p, ast_get_line(p, vtype), ast_get_col(p, vtype),
                           mb, 21 + tn_len);
        };
    };
    symtab_insert(st, kind, name_ptr, name_len, d, vtype, const_val, has_const);
    return 0;
}
ls_bit64 var_array_struct_parse_decl_c_style(Parser *p ,ls_bit64 is_const);


/* C 风格变量声明：type name [= init]; */
ls_bit64 var_array_struct_parse_decl_c_style(Parser *p ,ls_bit64 is_const){

    ls_bit64 type = type_parse_decl(p);
    or (type == 0) { return 0; };

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected variable name", 22);
        return 0;
    };
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    /* 数组维度 name[N][M] 或 name[]（存到 AST_TYPE） */
    ls_bit64 d_dims[8];
    ls_bit64 d_di = 0;
    loop (; d_di < 8 ; ;) { d_dims[d_di] = 0; d_di = d_di + 1; }
    ls_bit64 d_n_dims = 0;
    ls_bit64 d_is_dynamic = 0;

    loop (; tok_cur_kind(p) == TOK_LBRACKET ; ; ;) {
        tok_advance(p);
        or (tok_cur_kind(p) == TOK_RBRACKET) {
            tok_advance(p);
            d_is_dynamic = 1;
            loopStop;
        };
        or (tok_cur_kind(p) == TOK_INT_LIT) {
            ls_bit64 sz = tok_cur_int(p);
            tok_advance(p);
            tok_expect(p, TOK_RBRACKET, "expected ']'", 10);
            or (d_n_dims < 8) {
                d_dims[d_n_dims] = sz;
                d_n_dims = d_n_dims + 1;
            };
        };
    }

    // 写 type：array_size / n_dims / array_dims（照 C 版）
    array_set_n_dims(p, type, 0);
    array_set_size(p, type, 0);
    or (d_is_dynamic == 1) {
        array_set_size(p, type, 0 - 1);
    };
    or (d_n_dims > 0 && d_is_dynamic == 0) {
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < d_n_dims ; ;) { total = total * d_dims[k]; k = k + 1; }
        k = 0;
        loop (; k < d_n_dims ; ; ;) {
            array_set_dim(p, type, k, d_dims[k]);
            k = k + 1;
        }
        array_set_n_dims(p, type, d_n_dims);
        array_set_size(p, type, total);
    };

    ls_bit64 init = 0;
    or (tok_cur_kind(p) == TOK_ASSIGN) {
        tok_advance(p);
        /* '=' 后遇 @：按守门员分类分派
           @(       → 变量契约 T x = @(P)(E);
           @名字(   → 函数契约当表达式用 T x = @funA(...);
           @return  → 非法 */
        or (tok_cur_kind(p) == TOK_AT) {
            ls_bit64 nk = tok_peek_kind(p, 1);
            or (nk == TOK_LPAREN) { init = contract_var_parse(p); };
            or (nk == TOK_IDENT && tok_peek_kind(p, 2) == TOK_LPAREN) {
                init = contract_func_parse_call(p);
            };
            or (init == 0) {
                err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                             "非法的 '@'：返回契约不能出现在变量初始值里", 61,
                             "正确写法：T x = @(条件)(初值); 或 T x = @funA(传参);", 64);
                return 0;
            };
        };
        or (tok_cur_kind(p) != TOK_AT && init == 0) {
            init = expr_parse(p);
        };
        or (init == 0) { return 0; };
    };

    tok_expect(p, TOK_SEMI, "expected ';'", 10);

    ls_bit64 vid = ast_new(p,AST_VAR_DECL, line, col);
    ast_set_name(p, vid, name_ptr, name_len);
    ast_set_child1(p, vid, type);
    or (init != 0) { ast_set_child2(p, vid, init); };
    or (is_const == 1) {
        ls_bit64 f0 = ast_get_flags(p, vid);
        ast_set_flags(p, vid, f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}
ls_bit64 var_array_struct_parse_decl_c_style_no_semi(Parser *p,ls_bit64 is_const);


/* C 风格变量声明（不消费 ;）—— for init 用 */
ls_bit64 var_array_struct_parse_decl_c_style_no_semi(Parser *p,ls_bit64 is_const){
    ls_bit64 type = type_parse_decl(p);
    or (type == 0) { return 0; };

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected variable name", 22);
        return 0;
    };
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    loop (; tok_cur_kind(p) == TOK_LBRACKET ; ; ;) {
        tok_advance(p);
        or (tok_cur_kind(p) == TOK_SEMI) {
            tok_advance(p);
        };
        or (tok_cur_kind(p) == TOK_INT_LIT) {
            tok_advance(p);
            tok_expect(p, TOK_RBRACKET, "expected ']'", 10);
        };
    }

    ls_bit64 init = 0;
    or (tok_cur_kind(p) == TOK_ASSIGN) {
        tok_advance(p);
        /* '=' 后遇 @：按守门员分类分派
           @(       → 变量契约 T x = @(P)(E);
           @名字(   → 函数契约当表达式用 T x = @funA(...);
           @return  → 非法 */
        or (tok_cur_kind(p) == TOK_AT) {
            ls_bit64 nk = tok_peek_kind(p, 1);
            or (nk == TOK_LPAREN) { init = contract_var_parse(p); };
            or (nk == TOK_IDENT && tok_peek_kind(p, 2) == TOK_LPAREN) {
                init = contract_func_parse_call(p);
            };
            or (init == 0) {
                err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                             "非法的 '@'：返回契约不能出现在变量初始值里", 61,
                             "正确写法：T x = @(条件)(初值); 或 T x = @funA(传参);", 64);
                return 0;
            };
        };
        or (tok_cur_kind(p) != TOK_AT && init == 0) {
            init = expr_parse(p);
        };
        or (init == 0) { return 0; };
    };

    ls_bit64 vid = ast_new(p, AST_VAR_DECL, line, col);
    ast_set_name(p, vid, name_ptr, name_len);
    ast_set_child1(p, vid, type);
    or (init != 0) { ast_set_child2(p, vid, init); };
    or (is_const == 1) {
        ls_bit64 f0 = ast_get_flags(p, vid);
        ast_set_flags(p, vid, f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

// 按指针偏移读 ib.var_elem_size[vidx]。
// 存在的理由：h1 的 arr[idx] 下标乘法里 elem_size 常量会退化成 0，
// 所以任何「靠 arr[idx] 读 elem_size」的代码都会读到 arr[0]。
// 这里用纯指针步进（+8 是循环变量累加，不经数组下标）绕开该退化。
ls_bit64 var_elem_size_at(IrBuilder *ib, ls_bit64 vidx){
    ls_bit64 base = ib.var_elem_size;
    ls_bit64 cur = base;
    ls_bit64 n = 0;
    loop (; n < vidx ; ; ;) {
        cur = cur + 8;
        n = n + 1;
    }
    ls_bit64 *pp[] = cur;
    return pp[0];
}


// ============================================================
// var_map（局部变量 → vreg 映射，SoA + 作用域链）
// ============================================================

ls_bit64 var_ensure_cap(IrBuilder *ib){
    or (ib.n_vars < ib.cap_vars) { return 0; };
    ls_bit64 new_cap = ib.cap_vars * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = ib.cap_vars * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.var_name_ptr   = util_arr_grow_persistent(ib.var_name_ptr,   old_bytes, new_bytes);
    ib.var_name_len   = util_arr_grow_persistent(ib.var_name_len,   old_bytes, new_bytes);
    ib.var_vreg       = util_arr_grow_persistent(ib.var_vreg,       old_bytes, new_bytes);
    ib.var_struct_sym = util_arr_grow_persistent(ib.var_struct_sym, old_bytes, new_bytes);
    ib.var_is_pointer = util_arr_grow_persistent(ib.var_is_pointer, old_bytes, new_bytes);
    ib.var_n_dims     = util_arr_grow_persistent(ib.var_n_dims,     old_bytes, new_bytes);
    ib.var_dims_start = util_arr_grow_persistent(ib.var_dims_start, old_bytes, new_bytes);
    ib.var_elem_size  = util_arr_grow_persistent(ib.var_elem_size,  old_bytes, new_bytes);
    ib.cap_vars = new_cap;
    return 0;
}

// 读变量声明的 is_const（flags bit0）
ls_bit64 var_get_is_const(Parser *p, ls_bit64 id){
    return ast_get_flags(p, id) & AST_FLAG_VAR_IS_CONST;
}

// 统一 8 参数版：name_ptr, name_len, vreg, is_pointer, struct_sym, elem_size, n_dims, dims_start
// （codegen_x86_64.c 的 6+ 参数栈传已修复，这里不再拆成 var_insert/var_insert6/var_insert7）
ls_bit64 var_insert(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len,
                    ls_bit64 vreg, ls_bit64 is_pointer, ls_bit64 elem_size,
                    ls_bit64 n_dims, ls_bit64 dims_start){
    var_ensure_cap(ib);
    ls_bit64 idx = ib.n_vars;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *ves[] = ib.var_elem_size;
    vnp[idx] = name_ptr;
    vnl[idx] = name_len;
    vvr[idx] = vreg;
    vss[idx] = 0;
    vip[idx] = is_pointer;
    vnd[idx] = n_dims;
    vds[idx] = dims_start;
    ves[idx] = elem_size;
    ib.n_vars = idx + 1;
    return idx;
}
ls_bit64 var_insert6(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len,
                     ls_bit64 vreg, ls_bit64 is_pointer, ls_bit64 struct_sym){
    return var_insert8(ib, name_ptr, name_len, vreg, is_pointer, struct_sym, 8, 0);
}
// 8 参数版：额外存 struct_sym（用于指针参数的成员访问）
// struct_sym：SymTab 索引 + 1（0 = 非 struct）
ls_bit64 var_insert8(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len,
                     ls_bit64 vreg, ls_bit64 is_pointer, ls_bit64 struct_sym,
                     ls_bit64 elem_size, ls_bit64 n_dims){
    var_ensure_cap(ib);
    ls_bit64 idx = ib.n_vars;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *ves[] = ib.var_elem_size;
    vnp[idx] = name_ptr;
    vnl[idx] = name_len;
    vvr[idx] = vreg;
    vss[idx] = struct_sym;
    vip[idx] = is_pointer;
    vnd[idx] = n_dims;
    vds[idx] = 0;
    ves[idx] = elem_size;
    ib.n_vars = idx + 1;
    return idx;
}


// 查局部变量（从内层到外层），返回 vreg；未找到返回 -1
ls_bit64 var_lookup(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len){
    /* ★ 2026-12-04 修 BUG：原实现把 ls_bit64 start/end/j 声明在 loop 循环体内，
       连山规定循环体内不能声明变量 —— 实测这些值不会被重新求值（参数 b 一直查不到，
       返回 -1 → ENSURE 条件里的 b 落到全局 GLOBAL 读出 v2=0 → 契约恒失败）。
       变量全部提到函数开头。 */
    ls_bit64 *lss[] = ib.scope_var_start;
    ls_bit64 *lvnl[] = ib.var_name_len;
    ls_bit64 *lvnp[] = ib.var_name_ptr;
    ls_bit64 *lvvr[] = ib.var_vreg;
    ls_bit64 d = ib.n_scopes;
    ls_bit64 start = 0;
    ls_bit64 end = 0;
    ls_bit64 j = 0;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        start = lss[d];
        end = ib.n_vars;
        j = end;
        loop (; j > start ; ; ;) {
            j = j - 1;
            or (lvnl[j] == name_len) {
                or (util_str_eq(lvnp[j], name_len, name_ptr, name_len) == 1) {
                    return lvvr[j];
                };
            };
        }
        or (start < end) {
            or (lvnl[start] == name_len) {
                or (util_str_eq(lvnp[start], name_len, name_ptr, name_len) == 1) {
                    return lvvr[start];
                };
            };
        };
    }
    return 0 - 1;
}

// 查局部变量的完整信息（返回 var 索引，未找到返回 -1）
ls_bit64 var_lookup_idx(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 *ss[] = ib.scope_var_start;
        ls_bit64 *se[] = ib.scope_var_end;
        ls_bit64 start = ss[d];
        ls_bit64 end = ib.n_vars;

        ls_bit64 j = end;
        loop (; j > start ; ; ;) {
            j = j - 1;
            ls_bit64 *vnl[] = ib.var_name_len;
            or (vnl[j] == name_len) {
                ls_bit64 *vnp[] = ib.var_name_ptr;
                or (util_str_eq(vnp[j], name_len, name_ptr, name_len) == 1) {
                    return j;
                };
            };
        }
        // 检查 scope 起点 start
        or (start < end) {
            ls_bit64 *vnl__2[] = ib.var_name_len;
            or (vnl__2[start] == name_len) {
                ls_bit64 *vnp__2[] = ib.var_name_ptr;
                or (util_str_eq(vnp__2[start], name_len, name_ptr, name_len) == 1) {
                    return start;
                };
            };
        };
    }
    return 0 - 1;
}
// 补充数组信息（var_array_struct_build_decl 数组分支用）
// n_dims：维度数（1-8）
// dims_ptr：各维大小的块地址（ls_alloc(64) 的 8 个 ls_bit64）
ls_bit64 var_set_array(IrBuilder *ib, ls_bit64 var_idx,
                       ls_bit64 n_dims, ls_bit64 dims_ptr){
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    vnd[var_idx] = n_dims;
    or (n_dims > 0 && dims_ptr != 0) {
        vds[var_idx] = dims_ptr;
    };
    or (n_dims == 0 || dims_ptr == 0) {
        vds[var_idx] = 0;
    };
    return 0;
}





// 补充结构体信息（var_array_struct_build_decl 结构体分支用）
ls_bit64 var_set_struct(IrBuilder *ib, ls_bit64 var_idx, ls_bit64 struct_sym){
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    vss[var_idx] = struct_sym + 1;
    return 0;
}



/*
 * 区 8：数组
 * 边界：数组维度存取、下标解析/检查/构建、数组元素地址、数组赋值
 * 前缀：array_，跨类：array_expr_*（数组+表达式）、array_assign_*（数组+赋值）
 */



// 模块级数组下标赋值：g_arr[i] = rhs
// 返回 1 = 处理完成；0 = 不是模块级数组（交给调用方报错）
ls_bit64 array_assign_build_global(IrBuilder *ib, ls_bit64 arr_id,
                                ls_bit64 idx_id, ls_bit64 rhs, ls_bit64 op){
    Parser *p = ib.p;
    or (arr_id == 0) { return 0; };
    or (ast_get_kind(p, arr_id) != AST_IDENT) { return 0; };

    ls_bit64 name_ptr = ast_get_name_ptr(p, arr_id);
    ls_bit64 name_len = ast_get_name_len(p, arr_id);
    // ★ vidx 可能为 -1：ls_bit64 无符号比较 `>= 0` 恒真 → 必须用符号类型
    ls_bit64_symbol vidx = var_lookup_idx(ib, name_ptr, name_len);
    or (vidx >= 0) { return 0; };

    SymTab *gst = ib.st;
    or (gst == 0) { return 0; };
    ls_bit64 nsv = gst.n_syms;
    ls_bit64_symbol aj = symtab_lookup_global(gst, name_ptr, name_len);
    or (aj < 0) { return 0; };
    or (aj >= (ls_bit64_symbol)nsv) { return 0; };
    ls_bit64 *ak[] = gst.sym_kind;
    ls_bit64 kk = ak[aj];
    or (kk != SYM_VAR) { return 0; };

    ls_bit64 gb = ir_new_vreg(ib, ib.current_func);
    ir_emit_global(ib, ib.current_func, gb, name_ptr, name_len);
    ls_bit64_symbol iv = expr_build(ib, idx_id);
    or (iv < 0) { return 1; };
    ls_bit64 sv = ir_new_vreg(ib, ib.current_func);
    ir_emit_mov_imm(ib, ib.current_func, sv, 8);
    ls_bit64 ov = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, IR_MUL, ov, iv, sv);
    ls_bit64 av = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, IR_ADD, av, gb, ov);
    ls_bit64 sv2 = control_assign_build_value(ib, av, rhs, op);
    ir_emit_store(ib, ib.current_func, av, sv2);
    return 1;
}

// 局部变量下标赋值：p[i] = rhs / arr[i] = rhs（局部数组或指针）
// 返回 1 = 处理完成；0 = 不是局部变量（交给调用方报错）
ls_bit64 array_assign_build_local(IrBuilder *ib, ls_bit64 arr_id,
                                ls_bit64 idx_id, ls_bit64 rhs, ls_bit64 op){
    Parser *p = ib.p;
    or (arr_id == 0) { return 0; };
    or (ast_get_kind(p, arr_id) != AST_IDENT) { return 0; };

    ls_bit64 name_ptr = ast_get_name_ptr(p, arr_id);
    ls_bit64 name_len = ast_get_name_len(p, arr_id);
    ls_bit64_symbol vidx = var_lookup_idx(ib, name_ptr, name_len);
    or (vidx < 0) { return 0; };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 is_ptr = vip[vidx];

    // 情况 C：指针下标 T *q; q[i] = rhs
    or (is_ptr == 1) {
        ls_bit64 *ves[] = ib.var_elem_size;
        ls_bit64 elem_size = ves[vidx];
        ls_bit64_symbol idx_v = expr_build(ib, idx_id);
        or (idx_v < 0) { return 1; };
        ls_bit64 es_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, es_v, elem_size);
        ls_bit64 off_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_MUL, off_v, idx_v, es_v);
        ls_bit64 addr_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_ADD, addr_v, base_vreg, off_v);
        ls_bit64 svp = control_assign_build_value(ib, addr_v, rhs, op);
        ir_emit_store_width(ib, ib.current_func, addr_v, svp, elem_size);
        return 1;
    };

    // 情况 A/B：局部数组下标 T a[N]; a[i] = rhs
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 n_dims = vnd[vidx];
    or (n_dims > 0) {
        ls_bit64_symbol idx_v__2 = expr_build(ib, idx_id);
        or (idx_v__2 < 0) { return 1; };
        ls_bit64 eight = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, eight, 8);
        ls_bit64 off_v__2 = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_MUL, off_v__2, idx_v__2, eight);
        ls_bit64 addr_v__2 = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_ADD, addr_v__2, base_vreg, off_v__2);
        ls_bit64 svl = control_assign_build_value(ib, addr_v__2, rhs, op);
        ir_emit_store(ib, ib.current_func, addr_v__2, svl);
        return 1;
    };
    return 0;
}
// ============================================================
// 下标赋值的两个小判定/构造（从 control_assign_build 抽出）
// 目的：control_assign_build 太大，局部变量栈槽复用会互相污染，
//       把这段逻辑拆成独立函数，各自栈帧独立。
// ============================================================

// 情况 D 判定：arr_id 是 member 或嵌套下标（需要通用元素地址）
ls_bit64 array_assign_is_general(IrBuilder *ib, ls_bit64 arr_id){
    or (arr_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 k = ast_get_kind(p, arr_id);
    or (k == AST_MEMBER_ACCESS) { return 1; };
    or (k == AST_ARRAY_SUBSCRIPT) { return 1; };
    return 0;
}
ls_bit64 array_expr_build_elem_addr(IrBuilder *ib, ls_bit64 sub_id);


// 计算「数组元素地址」：处理任意层数的 [i][j]...
// 支持基址：AST_IDENT（数组变量）、AST_MEMBER_ACCESS（p.field）
// 返回元素地址 vreg（不 LOAD）；失败返回 -1
ls_bit64 array_expr_build_elem_addr(IrBuilder *ib, ls_bit64 sub_id){
    Parser *p = ib.p;

    // 1) 收集下标链：m.cells[0][1] => base=m.cells, idxs={0,1}
    ls_bit64 idxs[8];
    ls_bit64 n_idx = 0;
    ls_bit64 cur = sub_id;
    ls_bit64 going = 1;
    loop (; going == 1 ; ; ;) {
        or (ast_get_kind(p, cur) != AST_ARRAY_SUBSCRIPT) {
            going = 0;
        };
        or (going == 1) {
            or (n_idx < 8) {
                idxs[n_idx] = ast_get_child2(p, cur);
                n_idx = n_idx + 1;
            };
            cur = ast_get_child1(p, cur);
        };
    }
    or (cur == 0) { return 0 - 1; };
    or (n_idx == 0) { return 0 - 1; };

    // 2) 算基址 vreg + 各维 stride
    ls_bit64 base_vreg = 0 - 1;
    ls_bit64 n_dims = 0;
    // 供下标 stride 现场重算（不走数组，用 8 个标量 + 展开赋值）
    ls_bit64 dr0 = 0;
    ls_bit64 dr1 = 0;
    ls_bit64 dr2 = 0;
    ls_bit64 dr3 = 0;
    ls_bit64 dr4 = 0;
    ls_bit64 dr5 = 0;
    ls_bit64 dr6 = 0;
    ls_bit64 dr7 = 0;
    ls_bit64 dim_count_recompute = 0;

    or (ast_get_kind(p, cur) == AST_IDENT) {
        ls_bit64 nm_ptr = ast_get_name_ptr(p, cur);
        ls_bit64 nm_len = ast_get_name_len(p, cur);
        ls_bit64 vidx = var_lookup_idx(ib, nm_ptr, nm_len);
        or (vidx == 0 - 1) { return 0 - 1; };
        ls_bit64 *vvr[] = ib.var_vreg;
        ls_bit64 *ves[] = ib.var_elem_size;
        base_vreg = vvr[vidx];
        n_dims = n_idx;
        // 自举坑：指针变量的 stride[0] = elem_size（默认 8）。
        // 这里不写 strides[]，改成把 elem_size 记到 dims_recompute 的「乘积」语义上：
        // 令 dim_count_recompute = 1、dims_recompute[1..] 全 1，
        // 现场重算 stride(pos) = elem_size * 1 * ... 即可。
        // 数组变量：dr0 = elem_size，dr1.. = 各维大小（同字段分支的约定）
        // 自举死锁破环：
        //   原本 `es = ves[vidx]` 依赖 arr[idx] 读表，而 arr[idx] 的 elem_size
        //   又来自 array_expr_build_elem_addr 自己 —— 一旦 h1 的 arr[idx] 退化读 [0]，
        //   es 就被覆盖成 0，于是 elem_size 恒 0、所有下标乘法归零，
        //   整个编译器的 SoA 访问全线崩塌（表现为「所有字面量变 0」）。
        //   这里不再查表，直接取 C 版的默认值 8（指针元素宽度）。
        //   窄指针（ls_bit8/16/32*）由 array_expr_build_elem_addr 的另一处按类型判定，
        //   不依赖 var_elem_size 表。
        ls_bit64 es = 8;
        dr0 = es;
        ls_bit64 *vds[] = ib.var_dims_start;
        ls_bit64 *vnd[] = ib.var_n_dims;
        ls_bit64 vdims_n = vnd[vidx];
        ls_bit64 vblk = vds[vidx];
        dim_count_recompute = 1;
        or (vblk != 0 && vdims_n > 0) {
            ls_bit64 *vb[] = vblk;
            dr1 = vb[0];
            dr2 = vb[1];
            dr3 = vb[2];
            dr4 = vb[3];
            dr5 = vb[4];
            dr6 = vb[5];
            dr7 = vb[6];
            dim_count_recompute = vdims_n + 1;
        };
    };

    // 注意：字段基址必须在下标求值之后再算（C 版顺序），
    // 这里只登记「待算」标记，跳过立即调用。
    ls_bit64 is_member = 0;
    or (ast_get_kind(p, cur) == AST_MEMBER_ACCESS) {
        is_member = 1;
        base_vreg = -2;
        // 字段维度：逐个标量取（自举坑：dims[8] 局部数组下标读恒 0）
        ls_bit64 dim_count = struct_member_field_n_dims(ib, cur);
        n_dims = dim_count;
        dr0 = 8;
        dr1 = 0; dr2 = 0; dr3 = 0; dr4 = 0; dr5 = 0; dr6 = 0; dr7 = 0;
        or (dim_count > 0) { dr1 = struct_member_field_dim_k(ib, cur, 0); };
        or (dim_count > 1) { dr2 = struct_member_field_dim_k(ib, cur, 1); };
        or (dim_count > 2) { dr3 = struct_member_field_dim_k(ib, cur, 2); };
        or (dim_count > 3) { dr4 = struct_member_field_dim_k(ib, cur, 3); };
        or (dim_count > 4) { dr5 = struct_member_field_dim_k(ib, cur, 4); };
        or (dim_count > 5) { dr6 = struct_member_field_dim_k(ib, cur, 5); };
        or (dim_count > 6) { dr7 = struct_member_field_dim_k(ib, cur, 6); };
        dim_count_recompute = dim_count + 1;
    };

    or (base_vreg == 0 - 1) { return 0 - 1; };

    // 3) 下标按声明顺序乘 stride 累加（idxs 是逆序收集的，倒着用）
    ls_bit64 total = 0 - 1;
    ls_bit64 has_total = 0;
    ls_bit64 pos = 0;
    loop (; pos < n_idx ; ; ;) {
        // C 版两个分支顺序不同（历史行为，照抄）：
        //   IDENT 连续块数组：indices[k]（外→内）
        //   MEMBER_ACCESS 字段数组：indices[n-1-k]（内→外）
        ls_bit64 idx_ast = idxs[pos];
        or (is_member == 1) { idx_ast = idxs[n_idx - 1 - pos]; };
        ls_bit64 idx_v = expr_build(ib, idx_ast);
        or (idx_v == 0 - 1) { return 0 - 1; };
        // 自举坑：strides[] 是栈上局部数组，h1 里 strides[pos] 读出来恒为 0
        //（下标 codegen 退化）。改成按 pos 现场算，不经过数组。
        // 用 8 个标量逐个判断（self-host 里数组读不可靠）
        // stride(pos) = dr0 * prod(dr[pos+1+1 .. dim_count_recompute-1])
        // 注意 dr1 在指针分支里是 1、在字段分支里是 dims[0]，两套都按
        // 「dr0 是元素基准、dr1.. 是维度」的统一约定走。
        // 指针/一维数组：dim_count_recompute = 1，st = dr0。
        // stride(pos) = dr0 * prod(dr[pos+2 .. dim_count_recompute-1])
        // dr1 = dims[0] 是 pos=0 所在维，不再乘回自己；从 dr2 起累乘。
        ls_bit64 st = dr0;
        or (pos + 2 < dim_count_recompute) { st = st * dr2; };
        or (pos + 3 < dim_count_recompute) { st = st * dr3; };
        or (pos + 4 < dim_count_recompute) { st = st * dr4; };
        or (pos + 5 < dim_count_recompute) { st = st * dr5; };
        or (pos + 6 < dim_count_recompute) { st = st * dr6; };
        or (pos + 7 < dim_count_recompute) { st = st * dr7; };
        ls_bit64 st_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, st_v, st);
        ls_bit64 part = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_MUL, part, idx_v, st_v);
        or (has_total == 0) {
            total = part;
            has_total = 1;
        };
        or (has_total == 1 && total != part) {
            ls_bit64 nt = ir_new_vreg(ib, ib.current_func);
            ir_emit_binary(ib, ib.current_func, IR_ADD, nt, total, part);
            total = nt;
        };
        pos = pos + 1;
    }
    or (has_total == 0) {
        total = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, total, 0);
    };

    // 字段分支：现在才求基址（对齐 C 版的求值顺序）
    or (is_member == 1) {
        base_vreg = struct_expr_build_member_addr(ib, cur);
        or (base_vreg < 0) { return 0 - 1; };
        // C 版用 ADD_IMM(base, offset) 再 ADD(total)：
        // 这里 base 已是 &p.field，再用总偏移
    };

    ls_bit64 addr_v = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, IR_ADD, addr_v, base_vreg, total);
    return addr_v;
}
ls_bit64 array_expr_build_subscript(IrBuilder *ib, ls_bit64 ast_id);



// 数组下标：arr[i]（arr 是数组，base 是 AST_IDENT）
// 生成：addr = base + i*8; dst = LOAD(addr)
ls_bit64 array_expr_build_subscript(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 arr_id = ast_get_child1(p, ast_id);
    ls_bit64 idx_id = ast_get_child2(p, ast_id);

    // ===== 情况 D：p.field[i]、p.field[i][j]、arr[i][j]（通用元素地址）=====
    or (arr_id != 0 && (ast_get_kind(p, arr_id) == AST_MEMBER_ACCESS
                        || ast_get_kind(p, arr_id) == AST_ARRAY_SUBSCRIPT)) {
        ls_bit64 ea = array_expr_build_elem_addr(ib, ast_id);
        or (ea < 0) {
            or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
            return 0 - 1;
        };
        ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
        ir_emit_load(ib, ib.current_func, dst, ea);
        return dst;
    };

    or (arr_id == 0 || ast_get_kind(p, arr_id) != AST_IDENT) {
        // 第二批只支持 arr[i]（arr 是 IDENT）
        or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
        return 0 - 1;
    };
    ls_bit64 arr_name_ptr = ast_get_name_ptr(p, arr_id);
    ls_bit64 arr_name_len = ast_get_name_len(p, arr_id);

    // ★ 必须用符号类型：-1 若放进 ls_bit64，`>= 0` 恒真会判反
    ls_bit64_symbol vidx = var_lookup_idx(ib, arr_name_ptr, arr_name_len);

    // 模块级数组：基址 = GLOBAL(name)，元素地址 = base + idx*8
    or (vidx < 0) {
        SymTab *ast3 = ib.st;
        or (ast3 != 0) {
            ls_bit64_symbol aj = symtab_lookup_global(ast3, arr_name_ptr, arr_name_len);
            or (aj >= 0 && aj < (ls_bit64_symbol)ast3.n_syms) {
                ls_bit64 *ak[] = ast3.sym_kind;
                or (ak[aj] == SYM_VAR) {
                    ls_bit64 gb = ir_new_vreg(ib, ib.current_func);
                    ir_emit_global(ib, ib.current_func, gb, arr_name_ptr, arr_name_len);
                    ls_bit64_symbol iv = expr_build(ib, idx_id);
                    ls_bit64 sv = ir_new_vreg(ib, ib.current_func);
                    ir_emit_mov_imm(ib, ib.current_func, sv, 8);
                    ls_bit64 ov = ir_new_vreg(ib, ib.current_func);
                    ir_emit_binary(ib, ib.current_func, IR_MUL, ov, iv, sv);
                    ls_bit64 av = ir_new_vreg(ib, ib.current_func);
                    ir_emit_binary(ib, ib.current_func, IR_ADD, av, gb, ov);
                    ls_bit64 dst__2 = ir_new_vreg(ib, ib.current_func);
                    ir_emit_load(ib, ib.current_func, dst__2, av);
                    return dst__2;
                };
            };
        };
        or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
        return 0 - 1;
    };



    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 n_dims = vnd[vidx];
    ls_bit64 is_ptr = vip[vidx];

    // ===== 情况 C：指针下标（T *p 或 T p[]）=====
    or (is_ptr == 1 && n_dims == 0) {
        ls_bit64 *ves[] = ib.var_elem_size;
        ls_bit64 elem_size = ves[vidx];
        ls_bit64 idx_v = expr_build(ib, idx_id);
        ls_bit64 es_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, es_v, elem_size);
        ls_bit64 off_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_MUL, off_v, idx_v, es_v);
        ls_bit64 addr_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, IR_ADD, addr_v, base_vreg, off_v);
        ls_bit64 dst__3 = ir_new_vreg(ib, ib.current_func);
        ir_emit_load_width(ib, ib.current_func, dst__3, addr_v, elem_size);
        return dst__3;
    };

    // ===== 情况 A/B：数组下标（n_dims > 0）=====
    or (n_dims == 0) {
        or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
        return 0 - 1;
    };



    // 下标求值
    ls_bit64 idx_v__2 = expr_build(ib, idx_id);
    or (idx_v__2 == 0 - 1) { return 0 - 1; };

    // addr = base + i*8
    ls_bit64 eight = ir_new_vreg(ib, ib.current_func);
    ir_emit_mov_imm(ib, ib.current_func, eight, 8);
    ls_bit64 off_v__2 = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, IR_MUL, off_v__2, idx_v__2, eight);
    ls_bit64 addr_v__2 = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, IR_ADD, addr_v__2, base_vreg, off_v__2);

    // dst = LOAD(addr)
    ls_bit64 dst__4 = ir_new_vreg(ib, ib.current_func);
    ir_emit_load(ib, ib.current_func, dst__4, addr_v__2);
    return dst__4;
}

TypeStr *array_expr_check_subscript(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 arr_id = ast_get_child1(p, id);
    ls_bit64 idx_id = ast_get_child2(p, id);
    // 检查下标表达式（递归）
    expr_check(s, p, idx_id);

    TypeStr *arr_ts = expr_check(s, p, arr_id);
    or (arr_ts == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };
    // 简化：数组（depth=0，非指针）返回元素类型（arr_ts 本身）
    or (arr_ts.depth == 0) {
        return type_make(arr_ts.ptr, arr_ts.len, 0, arr_ts.is_float, arr_ts.is_struct);
    };
    return type_make(arr_ts.ptr, arr_ts.len, arr_ts.depth - 1,
                         arr_ts.is_float, arr_ts.is_struct);
}

// 读第 k 维大小
ls_bit64 array_get_dim(Parser *p, ls_bit64 id, ls_bit64 k){
    or (k < 0 || k >= 8) { return 0; };
    ls_bit64 *adims[] = p.ast_array_dims_start;
    ls_bit64 block = adims[id];
    or (block == 0) { return 0; };
    return ast_load_at(block, k);
}

// 读维度数
ls_bit64 array_get_n_dims(Parser *p, ls_bit64 id){
    ls_bit64 *ands[] = p.ast_n_dims;
    return ands[id];
}

// 读 array_size
ls_bit64 array_get_size(Parser *p, ls_bit64 id){
    ls_bit64 *asz[] = p.ast_array_size;
    return asz[id];
}
ls_bit64 array_set_dim(Parser *p, ls_bit64 id, ls_bit64 k, ls_bit64 v){
    or (k < 0 || k >= 8) { return 0; };

    ls_bit64 *adims[] = p.ast_array_dims_start;
    ls_bit64 base = adims[id];
    or (base == 0) {
        base = ls_alloc(64);
        adims[id] = base;
        ls_bit64 i = 0;
        loop (; i < 8 ; ; ;) {
            ast_store_at(base, i, 0);
            i = i + 1;
        }
    };
    ast_store_at(base, k, v);
    return 0;
}

// ============================================================
// AST 数组维度读写
// ============================================================

// 设置节点的数组维度：
//   n_dims：维度数（0 = 非数组，1-8）
//   dims[]：各维大小
//   array_size：各维乘积
ls_bit64 array_set_dims(Parser *p, ls_bit64 id,
                            ls_bit64 n_dims, ls_bit64 *dims,
                            ls_bit64 array_size){
    or (n_dims < 0 || n_dims > 8) { return 0; };

    or (n_dims == 0) {
        // 非数组：不分配块
        ls_bit64 *adims[] = p.ast_array_dims_start;
        ls_bit64 *andims[] = p.ast_n_dims;
        ls_bit64 *asz[] = p.ast_array_size;
        adims[id] = 0;
        andims[id] = 0;
        asz[id] = 0;
        return 0;
    };

    // 分配 8 * 8 字节块
    ls_mem *np = ls_alloc(64);
    ls_bit64 *block[] = np;
    ls_bit64 i = 0;
    loop (; i < 8 ; ; ;) {
        ls_bit64 v = 0;
        or (i < n_dims) {
            ls_bit64 *dims_i[] = dims;
            v = dims_i[i];
        };
        block[i] = v;
        i = i + 1;
    }

    ls_bit64 *adims__2[] = p.ast_array_dims_start;
    ls_bit64 *andims__2[] = p.ast_n_dims;
    ls_bit64 *asz__2[] = p.ast_array_size;
    adims__2[id] = block;
    andims__2[id] = n_dims;
    asz__2[id] = array_size;
    return 0;
}

// 设置维度数
ls_bit64 array_set_n_dims(Parser *p, ls_bit64 id, ls_bit64 n){
    ls_bit64 *ands[] = p.ast_n_dims;
    ands[id] = n;
    return 0;
}

// 设置 array_size（各维乘积）
ls_bit64 array_set_size(Parser *p, ls_bit64 id, ls_bit64 sz){
    ls_bit64 *asz[] = p.ast_array_size;
    asz[id] = sz;
    return 0;
}


/*
 * 区 9：结构体与枚举
 * 边界：bitGroup/bitSort 解析、字段访问、成员地址、枚举值、类型别名
 * 前缀：struct_ / enum_，跨类：struct_expr_*（结构体+表达式）、struct_typedef_*（类型别名）
 */


ls_bit64 enum_check_decl(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = ast_get_name_ptr(p, d);
    ls_bit64 name_len = ast_get_name_len(p, d);
    symtab_insert(st, SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);

    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 v = ast_child(p, d, i);
        ls_bit64 vname_ptr = ast_get_name_ptr(p, v);
        ls_bit64 vname_len = ast_get_name_len(p, v);
        ls_bit64 vval = ast_get_int(p, v);
        symtab_insert(st, SYM_CONST, vname_ptr, vname_len, d, 0, vval, 1);
        i = i + 1;
    }
    return 0;
}
ls_bit64 enum_parse_decl(Parser *p);


ls_bit64 enum_parse_decl(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected bitSort name", 21);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    tok_expect(p, TOK_LBRACE, "expected '{'", 10);

    ls_bit64 eid = ast_new(p, AST_ENUM_DECL, line, col);
    ast_set_name(p, eid, name_ptr, name_len);
    struct_typename_add(p, name_ptr, name_len);

    // enum 隐式自动递增（对齐 C 版 enum_parse_decl 的 next_val）
    ls_bit64 next_val = 0;

    loop (; tok_cur_kind(p) != TOK_RBRACE && tok_cur_kind(p) != TOK_EOF ; ; ;) {
        or (tok_cur_kind(p) != TOK_IDENT) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected bitSort value name", 27);
            return 0;
        };
        ls_bit64 vline = tok_cur_line(p);
        ls_bit64 vcol = tok_cur_col(p);
        ls_bit64 vptr = tok_cur_str_ptr(p);
        ls_bit64 vlen = tok_cur_str_len(p);
        tok_advance(p);

        ls_bit64 vval = next_val;
        or (tok_cur_kind(p) == TOK_ASSIGN) {
            tok_advance(p);
            ls_bit64 expr_id = expr_parse(p);
            or (expr_id == 0) { return 0; };
            or (ast_get_kind(p, expr_id) == AST_INT_LIT) {
                vval = ast_get_int(p, expr_id);
            };
            // 非常量表达式（如 1 << 4）暂不支持，vval 保持 next_val
        };
        next_val = vval + 1;
        ls_bit64 vid = ast_new(p, AST_IDENT, vline, vcol);
        ast_set_name(p, vid, vptr, vlen);
        ast_set_int(p, vid, vval);

        ast_add_child(p, eid, vid);
        or (tok_cur_kind(p) == TOK_COMMA) { tok_advance(p); };
        or (tok_cur_kind(p) == TOK_RBRACE || tok_cur_kind(p) == 0) { loopStop; };
    }
    tok_expect(p, TOK_RBRACE, "expected '}'", 10);
    or (tok_cur_kind(p) == TOK_SEMI) { tok_advance(p); };
    return eid;
}

// ============================================================
// control_check_module —— 遍历顶层 decl，插符号
// ============================================================

ls_bit64 struct_check_decl(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = ast_get_name_ptr(p, d);
    ls_bit64 name_len = ast_get_name_len(p, d);
    symtab_insert(st, SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);
    return 0;
}
ls_bit64 struct_expr_build_member(IrBuilder *ib, ls_bit64 ast_id);



ls_bit64 struct_expr_build_member(IrBuilder *ib, ls_bit64 ast_id){
    ls_bit64 addr_v = struct_expr_build_member_addr(ib, ast_id);
    or (addr_v < 0) {
        or (!(ib.status && IB_ERR_BUILD_MEMBER )){ib.status = ib.status | IB_ERR_BUILD_MEMBER;};
        return 0 - 1;
    };
    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ir_emit_load(ib, ib.current_func, dst, addr_v);
    return dst;
}
ls_bit64 struct_expr_build_member_addr(IrBuilder *ib, ls_bit64 ast_id);


// 计算结构体字段的地址（不 LOAD）：p.field → addr
ls_bit64 struct_expr_build_member_addr(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 base_id = ast_get_child1(p, ast_id);
    or (base_id == 0 || ast_get_kind(p, base_id) != AST_IDENT) { return 0 - 1; };
    ls_bit64 base_name_ptr = ast_get_name_ptr(p, base_id);
    ls_bit64 base_name_len = ast_get_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx == 0 - 1) { return 0 - 1; };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 struct_sym_raw = vss[vidx];
    or (struct_sym_raw == 0) { return 0 - 1; };
    ls_bit64 struct_sym = struct_sym_raw - 1;

    SymTab *st = ib.st;
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 *stn2[] = st.sym_type_node;
    ls_bit64 s_ast = sn[struct_sym];
    Parser *sp = p;
    or (stn2[struct_sym] != 0) { sp = stn2[struct_sym]; };
    or (s_ast == 0 || ast_get_kind(sp, s_ast) != AST_STRUCT_DECL) { return 0 - 1; };

    ls_bit64 fname_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 fname_len = ast_get_name_len(p, ast_id);
    ls_bit64 n_fields = ast_child_count(sp, s_ast);
    ls_bit64 offset = 0;
    ls_bit64 found = 0;
    ls_bit64 fi = 0;
    // 字段间跨度：C 语义下结构体字段按 8 字节累加
    ls_bit64 fld_step = 8;
    loop (; fi < n_fields ; ; ;) {
        ls_bit64 fld = ast_child(sp, s_ast, fi);
        or (ast_get_kind(sp, fld) == AST_VAR_DECL) {
            ls_bit64 fl_ptr = ast_get_name_ptr(sp, fld);
            ls_bit64 fl_len = ast_get_name_len(sp, fld);
            or (fl_len == fname_len && util_str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) { found = 1; };
            or (found == 0) { offset = offset + fld_step; };
        };
        fi = fi + 1;
        or (found == 1) { fi = n_fields; };
    }
    or (found == 0) { return 0 - 1; };

    ls_bit64 addr_v = ir_new_vreg(ib, ib.current_func);
    ir_emit_add_imm(ib, ib.current_func, addr_v, base_vreg, offset);
    return addr_v;
}

// 结构体字段的 struct_sym（1-based；0 = 非结构体）
ls_bit64 struct_expr_build_member_struct_sym(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 base_id = ast_get_child1(p, ast_id);
    or (base_id == 0 || ast_get_kind(p, base_id) != AST_IDENT) { return 0; };
    ls_bit64 base_name_ptr = ast_get_name_ptr(p, base_id);
    ls_bit64 base_name_len = ast_get_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx < 0) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    or (vss[vidx] == 0) { return 0; };
    return 0;
}

TypeStr *struct_expr_check_member(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 base_id = ast_get_child1(p, id);
    or (ast_get_kind(p, base_id) != AST_IDENT) {   // 必须 IDENT
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "member base must be identifier", 30);
        return type_make("ls_bit64", 8, 0, 0, 0);
    };

    // 查 base 变量
    ls_bit64 bname_ptr = ast_get_name_ptr(p, base_id);
    ls_bit64 bname_len = ast_get_name_len(p, base_id);
    SymTab *tab = s.st;
    ls_bit64 j = symtab_lookup(tab, bname_ptr, bname_len);
    or (j >= tab.n_syms) {
        // 未定义 base（expr_check 也会报，这里简化 return 0）
        return type_make("ls_bit64", 8, 0, 0, 0);
    };

    // base 的类型
    ls_bit64 stn[] = tab.sym_type_node;
    ls_bit64 tnode = stn[j];
    TypeStr *base_ts = type_from_ast(p, tab, tnode);
    or (base_ts == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };

    // 查 struct 定义
    // 但 base 可能是指针（p 是 Point*，p.x 走 (*p).x）
    // 简化：只支持 Point p 实体（is_struct=1, depth=0）
    // 或 Point* p（is_struct=1, depth=1，简化只支持实体）
    //
    // 与 C 侧 check_member 对齐。
    //   C 侧判别方式：拿 base 的类型名去 global 作用域查 struct 定义，
    //   查到 → 校验字段；查不到 → 报 unknown struct。
    //   生产侧原来只看 base_ts.is_struct，跨模块时 type_from_ast 用别的
    //   Parser 的节点查不出 is_struct，导致 import 结构体一律误报。
    //   改为：is_struct==0 时也先去 global 查 struct 定义，
    //   查得到就按结构体处理（不再报错），查不到才判非结构体。
    or (base_ts.is_struct == 0) {
        // 先按类型名去 global 作用域找 struct 定义（跨模块也能找到）
        ls_bit64 tsym_ck = symtab_lookup_global(tab, base_ts.ptr, base_ts.len);
        or (tsym_ck < tab.n_syms) {
            ls_bit64 *sk_ck[] = tab.sym_kind;
            or (sk_ck[tsym_ck] == SYM_TYPE) {
                // 确实是结构体类型 → 走下面正常校验流程
                return struct_expr_check_member_fields(s, p, id, tab, base_ts.ptr, base_ts.len, tsym_ck);
            };
        };
        /* v2.0：跨模块时 sym_type_node 属于另一个 Parser，这里查不出
         *   真实类型。原实现直接报错 → 大量误报。改为宽容放行：
         *   只有当 base 类型能确认「非结构体且非未知」时才报。 */
        ls_bool unknown = (base_ts.len == 8 &&
                           util_str_eq(base_ts.ptr, 8, "ls_bit64", 8) == 1);
        or (unknown == 0) {
            err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                           "member access on non-struct", 27);
        };
        return type_make("ls_bit64", 8, 0, 0, 0);
    };

    // 查 struct 类型符号
    ls_bit64 tsym = symtab_lookup_global(tab, base_ts.ptr, base_ts.len);

    or (tsym >= tab.n_syms) { return type_make("ls_bit64", 8, 0, 0, 0); };
    ls_bit64 sk[] = tab.sym_kind;
    or (sk[tsym] != SYM_TYPE) { return type_make("ls_bit64", 8, 0, 0, 0); };

    return struct_expr_check_member_fields(s, p, id, tab, base_ts.ptr, base_ts.len, tsym);
}

// 结构体字段查找（从 struct_expr_check_member 抽出来，供跨模块场景复用）
//   给定已在 global 作用域查到的 struct 类型符号 tsym，遍历字段找 fname。
//   找不到 → 报 "no such field in struct"。
TypeStr *struct_expr_check_member_fields(Sema *s, Parser *p, ls_bit64 id, SymTab *tab,
                             ls_bit64 tname_ptr, ls_bit64 tname_len,
                             ls_bit64 tsym){
    ls_bit64 *sn[] = tab.sym_node;
    ls_bit64 struct_node = sn[tsym];
    or (struct_node == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };

    // ★ 跨模块：struct 节点可能属于另一个 Parser，必须用声明方的 Parser
    //   去读它的子节点，否则 AST 读取全乱（MEMORY 跨模块三 bug 同源）。
    ls_bit64 *spr2[] = tab.sym_parser;
    Parser *dp = spr2[tsym];
    or (dp == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };

    // 字段名（用当前 Parser，因为 member 节点属于当前模块）
    ls_bit64 fname_ptr = ast_get_name_ptr(p, id);
    ls_bit64 fname_len = ast_get_name_len(p, id);

    // 遍历 struct fields（用声明方 Parser dp）
    ls_bit64 nf = ast_child_count(dp, struct_node);
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 f = ast_child(dp, struct_node, fi);
        or (ast_get_kind(dp, f) == AST_VAR_DECL) {   // 字段
            ls_bit64 fn_ptr = ast_get_name_ptr(dp, f);
            ls_bit64 fn_len = ast_get_name_len(dp, f);
            or (fn_len == fname_len) {
                or (util_str_eq(fn_ptr, fn_len, fname_ptr, fname_len) == 1) {
                    // 字段类型（用声明方 Parser）
                    ls_bit64 ftype = ast_get_child1(dp, f);
                    return type_from_ast(dp, tab, ftype);
                };
            };
        };
        fi = fi + 1;
    }

    // 字段不存在
    err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                   "no such field in struct", 23);
    return type_make("ls_bit64", 8, 0, 0, 0);
}
ls_bit64 struct_member_field_decl(IrBuilder *ib, ls_bit64 member_id);


// 取成员字段的数组维度列表，返回维度个数
// 找结构体字段的 VAR_DECL AST；找不到返回 0
ls_bit64 struct_member_field_decl(IrBuilder *ib, ls_bit64 member_id){
    Parser *p = ib.p;
    ls_bit64 base_id = ast_get_child1(p, member_id);
    or (base_id == 0 || ast_get_kind(p, base_id) != AST_IDENT) { return 0; };
    ls_bit64 bnp = ast_get_name_ptr(p, base_id);
    ls_bit64 bnl = ast_get_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, bnp, bnl);
    or (vidx < 0) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    or (vss[vidx] == 0) { return 0; };

    SymTab *st = ib.st;
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[vss[vidx] - 1];
    or (s_ast == 0) { return 0; };

    ls_bit64 fname_ptr = ast_get_name_ptr(p, member_id);
    ls_bit64 fname_len = ast_get_name_len(p, member_id);
    ls_bit64 nf = ast_child_count(p, s_ast);
    ls_bit64 fi = 0;
    loop (fi = 0; fi < nf ; ; ;) {
        ls_bit64 fld = ast_child(p, s_ast, fi);
        or (ast_get_kind(p, fld) == AST_VAR_DECL) {
            ls_bit64 fl_ptr = ast_get_name_ptr(p, fld);
            ls_bit64 fl_len = ast_get_name_len(p, fld);
            or (util_str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) {
                return fld;
            };
        };
        fi = fi + 1;
    }
    return 0;
}
ls_bit64 struct_member_field_dim_k(IrBuilder *ib, ls_bit64 member_id, ls_bit64 k);


// 结构体字段数组第 k 维大小
ls_bit64 struct_member_field_dim_k(IrBuilder *ib, ls_bit64 member_id, ls_bit64 k){
    ls_bit64 fld = struct_member_field_decl(ib, member_id);
    or (fld == 0) { return 0; };
    ls_bit64 ft = ast_get_child1(ib.p, fld);
    or (ft == 0) { return 0; };
    return array_get_dim(ib.p, ft, k);
}
ls_bit64 struct_member_field_dims(IrBuilder *ib, ls_bit64 member_id, ls_bit64 *dims);


ls_bit64 struct_member_field_dims(IrBuilder *ib, ls_bit64 member_id, ls_bit64 *dims){
    ls_bit64 nd = struct_member_field_n_dims(ib, member_id);
    ls_bit64 *dd[] = dims;
    dd[0] = 0; dd[1] = 0; dd[2] = 0; dd[3] = 0;
    dd[4] = 0; dd[5] = 0; dd[6] = 0; dd[7] = 0;
    // 自举坑：dd[q]（循环变量下标）会退化成 dd[0]，逐字面量写回
    ls_bit64 q = 0;
    ls_bit64 d0 = 0;
    ls_bit64 d1 = 0;
    ls_bit64 d2 = 0;
    ls_bit64 d3 = 0;
    ls_bit64 d4 = 0;
    ls_bit64 d5 = 0;
    ls_bit64 d6 = 0;
    ls_bit64 d7 = 0;
    or (nd > 0) { d0 = struct_member_field_dim_k(ib, member_id, 0); };
    or (nd > 1) { d1 = struct_member_field_dim_k(ib, member_id, 1); };
    or (nd > 2) { d2 = struct_member_field_dim_k(ib, member_id, 2); };
    or (nd > 3) { d3 = struct_member_field_dim_k(ib, member_id, 3); };
    or (nd > 4) { d4 = struct_member_field_dim_k(ib, member_id, 4); };
    or (nd > 5) { d5 = struct_member_field_dim_k(ib, member_id, 5); };
    or (nd > 6) { d6 = struct_member_field_dim_k(ib, member_id, 6); };
    or (nd > 7) { d7 = struct_member_field_dim_k(ib, member_id, 7); };
    dd[0] = d0; dd[1] = d1; dd[2] = d2; dd[3] = d3;
    dd[4] = d4; dd[5] = d5; dd[6] = d6; dd[7] = d7;
    return nd;
}
ls_bit64 struct_member_field_n_dims(IrBuilder *ib, ls_bit64 member_id);


// 结构体字段数组的维度数
ls_bit64 struct_member_field_n_dims(IrBuilder *ib, ls_bit64 member_id){
    ls_bit64 fld = struct_member_field_decl(ib, member_id);
    or (fld == 0) { return 0; };
    ls_bit64 ft = ast_get_child1(ib.p, fld);
    or (ft == 0) { return 0; };
    return array_get_n_dims(ib.p, ft);
}
ls_bit64 struct_parse_decl(Parser *p);


// ============================================================
// struct / enum / typedef
// ============================================================
ls_bit64 struct_parse_decl(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected bitGroup name", 22);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    /* 前向声明 struct Name; */
    or (tok_cur_kind(p) == TOK_SEMI) {
        tok_advance(p);
        ls_bit64 sid = ast_new(p, AST_STRUCT_DECL, line, col);
        ast_set_name(p, sid, name_ptr, name_len);
        struct_typename_add(p, name_ptr, name_len);
        ast_set_flags(p, sid, AST_FLAG_STRUCT_IS_FORWARD);   /* is_forward = 2 */
        return sid;
    };

    tok_expect(p, TOK_LBRACE, "expected '{'", 10);

    ls_bit64 sid__2 = ast_new(p, AST_STRUCT_DECL, line, col);
    ast_set_name(p, sid__2, name_ptr, name_len);
    struct_typename_add(p, name_ptr, name_len);





    loop (; tok_cur_kind(p) != TOK_RBRACE && tok_cur_kind(p) != TOK_EOF ; ; ;) {
        /* C 风格：type name [N] [M] ...; */
        ls_bit64 ftype = type_parse_decl(p);
        or (ftype == 0) { return 0; };

        or (tok_cur_kind(p) != TOK_IDENT) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected field name", 19);
            return 0;
        };
        ls_bit64 fline = tok_cur_line(p);
        ls_bit64 fcol = tok_cur_col(p);
        ls_bit64 fptr = tok_cur_str_ptr(p);
        ls_bit64 flen = tok_cur_str_len(p);
        tok_advance(p);

        /* 新增：字段数组维度 type name[N][M]... 或 type name[] */
        ls_bit64 fdims[8];
        ls_bit64 fdi = 0;
        loop (; fdi < 8 ;; ;) {
            fdims[fdi] = 0;
            fdi = fdi + 1;
        }
        ls_bit64 fn_dims = 0;
        ls_bit64 farray_size = 0;
        ls_bit64 is_dynamic = 0;

        loop (; tok_cur_kind(p) == TOK_LBRACKET ; ; ;) {
            tok_advance(p);
            or (tok_cur_kind(p) == TOK_RBRACKET) {
                tok_advance(p);
                // 动态数组 []：struct 字段不支持
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                          "struct 字段不支持动态数组 '[]'，请用定长 '[N]'", 60);
                return 0;
            };
            or (tok_cur_kind(p) == TOK_INT_LIT) {
                ls_bit64 sz = tok_cur_int(p);
                tok_advance(p);
                tok_expect(p, TOK_RBRACKET, "expected ']'", 10);
                or (fn_dims < 8) {
                    fdims[fn_dims] = sz;
                    fn_dims = fn_dims + 1;
                };
            };
        }

        // 计算 array_size
        or (fn_dims > 0) {
            ls_bit64 total = 1;
            ls_bit64 k = 0;
            loop (; k < fn_dims ; ; ;) {
                total = total * fdims[k];
                k = k + 1;
            }
            farray_size = total;
        };

        // 写 ftype 的数组维度（如果 ftype 不是数组，fn_dims=0，array_set_dims 清零）
        array_set_n_dims(p, ftype, 0);
        array_set_size(p, ftype, 0);
        or (fn_dims > 0) {
            ls_bit64 fk = 0;
            loop (; fk < fn_dims ;; ;) {
                array_set_dim(p, ftype, fk, fdims[fk]);
                fk = fk + 1;
            }
            array_set_n_dims(p, ftype, fn_dims);
            array_set_size(p, ftype, farray_size);
        };

        tok_expect(p, TOK_SEMI, "expected ';'", 10);

        ls_bit64 fid = ast_new(p, AST_VAR_DECL, fline, fcol);
        ast_set_name(p, fid, fptr, flen);
        ast_set_child1(p, fid, ftype);
        ast_add_child(p, sid__2, fid);
    }
    tok_expect(p, TOK_RBRACE, "expected '}'", 10);
    or (tok_cur_kind(p) == TOK_SEMI) { tok_advance(p); };
    return sid__2;
}

ls_bit64 struct_typedef_check(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 alias_ptr = ast_get_name_ptr(p, d);
    ls_bit64 alias_len = ast_get_name_len(p, d);
    ls_bit64 base = ast_get_child1(p, d);
    symtab_insert(st, SYM_TYPE, alias_ptr, alias_len, d, base, 0, 0);
    return 0;
}
ls_bit64 struct_typedef_parse(Parser *p);


ls_bit64 struct_typedef_parse(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);

    ls_bit64 base = type_parse_decl(p);
    or (base == 0) { return 0; };

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected bitNickName alias name", 31);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    tok_expect(p, TOK_SEMI, "expected ';'", 10);

    ls_bit64 tid = ast_new(p, AST_TYPEDEF_DECL, line, col);
    ast_set_name(p, tid, name_ptr, name_len);
    struct_typename_add(p, name_ptr, name_len);

    ast_set_child1(p, tid, base);
    return tid;
}

ls_bit64 struct_typename_add(Parser *p, ls_bit64 name_ptr, ls_bit64 len){
    or (struct_typename_has(p, name_ptr, len) == 1) { return 0; };
    or (p.n_type_names >= p.cap_type_names) {
        ls_bit64 new_cap = p.cap_type_names * 2;
        ls_bit64 old_bytes = p.cap_type_names * 8;
        ls_bit64 new_bytes = new_cap * 8;
        p.type_name_ptrs = util_arr_grow(p.type_name_ptrs, old_bytes, new_bytes);
        p.type_name_lens = util_arr_grow(p.type_name_lens, old_bytes, new_bytes);
        p.cap_type_names = new_cap;
    };
    ls_mem *copy = ls_alloc(len + 1);
    ls_memcpy(copy, name_ptr, len);
    ls_bit64 *ptrs[] = p.type_name_ptrs;
    ls_bit64 *lens[] = p.type_name_lens;
    ptrs[p.n_type_names] = copy;
    lens[p.n_type_names] = len;
    p.n_type_names = p.n_type_names + 1;
    return 0;
}
ls_bit64 struct_typename_has(Parser *p, ls_bit64 name_ptr, ls_bit64 len);


ls_bit64 struct_typename_has(Parser *p, ls_bit64 name_ptr, ls_bit64 len){

    ls_bit64 i = 0;
    loop (; i < p.n_type_names ; ; ;) {
        ls_bit64 *ptrs[] = p.type_name_ptrs;
        ls_bit64 *lens[] = p.type_name_lens;
        ls_bit64 pi = ptrs[i];
        ls_bit64 li = lens[i];
        or (li == len) {
            or (util_str_eq(pi, li, name_ptr, len) == 1) {
                return 1;
            };
        };



        i = i + 1;
    }
    return 0;
}


/*
 * 区 10：函数
 * 边界：函数声明解析/检查/构建、参数处理、函数签名、函数调用、协议调用、穿透扫描
 * 前缀：func_，跨类：func_expr_*（函数+表达式）
 */


ls_bit64 func_build(IrBuilder *ib, ls_bit64 ast_id);


// 函数：前向/extern 跳过 → 建 IR 函数 → 签名哈希 → 契约 → 作用域 → 参数 → body → 兜底 return
ls_bit64 func_build(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    ls_bit64 ret_type = ast_get_child3(p, ast_id);
    ls_bit64 body = ast_get_child2(p, ast_id);

    ls_bit64 flags = ast_get_flags(p, ast_id);
    or ((flags & AST_FLAG_FUNC_IS_FORWARD) != 0) { return 0; };
    or ((flags & AST_FLAG_FUNC_IS_EXTERN) != 0) { return 0; };

    ls_bit64 n_params = 0;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, ast_id, i);
        or (ast_get_kind(p, c) == AST_PARAM) { n_params = n_params + 1; };
        i = i + 1;
    }

    ls_bit64 fid = ir_func_create(ib, name_ptr, name_len, n_params);
    ib.current_func = fid;
    ib.current_func_node = ast_id;

    // 每个函数独立的「变量名 → 类型名」诊断表
    diag_reset();

    // 函数签名哈希 + 契约（顺序不能变：原代码契约在 n_vars 重置之前）
    func_build_signature_hash(ib, ast_id, fid);
    or (func_build_contracts(ib, ast_id, fid) == 1) { return 0; };

    // 每个函数独立 var_map
    ib.n_vars = 0;
    ib.n_scopes = 0;

    symtab_var_scope_push(ib);

    func_build_params(ib, ast_id, fid);
    /* ENSURE 隐式返回值变量（类型同返回类型）
       ★ 2026-12-05（爸爸定的语义）：ENSURE 条件首标识符 = 返回值变量名，
         在这里建一个初始 0 的 vreg 登记进 var_map，函数体可直接赋值使用；
         return 处先求 ENSURE 守卫（读的就是这个 vreg），再返回 return 的表达式。 */
    or (1) {
        ls_bit64 ens_n = ast_get_child4(p, ast_id);
        or (ens_n != 0) {
            ls_bit64 rn = ast_get_child5(p, ast_id);
            or (rn != 0) {
                ls_bit64 rv = ir_new_vreg(ib, fid);
                ir_emit_mov_imm(ib, fid, rv, 0);
                var_insert(ib, ast_get_name_ptr(p, rn), ast_get_name_len(p, rn),
                           rv, 0, 8, 0, 0);
            };
        };
    };
    func_build_body(ib, ast_id);
    func_build_default_ret(ib, ast_id, fid);

    symtab_var_scope_pop(ib);
    ib.current_func = 65535;
    ib.current_func_node = 0;
    return 0;
}
ls_bit64 func_build_signature_hash(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid);


// 函数签名哈希（对齐 C 版 fn->func_sig_hash）
ls_bit64 func_build_signature_hash(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fsh_set[] = fs.func_sig_hash;
    fsh_set[fid] = func_compute_sig_hash(ib, ast_id, name_ptr, name_len);
    return 0;
}
ls_bit64 func_build_contracts(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid);


// 提取契约（对齐 C 版 IrFunc.contracts：type/cond_text/msg/hash）
// 返回 1 = cblk 分配失败，调用方必须立即 return（原代码此处直接跳出 func_build）
ls_bit64 func_build_contracts(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *cq_s[] = p.func_req_start;
    ls_bit64 *cq_c[] = p.func_req_count;
    ls_bit64 *cq_cond[] = p.req_cond;
    ls_bit64 *cq_mp[] = p.req_msg_ptr;
    ls_bit64 *cq_ml[] = p.req_msg_len;
    ls_bit64 *cq_pre[] = p.req_is_pre;

    ls_bit64 cq_start = cq_s[ast_id];
    ls_bit64 cq_cnt = cq_c[ast_id];
    or (cq_cnt > 32) { cq_cnt = 32; };   // 对齐 C 版上限

    // v2.0：@no_bin（或 @no）→ 契约不编进二进制，整块跳过
    or (contract_switch_emit_enabled() == 0) { cq_cnt = 0; };

    or (cq_cnt > 0) {
        ls_bit64 *cs_arr[] = fs.contracts_start;
        ls_mem *cblk = ls_alloc(2048);   // 32 * 8 * 8
        or (cblk == 0) { return 1; };     // 分配失败：跳过契约块，不崩
        cs_arr[fid] = cblk;
        ls_bit64 *cb[] = cblk;

        // 函数签名哈希（契约里要写）
        ls_bit64 *fsh_arr[] = fs.func_sig_hash;
        ls_bit64 fsh_val = fsh_arr[fid];

        ls_bit64 *nc_arr[] = fs.n_contracts;
        ls_bit64 ci = 0;
        loop (; ci < cq_cnt ; ; ;) {
            ls_bit64 rq = cq_start + ci;
            ls_bit64 cond_ast = cq_cond[rq];
            or (cond_ast != 0) {
                // ctype: 0 = 入口检查，1 = 出口检查
                ls_bit64 ctype = 1;
                or (cq_pre[rq] == 1) { ctype = 0; };

                // cond_text 走 expr_to_str_buf
                ls_bit64 sb = util_strbuf_new();
                expr_to_str_buf(p, cond_ast, sb);
                ls_bit64 *sbp2[] = sb;
                ls_bit64 cond_ptr = sbp2[0];
                ls_bit64 cond_len = sbp2[1];

                ls_bit64 mptr = cq_mp[rq];
                ls_bit64 mlen = cq_ml[rq];

                ls_bit64 cond_hash = 0;
                or (cond_len > 0) { cond_hash = util_hash_fnv1a_64(cond_ptr, cond_len); };

                // contract_hash = fname + type + cond_text + msg 的 FNV-1a
                ls_bit64 ch = 14695981039346656037;
                ls_bit64 k = 0;
                loop (; k < name_len ; ; ;) {
                    ch = ch ^ ls_char_at(name_ptr, k);
                    ch = ch * 1099511628211;
                    k = k + 1;
                }
                ch = ch ^ ctype;
                ch = ch * 1099511628211;
                k = 0;
                loop (; k < cond_len ; ; ;) {
                    ch = ch ^ ls_char_at(cond_ptr, k);
                    ch = ch * 1099511628211;
                    k = k + 1;
                }
                k = 0;
                loop (; k < mlen ; ; ;) {
                    ch = ch ^ ls_char_at(mptr, k);
                    ch = ch * 1099511628211;
                    k = k + 1;
                }

                cb[ci * 8 + 0] = ctype;
                cb[ci * 8 + 1] = cond_ptr;
                cb[ci * 8 + 2] = cond_len;
                cb[ci * 8 + 3] = mptr;
                cb[ci * 8 + 4] = mlen;
                cb[ci * 8 + 5] = cond_hash;
                cb[ci * 8 + 6] = ch;
                cb[ci * 8 + 7] = fsh_val;
            };
            ci = ci + 1;
        }
        nc_arr[fid] = cq_cnt;
    };
    return 0;
}
ls_bit64 func_build_params(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid);


// 参数插（含参数类型登记）
ls_bit64 func_build_params(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid){
    Parser *p = ib.p;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    // 参数插
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, ast_id, i);
        or (ast_get_kind(p, c) == AST_PARAM) {
            ls_bit64 pname_ptr = ast_get_name_ptr(p, c);
            ls_bit64 pname_len = ast_get_name_len(p, c);
            ls_bit64 ptype = ast_get_child1(p, c);
            ls_bit64 pv = ir_new_vreg(ib, fid);
            ls_bit64 p_is_ptr = 0;
            ls_bit64 p_struct_sym = 0;
            or (ptype != 0 && ast_get_kind(p, ptype) == AST_TYPE) {
                ls_bit64 pf = ast_get_flags(p, ptype);
                or ((pf & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0){p_is_ptr = 1;};
                ls_bit64 tn_ptr = ast_get_name_ptr(p, ptype);
                ls_bit64 tn_len = ast_get_name_len(p, ptype);
                ls_bit64 tn_ptr_saved = tn_ptr;
                ls_bit64 tn_len_saved = tn_len;
                or (util_str_eq(tn_ptr_saved, tn_len_saved, "ls_bit16_bit16", 14) == 1 ||
                util_str_eq(tn_ptr_saved, tn_len_saved, "ls_bit32_bit32", 14) == 1 ||
                util_str_eq(tn_ptr_saved, tn_len_saved, "ls_bit1_bit8_bit23", 18) == 1 ||
                util_str_eq(tn_ptr_saved, tn_len_saved, "ls_bit1_bit11_bit52", 19) == 1 ||
                util_str_eq(tn_ptr_saved, tn_len_saved, "ls_bit64_bit64", 14) == 1) {
                    ir_vreg_set_float(ib, fid, pv);
                };
                SymTab *st_p = ib.st;
                or (st_p != 0) {
                    ls_bit64 sj = symtab_lookup_global(st_p, tn_ptr_saved, tn_len_saved);
                    or (sj < st_p.n_syms) {
                        ls_bit64 *sk_p[] = st_p.sym_kind;
                        or (sk_p[sj] == SYM_TYPE) {
                            ls_bit64 *sn_p[] = st_p.sym_node;
                            ls_bit64 snode = sn_p[sj];
                            or (snode != 0 && ast_get_kind(p, snode) == AST_STRUCT_DECL) {
                                p_struct_sym = sj + 1;
                            };
                        };
                    };
                };
            };
            /* 按参数类型算 elem_size */
            ls_bit64 p_elem_size = 8;
            or (p_is_ptr == 1 && ptype != 0) {
                ls_bit64 pt_ptr = ast_get_name_ptr(p, ptype);
                ls_bit64 pt_len = ast_get_name_len(p, ptype);
                or (util_str_eq(pt_ptr, pt_len, "ls_bit8", 7) == 1 ||
                    util_str_eq(pt_ptr, pt_len, "ls_bit8_symbol", 14) == 1) { p_elem_size = 1; };
                or (util_str_eq(pt_ptr, pt_len, "ls_bit16", 8) == 1 ||
                    util_str_eq(pt_ptr, pt_len, "ls_bit16_symbol", 15) == 1) { p_elem_size = 2; };
                or (util_str_eq(pt_ptr, pt_len, "ls_bit32", 8) == 1 ||
                    util_str_eq(pt_ptr, pt_len, "ls_bit32_symbol", 15) == 1) { p_elem_size = 4; };
            };
            var_insert8(ib, pname_ptr, pname_len, pv, p_is_ptr, p_struct_sym, p_elem_size, 0);
            // 参数也登记类型（指针不算无符号整数比较场景）
            or (ptype != 0 && ast_get_kind(p, ptype) == AST_TYPE && p_is_ptr == 0) {
                ls_bit64 dtp = ast_get_name_ptr(p, ptype);
                ls_bit64 dtl = ast_get_name_len(p, ptype);
                diag_record(pname_ptr, pname_len, dtp, dtl);
            };
        };
        i = i + 1;
    }
    return 0;
}
ls_bit64 func_build_body(IrBuilder *ib, ls_bit64 ast_id);


// 函数体构建
ls_bit64 func_build_body(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 body = ast_get_child2(p, ast_id);
    or (body != 0) { control_build_block(ib, body); };
    return 0;
}
ls_bit64 func_build_default_ret(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid);


// 兜底：函数体最后一条不是 RET 时补默认 return（对齐 C 版 func_build）
ls_bit64 func_build_default_ret(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 fid){
    Parser *p = ib.p;
    IrFuncSoA *bf_fs = ib.funcs;
    // 兜底：函数体最后一条不是 RET 时补默认 return（对齐 C 版 func_build）
    ls_bit64 bf_fid = ib.current_func;
    IrFuncSoA *bf_fs__2 = ib.funcs;
    ls_bit64 *bf_tl[] = bf_fs__2.tail;
    ls_bit64 bf_tail = bf_tl[bf_fid];
    ls_bit64 bf_need = 0;
    or (bf_tail == 0) {
        bf_need = 1;
    };
    or (bf_tail != 0) {
        IrInstSoA *bf_is = ib.insts;
        ls_bit64 *bf_op[] = bf_is.op;
        or (bf_op[bf_tail] != IR_RET) { bf_need = 1; };
    };
    or (bf_need == 1) {
        // void / ls_void 函数不设 rax，只 codegen_emit IR_RET(-1)
        ls_bit64 bf_void = 0;
        ls_bit64 bf_rt = ast_get_child3(p, ast_id);
        or (bf_rt != 0 && ast_get_kind(p, bf_rt) == AST_TYPE) {
            ls_bit64 bf_rp = ast_get_name_ptr(p, bf_rt);
            ls_bit64 bf_rl = ast_get_name_len(p, bf_rt);
            or (util_str_eq(bf_rp, bf_rl, "void", 4) == 1) { bf_void = 1; };
            or (util_str_eq(bf_rp, bf_rl, "ls_void", 7) == 1) { bf_void = 1; };
        };
        ls_bit64 bf_z = 0 - 1;
        or (bf_void == 0) {
            bf_z = ir_new_vreg(ib, bf_fid);
            ir_emit_mov_imm(ib, bf_fid, bf_z, 0);
        };
        /* 隐式返回 —— 写隐式返回值 + ENSURE 守卫 */
        or (bf_void == 0) {
            s41_return_ensure(ib, ast_id, bf_z);
        };
        ir_emit_ret(ib, bf_fid, 0 - 1);
    };

    return 0;
}

// 判断一次普通函数调用（AST_CALL）的所有实参是否都「无表达式」
//   是 → 可以自动补齐成协议调用（打印 + 穿透）
ls_bit64 func_call_args_plain(Parser *p, ls_bit64 call_id){
    ls_bit64 n = ast_child_count(p, call_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 a = ast_child(p, call_id, i);
        or (a != 0) {
            or (expr_arg_has_expr(p, a) == 1) { return 0; };
        };
        i = i + 1;
    }
    return 1;
}

ls_bit64 func_check_body(Sema *s, Parser *p, ls_bit64 d){
    // 进函数 scope（depth=1）
    symtab_push_scope(s.st);

    /* ENSURE 隐式返回值变量登记进 sema 作用域
       类型 = 函数返回类型（直接复用 AST_TYPE 节点，与普通变量一致） */
    or (1) {
        /* ★ 2026-12-05：判据从 flag 改为「child4 有 ENSURE 条件 && child5 有名」，
           因为 flag 留给「sema 已处理过」用（见 check_func 的 void 放宽）。 */
        ls_bit64 ens_n = ast_get_child4(p, d);
        ls_bit64 rn = ast_get_child5(p, d);
        ls_bit64 rt = ast_get_child3(p, d);
        or (ens_n != 0 && rn != 0 && rt != 0) {
            symtab_insert(s.st, SYM_VAR, ast_get_name_ptr(p, rn),
                          ast_get_name_len(p, rn), rn, rt, 0, 0);
        };
    };

    // v3.1：@EnterMust / @OutputEnsures 声明方式整体删除。
    // 规则 A/B/C/E（open 函数必须/禁止写旧契约）一并作废，契约只走 '@' 三种形态。
    // v2.0：登记当前函数节点（规则 18 用）
    s.cur_func = d;


//--------------契约自举优化------------
    // ===== v3.1 strict-contract：open 函数的「必须写契约」规则 =====
    //   判据：
    //     open + 有参数      → 函数体内必须至少 1 个 AST_CALL_CONTRACT
    //     open + 非 ls_void  → 必须有 AST_RETURN_CONTRACT
    //   ⚠️ main.ls 自身无 open 函数（只有 open bitGroup / open const），
    //      此段对 main.ls 零影响；对 import 依赖模块的 open 函数生效。
    or (g_contract_strict == 1) {
        ls_bit64 fn_flags_strict = ast_get_flags(p, d);
        ls_bit64 fn_is_open = (fn_flags_strict & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
        or (fn_is_open != 0) {
            // 数参数（n 在下面会重新算，这里用局部变量避免干扰）
            ls_bit64 np_strict = 0;
            ls_bit64 ni_strict = 0;
            ls_bit64 n_strict = ast_child_count(p, d);
            loop (; ni_strict < n_strict ; ; ;) {
                ls_bit64 c_strict = ast_child(p, d, ni_strict);
                or (ast_get_kind(p, c_strict) == AST_PARAM) {
                    np_strict = np_strict + 1;
                };
                ni_strict = ni_strict + 1;
            }
            // 扫 body 里的契约节点
            ls_bit64 has_call_c = 0;
            ls_bit64 has_ret_c  = 0;
            ls_bit64 body_strict = ast_get_child2(p, d);
            or (body_strict != 0) {
                contract_scan_in_body(p, body_strict, &has_call_c, &has_ret_c);
            };
            /* ★ 2026-12-04（对齐 C 版 sema.c:2356-2360）：
               ENSURE:(P) 前缀 = 返回契约；形参上 REQUIRE:(P) = 传参契约。 */
            or (ast_get_child4(p, d) != 0) { has_ret_c = 1; };
            ls_bit64 npr_strict = 0;
            loop (; npr_strict < n_strict ; ; ;) {
                ls_bit64 cp_strict = ast_child(p, d, npr_strict);
                or (ast_get_kind(p, cp_strict) == AST_PARAM) {
                    or (ast_get_child3(p, cp_strict) != 0) { has_call_c = 1; };
                };
                npr_strict = npr_strict + 1;
            }
            // 规则 A：open 有参数 → 必须有函数契约 OR 返回契约
            // v3.1：原「必须有函数契约」对 memory_ls/runtime_ls 层
            // 纯工具函数过严——这些函数只需要返回契约（return @(P)），不需要函数契约。
            // 改判据为「函数契约 OR 返回契约」，两者有其一即放行。
            // ⚠️ 副作用：有返回契约但业务上需要函数契约的 open 函数，规则 A 抓不到。
            // 当前 memory_ls（62）+ runtime_ls/print（8）全是纯工具函数，
            // 无此风险。业务模块（unknown_Compiler/src/main.ls 自身无 open 函数，
            // 其他模块如 import ls_platform 保持原规则）不受影响。
            or (np_strict > 0 && has_call_c == 0 && has_ret_c == 0) {
                err_sema_add(s, ast_get_line(p, d), ast_get_col(p, d),
                               "open 函数有参数时必须写函数契约 @被调函数(传参)", 66);
            };
            // 规则 B：open 非 ls_void → 必须有返回契约
            ls_bit64 ret_node_strict = ast_get_child3(p, d);
            or (ret_node_strict != 0) {
                TypeStr *fn_ret_strict = type_from_ast(p, s.st, ret_node_strict);
                or (fn_ret_strict != 0) {
                    ls_bit64 ret_void_s = 0;
                    or (util_str_eq(fn_ret_strict.ptr, fn_ret_strict.len, "ls_void", 7) == 1) { ret_void_s = 1; };
                    or (util_str_eq(fn_ret_strict.ptr, fn_ret_strict.len, "void", 4) == 1) { ret_void_s = 1; };
                    or (ret_void_s == 0 && has_ret_c == 0) {
                        err_sema_add(s, ast_get_line(p, d), ast_get_col(p, d),
                                       "open 非 ls_void 函数必须写返回契约 return @(条件);", 62);
                    };
                };
            };
        };
    };
    // ===== strict 检查结束 =====
//-------------------------



    // 收集参数（PARAM，depth=1）
    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, d, i);
        or (ast_get_kind(p, c) == AST_PARAM) {
            ls_bit64 pname_ptr = ast_get_name_ptr(p, c);
            ls_bit64 pname_len = ast_get_name_len(p, c);
            ls_bit64 ptype = ast_get_child1(p, c);
            symtab_insert(s.st, SYM_PARAM, pname_ptr, pname_len, c, ptype, 0, 0);
        };
        i = i + 1;
    }

    // v2.0：契约类型声明形态的变量也入符号表（供函数体引用）
    or (1) {
        ls_bit64 *cf_s[] = p.func_req_start;
        ls_bit64 *cf_c[] = p.func_req_count;
        ls_bit64 *cf_tf[] = p.req_is_type_form;
        ls_bit64 *cf_ta[] = p.req_type_ast;
        ls_bit64 *cf_np[] = p.req_name_ptr;
        ls_bit64 *cf_nl[] = p.req_name_len;
        ls_bit64 cf_start = cf_s[d];
        ls_bit64 cf_cnt = cf_c[d];
        ls_bit64 cfi = 0;
        loop (; cfi < cf_cnt ; ; ;) {
            ls_bit64 cf_idx = cf_start + cfi;
            or (cf_tf[cf_idx] == 1) {
                ls_bit64 cnp = cf_np[cf_idx];
                ls_bit64 cnl = cf_nl[cf_idx];
                ls_bit64 cta = cf_ta[cf_idx];
                or (cnp != 0) {
                    symtab_insert(s.st, SYM_VAR, cnp, cnl, cta, cta, 0, 0);
                };
            };
            cfi = cfi + 1;
        }
    };

    // ★ 形参全部登记完 → 把当前作用域标记为「函数体根作用域」。
    //   唯一性检查从最内层往外查，查到根就停（不再看全局作用域）。
    symtab_mark_func_body(s.st, s);

    // 拿返回类型
    ls_bit64 ret_node = ast_get_child3(p, d);
    TypeStr *fn_ret_ts = type_from_ast(p, s.st, ret_node);

    // 函数体
    ls_bit64 body = ast_get_child2(p, d);
    or (body != 0) {
        // ★ 新增：返回类型与函数体必须成对
        //   - 返回 ls_void 的函数体内出现 return → 编译报错
        //   - 返回非 ls_void 的函数体内没有 return → 编译报错
        or (fn_ret_ts != 0) {
            ls_bit64 ret_is_void = 0;
            or (util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "ls_void", 7) == 1) { ret_is_void = 1; };
            or (util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "void", 4) == 1) { ret_is_void = 1; };
            ls_bit64 has_ret = control_body_has_return(p, body);
            or (ret_is_void == 1 && has_ret == 1) {
                err_sema_add(s, ast_get_line(p, d), ast_get_col(p, d),
                               "ls_void 函数内不能出现 return", 36);
            };
            // ★ 2026-12-04：判「缺兜底」用 stmt_always_exits（所有路径都离开），
            //   与 C 侧一致；control_body_has_return 只判「出现过 return」，偏宽。
            ls_bit64 all_exit = stmt_always_exits(p, body);
            or (ret_is_void == 0 && all_exit == 0) {
                // 定位到最后一条不必然离开的语句（or 链 → `or` 行），找不到退回签名行
                ls_bit64 ffs = find_fallthrough_stmt(p, body);
                ls_bit64 e_line = ast_get_line(p, d);
                ls_bit64 e_col  = ast_get_col(p, d);
                or (ffs != 0) {
                    e_line = ast_get_line(p, ffs);
                    e_col  = ast_get_col(p, ffs);
                };
                err_sema_add(s, e_line, e_col,
                               "非 ls_void 函数内必须有 return", 37);
            };
        };
        control_check_block(s, p, body, fn_ret_ts);   // ← 传 fn_ret_ts
    };

    // 弹出函数 scope
    symtab_pop_scope(s.st);
    // v2.0：离开函数体，清空当前函数登记（规则 18 不再误判）
    s.cur_func = 0;
    return 0;
}

// 顶层声明检查：本层登记符号 + 检查签名契约 + 函数重定义检测。
//   函数重定义规则：前向+定义 → 用定义替换；定义+前向 → 忽略；
//   前向+前向 → 允许；定义+定义 → 报错（返回类型同名「函数重复定义」，
//   异名「返回类型歧义」）。.ls 源允许先声明后实现 / 同签名重复前向，故不报。
ls_bit64 func_check_decl_s1(Sema *s, Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = ast_get_name_ptr(p, d);
    ls_bit64 name_len = ast_get_name_len(p, d);

    ls_bit64 existing = symtab_lookup_global(st, name_ptr, name_len);
    or (existing < st.n_syms) {
        ls_bit64 sk[] = st.sym_kind;
        or (sk[existing] == SYM_FUNC) {
            /* 已存在同名函数：允许 前向+定义、定义+前向、前向+前向，
               只有 定义+定义 才报重定义（对齐 C 版 sema.c）。
               返回类型相同 → 函数重复定义；不同 → 返回类型歧义。 */
            ls_bit64 sn[] = st.sym_node;
            ls_bit64 old = sn[existing];
            or (old == 0) {
                /* 旧节点丢失，直接覆盖 */
                symtab_insert(st, SYM_FUNC, name_ptr, name_len, d, 0, 0, 0);
                return 0;
            };
            ls_bit64 old_flags = ast_get_flags(p, old);
            ls_bit64 new_flags = ast_get_flags(p, d);
            ls_bit64 old_fwd = old_flags & AST_FLAG_FUNC_IS_FORWARD;
            ls_bit64 new_fwd = new_flags & AST_FLAG_FUNC_IS_FORWARD;
            or (old_fwd != 0 && new_fwd == 0) {
                /* 前向 + 定义：用定义替换 */
                sn[existing] = d;
                return 0;
            };
            or (old_fwd == 0 && new_fwd != 0) {
                /* 定义 + 前向：忽略前向 */
                return 0;
            };
            or (old_fwd != 0 && new_fwd != 0) {
                /* 前向 + 前向：允许多次声明 */
                return 0;
            };
            /* 定义 + 定义：报错，区分返回类型同名/异名 */
            ls_bit64 ort = ast_get_child3(p, old);
            ls_bit64 nrt = ast_get_child3(p, d);
            ls_bit64 orp = 0;
            ls_bit64 orl = 0;
            ls_bit64 nrp = 0;
            ls_bit64 nrl = 0;
            or (ort != 0) { orp = ast_get_name_ptr(p, ort); orl = ast_get_name_len(p, ort); };
            or (nrt != 0) { nrp = ast_get_name_ptr(p, nrt); nrl = ast_get_name_len(p, nrt); };
            ls_bit64 same_ret = 0;
            or (orp != 0 && nrp != 0) {
                or (util_str_eq(orp, orl, nrp, nrl) == 1) { same_ret = 1; };
            };
            /* 拼消息：前缀(20B) + name + '(1B) */
            ls_bit64 total = 20 + name_len + 1;
            ls_mem *buf_m = ls_alloc(total + 1);
            ls_bit64 bp = buf_m;
            or (same_ret == 1) {
                ls_memcpy(bp, "函数重复定义 '", 20);
            };
            or (same_ret == 0) {
                ls_memcpy(bp, "返回类型歧义 '", 20);
            };
            ls_memcpy(bp + 20, name_ptr, name_len);
            ls_memcpy(bp + 20 + name_len, "'", 1);
            err_sema_add(s, ast_get_line(p, d), ast_get_col(p, d), bp, total);
            return 0;
        };
    };

    symtab_insert(st, SYM_FUNC, name_ptr, name_len, d, 0, 0, 0);
    return 0;
}

ls_bit64 func_compute_sig_hash(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 name_ptr, ls_bit64 name_len){
    Parser *p = ib.p;
    ls_bit64 h = 14695981039346656037;

    // 函数名
    ls_bit64 i = 0;
    loop (; i < name_len ; ; ;) {
        ls_bit64 c = ls_char_at(name_ptr, i);
        h = h ^ c;
        h = h * 1099511628211;
        i = i + 1;
    }

    // '('
    h = h ^ 40;   // '('
    h = h * 1099511628211;

    // 参数
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 pi = 0;
    ls_bit64 first = 1;
    loop (; pi < n ; ; ;) {
        ls_bit64 c__2 = ast_child(p, ast_id, pi);
        or (ast_get_kind(p, c__2) == AST_PARAM) {
            or (first == 0) {
                h = h ^ 44;   // ','
                h = h * 1099511628211;
            };
            first = 0;
            ls_bit64 ptype = ast_get_child1(p, c__2);
            or (ptype != 0 && ast_get_kind(p, ptype) == AST_TYPE) {
                ls_bit64 tn_ptr = ast_get_name_ptr(p, ptype);
                ls_bit64 tn_len = ast_get_name_len(p, ptype);
                ls_bit64 ti = 0;
                loop (; ti < tn_len ; ; ;) {
                    ls_bit64 tc = ls_char_at(tn_ptr, ti);
                    h = h ^ tc;
                    h = h * 1099511628211;
                    ti = ti + 1;
                }
                // 指针层数
                ls_bit64 pf = ast_get_flags(p, ptype);
                ls_bit64 depth = pf & AST_FLAG_TYPE_PTR_DEPTH_MASK;
                ls_bit64 di = 0;
                loop (; di < depth ; ; ;) {
                    h = h ^ 42;   // '*'
                    h = h * 1099511628211;
                    di = di + 1;
                }
            };
        };
        pi = pi + 1;
    }

    // ')'
    h = h ^ 41;   // ')'
    h = h * 1099511628211;

    // '->'
    h = h ^ 45; h = h * 1099511628211;   // '-'
    h = h ^ 62; h = h * 1099511628211;   // '>'

    // 返回类型
    ls_bit64 ret_type = ast_get_child3(p, ast_id);
    or (ret_type != 0 && ast_get_kind(p, ret_type) == AST_TYPE) {
        ls_bit64 tn_ptr__2 = ast_get_name_ptr(p, ret_type);
        ls_bit64 tn_len__2 = ast_get_name_len(p, ret_type);
        ls_bit64 ti__2 = 0;
        loop (; ti__2 < tn_len__2 ; ; ;) {
            ls_bit64 tc__2 = ls_char_at(tn_ptr__2, ti__2);
            h = h ^ tc__2;
            h = h * 1099511628211;
            ti__2 = ti__2 + 1;
        }
        ls_bit64 rf = ast_get_flags(p, ret_type);
        ls_bit64 depth__2 = rf & AST_FLAG_TYPE_PTR_DEPTH_MASK;
        ls_bit64 di__2 = 0;
        loop (; di__2 < depth__2 ; ; ;) {
            h = h ^ 42;
            h = h * 1099511628211;
            di__2 = di__2 + 1;
        }
    };

    return h;
}
ls_bit64 func_expr_build_auto_protocol_call(IrBuilder *ib, ls_bit64 call_id);
ls_bit64 s4_lookup_func_node(IrBuilder *ib, ls_bit64 fname_ptr, ls_bit64 fname_len);
ls_bit64 s4_call_require_av(IrBuilder *ib, ls_bit64 fn_node, ls_bit64 n_args, ls_bit64 *args_a);


// 把普通函数调用 AST_CALL 按「协议调用」方式发射：打印 + PARAM + CALL
//   用于 return f(a) 的自动补齐（无表达式传参），打印只在 --protocol-print 下发生
ls_bit64 func_expr_build_auto_protocol_call(IrBuilder *ib, ls_bit64 call_id){
    Parser *p = ib.p;
    ls_bit64 callee = ast_get_child1(p, call_id);
    or (callee == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee);
    ls_bit64 fname_len = ast_get_name_len(p, callee);
    ls_bit64 n_args = ast_child_count(p, call_id);
    or (n_args < 0) { n_args = 0; };
    or (n_args > 64) { n_args = 64; };

    // 阶段 1：求值全部传参（PARAM / PRINT 都挪到循环外）
    ls_bit64 *avs = ls_alloc(8 * (n_args + 1));
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 a = ast_child(p, call_id, ai);
        ls_bit64_symbol av = 0;
        or (a != 0) {
            av = expr_build(ib, a);
            or (av == 0 - 1) { return 0 - 1; };
        };
        avs[ai] = av;
        ai = ai + 1;
    }

    // 阶段 2：打印
    or (contract_switch_protocol_print_enabled() == 1) {
        ls_bit64 pi = 0;
        loop (; pi < n_args ; ; ;) {
            ir_emit_protocol_print(ib, ib.current_func, avs[pi],
                                      fname_ptr, fname_len, pi);
            pi = pi + 1;
        }
    };

    // ★ 2026-12-04：REQUIRE 运行期守卫
    //   本路径绕过 func_expr_build_call，此前只有它发了守卫，
    //   导致 return f:5,p:nil; 的传参契约永不校验（call_contract_runtime 得 6 而非 1）。
    ls_bit64 rq_fn_a = s4_lookup_func_node(ib, fname_ptr, fname_len);
    or (rq_fn_a != 0) {
        s4_call_require_av(ib, rq_fn_a, n_args, avs);
    };

    // 阶段 3：写实参寄存器
    ls_bit64 qj = 0;
    loop (; qj < n_args ; ; ;) {
        ir_emit_param(ib, ib.current_func, qj, avs[qj]);
        qj = qj + 1;
    }

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}
ls_bit64 func_expr_build_call(IrBuilder *ib, ls_bit64 ast_id);




// ============================================================
// REQUIRE / ENSURE 运行期契约（IR_CONTRACT_CHECK）
//   做法：把谓词里引用的 形参名 / result 先算进临时变量，再把谓词里的
//         IDENT 改写成临时变量名，正常 expr_build 求条件 vreg，发守卫。
//   表：(名字 ptr, 名字 len, vreg) 严格同序，s4_subst_add 一次写一条。
// ============================================================
ls_bit64 s4_helper_n = 0;      /* 临时变量名序号（单调递增，跨函数唯一） */
ls_bit64 s4_sub_ptr = 0;       /* 名字 ptr / len / vreg 三列 */
ls_bit64 s4_sub_len = 0;
ls_bit64 s4_sub_n = 0;
ls_bit64 s4_sub_cap = 0;

/* 开一段替换表（每处检查一份，用完即弃） */
ls_bit64 s4_sub_begin(){
    or (s4_sub_cap == 0) {
        ls_mem *tm = ls_alloc(256 * 24);
        or (tm == 0) { return 0; };
        s4_sub_ptr = tm;
        s4_sub_cap = 256;
    };
    s4_sub_n = 0;
    return 1;
}

/* 生成名字 "S4_<n>" 并登记 (名字, vreg)：名字 ptr 写入 *out_ptr，返回长度 */
ls_bit64 s4_sub_add(ls_bit64 vreg, ls_bit64 out_ptr){
    or (s4_sub_n >= s4_sub_cap) { return 0; };
    s4_helper_n = s4_helper_n + 1;
    ls_mem *nm = ls_alloc(16);
    ls_mem *db = ls_alloc(24);
    or (nm == 0 || db == 0) { return 0; };
    ls_bit64 n = nm;
    ls_memset(n, 83, 1);       /* 'S' */
    ls_memset(n + 1, 52, 1);   /* '4' */
    ls_memset(n + 2, 95, 1);   /* '_' */
    ls_bit64 dl = util_int_to_dec_digits(db, s4_helper_n);
    ls_memcpy(n + 3, db, dl);
    ls_bit64 len = 3 + dl;

    ls_bit64 *t_ptr[] = s4_sub_ptr;
    t_ptr[s4_sub_n * 3 + 0] = n;
    t_ptr[s4_sub_n * 3 + 1] = len;
    t_ptr[s4_sub_n * 3 + 2] = vreg;
    or (out_ptr != 0) {
        ls_bit64 *op = out_ptr;
        *op = n;
    };
    s4_sub_n = s4_sub_n + 1;
    return len;
}

/* 按原名查替换表：命中返回 vreg，否则 -1 */
ls_bit64 s4_sub_lookup(ls_bit64 name_ptr, ls_bit64 name_len){
    or (s4_sub_cap == 0) { return 0 - 1; };
    ls_bit64 *t_ptr[] = s4_sub_ptr;
    ls_bit64 k = 0;
    loop (; k < s4_sub_n ; ; ;) {
        or (t_ptr[k * 3 + 1] == name_len) {
            or (util_str_eq(t_ptr[k * 3 + 0], name_len, name_ptr, name_len) == 1) {
                return t_ptr[k * 3 + 2];
            };
        };
        k = k + 1;
    }
    return 0 - 1;
}

/* 按 vreg 反查名字：返回 ptr，查不到 0；len 写 *out_len */
ls_bit64 s4_sub_name_of(ls_bit64 vreg, ls_bit64 out_len){
    or (s4_sub_cap == 0) { return 0; };
    ls_bit64 *t_ptr[] = s4_sub_ptr;
    ls_bit64 k = 0;
    loop (; k < s4_sub_n ; ; ;) {
        or (t_ptr[k * 3 + 2] == vreg) {
            ls_bit64 *ol = out_len;
            *ol = t_ptr[k * 3 + 1];
            return t_ptr[k * 3 + 0];
        };
        k = k + 1;
    }
    return 0;
}

/* 原地改写谓词 AST：把命中的 IDENT 名字换成临时变量名
   kind 0 = REQUIRE（形参名）；kind 1 = ENSURE（result） */
ls_bit64 s4_sub_rewrite(IrBuilder *ib, ls_bit64 expr_id, ls_bit64 kind){
    or (expr_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 k = ast_get_kind(p, expr_id);

    or (k == AST_IDENT) {
        ls_bit64 np = ast_get_name_ptr(p, expr_id);
        ls_bit64 nl = ast_get_name_len(p, expr_id);
        ls_bit64 v = 0 - 1;
        or (kind == 1 && util_str_eq(np, nl, "result", 6) == 1) {
            /* ENSURE：result → 返回值 vreg（表里以 0 号位登记） */
            v = s4_sub_lookup("result", 6);
        };
        or (v < 0) { v = s4_sub_lookup(np, nl); };
        or (v >= 0) {
            ls_bit64 tn_len = 0;
            ls_bit64 tn = s4_sub_name_of(v, &tn_len);
            or (tn != 0) { ast_set_name(p, expr_id, tn, tn_len); };
        };
        return 1;
    };
    or (k == AST_BINARY || k == AST_UNARY) {
        ls_bit64 c1 = ast_get_child1(p, expr_id);
        ls_bit64 c2 = ast_get_child2(p, expr_id);
        or (c1 != 0) { s4_sub_rewrite(ib, c1, kind); };
        or (c2 != 0) { s4_sub_rewrite(ib, c2, kind); };
        return 1;
    };
    or (k == AST_CAST) {
        ls_bit64 c1c = ast_get_child1(p, expr_id);
        or (c1c != 0) { s4_sub_rewrite(ib, c1c, kind); };
        return 1;
    };
    return 1;
}

/* 发一处守卫：cond 假 → contract violation: <原文> + exit(1)
   imm 传负数 = 失败 ls_exit(1)（codegen 按符号位判） */
ls_bit64 s4_emit_guard(IrBuilder *ib, ls_bit64 cond_v, ls_bit64 pred_ast){
    Parser *p = ib.p;
    ls_bit64 sb = util_strbuf_new();
    expr_to_str_buf(p, pred_ast, sb);
    ls_bit64 *sbp[] = sb;
    ir_emit_contract_check(ib, ib.current_func, cond_v, 0,
                           sbp[0], sbp[1], 0 - 1);
    return 1;
}

/* ★ 2026-12-04：传参契约守卫，文案对齐 C 版 ir_builder.c:3264
   "REQUIRE(%s): %s" → "REQUIRE(pp): (pp != 0)" */
ls_bit64 s4_emit_guard_named(IrBuilder *ib, ls_bit64 cond_v, ls_bit64 pred_ast,
                             ls_bit64 name_ptr, ls_bit64 name_len){
    Parser *p = ib.p;
    ls_bit64 sb = util_strbuf_new();
    util_strbuf_append(sb, "REQUIRE(", 8);
    util_strbuf_append(sb, name_ptr, name_len);
    util_strbuf_append(sb, "): ", 3);
    expr_to_str_buf(p, pred_ast, sb);
    ls_bit64 *sbp[] = sb;
    ir_emit_contract_check(ib, ib.current_func, cond_v, 0,
                           sbp[0], sbp[1], 0 - 1);
    return 1;
}

/* 查被调函数的定义 AST_FUNC_DECL（找不到返回 0） */
ls_bit64 s4_lookup_func_node(IrBuilder *ib, ls_bit64 fname_ptr, ls_bit64 fname_len){
    SymTab *st = ib.st;
    or (st == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 j = symtab_lookup_global(st, fname_ptr, fname_len);
    or (j >= st.n_syms) { return 0; };
    ls_bit64 *sk[] = st.sym_kind;
    or (sk[j] != SYM_FUNC) { return 0; };
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 fn_node = sn[j];
    or (fn_node == 0) { return 0; };
    or (ast_get_kind(p, fn_node) != AST_FUNC_DECL) { return 0; };
    return fn_node;
}

/* 把「返回值」写进 ENSURE 隐式变量 ret_name
   ret_name 已在函数入口 var_insert 过，这里查 vreg 后发 MOV */
ls_bit64 s41_set_ret_val(IrBuilder *ib, ls_bit64 fn_node, ls_bit64 val_v){
    or (fn_node == 0 || val_v < 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 f = ast_get_flags(p, fn_node);
    or ((f & AST_FLAG_FUNC_HAS_ENSURE_RET) == 0) { return 0; };
    ls_bit64 rn = ast_get_child5(p, fn_node);
    or (rn == 0) { return 0; };
    ls_bit64 rnp = ast_get_name_ptr(p, rn);
    ls_bit64 rnl = ast_get_name_len(p, rn);
    ls_bit64 dst = var_lookup(ib, rnp, rnl);
    or (dst < 0) { return 0; };
    ir_emit_mov(ib, ib.current_func, dst, val_v);
    return 1;
}

/* ENSURE 守卫求值（ret_name 已在 var 表里，直接 expr_build） */
ls_bit64 s41_ensure_guard(IrBuilder *ib, ls_bit64 fn_node){
    or (fn_node == 0) { return 0; };
    Parser *p = ib.p;
    or (ast_get_kind(p, fn_node) != AST_FUNC_DECL) { return 0; };
    /* ★ 2026-12-04（对齐 C 版）：判据改成「child4 有没有 ENSURE 条件」，不再看 flag。
       C 版 build_return 就是直接看 current_func_node->u.func.ensure_cond。 */
    ls_bit64 ens = ast_get_child4(p, fn_node);
    or (ens == 0) { return 0; };
    /* ★ 2026-12-05（对齐 C 版语义 + C 版报错）：
       ENSURE 条件是**普通谓词表达式**，在 return 时对当前作用域求值。
       谓词里只能引用**形参/局部变量**（C 版同款：build_ident 找不到就报错）。
       本次顺手把 C 版那句报错对齐过来（`build_ident 未找到 'x'`），
       不再默默落到 GLOBAL=0 让契约恒真/恒假。 */
    ls_bit64 nv0 = ib.n_vars;
    ls_bit64 cond_v = expr_build(ib, ens);
    /* 撤销求值期间可能临时插入的绑定（目前 expr_build 不插入，防御性保留） */
    ib.n_vars = nv0;
    or (cond_v >= 0) { s4_emit_guard(ib, cond_v, ens); };
    return 1;
}

/* return 出口 —— 先写隐式返回值，再发 ENSURE 守卫
   src：return 表达式的 vreg（<0 表示无返回值，此时只发守卫） */
ls_bit64 s41_return_ensure(IrBuilder *ib, ls_bit64 fn_node, ls_bit64 src){
    or (fn_node == 0) { return 0; };
    /* ★ 2026-12-04（对齐 C 版 build_return）：不再写隐式返回值变量（C 版没有这东西），
       只发 ENSURE 守卫。src 保持没用到 —— 保留参数是为了不改调用点。 */
    s41_ensure_guard(ib, fn_node);
    return 1;
}


/* 阶段2.5：老语法调用（f(a,b,c) 位置对应）的 REQUIRE 检查
   与 s4_call_require 的区别：老语法无标签、无重排，第 i 个形参 ← 第 i 个实参（ord[i]=i）。
   只在参数个数与定义侧一致时检查；返回 1 表示做过检查（调用方据此跳过默认 PARAM？否——
   本函数只发 guard，不发 PARAM，PARAM 仍由调用方默认分支发）。 */
ls_bit64 s4_call_require_av(IrBuilder *ib, ls_bit64 fn_node,
                            ls_bit64 n_args, ls_bit64 *args_a){
    or (fn_node == 0) { return 0; };
    Parser *p = ib.p;
    ls_mem *dp_m = ls_alloc(64 * 32);
    or (dp_m == 0) { return 0; };
    ls_bit64 *dp[] = dp_m;
    ls_bit64 *args[] = args_a;

    /* ① 定义侧参数 */
    ls_bit64 n_def = ast_child_count(p, fn_node);
    ls_bit64 n_par = 0;
    ls_bit64 i = 0;
    ls_bit64 c = 0;
    loop (; i < n_def ; ; ;) {
        c = ast_child(p, fn_node, i);
        or (ast_get_kind(p, c) == AST_PARAM) {
            or (n_par < 64) {
                dp[n_par * 4 + 0] = ast_get_name_ptr(p, c);
                dp[n_par * 4 + 1] = ast_get_name_len(p, c);
                dp[n_par * 4 + 2] = ast_get_child3(p, c);
                dp[n_par * 4 + 3] = ast_get_child2(p, c);
                n_par = n_par + 1;
            };
        };
        i = i + 1;
    }
    or (n_par == 0) { return 0; };
    or (n_args != n_par) { return 0; };

    /* ② REQUIRE 检查：形参名临时绑到实参 vreg，求值后撤绑定（ord[i]=i）
       ★ 2026-12-04：谓词可引用**多个**形参（pp != 0 && bump(x) > 0），
         必须把全部形参都临时绑定，否则未绑的形参名落到 SymTab 找不到 → IB_ERR_BUILD_IDENT
         （实测 call_contract_side_effect：只绑 pp，x 找不到）。 */
    ls_bit64 p_req = 0;
    ls_bit64 sv = 0;
    ls_bit64 cond_v = 0;
    ls_bit64 nv0 = 0;
    ls_bit64 bk = 0;
    i = 0;
    loop (; i < n_par ; ; ;) {
        p_req = dp[i * 4 + 2];
        or (p_req != 0) {
            nv0 = ib.n_vars;
            bk = 0;
            loop (; bk < n_par ; ; ;) {
                var_insert(ib, dp[bk * 4 + 0], dp[bk * 4 + 1], args[bk], 0, 8, 0, 0);
                bk = bk + 1;
            }
            cond_v = expr_build(ib, p_req);
            ib.n_vars = nv0;
            or (cond_v >= 0) { s4_emit_guard_named(ib, cond_v, p_req, dp[i * 4 + 0], dp[i * 4 + 1]); };
        };
        i = i + 1;
    }
    return 1;
}

ls_bit64 s4_call_require_pos(IrBuilder *ib, ls_bit64 fn_node,
                             ls_bit64 n_args, ls_bit64 args_m){
    ls_bit64 *args_a[] = args_m;
    return s4_call_require_av(ib, fn_node, n_args, args_a);
}

// ============================================================
// 第一批：func_expr_build_call（最简版，无 ls_printf）
// 顺序照 C 版 ir_builder.c：先全部求值，再统一 codegen_emit PARAM
// ============================================================
ls_bit64 func_expr_build_call(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee_id = ast_get_child1(p, ast_id);
    or (callee_id == 0 || ast_get_kind(p, callee_id) != AST_IDENT) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee_id);
    ls_bit64 fname_len = ast_get_name_len(p, callee_id);

    // 第三批 3.1: ls_printf 走 func_expr_build_printf
    or (fname_len == 9 && util_str_eq(fname_ptr, fname_len, "ls_printf", 9) == 1) {
        return func_expr_build_printf(ib, ast_id);
    };

    ls_bit64 n_args = ast_child_count(p, ast_id);
    ls_bit64 args_stride = 1;
    or (n_args > 64) { n_args = 64; };

    // 1. 先全部求值到 args_m
    ls_mem *args_m = ls_alloc(64 * 8);
    ls_mem *flt_m = ls_alloc(64 * 8);
    or (args_m == 0 || flt_m == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 *args[] = args_m;
    ls_bit64 *flt[] = flt_m;
    ls_bit64 i = 0;
    loop (; i < n_args ; ; ;) {
        ls_bit64 arg_id = ast_child(p, ast_id, i * args_stride + (args_stride - 1));
        ls_bit64 arg_v = expr_build(ib, arg_id);
        or (arg_v == 0 - 1) { return 0 - 1; };
        args[i] = arg_v;
        flt[i] = ir_vreg_get_float(ib, ib.current_func, arg_v);
        i = i + 1;
    }
    // 2. 再统一 codegen_emit PARAM
    ls_bit64 s4_done = 0;
    or (s4_done == 0) {
        /* 阶段2.5：老语法调用 REQUIRE 运行时检查（位置对应，发 guard 不发 PARAM） */
        ls_bit64 rq_fn = s4_lookup_func_node(ib, fname_ptr, fname_len);
        or (rq_fn != 0) {
            s4_call_require_pos(ib, rq_fn, n_args, args_m);
        };
        ls_bit64 int_count = 0;
        ls_bit64 float_count = 0;
        i = 0;
        loop (; i < n_args ; ; ;) {
            or (flt[i] == 1) {
                ir_emit_param(ib, ib.current_func, float_count, args[i]);
                float_count = float_count + 1;
            };
            or (flt[i] == 0) {
                ir_emit_param(ib, ib.current_func, int_count, args[i]);
                int_count = int_count + 1;
            };
            i = i + 1;
        }
    };

    // 判断被调函数返回类型是否浮点（对齐 C 版 func_expr_build_call）
    ls_bit64 ret_is_float = 0;
    SymTab *st_call = ib.st;
    or (st_call != 0) {
        ls_bit64 j = symtab_lookup_global(st_call, fname_ptr, fname_len);
        or (j < st_call.n_syms) {
            ls_bit64 *sk[] = st_call.sym_kind;
            or (sk[j] == SYM_FUNC) {
                ls_bit64 *sn[] = st_call.sym_node;
                ls_bit64 fn_node = sn[j];
                or (fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL) {
                    ls_bit64 rt = ast_get_child3(p, fn_node);
                    or (rt != 0 && ast_get_kind(p, rt) == AST_TYPE) {
                        ls_bit64 tn_ptr = ast_get_name_ptr(p, rt);
                        ls_bit64 tn_len = ast_get_name_len(p, rt);
                        or (util_str_eq(tn_ptr, tn_len, "ls_bit16_bit16", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit32_bit32", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit8_bit23", 18) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit11_bit52", 19) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit64_bit64", 14) == 1) {
                            ret_is_float = 1;
                        };
                    };
                };
            };
        };
    };

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    or (ret_is_float == 1) {
        ir_vreg_set_float(ib, ib.current_func, dst);
    };
    ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}

// ============================================================
// 第三批 3.1: func_expr_build_printf（编译期格式化）
// 照 C 版 ir_builder.c 逐行翻译
// ============================================================

ls_bit64 func_expr_build_printf(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    // 参数个数
    ls_bit64 n_args = ast_child_count(p, ast_id);
    or (n_args < 1) {
        ib.status = 1;
        return 0 - 1;
    };

    // 第 1 个参数必须是字符串字面量
    ls_bit64 fmt_id = ast_child(p, ast_id, 0);
    or (ast_get_kind(p, fmt_id) != AST_STRING_LIT) {
        ib.status = 1;
        return 0 - 1;
    };

    ls_bit64 fmt_ptr = ast_get_name_ptr(p, fmt_id);
    ls_bit64 fmt_len = ast_get_name_len(p, fmt_id);
    or (fmt_ptr == 0) {
        ib.status = 1;
        return 0 - 1;
    };

    ls_bit64 arg_idx = 1;
    ls_bit64 seg_start = 0;
    ls_bit64 i = 0;

    loop (; i < fmt_len ; ; ;) {
        ls_bit64 c = ls_char_at(fmt_ptr, i);
        or (c == 37) {   // '%'
            // 先输出前面的片段
            or (i > seg_start) {
                ls_bit64 seg_len = i - seg_start;
                ls_bit64 str_v = ir_new_vreg(ib, ib.current_func);
                ir_emit_str(ib, ib.current_func, str_v, fmt_ptr + seg_start, seg_len);

                ir_emit_param(ib, ib.current_func, 0, str_v);
                ls_bit64 len_v = ir_new_vreg(ib, ib.current_func);
                ir_emit_mov_imm(ib, ib.current_func, len_v, seg_len);
                ir_emit_param(ib, ib.current_func, 1, len_v);

                ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
                ir_emit_call(ib, ib.current_func, dst, "ls_print_str", 12);
                // @ls_print_str(str_v, len_v);//契约自举优化
            };

            // 解析描述符
            i = i + 1;
            or (i >= fmt_len) { i = fmt_len; loopStop; };
            ls_bit64 c2 = ls_char_at(fmt_ptr, i);
            or (c2 == 37) {   // '%%'
                ls_bit64 str_v__2 = ir_new_vreg(ib, ib.current_func);
                ir_emit_str(ib, ib.current_func, str_v__2, "%", 1);
                ir_emit_param(ib, ib.current_func, 0, str_v__2);
                ls_bit64 len_v__2 = ir_new_vreg(ib, ib.current_func);
                ir_emit_mov_imm(ib, ib.current_func, len_v__2, 1);
                ir_emit_param(ib, ib.current_func, 1, len_v__2);
                ls_bit64 dst__2 = ir_new_vreg(ib, ib.current_func);
                ir_emit_call(ib, ib.current_func, dst__2, "ls_print_str", 12);
                // @ls_print_str(str_v, len_v);//契约自举优化
                i = i + 1;
                seg_start = i;
            };
            or (c2 != 37) {
                or (c2 == 100) {   // 'd'
                    // ls_print_int
                    or (arg_idx >= n_args) {
                        ib.status = 1;
                        return 0 - 1;
                    };
                    ls_bit64 arg_id = ast_child(p, ast_id, arg_idx);
                    ls_bit64 arg_v = expr_build(ib, arg_id);
                    or (arg_v == 0 - 1) { return 0 - 1; };
                    ir_emit_param(ib, ib.current_func, 0, arg_v);
                    ls_bit64 dst__3 = ir_new_vreg(ib, ib.current_func);
                    ir_emit_call(ib, ib.current_func, dst__3, "ls_print_int", 12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 == 120) {   // 'x'
                    // ls_print_hex
                    or (arg_idx >= n_args) {
                        ib.status = 1;
                        return 0 - 1;
                    };
                    ls_bit64 arg_id__2 = ast_child(p, ast_id, arg_idx);
                    ls_bit64 arg_v__2 = expr_build(ib, arg_id__2);
                    or (arg_v__2 == 0 - 1) { return 0 - 1; };
                    ir_emit_param(ib, ib.current_func, 0, arg_v__2);
                    ls_bit64 dst__4 = ir_new_vreg(ib, ib.current_func);
                    ir_emit_call(ib, ib.current_func, dst__4, "ls_print_hex", 12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 == 115) {   // 's'
                    // ls_printf 的 %s：编译期拆成 ls_strlen + ls_print_str
                    // p 指针取实参值，len = ls_strlen(p)（运行期扫到 '\0'）
                    or (arg_idx >= n_args) {
                        ib.status = 1;
                        return 0 - 1;
                    };
                    ls_bit64 arg_id__3 = ast_child(p, ast_id, arg_idx);
                    ls_bit64 arg_v__3 = expr_build(ib, arg_id__3);
                    or (arg_v__3 == 0 - 1) { return 0 - 1; };
                    // 调 ls_strlen(arg) 求长度
                    ir_emit_param(ib, ib.current_func, 0, arg_v__3);
                    ls_bit64 len_dst = ir_new_vreg(ib, ib.current_func);
                    ir_emit_call(ib, ib.current_func, len_dst, "ls_strlen", 9);
                    // 调 ls_print_str(ptr, len)
                    ir_emit_param(ib, ib.current_func, 0, arg_v__3);
                    ir_emit_param(ib, ib.current_func, 1, len_dst);
                    ls_bit64 dst__5 = ir_new_vreg(ib, ib.current_func);
                    ir_emit_call(ib, ib.current_func, dst__5, "ls_print_str", 12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 != 100 && c2 != 120 && c2 != 115) {
                    // 不支持的描述符
                    ib.status = 1;
                    return 0 - 1;
                };
            };
        };
        or (c != 37) {
            i = i + 1;
        };
    }

    // 输出尾部片段
    or (i > seg_start) {
        ls_bit64 seg_len__2 = i - seg_start;
        ls_bit64 str_v__3 = ir_new_vreg(ib, ib.current_func);
        ir_emit_str(ib, ib.current_func, str_v__3, fmt_ptr + seg_start, seg_len__2);
        ir_emit_param(ib, ib.current_func, 0, str_v__3);
        ls_bit64 len_v__3 = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, len_v__3, seg_len__2);
        ir_emit_param(ib, ib.current_func, 1, len_v__3);
        ls_bit64 dst__6 = ir_new_vreg(ib, ib.current_func);
        ir_emit_call(ib, ib.current_func, dst__6, "ls_print_str", 12);
        // @ls_print_str(str_v, len_v);//契约自举优化
    };

    return 0;
}

// ============================================================
// check_call —— 函数调用检查 + 契约常量折叠
// ============================================================
TypeStr *func_expr_check_call(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 callee_id = ast_get_child1(p, id);
    or (ast_get_kind(p, callee_id) != AST_IDENT) {   // 必须是 IDENT
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee_id);
    ls_bit64 fname_len = ast_get_name_len(p, callee_id);
    or (util_str_eq(fname_ptr, fname_len, "ls_printf", 9) == 1) {
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    // 查 FUNC 符号
    SymTab *tab = s.st;
    ls_bit64 j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        // 未定义函数
        // 消息：undefined function 'xxx'
        ErrMsg *msg = err_make_msg(p, "undefined function '", 20,
                                   fname_ptr, fname_len, "'", 1);
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       msg.ptr, msg.len);
        return type_make("ls_bit64", 8, 0, 0, 0);
    };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        // 简化：不报错（C 版会报 undefined function 或类型错）
        return type_make("ls_bit64", 8, 0, 0, 0);
    };

    // 拿 FUNC AST 节点
    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (fn_node == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };

    //     //   fn_node 属于「声明该函数的那个模块」的 Parser，不一定是当前 p。
    //   原来一律用 p 去 ast_child_count / ast_child，
    //   等于拿 A 文件的 AST id 去 B 文件的池里查 → 个数是垃圾
    //   → 跨模块调用全部误报 "function argument count mismatch"。
    //   现在从符号表取 sym_parser[j]，用它查函数签名；实参仍用当前 p。
    ls_bit64 *spr[] = tab.sym_parser;
    Parser *fparser = spr[j];
    or (fparser == 0) { fparser = p; };   // 老数据兜底
    Parser *fp = fparser;

    // 参数个数（实参用 p，形参用声明方 fp）
    ls_bit64 n_args = ast_child_count(p, id);
    ls_bit64 args_stride = 1;      // 每个参数占几个 child 槽位
    ls_bit64 n_fn_params = ast_child_count(fp, fn_node);
    // 数 fn_params 里是 PARAM 的
    ls_bit64 cnt_params = 0;
    ls_bit64 ip = 0;
    loop (; ip < n_fn_params ; ; ;) {
        ls_bit64 c = ast_child(fp, fn_node, ip);
        or (ast_get_kind(fp, c) == AST_PARAM) { cnt_params = cnt_params + 1; };
        ip = ip + 1;
    }

    or (n_args != cnt_params) {
        // 参数个数不匹配
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "function argument count mismatch", 32);
        return type_make("ls_bit64", 8, 0, 0, 0);
    };


    // 参数类型检查
    ls_bit64 ipt = 0;
    ls_bit64 iat = 0;
    loop (; ipt < n_fn_params && iat < n_args ; ; ;) {
        // ★ 跨模块修复：形参节点属于 fp，实参属于 p
        ls_bit64 c__2 = ast_child(fp, fn_node, ipt);
        or (ast_get_kind(fp, c__2) == AST_PARAM) {
            ls_bit64 ptype_node = ast_get_child1(fp, c__2);
            TypeStr *param_ts = type_from_ast(fp, tab, ptype_node);

            ls_bit64 arg_node = ast_child(p, id, iat * args_stride + (args_stride - 1));
            TypeStr *arg_ts = expr_check(s, p, arg_node);

            or (param_ts != 0 && arg_ts != 0 && type_compat_strict(param_ts, arg_ts) != 1) {
                err_sema_add(s, ast_get_line(p, arg_node), ast_get_col(p, arg_node),
                               "argument type mismatch in call", 30);
            };
            iat = iat + 1;
        };
        ipt = ipt + 1;
    }

    // 收集实参的常量化信息（改成指针）
    ls_bit64 *arg_vals        = ls_alloc(64 * 8);
    ls_bit64 *arg_consts      = ls_alloc(64 * 8);
    ls_bit64 *param_names     = ls_alloc(64 * 8);
    ls_bit64 *param_name_lens = ls_alloc(64 * 8);
    ls_bit64 *param_vals      = ls_alloc(64 * 8);

    ls_bit64 ipa = 0;
    ls_bit64 ia = 0;
    loop (; ipa < n_fn_params && ia < 64 ; ; ;) {
        // ★ 跨模块修复：形参名取自声明方 fp
        ls_bit64 c__3 = ast_child(fp, fn_node, ipa);
        or (ast_get_kind(fp, c__3) == AST_PARAM) {
            ls_bit64 pn_ptr = ast_get_name_ptr(fp, c__3);
            ls_bit64 pn_len = ast_get_name_len(fp, c__3);
            ls_bit64 *pnl = param_name_lens;
            ls_bit64 *pn  = param_names;
            pn[ia]  = pn_ptr;
            pnl[ia] = pn_len;

            ls_bit64 arg_node__2 = ast_child(p, id, ia * args_stride + (args_stride - 1));
            ls_bit64 *av = arg_vals;
            ls_bit64 *ac = arg_consts;
            ls_bit64 *pv = param_vals;
            ls_bit64 arg_kind = ast_get_kind(p, arg_node__2);
            or (arg_kind == AST_INT_LIT) {
                av[ia] = 1;
                ac[ia] = ast_get_int(p, arg_node__2);
                pv[ia] = ac[ia];
            };
            or (arg_kind != AST_INT_LIT) {
                av[ia] = 0;
                ac[ia] = 0;
                pv[ia] = 0;
            };
            ia = ia + 1;
        };
        ipa = ipa + 1;
    }
    ls_bit64 n_params_collected = ia;

    // 对每个入口契约（is_pre=1）做常量折叠
    // ★ C2：契约索引属于声明方 Parser（fn_node 是 fp 的 AST id），
    //   全部改用 fp 取，否则跨模块调用会拿 fp 的 id 查 p 的池 → 越界。
    ls_bit64 frs[] = fp.func_req_start;
    ls_bit64 frc[] = fp.func_req_count;
    ls_bit64 start = frs[fn_node];
    ls_bit64 cnt = frc[fn_node];
    // ★ C2 防护：fn_node 可能 ≥ fp.ast_cap；cnt 未清零时可能是垃圾
    or (fn_node >= fp.ast_cap) { cnt = 0; };
    or (cnt > 32) { cnt = 0; };
    ls_bit64 rcp[] = fp.req_cond;
    ls_bit64 rip[] = fp.req_is_pre;
    ls_bit64 rmp[] = fp.req_msg_ptr;
    ls_bit64 rml[] = fp.req_msg_len;
    ls_bit64 rit[] = fp.req_is_type_form;

    ls_bit64 gi = 0;
    loop (; gi < cnt ; ; ;) {
        ls_bit64 ri = start + gi;
        /* v2.0：类型声明形态 cond 为 0，跳过常量折叠 */
        or (rit[ri] == 0 && rip[ri] == 1) {
            ls_bit64 all_const = 1;
            ls_bit64 ai2 = 0;
            loop (; ai2 < n_params_collected ; ; ;) {
                ls_bit64 *av2 = arg_vals;
                or (av2[ai2] == 0) { all_const = 0; };
                ai2 = ai2 + 1;
            }
            or (all_const == 1) {
                // 构造 EvalCtx
                EvalCtx *ectx = ls_alloc(40);
                ectx.param_names = param_names;
                ectx.param_name_lens = param_name_lens;
                ectx.param_const_vals = param_vals;
                ectx.n_params = n_params_collected;

                ls_bit64 *result = ls_alloc(8);
                ls_bit64 ok = operator_fold_const_expr(s, p, rcp[ri], ectx, result);

                ls_bit64 *rp = result;
                or (ok == 1 && rp[0] == 0) {
                    // guard 违反，拼消息（v2.0：中文 + 正确写法 hint）
                    ls_bit64 mp = rmp[ri];
                    ls_bit64 ml = rml[ri];
                    // 消息 = "函数契约违反：调用 '" + fname + "' 时条件不满足"
                    ls_bit64 p1 = 29;   // "函数契约违反：调用 '"
                    ls_bit64 p2 = 20;   // "' 时条件不满足"
                    ls_bit64 total = p1 + fname_len + p2;
                    ls_mem *buf = ls_alloc(total + 1);
                    ls_bit64 bp = buf;
                    ls_memcpy(bp, "函数契约违反：调用 '", p1);
                    ls_memcpy(bp + p1, fname_ptr, fname_len);
                    ls_memcpy(bp + p1 + fname_len, "' 时条件不满足", p2);
                    // hint = 两段拼：固定前段 + fname + 固定后段
                    ls_bit64 h1 = 79;   // "被调函数声明了契约，调用点的实参违反了契约。\n调用点："
                    ls_bit64 h2 = 22;   // "(...)\n正确写法：\n"
                    ls_bit64 h3 = 22;   // "  or (条件满足) { "
                    ls_bit64 h4 = 41;   // "(...); }\n  or (1) { 处理非法实参 };"
                    ls_bit64 hlen = h1 + fname_len + h2 + h3 + fname_len + h4;
                    ls_mem *hb = ls_alloc(hlen + 1);
                    ls_bit64 hp = hb;
                    ls_memcpy(hp, "被调函数声明了契约，调用点的实参违反了契约。\n调用点：", h1);
                    ls_memcpy(hp + h1, fname_ptr, fname_len);
                    ls_memcpy(hp + h1 + fname_len, "(...)\n正确写法：\n", h2);
                    ls_memcpy(hp + h1 + fname_len + h2, "  or (条件满足) { ", h3);
                    ls_memcpy(hp + h1 + fname_len + h2 + h3, fname_ptr, fname_len);
                    ls_memcpy(hp + h1 + fname_len + h2 + h3 + fname_len,
                              "(...); }\n  or (1) { 处理非法实参 };", h4);
                    err_sema_add_ex(s, ast_get_line(p, id), ast_get_col(p, id),
                                      bp, total, hp, hlen);
                };
            };
        };
        gi = gi + 1;
    }

    // ★ 与 C 版 check_call 对齐：返回被调函数的返回类型
    //   原来一律 return 0（空类型），导致 type_compat(0, x) 直接判兼容，
    //   funC(bool_expr) 这类「返回类型不匹配」的调用静默通过。
    ls_bit64 rt_node = ast_get_child3(fp, fn_node);
    or (rt_node != 0) {
        return type_from_ast(fp, tab, rt_node);
    };
    return type_make("ls_bit64", 8, 0, 0, 0);
}
ls_bit64 func_parse_decl(Parser *p, ls_bit64 is_static, ls_bit64 is_extern, ls_bit64 is_open);
ls_bit64 func_parse_colon(Parser *p, ls_bit64 ret_type, ls_bit64 name_ptr,
                       ls_bit64 name_len, ls_bit64 is_extern, ls_bit64 is_open,
                       ls_bit64 ensure_expr, ls_bit64 ensure_ret_name);


// ============================================================
// 语法 v2 函数解析
//
//   定义/声明：  [ENSURE:(expr)] return_type func_name : ( param_list ) {body} | ;
//   参数：       [label :] ( [REQUIRE:(expr)] type ) param_name
//
// AST 落点：
//   AST_FUNC_DECL  child1=参数链  child2=函数体  child3=返回类型  child4=ENSURE 表达式
//   AST_PARAM      child1=类型    child2=标签 ASCII 字节值   child3=REQUIRE 表达式
//                  flags  bit0=有标签  bit1=有 REQUIRE
// ============================================================


// 定义/声明： [ENSURE:(expr)] return_type func_name : ( params ) {body} | ;
/* 按最左优先找 ENSURE 表达式里第一个 AST_IDENT 节点
   返回节点 id；找不到返回 0 */
ls_bit64 ensure_first_ident(Parser *p, ls_bit64 e){
    or (e == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, e);
    or (k == AST_IDENT) { return e; };
    /* ★ 2026-12-04（移植自举版 2830c4c）：or 块体在 AST 里是 AST_OR_BRANCH(kind=11)。
       原白名单漏了它 → ENSURE:(b != 0 && a / b > 0) 取不到返回值名 b。 */
    or (k == AST_OR_BRANCH) {
        ls_bit64 ob1 = ast_get_child1(p, e);
        ls_bit64 orr = ensure_first_ident(p, ob1);
        or (orr != 0) { return orr; };
        ls_bit64 ob2 = ast_get_child2(p, e);
        or (ob2 != 0) { return ensure_first_ident(p, ob2); };
        return 0;
    };
    or (k == AST_BINARY || k == AST_UNARY || k == AST_CAST || k == AST_CALL) {
        ls_bit64 c1 = ast_get_child1(p, e);
        ls_bit64 r = ensure_first_ident(p, c1);
        or (r != 0) { return r; };
        ls_bit64 c2 = ast_get_child2(p, e);
        or (c2 != 0) { return ensure_first_ident(p, c2); };
        return 0;
    };
    /* 其它 kind（字面量等）没有标识符 */
    return 0;
}

/* 在已解析的 AST_FUNC_DECL 参数里找同名参数
   fid：函数节点；返回 1 = 找到 */
ls_bit64 ensure_param_name_exists(Parser *p, ls_bit64 fid,
                                 ls_bit64 nm_ptr, ls_bit64 nm_len){
    ls_bit64 nc = ast_child_count(p, fid);
    ls_bit64 i = 0;
    loop (; i < nc ; ; ;) {
        ls_bit64 cur = ast_child(p, fid, i);
        or (cur != 0 && ast_get_kind(p, cur) == AST_PARAM) {
            or (ast_get_name_len(p, cur) == nm_len) {
                or (util_str_eq(ast_get_name_ptr(p, cur), nm_len, nm_ptr, nm_len) == 1) {
                    return 1;
                };
            };
        };
        i = i + 1;
    }
    /* ★ 2026-12-04：ENSURE 返回值名节点也被挂成了子节点，名字全等在列表里，
       不能再按「子树里有同名」判定冲突。只认 AST_PARAM。 */
    return 0;
}



// ============================================================

// ============================================================
// 函数解析
// ============================================================
ls_bit64 func_parse_decl(Parser *p, ls_bit64 is_static, ls_bit64 is_extern, ls_bit64 is_open){

    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);

    /* ---- 可选返回契约 ENSURE:(expr)（老语法也支持）----
       表达式里最左的标识符即返回值名（ret_name） */
    ls_bit64 ensure_expr = 0;
    ls_bit64 ensure_ret_name = 0;
    or (tok_cur_kind(p) == TOK_KW_ENSURE) {
        tok_advance(p);
        tok_expect(p, TOK_COLON, "expected ':' after ENSURE", 26);
        tok_expect(p, TOK_LPAREN, "expected '(' after ENSURE:", 27);
        ensure_expr = expr_parse(p);
        or (ensure_expr == 0) { return 0; };
        tok_expect(p, TOK_RPAREN, "expected ')' after ENSURE 表达式", 34);
        /* ★ 2026-12-05（对齐 C 版 sema.c:4135 / ir_builder.c:6831）：
           C 版的 ENSURE 条件是**普通谓词表达式**，在 return 处直接求值，
           没有「返回值名变量」的概念。条件首标识符可以是形参
           （如 `b != 0 && a / b > 0`），因此这里**不要求**首标识符是返回值名。 */
        ensure_ret_name = ensure_first_ident(p, ensure_expr);
    };

    /* 返回类型 */
    ls_bit64 ret_type = type_parse_decl(p);
    or (ret_type == 0) { return 0; };

    /* ★ 2026-12-04（移植自举版 2830c4c，对齐 C 版 parse_func）：ENSURE 的返回值名
       必须属于本函数的返回表达式。取不到 → ensure_ret_name = 0；
       此时与形参同名的标识符是**形参自己**，不是返回值，不能拿来做冲突/void 校验。 */

    /* 返回类型不能 const */
    ls_bit64 rf = ast_get_flags(p, ret_type);
    or ((rf & AST_FLAG_TYPE_IS_CONST) != 0) {
        err_parser_set(p, line, col, "函数返回类型不能用 const", 33);
        return 0;
    };

    /* 函数名 */
    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected function name", 21);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    ls_bit64 colon_k = tok_peek_kind(p, 1);
    tok_advance(p);

    /* ★ 2026-12-04（移植自举版 2830c4c，对齐 C 版 parse_func_colon 入口）：
       标签形参 f:(...) —— 交给 func_parse_colon。
       ⚠️ 不能写 `or (...) { return X; }` 直接 return：连山会把函数剩余返回判为
          不可达 → 整个函数返回 0 → 声明不进 AST（052_ensures Undefined _main）。 */
    ls_bit64 fid_col = 0;
    or (colon_k == TOK_COLON) {
        fid_col = func_parse_colon(p, ret_type, name_ptr, name_len,
                                   is_extern, is_open,
                                   ensure_expr, ensure_ret_name);
    };
    or (colon_k == TOK_COLON) { return fid_col; };

    tok_expect(p, TOK_LPAREN, "expected '('", 10);

    /* 禁止 (void) / (ls_void) 空参数 */
    or (tok_cur_kind(p) == TOK_KW_LS_VOID && tok_peek_kind(p, 1) == TOK_RPAREN) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                  "空参数请用 '()'，不要用 '(void)' 或 '(ls_void)'", 57);
        return 0;
    };

    ls_bit64 fid = ast_new(p, AST_FUNC_DECL, line, col);
    ast_set_name(p, fid, name_ptr, name_len);
    ls_bit64 f0 = 0;
    or (is_extern != 0) { f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0)   { f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags(p, fid, f0);
    ast_set_child3(p, fid, ret_type);   // 存 ret_type
    /* ★ 2026-12-05：child4/child5 都显式写（可为 0）。
       malloc 不清零，不写就会留着垃圾 id，被后续「有 ENSURE」分支当节点读。 */
    ast_set_child4(p, fid, ensure_expr);
    ast_set_child5(p, fid, ensure_ret_name);

    /* ★ 2026-12-04 修：ensure_ret_name 是「先解析出来的 AST_IDENT 节点 id」，
       但 ast_set_child5 是**按字段写**（不是按位置追加子节点），所以它不在子节点
       列表里。ensure_param_name_exists 遍历 fn_node 的子节点去找名字，找不到 →
       恒返回 0。可 ENSURE:(b != 0) 里 b 与形参 b 同名时要报「冲突」，这里只能
       单独把返回值名节点也挂成子节点才能比对。
       ⚠️ 一旦挂进去，n_params / build_params 的计数就会把 AST_IDENT 当参数吗？
         不会：所有计数都判 `kind == AST_PARAM`。但为安全，放到参数循环**之后**。 */
    
    /* 参数循环 */
    loop (; ; ; ;) {
        or (tok_cur_kind(p) == TOK_RPAREN || tok_cur_kind(p) == TOK_EOF) { loopStop; };

        /* 可选传参契约 REQUIRE:(expr)（老语法也支持） */
        ls_bit64 req_expr = 0;
        or (tok_cur_kind(p) == TOK_KW_REQUIRE) {
            tok_advance(p);
            tok_expect(p, TOK_COLON, "expected ':' after REQUIRE", 28);
            tok_expect(p, TOK_LPAREN, "expected '(' after REQUIRE:", 29);
            req_expr = expr_parse(p);
            or (req_expr == 0) { return 0; };
            tok_expect(p, TOK_RPAREN, "expected ')' after REQUIRE 表达式", 36);
        };

        /* 参数开头 const 报错 */
        or (tok_cur_kind(p) == TOK_KW_CONST) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "函数参数不能用 const（用 '*' 决定是否可修改）", 62);
            return 0;
        };

        ls_bit64 ptype = type_parse_decl(p);
        or (ptype == 0) { return 0; };

        /* 参数类型里 is_const 报错 */
        ls_bit64 pf = ast_get_flags(p, ptype);
        or ((pf & AST_FLAG_TYPE_IS_CONST) != 0) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "函数参数不能用 const", 27);
            return 0;
        };

        /* void / ls_void 不能作参数类型 */
        ls_bit64 tn_ptr = ast_get_name_ptr(p, ptype);
        ls_bit64 tn_len = ast_get_name_len(p, ptype);
        or (util_str_eq(tn_ptr, tn_len, "void", 4)) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "void/ls_void 不能作参数类型", 34);
            return 0;
        };
        or (util_str_eq(tn_ptr, tn_len, "ls_void", 7)) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "void/ls_void 不能作参数类型", 34);
            return 0;
        };

        /* 参数名 */
        or (tok_cur_kind(p) != TOK_IDENT) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected parameter name", 23);
            return 0;
        };
        ls_bit64 pline = tok_cur_line(p);
        ls_bit64 pcol = tok_cur_col(p);
        ls_bit64 pp = tok_cur_str_ptr(p);
        ls_bit64 pl = tok_cur_str_len(p);
        tok_advance(p);

        ls_bit64 pid = ast_new(p, AST_PARAM, pline, pcol);
        ast_set_name(p, pid, pp, pl);
        ast_set_child1(p, pid, ptype);
        or (req_expr != 0) {
            ast_set_child3(p, pid, req_expr);
            ast_set_flags(p, pid, ast_get_flags(p, pid) + 2);
        };
        ast_add_child(p, fid, pid);

        or (tok_cur_kind(p) == TOK_COMMA) { tok_advance(p); };
    }
    tok_expect(p, TOK_RPAREN, "expected ')'", 10);

    /* ★ 2026-12-04（对齐自举版）：ENSURE 返回值名**不挂**成子节点。
       挂进去会被 func_build_params / 形参计数当成一个「参数」，而且它的 AST_IDENT
       名字（如 b）会抢在形参 b 前面被 var_insert8 登记成 v2=0 →
       ENSURE 条件里的 b 全部解析到 v2 → 契约恒失败。
       冲突检查在自举版里已经删掉，这里不挂也不需要。 */

    /* 禁止 -> 返回类型 */
    or (tok_cur_kind(p) == TOK_ARROW) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                  "返回类型应写在函数名之前，不要用 '->'", 53);
        return 0;
    };

    /* v3.1：@EnterMust / @OutputEnsures 声明方式整体删除。
     * 契约只认 '@' 三种形态：函数契约 @f(args)、返回契约 return @(P)、变量契约 T x=@(P)(E)。
     * 函数头后不再接受任何 @ 声明。 */
    or (tok_cur_kind(p) == TOK_AT) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "函数头后不能再写 @ 契约声明（@EnterMust/@OutputEnsures 已删除）", 80,
                     "契约写法：函数契约 @f(参数)、返回契约 return @(条件)、变量契约 T x = @(条件)(初值);", 110);
        return 0;
    };

    /* ---- ENSURE 契约登记（参数解析完成后）---- */
    /* ★ 2026-12-04（移植自举版 2830c4c）：确保条件 AST 挂到 child4、返回值名挂到 child5。
       构造函数时若 ENSURE 解析发生在别处，这里兜底补齐。 */
    ast_set_child4(p, fid, ensure_expr);
    /* ★ 2026-12-04（对齐自举版 2830c4c）：
       ① 不再校验「返回值名与参数名冲突」—— ENSURE 表达式里第一个标识符
          常常就是形参（`b != 0 && a / b > 0`），必然误报。
       ② 「ls_void 函数不可有 ENSURE」只对**真的声明了 ENSURE** 的函数生效；
          ensure_ret_name 非 0 并不代表有 ENSURE（`or (1) { return x; }` 也会取到 x），
          必须看 ensure_expr 是否真的解析出了条件。 */
    or (ensure_expr != 0) {
        ls_bit64 tnp = ast_get_name_ptr(p, ret_type);
        ls_bit64 tnl = ast_get_name_len(p, ret_type);
        or (util_str_eq("ls_void", 7, tnp, tnl) == 1 || util_str_eq("void", 4, tnp, tnl) == 1) {
            err_parser_set(p, line, col,
                "ls_void 函数不可有 ENSURE", 26);
            return 0;
        };
        /* ★ 2026-12-04（对齐 C 版 ir_builder.c build_return）：C 版**没有**隐式返回值
           变量。它在每个 return 处直接 build_expr(ensure_cond) —— 那时形参还在作用域，
           不需要把返回值绑进 var_map。
           原来这里置 HAS_ENSURE_RET → func_build 会 var_insert 一个「返回值名」变量，
           而 ensure_first_ident(`b != 0 && a/b > 0`) 取到的就是形参 b →
           多插一条 b→v2，把真形参 b→v1 盖住 → 契约恒失败。
           现在不再置位，隐式变量路径整体废弃。 */
    };

    /* extern 函数无体 */
    or (is_extern != 0) {
        tok_expect(p, TOK_SEMI, "expected ';'", 10);
        return fid;
    };

    /* 前向声明 */
    or (tok_cur_kind(p) == TOK_SEMI) {
        tok_advance(p);
        ls_bit64 ff = ast_get_flags(p, fid);
        ast_set_flags(p, fid, ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };

    /* 函数体 */
    ls_bit64 body = control_parse_block(p);
    or (body == 0) { return 0; };
    ast_set_child2(p, fid, body);
    return fid;
}

// ★ 2026-12-04（移植自举版 2830c4c，逐段对齐 C 版 parse_func_colon）：
//   标签形参声明 f:(...) / f:标签:(T)x,str:(T*)y
//   进本函数时 tok 停在函数名后的 ':' 上。
//   ⚠️ 连山不能循环内声明变量，每轮变量声明提到循环外（复用上一轮值）。
ls_bit64 func_parse_colon(Parser *p, ls_bit64 ret_type, ls_bit64 name_ptr,
                          ls_bit64 name_len, ls_bit64 is_extern, ls_bit64 is_open,
                          ls_bit64 ensure_expr, ls_bit64 ensure_ret_name){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    or (tok_cur_kind(p) == TOK_COLON) { tok_advance(p); };   /* ':' */
    ls_bit64 fid = ast_new(p, AST_FUNC_DECL, line, col);
    ast_set_name(p, fid, name_ptr, name_len);
    ls_bit64 fl = 0;
    or (is_open != 0)   { fl = fl + AST_FLAG_FUNC_IS_OPEN; };
    or (is_extern != 0) { fl = fl + AST_FLAG_FUNC_IS_EXTERN; };
    ast_set_flags(p, fid, fl);
    ast_set_child3(p, fid, ret_type);
    /* ★ 2026-12-04（对齐自举版 2830c4c）：只有**确实声明了 ENSURE**（ensure_expr != 0）
       才置 HAS_ENSURE_RET / child5。否则 `or (1) { return x; }` 里的 x 会被当成
       隐式返回值变量，抢在形参前面占 vreg（实测：b 被解析成 v2=0，契约恒失败）。
       ★ 2026-12-05：ENSURE 条件无条件挂 child4（children 不带标签，补空格即可）；
       child5 连 0 一起显式清空 —— ls_ast_create 的 malloc 不清零，
       残留垃圾会被「HAS_ENSURE_RET」路径当成返回值名节点读 → IB_ERR_BUILD_IDENT。 */
    ast_set_child4(p, fid, ensure_expr);
    ast_set_child5(p, fid, ensure_ret_name);
    /* ★ 2026-12-05：child5 无条件写（可为 0），避免 malloc 垃圾 id。 */

    /* 形参：`标签:(类型*)名字 , ...`（标签可选，(类型) 可选） */
    ls_bit64 go = 1;
    or (tok_cur_kind(p) == TOK_RPAREN) { go = 0; };
    or (tok_cur_kind(p) == TOK_LBRACE) { go = 0; };
    loop (; ; ; ;) {
        or (go == 0) { loopStop; };
        ls_bit64 t_ptr = 0;
        ls_bit64 p_ty_ptr = "ls_bit64";
        ls_bit64 p_ty_len = 8;
        ls_bit64 have_ty = 0;

        /* 形态一：`标签:(类型*)名字` */
        ls_bit64 f1 = 0;
        or (tok_cur_kind(p) == TOK_IDENT && tok_peek_kind(p, 1) == TOK_COLON) { f1 = 1; };
        or (f1 == 1) { tok_advance(p); };   /* 标签名 */
        or (f1 == 1) { tok_advance(p); };   /* ':' */
        ls_bit64 lp1 = 0;
        or (f1 == 1 && tok_cur_kind(p) == TOK_LPAREN) { lp1 = 1; };
        or (lp1 == 1) { tok_advance(p); };            /* '(' */
        /* ★ 2026-12-04：REQUIRE:(cond) 必须保存并挂 AST_PARAM.child3，
           否则运行期 REQUIRE 守卫永不发射（原来直接 expr_parse 丢弃了返回值）。 */
        ls_bit64 req_cnd = 0;
        or (lp1 == 1 && tok_cur_kind(p) == TOK_KW_REQUIRE) {
            tok_advance(p);
            tok_expect(p, TOK_COLON, "expected ':' after REQUIRE", 28);
            tok_expect(p, TOK_LPAREN, "expected '(' after REQUIRE:", 29);
            req_cnd = expr_parse(p);
            or (req_cnd == 0) { return 0; };
            tok_expect(p, TOK_RPAREN, "expected ')' after REQUIRE 表达式", 36);
        };
        or (lp1 == 1 && tok_cur_kind(p) == TOK_IDENT) { have_ty = 1; p_ty_ptr = tok_cur_str_ptr(p); p_ty_len = tok_cur_str_len(p); };
        or (lp1 == 1 && have_ty == 1) { tok_advance(p); };
        loop (; lp1 == 1 && tok_cur_kind(p) == TOK_STAR ; ; ;) { t_ptr = t_ptr + 1; tok_advance(p); }
        or (lp1 == 1 && tok_cur_kind(p) != TOK_RPAREN) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "形参类型括号不匹配，例如 str:(ls_bit64*)b", 47);
            return 0;
        };
        or (lp1 == 1) { tok_advance(p); };            /* ')' */
        /* 形态一不带括号：标签:类型* 名字 */
        or (f1 == 1 && lp1 == 0 && tok_cur_kind(p) == TOK_IDENT) { have_ty = 1; p_ty_ptr = tok_cur_str_ptr(p); p_ty_len = tok_cur_str_len(p); };
        or (f1 == 1 && lp1 == 0 && have_ty == 1) { tok_advance(p); };
        loop (; f1 == 1 && lp1 == 0 && tok_cur_kind(p) == TOK_STAR ; ; ;) { t_ptr = t_ptr + 1; tok_advance(p); }

        /* 形态二：`(类型*)名字`（不要求类型已登记，交给 sema 查） */
        ls_bit64 lp2 = 0;
        or (f1 == 0 && tok_cur_kind(p) == TOK_LPAREN) { lp2 = 1; };
        or (lp2 == 1) { tok_advance(p); };            /* '(' */
        or (lp2 == 1 && tok_cur_kind(p) == TOK_IDENT) { have_ty = 1; p_ty_ptr = tok_cur_str_ptr(p); p_ty_len = tok_cur_str_len(p); };
        or (lp2 == 1 && have_ty == 1) { tok_advance(p); };
        loop (; lp2 == 1 && tok_cur_kind(p) == TOK_STAR ; ; ;) { t_ptr = t_ptr + 1; tok_advance(p); }
        or (lp2 == 1 && tok_cur_kind(p) != TOK_RPAREN) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                      "形参必须是「类型 名字」形式，例如 (ls_bit64*)b", 52);
            return 0;
        };
        or (lp2 == 1) { tok_advance(p); };            /* ')' */

        /* 参数名 */
        ls_bit64 okn = 0;
        ls_bit64 pn_ptr = 0;
        ls_bit64 pn_len = 0;
        or (tok_cur_kind(p) == TOK_IDENT) { okn = 1; pn_ptr = tok_cur_str_ptr(p); pn_len = tok_cur_str_len(p); tok_advance(p); };
        loop (; tok_cur_kind(p) == TOK_STAR ; ; ;) { t_ptr = t_ptr + 1; tok_advance(p); }
        or (okn == 0) { go = 0; };
        or (okn == 1) {
            ls_bit64 ptd = ast_new(p, AST_TYPE, line, col);
            ast_set_name(p, ptd, p_ty_ptr, p_ty_len);
            ast_set_flags(p, ptd, t_ptr);
            ls_bit64 pm = ast_new(p, AST_PARAM, line, col);
            ast_set_name(p, pm, pn_ptr, pn_len);
            ast_set_child1(p, pm, ptd);
            or (req_cnd != 0) { ast_set_child3(p, pm, req_cnd); };
            ast_add_child(p, fid, pm);
        };
        or (okn == 0) { loopStop; };
        ls_bit64 had_c = 0;
        or (tok_cur_kind(p) == TOK_COMMA) { had_c = 1; tok_advance(p); };
        or (had_c == 0) { loopStop; };
    }
    /* 参数表没有整体括号：收尾可能是 ')'（有包裹）也可能直接是 '{'（无包裹） */
    or (tok_cur_kind(p) == TOK_RPAREN) { tok_advance(p); };
    or (is_extern != 0) {
        tok_expect(p, TOK_SEMI, "expected ';'", 10);
        return fid;
    };
    or (tok_cur_kind(p) == TOK_SEMI) {
        tok_advance(p);
        ls_bit64 ff2 = ast_get_flags(p, fid) + AST_FLAG_FUNC_IS_FORWARD;
        ast_set_flags(p, fid, ff2);
        return fid;
    };
    ls_bit64 cbody = control_parse_block(p);
    or (cbody == 0) { return 0; };
    ast_set_child2(p, fid, cbody);
    return fid;
}

// 递归扫描 AST，登记穿透目标：
//   ① 用户显式写的 @f(...)（全无表达式）      → 穿透
//   ② return 直接返回普通函数调用 f(...)        → 自动补齐成协议调用，穿透
//   ③ @f(a != 0) / return f(a != 0)（有表达式） → 不穿透
ls_bit64 func_scan_traversal_targets(Parser *p, ls_bit64 id){
    or (id == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, id);
    or (k == AST_CALL_CONTRACT) {
        ls_bit64 callee = ast_get_child1(p, id);
        or (callee != 0) {
            ls_bit64 flags = ast_get_flags(p, id);
            or ((flags & AST_FLAG_CONTRACT_HAS_EXPR) == 0) {
                func_traversal_add(ast_get_name_ptr(p, callee), ast_get_name_len(p, callee));
            };
        };
    };
    or (k == AST_RETURN) {
        ls_bit64 ex = ast_get_child1(p, id);
        or (ex != 0 && ast_get_kind(p, ex) == AST_CALL) {
            or (func_call_args_plain(p, ex) == 1) {
                ls_bit64 callee__2 = ast_get_child1(p, ex);
                or (callee__2 != 0 && ast_get_kind(p, callee__2) == AST_IDENT) {
                    func_traversal_add(ast_get_name_ptr(p, callee__2), ast_get_name_len(p, callee__2));
                };
            };
        };
    };
    ls_bit64 n = ast_child_count(p, id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        func_scan_traversal_targets(p, ast_child(p, id, i));
        i = i + 1;
    }
    return 0;
}

ls_bit64 func_traversal_add(ls_bit64 ptr, ls_bit64 len){
    or (g_trav_init == 0) { func_traversal_reset(); };
    or (g_trav_n >= g_trav_cap) { return 0; };
    or (func_traversal_has(ptr, len) == 1) { return 0; };
    g_trav_ptrs[g_trav_n] = ptr;
    g_trav_lens[g_trav_n] = len;
    g_trav_n = g_trav_n + 1;
    return 1;
}
ls_bit64 func_traversal_has(ls_bit64 ptr, ls_bit64 len);


// ★ 按字符串内容比较，不能比指针
//   同一个函数名在 AST 各处是不同的字符串对象，指针不同
ls_bit64 func_traversal_has(ls_bit64 ptr, ls_bit64 len){
    or (g_trav_init == 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < g_trav_n ; ; ;) {
        or (g_trav_lens[i] == len) {
            or (util_str_eq(g_trav_ptrs[i], len, ptr, len) == 1) { return 1; };
        };
        i = i + 1;
    }
    return 0;
}
ls_bit64 func_traversal_reset(){
    g_trav_n = 0;
    or (g_trav_init == 0) {
        g_trav_cap = 1024;
        g_trav_init = 1;
    };
    return 0;
}


/*
 * 区 11：表达式
 * 边界：表达式优先级链解析、表达式类型推导、表达式 IR 构建、表达式转文本
 * 前缀：expr_，跨类：expr_operator_*（表达式+运算）、expr_build_call_contract（表达式+契约）
 */

ls_bit64 expr_arg_has_expr(Parser *p, ls_bit64 arg_id);


// ============================================================
// v3.0 调用点契约：@fun(cond)
//   AST_CALL_CONTRACT：child1 = callee(IDENT)，child2 = 谓词
//   位置约定见 grammar.md §7.4
// ============================================================
// 传参是否「含表达式」：取值不算计算，计算才需要展开判断
//   IDENT / INT_LIT / FLOAT_LIT / STRING_LIT / ARRAY_SUBSCRIPT /
//   MEMBER_ACCESS / DEREF / CAST  → 无表达式（0）
//   BINARY / UNARY / CALL / ADDR  → 有表达式（1）
//   其他（保守）→ 有表达式（1）
ls_bit64 expr_arg_has_expr(Parser *p, ls_bit64 arg_id){
    or (arg_id == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, arg_id);
    or (k == AST_IDENT) { return 0; };
    or (k == AST_INT_LIT) { return 0; };
    or (k == AST_FLOAT_LIT) { return 0; };
    or (k == AST_STRING_LIT) { return 0; };
    or (k == AST_ARRAY_SUBSCRIPT) { return 0; };
    or (k == AST_MEMBER_ACCESS) { return 0; };
    or (k == AST_DEREF) { return 0; };
    or (k == AST_CAST) { return 0; };
    return 1;
}
ls_bit64 expr_build(IrBuilder *ib, ls_bit64 ast_id);


ls_bit64 expr_build(IrBuilder *ib, ls_bit64 ast_id){
    or (ast_id == 0) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 kind = ast_get_kind(p, ast_id);
    or (kind == AST_INT_LIT)   { return expr_build_int_lit(ib, ast_id); }
    or (kind == AST_IDENT)     { return expr_build_ident(ib, ast_id); }
    or (kind == AST_FLOAT_LIT) { return expr_build_float_lit(ib, ast_id); }
    or (kind == AST_STRING_LIT){ return expr_build_string_lit(ib, ast_id); }
    or (kind == AST_BINARY)    { return expr_operator_build_binary(ib, ast_id); }
    or (kind == AST_UNARY)     { return expr_operator_build_unary(ib, ast_id); }
    or (kind == AST_CAST)      { return expr_build_cast(ib, ast_id); }
    or (kind == AST_ADDR)      { return expr_build_addr(ib, ast_id); }
    or (kind == AST_DEREF)     { return expr_build_deref(ib, ast_id); }
    or (kind == AST_MEMBER_ACCESS)  { return struct_expr_build_member(ib, ast_id); }
    or (kind == AST_ARRAY_SUBSCRIPT){ return array_expr_build_subscript(ib, ast_id); }
    or (kind == AST_CALL) { return func_expr_build_call(ib, ast_id); }
    or (kind == AST_CALL_CONTRACT) { return contract_func_build_call(ib, ast_id); }
    or (!(ib.status && IB_ERR_BUILD_STMT )){ib.status = ib.status | IB_ERR_BUILD_STMT;};
    return 0 - 1;
}

// 取地址：ADDR v, v_src
ls_bit64 expr_build_addr(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = ast_get_child1(p, ast_id);
    /* ★ 2026-12-04（移植自举版 2830c4c，对齐 C 版 ir_builder.c AST_ADDR §2.1）：
       `&*p` —— 剥完 * 后 base 是指针变量 p 时，取的是 p 自己那块存储的地址，
       即 IR_ADDR(p)（与 &p 机器码一致）；语义上比 p 多一级帽子。
       C 版这样写，所以 **pp = &*p 的 STORE 才落到 p 的槽上。 */
    ls_bit64 ad_id = operand_id;
    ls_bit64 base_id = ad_id;
    ls_bit64 walk_b = 1;
    loop (; walk_b == 1 ; ; ;) {
        or (base_id == 0) { walk_b = 0; } or (ast_get_kind(p, base_id) != AST_DEREF) { walk_b = 0; } or (1) {
            base_id = ast_get_child1(p, base_id);
        };
    }
    or (ast_get_kind(p, ad_id) == AST_DEREF && base_id != 0 &&
        ast_get_kind(p, base_id) == AST_IDENT) {
        ls_bit64 bn_ptr = ast_get_name_ptr(p, base_id);
        ls_bit64 bn_len = ast_get_name_len(p, base_id);
        ls_bit64 bvi = var_lookup_idx(ib, bn_ptr, bn_len);
        or (bvi >= 0) {
            ls_bit64 *bip[] = ib.var_is_pointer;
            ls_bit64 *bvr[] = ib.var_vreg;
            or (bip[bvi] != 0) {
                ir_set_vreg_size(ib, ib.current_func, bvr[bvi], 8);
                ls_bit64 adst = ir_new_vreg(ib, ib.current_func);
                ir_set_vreg_size(ib, ib.current_func, adst, 8);
                ir_emit_addr(ib, ib.current_func, adst, bvr[bvi]);
                return adst;
            };
        };
        /* 全局指针变量：&*gp → 全局符号地址 */
        SymTab *bst = ib.st;
        or (bst != 0) {
            ls_bit64 bj2 = symtab_lookup_global(bst, bn_ptr, bn_len);
            or (bj2 < bst.n_syms) {
                ls_bit64 *bk2[] = bst.sym_kind;
                or (bk2[bj2] == SYM_VAR) {
                    ls_bit64 gvp = ir_new_vreg(ib, ib.current_func);
                    ir_emit_global(ib, ib.current_func, gvp, bn_ptr, bn_len);
                    return gvp;
                };
            };
        };
    };
    // 对齐 C 版 expr_build AST_ADDR：普通形态只支持 &x（x 是 IDENT）
    or (ast_get_kind(p, operand_id) == AST_DEREF) {
        /* ★ 2026-12-04：兜底 —— 照 C 版 §2.2：解出的值就在 p 指向的内存里，
           它的地址就是 p 装着的地址 → 直接返回 build_expr(p)。 */
        ls_bit64 din = ast_get_child1(p, operand_id);
        or (din == 0) {
            or (!(ib.status && IB_ERR_BUILD_ADDR )){ib.status = ib.status | IB_ERR_BUILD_ADDR;};
            return 0 - 1;
        };
        return expr_build(ib, din);
    };
    or (ast_get_kind(p, operand_id) != AST_IDENT) {
        or (!(ib.status && IB_ERR_BUILD_ADDR )){ib.status = ib.status | IB_ERR_BUILD_ADDR;};
        return 0 - 1;
    };
    ls_bit64 name_ptr = ast_get_name_ptr(p, operand_id);
    ls_bit64 name_len = ast_get_name_len(p, operand_id);
    ls_bit64 vidx = var_lookup_idx(ib, name_ptr, name_len);
    or (vidx < 0) {
        or (!(ib.status && IB_ERR_BUILD_ADDR )){ib.status = ib.status | IB_ERR_BUILD_ADDR;};
        return 0 - 1;
    };
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64_symbol src = vvr[vidx];

    /* ★ 2026-12-04（移植自举版 2830c4c）：&p（p 是指针 T*）必须按 8 字节分配槽位。
       p 的 vreg 宽度原本跟随元素类型（ls_bit8/16/32* 指针 → 1/2/4 字节槽），
       T** 解引用时会按 8 字节读/写，踩坏相邻栈槽 → 实测 **pp = 42 SIGSEGV。 */
    or (vip[vidx] != 0) {
        ir_set_vreg_size(ib, ib.current_func, src, 8);
    };

    // ★ 指针变量（T *p / T p[]）：&p = 指针变量本身的地址（T**）
    or (vip[vidx] != 0) {
        ir_set_vreg_size(ib, ib.current_func, src, 8);
        ls_bit64 dstp = ir_new_vreg(ib, ib.current_func);
        ir_set_vreg_size(ib, ib.current_func, dstp, 8);
        ir_emit_addr(ib, ib.current_func, dstp, src);
        return dstp;
    };

    // 结构体实体（T p，T 是结构体）：&p = p 的数据块地址（T*，即 p 的值）
    or (vss[vidx] != 0) {
        ls_bit64 dsts = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov(ib, ib.current_func, dsts, src);
        return dsts;
    };

    // 普通变量（T p，非结构体）：&p = 变量栈槽地址（T*）
    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ir_emit_addr(ib, ib.current_func, dst, src);
    return dst;
}

// 表达式分发
// 显式强转 (T)expr —— 对齐 C：同位宽按位重解释，宽→窄截断，窄→宽零/符号扩展
ls_bit64 expr_build_cast(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand = ast_get_child1(p, ast_id);
    ls_bit64_symbol src = expr_build(ib, operand);
    or (src < 0) { return 0 - 1; };

    ls_bit64 tptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 tlen = ast_get_name_len(p, ast_id);
    ls_bit64 is_ptr = ast_get_int(p, ast_id);

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ir_emit_mov(ib, ib.current_func, dst, src);

    ls_bit64 width = 8;
    or (is_ptr == 0) { width = type_name_width(tptr, tlen); };
    ls_bit64 tgt_un = type_name_is_unsigned(tptr, tlen);

    or (width > 0 && width < 8) {
        ls_bit64 is_signed = 1;
        or (tgt_un == 1) { is_signed = 0; };
        ir_emit_trunc(ib, ib.current_func, dst, dst, width, is_signed);
    };
    return dst;
}

// 解引用：LOAD v, v_src
ls_bit64 expr_build_deref(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = ast_get_child1(p, ast_id);
    ls_bit64_symbol src = expr_build(ib, operand_id);
    or (src < 0) { return 0 - 1; };
    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ir_emit_load(ib, ib.current_func, dst, src);
    return dst;
}

// 浮点常量：MOV_F v, "text"
ls_bit64 expr_build_float_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 sptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 slen = ast_get_name_len(p, ast_id);
    ls_bit64 v = ir_new_vreg(ib, ib.current_func);
    ir_emit_float_const(ib, ib.current_func, v, sptr, slen);
    ir_vreg_set_float(ib, ib.current_func, v);
    return v;
}

// 标识符
ls_bit64 expr_build_ident(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);

    // 内置常量
    or (util_str_eq(name_ptr, name_len, "LS_TRUE", 7) == 1) {
        ls_bit64 v = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, v, 1);
        return v;
    };
    or (util_str_eq(name_ptr, name_len, "LS_FALSE", 8) == 1) {
       ls_bit64 v__2 = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, v__2, 0);
        return v__2;
    };
    or (util_str_eq(name_ptr, name_len, "LS_UNKNOWN", 10) == 1) {
       ls_bit64 v__3 = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, v__3, 0 - 1);
        return v__3;
    };
    // 先查局部变量（var_map）
    ls_bit64_symbol v__4 = var_lookup(ib, name_ptr, name_len);
    or (v__4 >= 0) { return (ls_bit64)v__4; };

    // 再查 SymTab（模块级 const / enum 值 / 变量）
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64 j = symtab_lookup_global(st, name_ptr, name_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[]  = st.sym_kind;
            ls_bit64 *scv[] = st.sym_const_val;
            ls_bit64 *shc[] = st.sym_has_const;
            or (sk[j] == SYM_CONST && shc[j] == 1) {
                ls_bit64 dv = ir_new_vreg(ib, ib.current_func);
                ir_emit_mov_imm(ib, ib.current_func, dv, scv[j]);
                return dv;
            };
            // 模块级变量：GLOBAL 取地址 + LOAD
            or (sk[j] == SYM_VAR) {
                ls_bit64 ga = ir_new_vreg(ib, ib.current_func);
                ir_emit_global(ib, ib.current_func, ga, name_ptr, name_len);
                // 模块级数组裸名 = 数组首地址（不 LOAD）
                // 判据用 sym_dims_n（对齐 C 版 sym->array_dims_n > 0）
                // 注意：st 是结构体指针，st.xxx 会被编成 st[0].xxx，必须先转指针再解引用
                // sym_dims_n 的真实偏移是 168（不能写死成 sym_type_str_len 的 120）。
                //   偏移按 SymTab 字段声明顺序：scope_start(0) ... cur_parser(160)
                //   sym_dims_n(168) sym_dims(176) sym_parser(184)
                ls_bit64 sdn_base = (ls_bit64)st + 168;
                ls_bit64 *sdnp[] = sdn_base;
                ls_bit64 sdn_blk = sdnp[0];
                ls_bit64 *sdv[] = sdn_blk;
                or (sdv[j] > 0) { return ga; };
                ls_bit64 lv = ir_new_vreg(ib, ib.current_func);
                ir_emit_load(ib, ib.current_func, lv, ga);
                return lv;
            };
        };
    };

    or (!(ib.status && IB_ERR_BUILD_IDENT )){ib.status = ib.status | IB_ERR_BUILD_IDENT;};
    /* ★ 2026-12-05（对齐 C 版 build_ident 报错）：带上标识符名与位置，
       否则只看到「IB_ERR_BUILD_IDENT」根本不知道是哪个名字找不到。 */
    ls_bit64 bn_l = ast_get_name_len(p, ast_id);
    or (bn_l > 127) { bn_l = 127; };
    /* ls_emit_print_str 只认静态 C 字符串（连山字面量会在常量段合并），
       不能用堆缓冲 —— 名字单独另发一行，不带前缀。 */
    ls_emit_print_str("error: build_ident unknown ident: ");
    or (bn_l > 0) {
        ls_mem *bmb_m = ls_alloc(160);
        ls_bit64 bmb = bmb_m;
        ls_memcpy(bmb, ast_get_name_ptr(p, ast_id), bn_l);
        ls_memcpy(bmb + bn_l, "\n", 2);
        ls_emit_print_str(bmb);
    };


    return 0 - 1;
}


// 整数常量：MOV v, imm
ls_bit64 expr_build_int_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 v = ir_new_vreg(ib, ib.current_func);
    ls_bit64 imm = ast_get_int(p, ast_id);
    // ir_emit_mov_imm(ib, ib.current_func, v, imm);

    //契约自举优化
    // v3.1 函数契约：调用 ir_emit_mov_imm 前检查 dst/src 合法
    //   imm 是任意 ls_bit64，无约束；v 是刚分配的 vreg，必须 < VREG_CAP
    @ir_emit_mov_imm(ib, ib.current_func, v, imm);
    return v;
}

// 字符串常量：STR v, "text"
ls_bit64 expr_build_string_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 sptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 slen = ast_get_name_len(p, ast_id);
    ls_bit64 v = ir_new_vreg(ib, ib.current_func);
    ir_emit_str(ib, ib.current_func, v, sptr, slen);
    return v;
}

TypeStr *expr_check(Sema *s, Parser *p, ls_bit64 id){
    or (id == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };
    ls_bit64 k = ast_get_kind(p, id);

    or (k == AST_INT_LIT) { return type_make("ls_int_lit", 10, 0, 0, 0); };
    or (k == AST_FLOAT_LIT) { return type_make("ls_bit32_bit32", 14, 0, 1, 0); };
    or (k == AST_STRING_LIT) { return type_make("ls_bit64", 8, 0, 0, 0); };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = ast_get_name_ptr(p, id);
        ls_bit64 name_len = ast_get_name_len(p, id);

        or (util_str_eq(name_ptr, name_len, "LS_TRUE", 7) == 1 ||
            util_str_eq(name_ptr, name_len, "LS_FALSE", 8) == 1 ||
            util_str_eq(name_ptr, name_len, "LS_UNKNOWN", 10) == 1) {
            return type_make("ls_bool", 7, 0, 0, 0);
        };

        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        /* ★ 2026-12-05：ENSURE 返回值变量在 func_check_body 里登记，
           但检查顺序是「先查函数体语句、后登记」？不是 —— 登记在 func_check_body
           最前（symtab_push_scope 之后立刻 insert）。可 main() 这类无参函数的
           函数体检查走 control_check_block，此前已把 scope 内容拷出来。
           兜底：查不到时再看一眼当前函数节点的 ENSURE 名，命中就按返回类型给。 */
        or (j >= tab.n_syms) {
            ls_bit64 curf = s.cur_func;
            or (curf != 0) {
                ls_bit64 rn_e = ast_get_child5(p, curf);
                ls_bit64 ens_e = ast_get_child4(p, curf);
                or (ens_e != 0 && rn_e != 0 &&
                    ast_get_name_len(p, rn_e) == name_len &&
                    util_str_eq(ast_get_name_ptr(p, rn_e), name_len, name_ptr, name_len) == 1) {
                    return type_from_ast(p, tab, ast_get_child3(p, curf));
                };
            };
            // 报错（对齐 C 版 check_ident）
            ls_bit64 line = ast_get_line(p, id);
            ls_bit64 col = ast_get_col(p, id);
            ErrMsg *msg = err_make_msg(p, "check_ident 未定义 '", 23,
                                       name_ptr, name_len, "'", 1);
            err_sema_add(s, line, col, msg.ptr, msg.len);
            return type_make("ls_bit64", 8, 0, 0, 0);
        };

        ls_bit64 stn[] = tab.sym_type_node;
        ls_bit64 type_node = stn[j];
        return type_from_ast(p, tab, type_node);
    };

    or (k == AST_BINARY) { return expr_operator_check_binary(s, p, id); };
    or (k == AST_UNARY) { return expr_operator_check_unary(s, p, id); };
    or (k == AST_CALL) {
        // ★ 把 func_expr_check_call 的返回值（被调函数返回类型）透传出去
        //   原来固定返回 ls_bit64，导致 funC(bool_expr) 类型错误被吞
        return func_expr_check_call(s, p, id);
    };
    or (k == AST_CALL_CONTRACT) {
        contract_func_check_call(s, p, id);
        // 返回值类型 = callee 的返回类型
        SymTab *cc_tab = s.st;
        ls_bit64 cc_callee = ast_get_child1(p, id);
        ls_bit64 cc_ptr = ast_get_name_ptr(p, cc_callee);
        ls_bit64 cc_len = ast_get_name_len(p, cc_callee);
        ls_bit64 cc_j = symtab_lookup(cc_tab, cc_ptr, cc_len);
        or (cc_j < cc_tab.n_syms) {
            ls_bit64 *cc_sn[] = cc_tab.sym_node;
            ls_bit64 cc_fn = cc_sn[cc_j];
            or (cc_fn != 0 && ast_get_kind(p, cc_fn) == AST_FUNC_DECL) {
                ls_bit64 cc_rt = ast_get_child3(p, cc_fn);
                or (cc_rt != 0) { return type_from_ast(p, cc_tab, cc_rt); };
            };
        };
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    or (k == AST_MEMBER_ACCESS) { return struct_expr_check_member(s, p, id); };
    or (k == AST_ADDR) { return expr_operator_check_addr(s, p, id); };
    or (k == AST_DEREF) { return expr_operator_check_deref(s, p, id); };
    or (k == AST_ARRAY_SUBSCRIPT) { return array_expr_check_subscript(s, p, id); };
    return type_make("ls_bit64", 8, 0, 0, 0);
}

// ============================================================
// 表达式检查（只做 AST_IDENT）
// 返回 0 表示类型未知
// ============================================================
ls_bit64 expr_check_s31(Sema *s, Parser *p, ls_bit64 id){
    or (id == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, id);

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = ast_get_name_ptr(p, id);
        ls_bit64 name_len = ast_get_name_len(p, id);
        ls_bit64 line = ast_get_line(p, id);
        ls_bit64 col = ast_get_col(p, id);

        // 内置常量
        or (util_str_eq(name_ptr, name_len, "LS_TRUE", 7) == 1 ||
            util_str_eq(name_ptr, name_len, "LS_FALSE", 8) == 1 ||
            util_str_eq(name_ptr, name_len, "LS_UNKNOWN", 10) == 1) {
            return 0;
        };

        // 查符号
       SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        or (j >= tab.n_syms)  {
            // 报错：check_ident 未定义 'x'
            ls_bit64 line__2 = ast_get_line(p, id);
            ls_bit64 col__2 = ast_get_col(p, id);
            ErrMsg *msg = err_make_msg(p, "check_ident 未定义 '", 23, name_ptr, name_len, "'", 1);
            err_sema_add(s, line__2, col__2, msg.ptr, msg.len);
            return 0;
        };
        return 0;
    };

    // 其他表达式全跳过
    return 0;
}
ls_bit64 expr_operator_build_binary(IrBuilder *ib, ls_bit64 ast_id);


// 二元表达式：分发（短路运算符走单独路径，其余走 operator_emit_binary）
ls_bit64 expr_operator_build_binary(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 op = ast_get_op(p, ast_id);

    or (op == AST_OP_LAND) { return expr_build_short_circuit_and(ib, ast_id); };
    or (op == AST_OP_LOR)  { return expr_build_short_circuit_or(ib, ast_id); };
    return operator_emit_binary(ib, ast_id);
}
ls_bit64 expr_build_short_circuit_and(IrBuilder *ib, ls_bit64 ast_id);


// 逻辑与 && ：短路求值（lhs 假 → 跳过 rhs）
ls_bit64 expr_build_short_circuit_and(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 lhs = expr_build(ib, lhs_id);
    or (lhs == 0 - 1) { return 0 - 1; };
    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ls_bit64 l_short = ir_new_label(ib, ib.current_func);
    ls_bit64 l_end   = ir_new_label(ib, ib.current_func);

    // lhs 假 → dst=0，跳过 rhs
    ir_emit_jump_if_not(ib, ib.current_func, lhs, l_short);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };
    // 对齐 C 版 build_logical：rhs 为假也短路，少一条 cmp
    ir_emit_jump_if_not(ib, ib.current_func, rhs, l_short);
    ir_emit_mov_imm(ib, ib.current_func, dst, 1);
    ir_emit_jump(ib, ib.current_func, l_end);

    ir_emit_label(ib, ib.current_func, l_short);
    ir_emit_mov_imm(ib, ib.current_func, dst, 0);
    ir_emit_label(ib, ib.current_func, l_end);
    return dst;
}
ls_bit64 expr_build_short_circuit_or(IrBuilder *ib, ls_bit64 ast_id);


// 逻辑或 || ：短路求值（lhs 真 → 跳过 rhs）
ls_bit64 expr_build_short_circuit_or(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 lhs = expr_build(ib, lhs_id);
    or (lhs == 0 - 1) { return 0 - 1; };
    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    ls_bit64 l_short = ir_new_label(ib, ib.current_func);
    ls_bit64 l_end   = ir_new_label(ib, ib.current_func);

    // lhs 真 → dst=1，跳过 rhs
    ir_emit_jump_if(ib, ib.current_func, lhs, l_short);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };
    // 对齐 C 版 build_logical：rhs 为真也短路，少一条 cmp
    ir_emit_jump_if(ib, ib.current_func, rhs, l_short);
    ir_emit_mov_imm(ib, ib.current_func, dst, 0);
    ir_emit_jump(ib, ib.current_func, l_end);

    ir_emit_label(ib, ib.current_func, l_short);
    ir_emit_mov_imm(ib, ib.current_func, dst, 1);
    ir_emit_label(ib, ib.current_func, l_end);
    return dst;
}
ls_bit64 operator_emit_binary(IrBuilder *ib, ls_bit64 ast_id);


// 二元运算：求值 + 浮点提升 + 符号性 + irop 映射 + emit
ls_bit64 operator_emit_binary(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    // 其它二元：先全求值
    ls_bit64 lhs = expr_build(ib, lhs_id);
    or (lhs == 0 - 1) { return 0 - 1; };
    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };

    // ★ 判断是否浮点
    ls_bit64 lhs_f = ir_vreg_get_float(ib, ib.current_func, lhs);
    ls_bit64 rhs_f = ir_vreg_get_float(ib, ib.current_func, rhs);
    ls_bit64 is_float = 0;
    or (lhs_f == 1 || rhs_f == 1) { is_float = 1; };
    ls_bit64 is_cmp = operator_is_cmp_op(op);

    // 无符号变量与负数字面量比大小（几乎一定是 bug）
    // 只打 stderr 警告，不改变任何 IR 生成。
    or (is_float == 0) {
        diag_check_cmp_neg(p, ast_id, lhs_id, rhs_id, op,ib.current_func_node);
    };

    ls_bit64 irop = operator_map_to_irop(op, is_float);


    or (irop == 0) {
        or (!(ib.status && IB_ERR_BUILD_BINARY )){ib.status = ib.status | IB_ERR_BUILD_BINARY;};
        return 0 - 1;
    };

    // ★ 浮点运算里若有整数操作数，先 I2F 提升成浮点
    //   （否则 codegen 会把整数位模式直接塞进 xmm，算出垃圾）
    ls_bit64 lhs_x = lhs;
    ls_bit64 rhs_x = rhs;
    or (is_float == 1) {
        or (lhs_f == 0) {
            ls_bit64 tmp_a = ir_new_vreg(ib, ib.current_func);
            ir_emit_int_to_float(ib, ib.current_func, tmp_a, lhs);
            ir_vreg_set_float(ib, ib.current_func, tmp_a);
            lhs_x = tmp_a;
        };
        or (rhs_f == 0) {
            ls_bit64 tmp_b = ir_new_vreg(ib, ib.current_func);
            ir_emit_int_to_float(ib, ib.current_func, tmp_b, rhs);
            ir_vreg_set_float(ib, ib.current_func, tmp_b);
            rhs_x = tmp_b;
        };
    };

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    or (is_float == 1 && is_cmp == 0) {
        ir_vreg_set_float(ib, ib.current_func, dst);   // 浮点结果
    };
    // 整数结果无符号标记 = 左操作数无符号则无符号
    //   / % < > <= >= 按左操作数符号性选 div/setg/shr
    or (is_float == 0) {
        ls_bit64 lu = ir_vreg_get_unsigned(ib, ib.current_func, lhs);
        or (lu == 1) {
            ir_vreg_set_unsigned(ib, ib.current_func, dst, 1);
        };
    };
    ir_emit_binary(ib, ib.current_func, irop, dst, lhs_x, rhs_x);
    return dst;
}
ls_bit64 operator_is_short_circuit(ls_bit64 op);


// 是否为短路运算符（LAND/LOR）
ls_bit64 operator_is_short_circuit(ls_bit64 op){
    or (op == AST_OP_LAND) { return 1; }
    or (op == AST_OP_LOR)  { return 1; };
    return 0;
}
ls_bit64 operator_map_to_irop(ls_bit64 op, ls_bit64 is_float);


// 运算符 → IR op 映射（纯映射，不含浮点提升/符号性/emit）
ls_bit64 operator_map_to_irop(ls_bit64 op, ls_bit64 is_float){
    or (is_float == 1) {
        or (op == AST_OP_ADD) { return IR_ADD_F; }
        or (op == AST_OP_SUB) { return IR_SUB_F; }
        or (op == AST_OP_MUL) { return IR_MUL_F; }
        or (op == AST_OP_DIV) { return IR_DIV_F; }
        or (op == AST_OP_EQ)  { return IR_CMP_EQ_F; }
        or (op == AST_OP_NE)  { return IR_CMP_NE_F; }
        or (op == AST_OP_LT)  { return IR_CMP_LT_F; }
        or (op == AST_OP_GT)  { return IR_CMP_GT_F; }
        or (op == AST_OP_LE)  { return IR_CMP_LE_F; }
        or (op == AST_OP_GE)  { return IR_CMP_GE_F; };
        return 0;
    };
    or (op == AST_OP_ADD) { return IR_ADD; }
    or (op == AST_OP_SUB) { return IR_SUB; }
    or (op == AST_OP_MUL) { return IR_MUL; }
    or (op == AST_OP_DIV) { return IR_DIV; }
    or (op == AST_OP_MOD) { return IR_MOD; }
    or (op == AST_OP_AND) { return IR_AND; }
    or (op == AST_OP_OR)  { return IR_OR; }
    or (op == AST_OP_XOR) { return IR_XOR; }
    or (op == AST_OP_SHL) { return IR_SHL; }
    or (op == AST_OP_SHR) { return IR_SHR; }
    or (op == AST_OP_EQ)  { return IR_CMP_EQ; }
    or (op == AST_OP_NE)  { return IR_CMP_NE; }
    or (op == AST_OP_LT)  { return IR_CMP_LT; }
    or (op == AST_OP_GT)  { return IR_CMP_GT; }
    or (op == AST_OP_LE)  { return IR_CMP_LE; }
    or (op == AST_OP_GE)  { return IR_CMP_GE; };
    return 0;
}
ls_bit64 expr_operator_build_unary(IrBuilder *ib, ls_bit64 ast_id);



// 一元表达式
ls_bit64 expr_operator_build_unary(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = ast_get_child1(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64_symbol src = expr_build(ib, operand_id);
    or (src < 0) { return 0 - 1; };

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    or (op == AST_OP_NEG) {
        ir_emit_unary(ib, ib.current_func, IR_NEG, dst, src);
        ir_vreg_set_unsigned(ib, ib.current_func, dst, 0);   // -x 结果按有符号处理
        return dst;
    };
    or (op == AST_OP_NOT) {
        ir_emit_unary(ib, ib.current_func, IR_NOT, dst, src);
        return dst;
    };
    or (op == AST_OP_LNOT) {
        ls_bit64 zero = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, zero, 0);
        ir_emit_binary(ib, ib.current_func, IR_CMP_EQ, dst, src, zero);
        return dst;
    };
    or (!(ib.status && IB_ERR_BUILD_UNARY )){ib.status = ib.status | IB_ERR_BUILD_UNARY;};
    return 0 - 1;
}

TypeStr *expr_operator_check_addr(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = ast_get_child1(p, id);
    // 无名语言铁律：const 出现即全冻结，不许取 const 的地址绕保护
    or (operand_id != 0 && ast_get_kind(p, operand_id) == AST_IDENT) {
        ls_bit64 an_ptr = ast_get_name_ptr(p, operand_id);
        ls_bit64 an_len = ast_get_name_len(p, operand_id);
        SymTab *atab = s.st;
        ls_bit64 aj = symtab_lookup(atab, an_ptr, an_len);
        or (aj < atab.n_syms) {
            ls_bit64 ak[] = atab.sym_kind;
            or (ak[aj] == SYM_CONST) {
                ErrMsg *m = err_make_msg(p, "不能对 const '", 17,
                                         an_ptr, an_len,
                                         "' 取地址（const 声明一律不可改）", 44);
                err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                               m.ptr, m.len);
                return type_make("ls_bit64", 8, 0, 0, 0);
            };
        };
    };
    TypeStr *t = expr_check(s, p, operand_id);
    or (t == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };
    return type_make(t.ptr, t.len, t.depth + 1, t.is_float, t.is_struct);
}

// ============================================================
// expr_check（递归推类型）
// ============================================================
// 前向声明：常量折叠（定义在文件后部），供 check_binary 的除零判定使用
ls_bit64 operator_fold_const_int(Parser *p, ls_bit64 ast_id, ls_bit64 *out);

TypeStr *expr_operator_check_binary(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 lhs_id = ast_get_child1(p, id);
    ls_bit64 rhs_id = ast_get_child2(p, id);
    ls_bit64 op = ast_get_op(p, id);

    TypeStr *lhs = expr_check(s, p, lhs_id);
    TypeStr *rhs = expr_check(s, p, rhs_id);

    // ★ 除零 / 模零编译期拦截（对齐 C 版 sema.c check_div_const_guard §1.3）
    //   除数折成常量且 == 0 → 报错（会产生除零异常）；折不出来=运行期值→放行
    or (op == AST_OP_DIV || op == AST_OP_MOD) {
        ls_bit64 dv = 0;
        or (operator_fold_const_int(p, rhs_id, &dv) == 1) {
            or (dv == 0) {
                or (op == AST_OP_DIV) {
                    err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                                   "除数为 0，编译期已可判定（会产生除零异常）", 62);
                };
                or (op == AST_OP_MOD) {
                    err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                                   "取模数为 0，编译期已可判定（会产生除零异常）", 65);
                };
            };
        };
    };

    or (op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT || op == AST_OP_GT ||
        op == AST_OP_LE || op == AST_OP_GE || op == AST_OP_LAND || op == AST_OP_LOR) {
        return type_make("ls_bool", 7, 0, 0, 0);
    };

    ls_bit64 lb = type_bits(lhs);
    ls_bit64 rb = type_bits(rhs);
    or (lb >= rb) { return lhs; };
    return rhs;
}

// ============================================================
// check_member / check_subscript / check_addr / check_deref
// ============================================================

TypeStr *expr_operator_check_deref(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = ast_get_child1(p, id);
    TypeStr *t = expr_check(s, p, operand_id);
    or (t == 0) { return type_make("ls_bit64", 8, 0, 0, 0); };
    or (t.depth == 0) {
        // cannot dereference non-pointer
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "cannot dereference non-pointer", 30);
        return type_make("ls_bit64", 8, 0, 0, 0);
    };
    return type_make(t.ptr, t.len, t.depth - 1, t.is_float, t.is_struct);
}

TypeStr *expr_operator_check_unary(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = ast_get_child1(p, id);
    ls_bit64 op = ast_get_op(p, id);
    TypeStr *operand = expr_check(s, p, operand_id);
    or (op == AST_OP_LNOT) {
        return type_make("ls_bool", 7, 0, 0, 0);
    };
    return operand;
}

ls_bit64 expr_parse(Parser *p){
    return expr_parse_assignment(p);
}
ls_bit64 expr_parse_additive(Parser *p);


ls_bit64 expr_parse_additive(Parser *p){
    ls_bit64 lhs = expr_parse_multiplicative(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_PLUS) { op = AST_OP_ADD; };
        or (k == TOK_MINUS) { op = AST_OP_SUB; };
        or (op == 0) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_multiplicative(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_assignment(Parser *p);


ls_bit64 expr_parse_assignment(Parser *p){
    ls_bit64 lhs = expr_parse_logic_or(p);
    or (lhs == 0) { return 0; };
    ls_bit64 k = tok_cur_kind(p);
    ls_bit64 op = 0;
    or (k == TOK_ASSIGN) { op = AST_OP_ASSIGN; };
    or (k == TOK_PLUS_ASSIGN) { op = AST_OP_ADD_ASSIGN; };
    or (k == TOK_MINUS_ASSIGN) { op = AST_OP_SUB_ASSIGN; };
    or (k == TOK_STAR_ASSIGN) { op = AST_OP_MUL_ASSIGN; };
    or (k == TOK_SLASH_ASSIGN) { op = AST_OP_DIV_ASSIGN; };
    or (k == TOK_PERCENT_ASSIGN) { op = AST_OP_MOD_ASSIGN; };
    or (k == TOK_AMP_ASSIGN) { op = AST_OP_AND_ASSIGN; };
    or (k == TOK_PIPE_ASSIGN) { op = AST_OP_OR_ASSIGN; };
    or (k == TOK_CARET_ASSIGN) { op = AST_OP_XOR_ASSIGN; };
    or (k == TOK_SHL_ASSIGN) { op = AST_OP_SHL_ASSIGN; };
    or (k == TOK_SHR_ASSIGN) { op = AST_OP_SHR_ASSIGN; };
    or (op == 0) { return lhs; };
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    ls_bit64 rhs = expr_parse_assignment(p);
    or (rhs == 0) { return 0; };

    // ★ 禁止自赋值：x = x;  （对齐 C 侧 parser.c expr_parse_assignment）
    //   无名语言代码生成对「源和目标是同一个变量」会破坏值，
    //   所以在语法层直接拒绝，要求拆成两步。
    //   ★ 复合赋值合法：
    //     x += x / x -= x / x *= x / x /= x 都允许 —— 走另一条代码生成路径，
    //     先读旧值算再写回，不破坏值。
    or (op == AST_OP_ASSIGN) {
        or (ast_get_kind(p, lhs) == AST_IDENT) {
            or (ast_get_kind(p, rhs) == AST_IDENT) {
                ls_bit64 ln_ptr = ast_get_name_ptr(p, lhs);
                ls_bit64 ln_len = ast_get_name_len(p, lhs);
                ls_bit64 rn_ptr = ast_get_name_ptr(p, rhs);
                ls_bit64 rn_len = ast_get_name_len(p, rhs);
                or (ln_len == rn_len) {
                    or (util_str_eq(ln_ptr, ln_len, rn_ptr, rn_len) == 1) {
                        err_parser_set(p, line, col,
                            "自赋值非法：左右两侧是同一个变量，无名语言会破坏其值。请拆成两步（先算到临时变量再赋值）", 132);
                        return 0;
                    };
                };
            };
        };
    };

    ls_bit64 nid = ast_new(p, AST_ASSIGN, line, col);
    ast_set_op(p, nid, op);
    ast_set_child1(p, nid, lhs);
    ast_set_child2(p, nid, rhs);
    return nid;
}
ls_bit64 expr_parse_bit_and(Parser *p);


ls_bit64 expr_parse_bit_and(Parser *p){
    ls_bit64 lhs = expr_parse_equality(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (tok_cur_kind(p) != TOK_AMP) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_equality(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, AST_OP_AND);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_bit_or(Parser *p);


ls_bit64 expr_parse_bit_or(Parser *p){
    ls_bit64 lhs = expr_parse_bit_xor(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (tok_cur_kind(p) != TOK_PIPE) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_bit_xor(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, AST_OP_OR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_bit_xor(Parser *p);


ls_bit64 expr_parse_bit_xor(Parser *p){
    ls_bit64 lhs = expr_parse_bit_and(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (tok_cur_kind(p) != TOK_CARET) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_bit_and(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, AST_OP_XOR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_call(Parser *p, ls_bit64 callee);


ls_bit64 expr_unstar_if_closing(Parser *p);
ls_bit64 expr_parse_call_colon(Parser *p, ls_bit64 callee);
/* ★ 2026-12-04（移植自举版 2830c4c，对齐 C 版 parse_call_colon）：
     f:5,p:arr / f:(g:c) / f:(x+1)
   实参按出现顺序挂到 AST_CALL 子节点；标签（ASCII）写到叶子节点的名字段，
   无标签实参不写名（普通调用按位置绑定）。 */
/* ★ 2026-12-04（移植自举版 2830c4c）：函数括号内标签 `(ls_bit8*)a` 的 `*` 被词法当成乘号，
   表达式解析走 multiplicative 会吞掉 `)b`。这里把「ident * 的闭括号」回退成乘号，
   交给后续 multiplicative 继续解析。条件：IDENT 后跟 '*'，且 '*' 后是 ')'。 */
ls_bit64 expr_unstar_if_closing(Parser *p){
    or (tok_cur_kind(p) != TOK_STAR) { return 0; };
    or (tok_peek_kind(p, 1) != TOK_RPAREN) { return 0; };
    p.tok_pos = p.tok_pos + 1;
    p.tok_col = p.tok_col + 1;
    return 1;
}

ls_bit64 expr_parse_call_colon(Parser *p, ls_bit64 callee){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);   /* ':' */
    ls_bit64 cid = ast_new(p, AST_CALL, line, col);
    ast_set_child1(p, cid, callee);
    loop (; ; ; ;) {
        or (tok_cur_kind(p) == TOK_RPAREN || tok_cur_kind(p) == TOK_EOF ||
            tok_cur_kind(p) == TOK_SEMI || tok_cur_kind(p) == TOK_COMMA) { loopStop; };
        /* 标签名可能多字符（str:），必须完整记下来 */
        ls_bit64 label_ptr = 0;
        ls_bit64 label_len = 0;
        or (tok_cur_kind(p) == TOK_IDENT && tok_peek_kind(p, 1) == TOK_COLON) {
            label_ptr = tok_cur_str_ptr(p);
            label_len = tok_cur_str_len(p);
            tok_advance(p);   /* label */
            tok_advance(p);   /* ':' */
        };
        /* 括号包裹实参 f:(g:c) —— 剥括号 */
        ls_bit64 a = 0;
        or (tok_cur_kind(p) == TOK_LPAREN) {
            tok_advance(p);
            a = expr_parse(p);
            or (a == 0) { return 0; };
            or (tok_cur_kind(p) != TOK_RPAREN) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "实参括号不匹配", 21);
                return 0;
            };
            tok_advance(p);
        };
        or (tok_cur_kind(p) != TOK_LPAREN && a == 0) {
            a = expr_parse(p);
            or (a == 0) { return 0; };
        };
        ast_add_child(p, cid, a);
        or (label_ptr != 0 && ast_get_name_len(p, a) == 0 &&
            (ast_get_kind(p, a) == AST_IDENT || ast_get_kind(p, a) == AST_INT_LIT ||
             ast_get_kind(p, a) == AST_STRING_LIT || ast_get_kind(p, a) == AST_FLOAT_LIT)) {
            ast_set_name(p, a, label_ptr, label_len);
        };
        or (tok_cur_kind(p) == TOK_COMMA) { tok_advance(p); };
    }
    return cid;
}

ls_bit64 expr_parse_call(Parser *p, ls_bit64 callee){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    ls_bit64 cid = ast_new(p, AST_CALL, line, col);
    ast_set_child1(p, cid, callee);
    loop (; ; ; ;) {
        or (tok_cur_kind(p) == TOK_RPAREN || tok_cur_kind(p) == TOK_EOF) { loopStop; };
        ls_bit64 a = expr_parse(p);
        or (a == 0) { return 0; };
        ast_add_child(p, cid, a);
        or (tok_cur_kind(p) == TOK_COMMA) { tok_advance(p); };
    }
    tok_expect(p, TOK_RPAREN, "expected ')'", 11);
    return cid;
}
ls_bit64 expr_parse_comparison(Parser *p);


ls_bit64 expr_parse_comparison(Parser *p){
    ls_bit64 lhs = expr_parse_shift(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_LT) { op = AST_OP_LT; };
        or (k == TOK_GT) { op = AST_OP_GT; };
        or (k == TOK_LE) { op = AST_OP_LE; };
        or (k == TOK_GE) { op = AST_OP_GE; };
        or (op == 0) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_shift(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_equality(Parser *p);


ls_bit64 expr_parse_equality(Parser *p){
    ls_bit64 lhs = expr_parse_comparison(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_EQ) { op = AST_OP_EQ; };
        or (k == TOK_NE) { op = AST_OP_NE; };
        or (op == 0) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_comparison(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}

ls_bit64 expr_parse_ident(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 ptr = tok_cur_str_ptr(p);
    ls_bit64 len = tok_cur_str_len(p);
    tok_advance(p);
    ls_bit64 id = ast_new(p, AST_IDENT, line, col);
    ast_set_name(p, id, ptr, len);
    return id;
}

ls_bit64 expr_parse_int_lit(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 v = tok_cur_int(p);
    tok_advance(p);
    ls_bit64 id = ast_new(p, AST_INT_LIT, line, col);
    ast_set_int(p, id, v);
    return id;
}
ls_bit64 expr_parse_logic_and(Parser *p);


ls_bit64 expr_parse_logic_and(Parser *p){
    ls_bit64 lhs = expr_parse_bit_or(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (tok_cur_kind(p) != TOK_AND) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_bit_or(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, AST_OP_LAND);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_logic_or(Parser *p);


ls_bit64 expr_parse_logic_or(Parser *p){
    ls_bit64 lhs = expr_parse_logic_and(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (tok_cur_kind(p) != TOK_OR) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_logic_and(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, AST_OP_LOR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_multiplicative(Parser *p);


ls_bit64 expr_parse_multiplicative(Parser *p){
    ls_bit64 lhs = expr_parse_unary(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 op = 0;
        /* ★ 2026-12-04：形参类型 `(ls_bit8*)` 里 `*` 后紧跟 ')' —— 不是乘号，停下 */
        or (k == TOK_STAR && tok_peek_kind(p, 1) == TOK_RPAREN) { loopStop; };
        or (k == TOK_STAR) {op = AST_OP_MUL;};
        or (k == TOK_SLASH) { op = AST_OP_DIV; };
        or (k == TOK_PERCENT) { op = AST_OP_MOD; };
        or (op == 0) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_unary(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_postfix(Parser *p);


ls_bit64 expr_parse_postfix(Parser *p){
    ls_bit64 e = expr_parse_primary(p);
    or (e == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        or (k == TOK_DOT) {   /* . */
            ls_bit64 line = tok_cur_line(p);
            ls_bit64 col = tok_cur_col(p);
            tok_advance(p);
            or (tok_cur_kind(p) != TOK_IDENT) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected field name", 19);
                return 0;
            };
            ls_bit64 field_ptr = tok_cur_str_ptr(p);
            ls_bit64 field_len = tok_cur_str_len(p);
            tok_advance(p);
            ls_bit64 mid = ast_new(p, AST_MEMBER_ACCESS, line, col);
            ast_set_child1(p, mid, e);
            ast_set_name(p, mid, field_ptr, field_len);
            e = mid;
        };
        or (k == TOK_LBRACKET) {   /* [ */
            ls_bit64 line__2 = tok_cur_line(p);
            ls_bit64 col__2 = tok_cur_col(p);
            tok_advance(p);
            ls_bit64 idx = expr_parse(p);
            or (idx == 0) { return 0; };
            tok_expect(p, TOK_RBRACKET, "expected ']'", 10);
            ls_bit64 sid = ast_new(p, AST_ARRAY_SUBSCRIPT, line__2, col__2);
            ast_set_child1(p, sid, e);
            ast_set_child2(p, sid, idx);
            e = sid;
        };
        or (k != TOK_DOT && k != TOK_LBRACKET) { loopStop; };
    }
    return e;
}
ls_bit64 expr_parse_primary(Parser *p);


ls_bit64 expr_parse_primary(Parser *p){
    ls_bit64 k = tok_cur_kind(p);
    or (k == TOK_INT_LIT) { return expr_parse_int_lit(p); };

    /* 表达式位置的 @（守门员已放行三种形态之一）
       @(          → 谓词 P
       @名字(      → 函数契约
       @return空格 → 返回契约（表达式里不合法） */
    or (k == TOK_AT) {
        or (tok_peek_kind(p, 1) == TOK_LPAREN) { return contract_parse_at_cond(p); };
        ls_bit64 c2k = tok_peek_kind(p, 2);
        or (c2k == TOK_LPAREN) {
             return contract_func_parse_call(p);
            };
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "返回契约只能在 return 之后出现", 41,
                     "正确写法：return @(条件);", 32);
        return 0;
    };

    or (k == TOK_STRING_LIT) {
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        ls_bit64 sptr = tok_cur_str_ptr(p);
        ls_bit64 slen = tok_cur_str_len(p);
        tok_advance(p);
        ls_bit64 nid = ast_new(p, AST_STRING_LIT, line, col);
        ast_set_name(p, nid, sptr, slen);
        return nid;
    };

    or (k == TOK_FLOAT_LIT) {
        ls_bit64 line__2 = tok_cur_line(p);
        ls_bit64 col__2 = tok_cur_col(p);
        ls_bit64 sptr__2 = tok_cur_str_ptr(p);
        ls_bit64 slen__2 = tok_cur_str_len(p);
        tok_advance(p);
        ls_bit64 nid__2 = ast_new(p, AST_FLOAT_LIT, line__2, col__2);
        ast_set_name(p, nid__2, sptr__2, slen__2);
        return nid__2;
    };

    or (k == TOK_IDENT) {
        ls_bit64 id = expr_parse_ident(p);
        or (tok_cur_kind(p) == TOK_LPAREN) { return expr_parse_call(p, id); };
        /* ★ 2026-12-04（移植自举版 2830c4c）：标签调用 f:5,p:arr / f:(g:c)
           —— 对齐 C 版 parse_call_colon */
        or (tok_cur_kind(p) == TOK_COLON) { return expr_parse_call_colon(p, id); };
        return id;
    };
    or (k == TOK_LPAREN) {
        // ===== 显式强转 (T)expr —— 对齐 C 的 (int64_t)x =====
        ls_bit64 is_cast = 0;
        ls_bit64 cast_is_ptr = 0;
        or (tok_peek_kind(p, 1) == TOK_IDENT) {
            ls_bit64 ti = p.tok_pos + 1;
            ls_bit64 tptr = tok_get_str_ptr(p, ti);
            ls_bit64 tlen = tok_get_str_len(p, ti);
            or (type_is_builtin_name(tptr, tlen) == 1) {
                is_cast = 1;
                or (tok_peek_kind(p, 2) == TOK_STAR) { cast_is_ptr = 1; };
            };
        };

        or (is_cast == 1) {
            ls_bit64 cline = tok_cur_line(p);
            ls_bit64 ccol  = tok_cur_col(p);
            tok_advance(p);                     // (
            ls_bit64 ti2 = p.tok_pos;
            ls_bit64 tptr2 = tok_get_str_ptr(p, ti2);
            ls_bit64 tlen2 = tok_get_str_len(p, ti2);
            tok_advance(p);                     // IDENT
            or (cast_is_ptr == 1) { tok_advance(p); };   // *
            or (tok_cur_kind(p) != TOK_RPAREN) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "强转缺少 ')'", 16);
                return 0;
            };
            tok_advance(p);                     // )

            ls_bit64 nk = tok_cur_kind(p);
            ls_bit64 starts = 0;
            or (nk == TOK_IDENT || nk == TOK_INT_LIT || nk == TOK_FLOAT_LIT ||
                nk == TOK_STRING_LIT || nk == TOK_LPAREN || nk == TOK_MINUS ||
                nk == TOK_NOT || nk == TOK_TILDE || nk == TOK_PLUS) { starts = 1; };
            or (starts == 0) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "强转后缺少表达式", 24);
                return 0;
            };

            ls_bit64 operand = expr_parse_unary(p);
            or (operand == 0) { return 0; };
            ls_bit64 nid__3 = ast_new(p, AST_CAST, cline, ccol);
            ls_bit64 np[] = p.ast_name_ptr;
            ls_bit64 nl[] = p.ast_name_len;
            np[nid__3] = tptr2;
            nl[nid__3] = tlen2;
            ast_set_int(p, nid__3, cast_is_ptr);
            ast_set_child1(p, nid__3, operand);
            return nid__3;
        };

        tok_advance(p);
        ls_bit64 e = expr_parse(p);
        tok_expect(p, TOK_RPAREN, "expected ')'", 11);
        return e;
    };
    err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected expression语法错误", 31);
    return 0;
}
ls_bit64 expr_parse_shift(Parser *p);


ls_bit64 expr_parse_shift(Parser *p){
    ls_bit64 lhs = expr_parse_additive(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_SHL) { op = AST_OP_SHL; };
        or (k == TOK_SHR) { op = AST_OP_SHR; };
        or (op == 0) { loopStop; };
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 rhs = expr_parse_additive(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    }
    return lhs;
}
ls_bit64 expr_parse_unary(Parser *p);


ls_bit64 expr_parse_unary(Parser *p){
    ls_bit64 k = tok_cur_kind(p);

    /* 一元负号 -x */
    or (k == TOK_MINUS) {
        ls_bit64 line = tok_cur_line(p);
        ls_bit64 col = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 operand = expr_parse_unary(p);
        or (operand == 0) { return 0; };
        ls_bit64 nid = ast_new(p, AST_UNARY, line, col);
        ast_set_op(p, nid, AST_OP_NEG);
        ast_set_child1(p, nid, operand);
        return nid;
    };

    /* 逻辑非 !x */
    or (k == TOK_NOT) {
        ls_bit64 line__2 = tok_cur_line(p);
        ls_bit64 col__2 = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 operand__2 = expr_parse_unary(p);
        or (operand__2 == 0) { return 0; };
        ls_bit64 nid__2 = ast_new(p, AST_UNARY, line__2, col__2);
        ast_set_op(p, nid__2, AST_OP_LNOT);
        ast_set_child1(p, nid__2, operand__2);
        return nid__2;
    };

    /* 按位取反 ~x */
    or (k == TOK_TILDE) {
        ls_bit64 line__3 = tok_cur_line(p);
        ls_bit64 col__3 = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 operand__3 = expr_parse_unary(p);
        or (operand__3 == 0) { return 0; };
        ls_bit64 nid__3 = ast_new(p, AST_UNARY, line__3, col__3);
        ast_set_op(p, nid__3, AST_OP_NOT);
        ast_set_child1(p, nid__3, operand__3);
        return nid__3;
    };

    /* 解引用 *p：* 后必须紧贴变量名 */
    or (k == TOK_STAR) {
        ls_bit64 line__4 = tok_cur_line(p);
        ls_bit64 col__4 = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 operand__4 = expr_parse_unary(p);
        or (operand__4 == 0) { return 0; };
        ls_bit64 nid__4 = ast_new(p, AST_DEREF, line__4, col__4);
        ast_set_child1(p, nid__4, operand__4);
        return nid__4;
    };

    /* 取地址 &x */
    or (k == TOK_AMP) {
        ls_bit64 line__5 = tok_cur_line(p);
        ls_bit64 col__5 = tok_cur_col(p);
        tok_advance(p);
        ls_bit64 operand__5 = expr_parse_unary(p);
        or (operand__5 == 0) { return 0; };
        ls_bit64 nid__5 = ast_new(p, AST_ADDR, line__5, col__5);
        ast_set_child1(p, nid__5, operand__5);
        return nid__5;
    };

    return expr_parse_postfix(p);
}

// ============================================================
ls_bit64 expr_to_str_buf(Parser *p, ls_bit64 ast_id, ls_bit64 sb){
    or (ast_id == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, ast_id);

        or (kind == AST_INT_LIT) {
        ls_bit64 v = ast_get_int(p, ast_id);
        ls_mem *buf = ls_alloc(32);
        // ⚠️ 必须用有符号：ls_bit64 无符号，v < 0 恒 false
        ls_bit64_symbol neg = 0;
        ls_bit64_symbol sv = v;
        or (sv < 0) { neg = 1; sv = 0 - sv; };
        ls_bit64 nd = 0;
        or (sv == 0) {
            // 写 '0' 到 buf[0]
            ls_mem *tmp0 = ls_alloc(8);
            ls_bit64 *tp0[] = tmp0;
            tp0[0] = 48;
            ls_memcpy(buf, tmp0, 1);
            nd = 1;
        };
        loop (; sv > 0 ; ; ;) {
            ls_bit64 digit = (sv % 10) + 48;
            ls_mem *tmp = ls_alloc(8);
            ls_bit64 *tp[] = tmp;
            tp[0] = digit;
            ls_memcpy(buf + nd, tmp, 1);   // 逐字节写
            nd = nd + 1;
            sv = sv / 10;
        }
        or (neg == 1) { util_strbuf_append(sb, "-", 1); };
        ls_bit64 di = nd;
        loop (; di > 0 ; ; ;) {
            di = di - 1;
            util_strbuf_append(sb, buf + di, 1);   // 逐字节读
        }
        return 0;
    };

    or (kind == AST_IDENT) {
        ls_bit64 n_ptr = ast_get_name_ptr(p, ast_id);
        ls_bit64 n_len = ast_get_name_len(p, ast_id);
        util_strbuf_append(sb, n_ptr, n_len);
        return 0;
    }
    or (kind == AST_BINARY) {
        util_strbuf_append(sb, "(", 1);
        ls_bit64 lhs = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, lhs, sb);
        util_strbuf_append(sb, " ", 1);
        ls_bit64 op = ast_get_op(p, ast_id);
        ls_bit64 op_ptr = operator_name_ptr(op);
        ls_bit64 op_len = operator_name_len(op);
        util_strbuf_append(sb, op_ptr, op_len);
        util_strbuf_append(sb, " ", 1);
        ls_bit64 rhs = ast_get_child2(p, ast_id);
        expr_to_str_buf(p, rhs, sb);
        util_strbuf_append(sb, ")", 1);
        return 0;
    }
    or (kind == AST_UNARY) {
        util_strbuf_append(sb, "(", 1);
        ls_bit64 op__2 = ast_get_op(p, ast_id);
        ls_bit64 op_ptr__2 = operator_name_ptr(op__2);
        ls_bit64 op_len__2 = operator_name_len(op__2);
        util_strbuf_append(sb, op_ptr__2, op_len__2);
        ls_bit64 operand = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, operand, sb);
        util_strbuf_append(sb, ")", 1);
        return 0;
    }
    or (kind == AST_CALL) {
        ls_bit64 callee = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, callee, sb);
        util_strbuf_append(sb, "(", 1);
        ls_bit64 n = ast_child_count(p, ast_id);
        ls_bit64 ai = 0;
        loop (; ai < n ; ; ;) {
            or (ai > 0) { util_strbuf_append(sb, ", ", 2); };
            ls_bit64 arg = ast_child(p, ast_id, ai);
            expr_to_str_buf(p, arg, sb);
            ai = ai + 1;
        }
        util_strbuf_append(sb, ")", 1);
        return 0;
    }
    or (kind == AST_CALL_CONTRACT) {
        util_strbuf_append(sb, "@", 1);
        ls_bit64 cc_callee = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, cc_callee, sb);
        util_strbuf_append(sb, "(", 1);
        ls_bit64 cc_cond = ast_get_child2(p, ast_id);
        expr_to_str_buf(p, cc_cond, sb);
        util_strbuf_append(sb, ")", 1);
        return 0;
    }
    or (kind == AST_MEMBER_ACCESS) {
        ls_bit64 base = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, base, sb);
        util_strbuf_append(sb, ".", 1);
        ls_bit64 f_ptr = ast_get_name_ptr(p, ast_id);
        ls_bit64 f_len = ast_get_name_len(p, ast_id);
        util_strbuf_append(sb, f_ptr, f_len);
        return 0;
    }
    or (kind == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 arr = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, arr, sb);
        util_strbuf_append(sb, "[", 1);
        ls_bit64 idx = ast_get_child2(p, ast_id);
        expr_to_str_buf(p, idx, sb);
        util_strbuf_append(sb, "]", 1);
        return 0;
    }
    or (kind == AST_ADDR) {
        util_strbuf_append(sb, "&", 1);
        ls_bit64 operand__2 = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, operand__2, sb);
        return 0;
    }
    or (kind == AST_DEREF) {
        util_strbuf_append(sb, "*", 1);
        ls_bit64 operand__3 = ast_get_child1(p, ast_id);
        expr_to_str_buf(p, operand__3, sb);
        return 0;
    };

    util_strbuf_append(sb, "<expr>", 6);
    return 0;
}


/*
 * 区 12：运算
 * 边界：运算符名表、常量折叠、运算符 → IR 映射、符号性判定、谓词形态判定
 * 前缀：operator_，跨类：无（被 expr_/contract_ 调用）
 */


// 判定一个谓词操作数能否编译期求值：
//   1 = 整数字面量，或 const 变量（符号表带常量值）
//   0 = 其他（变量/函数调用/复合表达式 → 必须运行期守卫）
ls_bit64 operator_const_operand_ok(Sema *s, Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, node);
    or (k == AST_INT_LIT) { return 1; };
    or (k == AST_IDENT) {
        ls_bit64 np = ast_get_name_ptr(p, node);
        ls_bit64 nl = ast_get_name_len(p, node);
        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, np, nl);
        or (j < tab.n_syms) {
            ls_bit64 *shc[] = tab.sym_has_const;
            or (shc[j] == 1) { return 1; };
        };
    };
    return 0;
}

// ============================================================
// 常量折叠求值
// 返回 1 = 成功求值，*out_val 有值；0 = 无法求值（有变量）
// ============================================================
ls_bit64 operator_fold_const_expr(Sema *s, Parser *p, ls_bit64 id, EvalCtx *ctx, ls_bit64 *out_val){
    or (id == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, id);

    or (k == AST_INT_LIT) {
        ls_bit64 *ov = out_val;
        ov[0] = ast_get_int(p, id);
        return 1;
    };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = ast_get_name_ptr(p, id);
        ls_bit64 name_len = ast_get_name_len(p, id);
        EvalCtx *c = ctx;
        ls_bit64 *pnames = c.param_names;
        ls_bit64 *plens  = c.param_name_lens;
        ls_bit64 *pvals  = c.param_const_vals;
        ls_bit64 np = c.n_params;
        ls_bit64 i = 0;
        loop (; i < np ; ; ;) {
            or (plens[i] == name_len) {
                or (util_str_eq(pnames[i], name_len, name_ptr, name_len) == 1) {
                    ls_bit64 *ov__2 = out_val;
                    ov__2[0] = pvals[i];
                    return 1;
                };
            };
            i = i + 1;
        }
        return 0;
    };

    or (k == AST_UNARY) {
        ls_bit64 operand_id = ast_get_child1(p, id);
        ls_bit64 op = ast_get_op(p, id);
        ls_bit64 v = 0;
        or (operator_fold_const_expr(s, p, operand_id, ctx, &v) != 1) {
            return 0;
        };
        ls_bit64 *ov__3 = out_val;
        or (op == AST_OP_NEG)  { ov__3[0] = -v; return 1; };
        or (op == AST_OP_NOT) { ov__3[0] = ~v; return 1; };
        or (op == AST_OP_LNOT) {
            or (v == 0) { ov__3[0] = 1; };
            or (v != 0) { ov__3[0] = 0; };
            return 1;
        };
        return 0;
    };

    or (k == AST_BINARY) {
        ls_bit64 lhs_id = ast_get_child1(p, id);
        ls_bit64 rhs_id = ast_get_child2(p, id);
        ls_bit64 op__2 = ast_get_op(p, id);
        ls_bit64 l = 0;
        ls_bit64 r = 0;
        or (operator_fold_const_expr(s, p, lhs_id, ctx, &l) != 1) { return 0; };
        or (operator_fold_const_expr(s, p, rhs_id, ctx, &r) != 1) { return 0; };
        ls_bit64 *ov__4 = out_val;
        or (op__2 == AST_OP_ADD)  { ov__4[0] = l + r; return 1; };
        or (op__2 == AST_OP_SUB)  { ov__4[0] = l - r; return 1; };
        or (op__2 == AST_OP_MUL)  { ov__4[0] = l * r; return 1; };
        or (op__2 == AST_OP_DIV)  { or (r == 0) { return 0; }; ov__4[0] = l / r; return 1; };
        or (op__2 == AST_OP_MOD)  { or (r == 0) { return 0; }; ov__4[0] = l % r; return 1; };
        or (op__2 == AST_OP_AND)  { ov__4[0] = l & r; return 1; };
        or (op__2 == AST_OP_OR)  { ov__4[0] = l | r; return 1; };
        or (op__2 == AST_OP_XOR)  { ov__4[0] = l ^ r; return 1; };
        or (op__2 == AST_OP_SHL) { ov__4[0] = l << r; return 1; };
        or (op__2 == AST_OP_SHR) { ov__4[0] = l >> r; return 1; };
        or (op__2 == AST_OP_LAND) { or (l != 0 && r != 0) { ov__4[0] = 1; } or (l == 0 || r == 0) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_LOR) { or (l != 0 || r != 0) { ov__4[0] = 1; } or (l == 0 && r == 0) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_EQ) { or (l == r) { ov__4[0] = 1; } or (l != r) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_NE) { or (l != r) { ov__4[0] = 1; } or (l == r) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_LT) { or (l < r)  { ov__4[0] = 1; } or (l >= r) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_GT) { or (l > r)  { ov__4[0] = 1; } or (l <= r) { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_LE) { or (l <= r) { ov__4[0] = 1; } or (l > r)  { ov__4[0] = 0; }; return 1; };
        or (op__2 == AST_OP_GE) { or (l >= r) { ov__4[0] = 1; } or (l < r)  { ov__4[0] = 0; }; return 1; };
        return 0;
    };

    return 0;
}

// ============================================================
// expr_to_str_buf：AST 转文本（写进 StrBuf）
// ============================================================
// 编译期常量求值（与 C 版 sema.c 的 operator_fold_const_int 对齐）
//
// 模块级 const 的初值可以是常量表达式（0 - 1、1 << 8 ...），
// 不必是裸字面量。*out 写结果，返回 1 = 求值成功，0 = 求不出来。
// 支持：INT_LIT / 一元(- ~ !) / 二元(+ - * / % & | ^ << >> 比较 逻辑)
// ============================================================
ls_bit64 operator_fold_const_int(Parser *p, ls_bit64 ast_id, ls_bit64 *out){
    or (ast_id == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, ast_id);

    or (kind == AST_INT_LIT) {
        *out = ast_get_int(p, ast_id);
        return 1;
    };

    or (kind == AST_UNARY) {
        ls_bit64 ov = 0;
        ls_bit64 operand = ast_get_child1(p, ast_id);
        or (operator_fold_const_int(p, operand, &ov) == 0) { return 0; };
        ls_bit64 op = ast_get_op(p, ast_id);
        or (op == AST_OP_NEG)  { *out = 0 - ov; return 1; };
        or (op == AST_OP_NOT)  { *out = ~ov; return 1; };
        or (op == AST_OP_LNOT) {
            or (ov == 0) { *out = 1; return 1; };
            *out = 0;
            return 1;
        };
        return 0;
    };

    or (kind == AST_BINARY) {
        ls_bit64 a = 0;
        ls_bit64 b = 0;
        ls_bit64 lhs = ast_get_child1(p, ast_id);
        ls_bit64 rhs = ast_get_child2(p, ast_id);
        or (operator_fold_const_int(p, lhs, &a) == 0) { return 0; };
        or (operator_fold_const_int(p, rhs, &b) == 0) { return 0; };

        ls_bit64 op__2 = ast_get_op(p, ast_id);
        or (op__2 == AST_OP_ADD) { *out = a + b; return 1; }
        or (op__2 == AST_OP_SUB) { *out = a - b; return 1; }
        or (op__2 == AST_OP_MUL) { *out = a * b; return 1; }
        or (op__2 == AST_OP_DIV) {
            or (b == 0) { return 0; };
            *out = a / b;
            return 1;
        }
        or (op__2 == AST_OP_MOD) {
            or (b == 0) { return 0; };
            *out = a % b;
            return 1;
        }
        or (op__2 == AST_OP_AND) { *out = a & b; return 1; }
        or (op__2 == AST_OP_OR)  { *out = a | b; return 1; }
        or (op__2 == AST_OP_XOR) { *out = a ^ b; return 1; }
        or (op__2 == AST_OP_SHL) { *out = a << b; return 1; }
        or (op__2 == AST_OP_SHR) { *out = a >> b; return 1; }
        or (op__2 == AST_OP_EQ) {
            or (a == b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op__2 == AST_OP_NE) {
            or (a != b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op__2 == AST_OP_LT) {
            or (a < b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op__2 == AST_OP_GT) {
            or (a > b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op__2 == AST_OP_LE) {
            or (a <= b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op__2 == AST_OP_GE) {
            or (a >= b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        };
        return 0;
    };

    return 0;
}
ls_bit64 operator_fold_pred_literal(Sema *s, Parser *p, ls_bit64 cond, ls_bit64 *out_foldable, ls_bit64 *out_val);


// 编译期折叠谓词（两个字面量比较）
//   foldable=1 时 fold_val 为真值（0/1）
ls_bit64 operator_fold_pred_literal(Sema *s, Parser *p, ls_bit64 cond,
                           ls_bit64 *out_foldable, ls_bit64 *out_val){
    ls_bit64 *f = out_foldable;
    ls_bit64 *v = out_val;
    f[0] = 0;
    v[0] = 0;
    or (cond == 0) { return 0; };
    or (ast_get_kind(p, cond) != AST_BINARY) { return 0; };
    ls_bit64 op = ast_get_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = ast_get_child1(p, cond);
    ls_bit64 r = ast_get_child2(p, cond);
    or (l == 0 || ast_get_kind(p, l) != AST_INT_LIT) { return 0; };
    or (r == 0 || ast_get_kind(p, r) != AST_INT_LIT) { return 0; };
    ls_bit64 lv = ast_get_int(p, l);
    ls_bit64 rv = ast_get_int(p, r);
    ls_bit64 res = 0;
    or (op == AST_OP_EQ && lv == rv) { res = 1; };
    or (op == AST_OP_NE && lv != rv) { res = 1; };
    or (op == AST_OP_LT && lv < rv)  { res = 1; };
    or (op == AST_OP_GT && lv > rv)  { res = 1; };
    or (op == AST_OP_LE && lv <= rv) { res = 1; };
    or (op == AST_OP_GE && lv >= rv) { res = 1; };
    f[0] = 1;
    v[0] = res;
    return 0;
}

// 谓词形态 B 判定：cond 是否为「返回 ls_bool 且恰一实参」的函数调用
ls_bit64 operator_is_bool_pred_call(Sema *s, Parser *p, ls_bit64 cond){
    SymTab *tab = s.st;
    ls_bit64 pred_callee = ast_get_child1(p, cond);
    or (ast_get_kind(p, pred_callee) != AST_IDENT) { return 0; };
    ls_bit64 pn_ptr = ast_get_name_ptr(p, pred_callee);
    ls_bit64 pn_len = ast_get_name_len(p, pred_callee);
    ls_bit64 pj = symtab_lookup(tab, pn_ptr, pn_len);
    or (!(pj < tab.n_syms)) { return 0; };
    ls_bit64 *pk[] = tab.sym_kind;
    or (pk[pj] != SYM_FUNC) { return 0; };
    ls_bit64 *sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[pj];
    or (!(fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL)) { return 0; };
    ls_bit64 rt = ast_get_child3(p, fn_node);
    or (!(rt != 0 && ast_get_kind(p, rt) == AST_TYPE)) { return 0; };
    ls_bit64 rtn_ptr = ast_get_name_ptr(p, rt);
    ls_bit64 rtn_len = ast_get_name_len(p, rt);
    or (util_str_eq(rtn_ptr, rtn_len, "ls_bool", 7) != 1) { return 0; };
    ls_bit64 n_args = ast_child_count(p, cond);
    or (n_args != 1) {
        /* 多实参：返回 0 由调用方报形态错，这里不单独报 */
        return 0;
    };
    return 1;
}

// 谓词形态 A 判定：op 是否为比较运算符
ls_bit64 operator_is_cmp_op(ls_bit64 op){
    or (op == AST_OP_EQ) { return 1; };
    or (op == AST_OP_NE) { return 1; };
    or (op == AST_OP_LT) { return 1; };
    or (op == AST_OP_GT) { return 1; };
    or (op == AST_OP_LE) { return 1; };
    or (op == AST_OP_GE) { return 1; };
    return 0;
}

ls_bit64 operator_name_len(ls_bit64 op){
    or (op == 1)  { return 1; }
    or (op == 2)  { return 1; }
    or (op == 3)  { return 1; }
    or (op == 4)  { return 1; }
    or (op == 5)  { return 1; }
    or (op == 6)  { return 1; }
    or (op == 7)  { return 1; }
    or (op == 8)  { return 1; }
    or (op == 9)  { return 1; }
    or (op == 10) { return 1; }
    or (op == 11) { return 2; }
    or (op == 12) { return 2; }
    or (op == 13) { return 2; }
    or (op == 14) { return 2; }
    or (op == 15) { return 1; }
    or (op == 16) { return 2; }
    or (op == 17) { return 2; }
    or (op == 18) { return 1; }
    or (op == 19) { return 1; }
    or (op == 20) { return 2; }
    or (op == 21) { return 2; }
    or (op == 22) { return 1; }
    or (op == 23) { return 2; }
    or (op == 24) { return 2; }
    or (op == 25) { return 2; }
    or (op == 26) { return 2; }
    or (op == 27) { return 2; }
    or (1) { return 1; };
}
ls_bit64 operator_name_ptr(ls_bit64 op){
    or (op == 1)  { return "+"; }
    or (op == 2)  { return "-"; }
    or (op == 3)  { return "*"; }
    or (op == 4)  { return "/"; }
    or (op == 5)  { return "%"; }
    or (op == 6)  { return "-"; }  // NEG
    or (op == 7)  { return "&"; }
    or (op == 8)  { return "|"; }
    or (op == 9)  { return "^"; }
    or (op == 10) { return "~"; }
    or (op == 11) { return "<<"; }
    or (op == 12) { return ">>"; }
    or (op == 13) { return "&&"; }
    or (op == 14) { return "||"; }
    or (op == 15) { return "!"; }
    or (op == 16) { return "=="; }
    or (op == 17) { return "!="; }
    or (op == 18) { return "<"; }
    or (op == 19) { return ">"; }
    or (op == 20) { return "<="; }
    or (op == 21) { return ">="; }
    or (op == 22) { return "="; }
    or (op == 23) { return "+="; }
    or (op == 24) { return "-="; }
    or (op == 25) { return "*="; }
    or (op == 26) { return "/="; }
    or (op == 27) { return "%="; }
    or (1) { return "?"; };
}

ls_bit64 operator_pred_consts_only(Sema *s, Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, node);
    or (k == AST_INT_LIT) { return 1; };
    or (k == AST_IDENT) {
        or (operator_const_operand_ok(s, p, node) == 1) { return 1; };
        return 0;
    };
    or (k != AST_BINARY) { return 0; };
    ls_bit64 op = ast_get_op(p, node);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    or (operator_pred_consts_only(s, p, ast_get_child1(p, node)) == 0) { return 0; };
    or (operator_pred_consts_only(s, p, ast_get_child2(p, node)) == 0) { return 0; };
    return 1;
}



/*
 * 区 13：控制流
 * 边界：or 链/loop/if/return/loopStop/orNext 的解析/检查/构建、语句分发、赋值语句、块结构
 * 前缀：control_，跨类：control_assign_*（控制流+赋值）、control_or_chain_*（控制流+or 链）、control_switch_*（控制流+switch 态）
 */



ls_bit64 control_assign_build(IrBuilder *ib, ls_bit64 ast_id);


// 赋值：顶层分发（按 lhs 的 AST 形态分流）
ls_bit64 control_assign_build(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 lhs_kind = ast_get_kind(p, lhs_id);

    or (lhs_kind == AST_IDENT) { return control_assign_build_ident(ib, ast_id); };
    or (lhs_kind == AST_MEMBER_ACCESS) { return struct_expr_build_assign_member(ib, ast_id); };
    or (lhs_kind == AST_ARRAY_SUBSCRIPT) { return array_expr_build_assign(ib, ast_id); };
    or (lhs_kind == AST_DEREF) { return expr_build_assign_deref(ib, ast_id); };

    // 其他 lvalue 形式（至此所有已支持的赋值形态都已在上方分支处理完）
    or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
    return 0 - 1;
}
ls_bit64 control_assign_build_ident(IrBuilder *ib, ls_bit64 ast_id);


// 赋值：IDENT 分支（普通变量 / 模块级变量 / 复合赋值 / 窄类型截断）
ls_bit64 control_assign_build_ident(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };

    ls_bit64 name_ptr = ast_get_name_ptr(p, lhs_id);
    ls_bit64 name_len = ast_get_name_len(p, lhs_id);
    ls_bit64_symbol target = var_lookup(ib, name_ptr, name_len);

    // 模块级变量：GLOBAL 取地址 + STORE（复合赋值先 LOAD）
    or (target < 0) {
        SymTab *gst = ib.st;
        or (gst != 0) {
            ls_bit64 gj = symtab_lookup_global(gst, name_ptr, name_len);
            or (gj < gst.n_syms) {
                ls_bit64 *gk[] = gst.sym_kind;
                or (gk[gj] == SYM_VAR) {
                    ls_bit64 ga = ir_new_vreg(ib, ib.current_func);
                    ir_emit_global(ib, ib.current_func, ga, name_ptr, name_len);
                    or (op != AST_OP_ASSIGN) {
                        ls_bit64 irop2 = 0;
                        or (op == AST_OP_ADD_ASSIGN) { irop2 = IR_ADD; }
                        or (op == AST_OP_SUB_ASSIGN) { irop2 = IR_SUB; }
                        or (op == AST_OP_MUL_ASSIGN) { irop2 = IR_MUL; }
                        or (op == AST_OP_DIV_ASSIGN) { irop2 = IR_DIV; }
                        or (op == AST_OP_MOD_ASSIGN) { irop2 = IR_MOD; }
                        or (op == AST_OP_AND_ASSIGN) { irop2 = IR_AND; }
                        or (op == AST_OP_OR_ASSIGN)  { irop2 = IR_OR; }
                        or (op == AST_OP_XOR_ASSIGN) { irop2 = IR_XOR; }
                        or (op == AST_OP_SHL_ASSIGN) { irop2 = IR_SHL; }
                        or (op == AST_OP_SHR_ASSIGN) { irop2 = IR_SHR; };
                        ls_bit64 cur2 = ir_new_vreg(ib, ib.current_func);
                        ir_emit_load(ib, ib.current_func, cur2, ga);
                        ls_bit64 nv2 = ir_new_vreg(ib, ib.current_func);
                        ir_emit_binary(ib, ib.current_func, irop2, nv2, cur2, rhs);
                        ir_emit_store(ib, ib.current_func, ga, nv2);
                        return 0;
                    };
                    ir_emit_store(ib, ib.current_func, ga, rhs);
                    return 0;
                };
            };
        };
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1;
    };

    // 复合赋值
    or (op != AST_OP_ASSIGN) {
        ls_bit64 irop = 0;
        or (op == AST_OP_ADD_ASSIGN) { irop = IR_ADD; }
        or (op == AST_OP_SUB_ASSIGN) { irop = IR_SUB; }
        or (op == AST_OP_MUL_ASSIGN) { irop = IR_MUL; }
        or (op == AST_OP_DIV_ASSIGN) { irop = IR_DIV; }
        or (op == AST_OP_MOD_ASSIGN) { irop = IR_MOD; }
        or (op == AST_OP_AND_ASSIGN) { irop = IR_AND; }
        or (op == AST_OP_OR_ASSIGN)  { irop = IR_OR; }
        or (op == AST_OP_XOR_ASSIGN) { irop = IR_XOR; }
        or (op == AST_OP_SHL_ASSIGN) { irop = IR_SHL; }
        or (op == AST_OP_SHR_ASSIGN) { irop = IR_SHR; };
        ls_bit64 newv = ir_new_vreg(ib, ib.current_func);
        ir_emit_binary(ib, ib.current_func, irop, newv, target, rhs);
        ir_emit_mov(ib, ib.current_func, target, newv);
        return 0;
    };

    ls_bit64 target_is_float2 = ir_vreg_get_float(ib, ib.current_func, target);
    ls_bit64 rhs_is_float2 = ir_vreg_get_float(ib, ib.current_func, rhs);
    or (target_is_float2 == 0 && rhs_is_float2 == 1) {
        ir_emit_float_to_int(ib, ib.current_func, target, rhs);
        return 0;
    };
    ir_emit_mov(ib, ib.current_func, target, rhs);
    // ★ 窄类型赋值截断：`ls_bit8 t; t = 300;` → 44（对齐 C）
    or (target_is_float2 == 0) {
        ls_bit64 tw = ir_vreg_get_width(ib, ib.current_func, target);
        or (tw > 0 && tw < 8) {
            ls_bit64 tw_uns = 1;
            or (ir_vreg_get_unsigned(ib, ib.current_func, target) == 1) { tw_uns = 0; };
            ir_emit_trunc(ib, ib.current_func, target, target, tw, tw_uns);
        };
    };
    return 0;
}
ls_bit64 struct_expr_build_assign_member(IrBuilder *ib, ls_bit64 ast_id);


// 赋值：MEMBER 分支（p.x = rhs）
ls_bit64 struct_expr_build_assign_member(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };

    // p.x = rhs：先算 addr，再 STORE
    // 复用 struct_expr_build_member 的"地址计算"逻辑，但这里要地址不是值
    ls_bit64 base_id = ast_get_child1(p, lhs_id);
    or (base_id == 0 || ast_get_kind(p, base_id) != AST_IDENT) {
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1;
    };
    ls_bit64 base_name_ptr = ast_get_name_ptr(p, base_id);
    ls_bit64 base_name_len = ast_get_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx < 0) {
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1; 
    };


    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 struct_sym_raw = vss[vidx];
    or (struct_sym_raw == 0) {
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1; 
    };
    // 复用 struct_expr_build_member_addr（统一字段地址计算 + 跨模块 Parser）
    ls_bit64 addr_v = struct_expr_build_member_addr(ib, lhs_id);
    or (addr_v < 0) {
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1;
    };
    ls_bit64 smv = control_assign_build_value(ib, addr_v, rhs, op);
    ir_emit_store(ib, ib.current_func, addr_v, smv);
    return 0;
}
ls_bit64 array_expr_build_assign(IrBuilder *ib, ls_bit64 ast_id);


// 赋值：SUBSCRIPT 分支（arr[i] = rhs，含通用元素地址路径）
ls_bit64 array_expr_build_assign(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };

    // arr[i] = rhs：addr = base + i*8; STORE(addr, rhs)
    ls_bit64 arr_id = ast_get_child1(p, lhs_id);
    ls_bit64 idx_id = ast_get_child2(p, lhs_id);

    // 情况 D：p.field[i]/p.field[i][j]/arr[i][j] = rhs（通用元素地址）
    // Bug 规避：这段判定放在独立函数里算，避免与外层大函数的栈槽撞车
    or (array_assign_is_general(ib, arr_id) == 1) {
        ls_bit64 ea = array_expr_build_elem_addr(ib, lhs_id);
        or (ea < 0) {
            or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
            return 0 - 1;
        };
        ls_bit64 seg = control_assign_build_value(ib, ea, rhs, op);
        ir_emit_store(ib, ib.current_func, ea, seg);
        return 0;
    };

    // 模块级数组：基址 = GLOBAL(name)，元素地址 = base + idx*stride
    // Bug 规避：整段抽到独立函数，避免栈槽复用冲突
    or (array_assign_build_global(ib, arr_id, idx_id, rhs, op) == 1) {
        return 0;
    };
    or (array_assign_build_local(ib, arr_id, idx_id, rhs, op) == 1) {
        return 0;
    };
    or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
    return 0 - 1;
}
ls_bit64 expr_build_assign_deref(IrBuilder *ib, ls_bit64 ast_id);


// 赋值：DEREF 分支（*p = rhs）
ls_bit64 expr_build_assign_deref(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = ast_get_child1(p, ast_id);
    ls_bit64 rhs_id = ast_get_child2(p, ast_id);
    ls_bit64 op = ast_get_op(p, ast_id);

    ls_bit64 rhs = expr_build(ib, rhs_id);
    or (rhs == 0 - 1) { return 0 - 1; };

    // *p = rhs：ptr = expr_build(operand); STORE(ptr, rhs)
    ls_bit64 operand_id = ast_get_child1(p, lhs_id);
    ls_bit64 ptr_v = expr_build(ib, operand_id);
    or (ptr_v == 0 - 1) { return 0 - 1; };
    ls_bit64 sdv = control_assign_build_value(ib, ptr_v, rhs, op);
    ir_emit_store(ib, ib.current_func, ptr_v, sdv);
    return 0;
}
ls_bit64 control_assign_build_value(IrBuilder *ib, ls_bit64 addr_v, ls_bit64 rhs, ls_bit64 op);


// ★ 下标/成员/解引用复合赋值统一处理
//   问题：arr[i] += v 只做了 STORE，丢了原有值 → 变成覆盖。
//   修法：先把 addr 处的旧值 LOAD 出来，与 rhs 做 op 运算，再 store 结果。
//   返回：新值 vreg（op == AST_OP_ASSIGN 时直接返回 rhs）。
ls_bit64 control_assign_build_value(IrBuilder *ib, ls_bit64 addr_v,
                            ls_bit64 rhs, ls_bit64 op){
    or (op == AST_OP_ASSIGN) { return rhs; };
    ls_bit64 irop = 0;
    or (op == AST_OP_ADD_ASSIGN) { irop = IR_ADD; }
    or (op == AST_OP_SUB_ASSIGN) { irop = IR_SUB; }
    or (op == AST_OP_MUL_ASSIGN) { irop = IR_MUL; }
    or (op == AST_OP_DIV_ASSIGN) { irop = IR_DIV; }
    or (op == AST_OP_MOD_ASSIGN) { irop = IR_MOD; }
    or (op == AST_OP_AND_ASSIGN) { irop = IR_AND; }
    or (op == AST_OP_OR_ASSIGN)  { irop = IR_OR; }
    or (op == AST_OP_XOR_ASSIGN) { irop = IR_XOR; }
    or (op == AST_OP_SHL_ASSIGN) { irop = IR_SHL; }
    or (op == AST_OP_SHR_ASSIGN) { irop = IR_SHR; };
    or (irop == 0) { return rhs; };
    ls_bit64 cur = ir_new_vreg(ib, ib.current_func);
    ir_emit_load(ib, ib.current_func, cur, addr_v);
    ls_bit64 nv = ir_new_vreg(ib, ib.current_func);
    ir_emit_binary(ib, ib.current_func, irop, nv, cur, rhs);
    return nv;
}

// ============================================================
// check_assign
// ============================================================
ls_bit64 control_assign_check(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 lhs_id = ast_get_child1(p, id);
    ls_bit64 rhs_id = ast_get_child2(p, id);
    ls_bit64 op = ast_get_op(p, id);

    // a[i] = ...：无名语言铁律，const 数组元素不可改
    or (ast_get_kind(p, lhs_id) == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 abase = ast_get_child1(p, lhs_id);
        or (abase != 0 && ast_get_kind(p, abase) == AST_IDENT) {
            ls_bit64 cn_ptr = ast_get_name_ptr(p, abase);
            ls_bit64 cn_len = ast_get_name_len(p, abase);
            SymTab *ctab = s.st;
            ls_bit64 cj = symtab_lookup(ctab, cn_ptr, cn_len);
            or (cj < ctab.n_syms) {
                ls_bit64 ck[] = ctab.sym_kind;
                or (ck[cj] == SYM_CONST) {
                    ErrMsg *m2 = err_make_msg(p, "不能修改 const '", 20,
                                              cn_ptr, cn_len,
                                              "'（const 数组的元素不可改）", 37);
                    err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                                   m2.ptr, m2.len);
                };
            };
        };
    };

    or (ast_get_kind(p, lhs_id) == AST_IDENT) {
        ls_bit64 name_ptr = ast_get_name_ptr(p, lhs_id);
        ls_bit64 name_len = ast_get_name_len(p, lhs_id);
        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        or (j < tab.n_syms) {
            ls_bit64 sk[] = tab.sym_kind;

            // const
            or (sk[j] == SYM_CONST) {
                ErrMsg *msg = err_make_msg(p, "不能修改 const '",
                                           ls_strlen("不能修改 const '"),
                                           name_ptr, name_len,
                                           "'（const 声明的变量、数组、指针一律不可改）",
                                           ls_strlen("'（const 声明的变量、数组、指针一律不可改）"));
                err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                               msg.ptr, msg.len);
            };

            // 参数写保护
            or (sk[j] == SYM_PARAM) {
                ls_bit64 stn[] = tab.sym_type_node;
                ls_bit64 tnode = stn[j];
                ls_bit64 is_ptr = 0;
                ls_bit64 is_struct = 0;
                or (tnode != 0 && ast_get_kind(p, tnode) == AST_TYPE) {
                    ls_bit64 flags = ast_get_flags(p, tnode);
                    or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };   /* bit 0-3 = ptr_depth */
                    TypeStr *ts = type_from_ast(p, tab, tnode);
                    is_struct = ts.is_struct;
                };
                or (is_ptr == 0 && is_struct == 0) {
                    // cannot assign to parameter 'x' (only pointer or struct parameters are mutable)
                    ls_bit64 pre_len = 28;
                    ls_bit64 suf_len = 49;
                    ls_bit64 total = pre_len + name_len + suf_len;
                    ls_mem *buf = ls_alloc(total + 1);
                    ls_bit64 bp = buf;
                    ls_memcpy(bp, "cannot assign to parameter '", pre_len);
                    ls_memcpy(bp + pre_len, name_ptr, name_len);
                    ls_memcpy(bp + pre_len + name_len,
                              "' (only pointer or struct parameters are mutable)", suf_len);
                    err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                                   bp, total);
                };
            };
        };
    };

    // 纯 = 赋值
    //   ⚠️ 与 C 版对齐：C 侧 sema.c 对赋值**不做**类型检查。
    //   仍然调用 expr_check，保证左右两侧表达式本身被检查。
    or (op == AST_OP_ASSIGN) {
        expr_check(s, p, lhs_id);
        expr_check(s, p, rhs_id);
    };

    return 0;
}
ls_bit64 control_body_has_return(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, node);
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, node);
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; ; ;) {
            or (hit == 0 && control_body_has_return(p, ast_child(p, node, i)) == 1) { hit = 1; };
            i = i + 1;
        }
        or (hit == 1) { return 1; };
        return 0;
    };
    or (kind == AST_IF) {
        or (control_body_has_return(p, ast_get_child1(p, node)) == 1) { return 1; };
        or (control_body_has_return(p, ast_get_child2(p, node)) == 1) { return 1; };
        or (control_body_has_return(p, ast_get_child3(p, node)) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_FOR) {
        ls_bit64 n__2 = ast_child_count(p, node);
        ls_bit64 i__2 = 0;
        ls_bit64 hit__2 = 0;
        loop (; i__2 < n__2 ; ; ;) {
            or (hit__2 == 0 && control_body_has_return(p, ast_child(p, node, i__2)) == 1) { hit__2 = 1; };
            i__2 = i__2 + 1;
        }
        or (hit__2 == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n__3 = ast_child_count(p, node);
        ls_bit64 i__3 = 0;
        ls_bit64 hit__3 = 0;
        loop (; i__3 < n__3 ; ; ;) {
            or (hit__3 == 0 && control_body_has_return(p, ast_child(p, node, i__3)) == 1) { hit__3 = 1; };
            i__3 = i__3 + 1;
        }
        or (hit__3 == 1) { return 1; };
        return 0;
    };
    // OR_BRANCH：child1 = cond，child2 = body。C 侧只扫 body，这里同样只看 body。
    or (kind == AST_OR_BRANCH) {
        return control_body_has_return(p, ast_get_child2(p, node));
    };
    return 0;
}

// ★ 2026-12-04（与 C 侧 sema.c / 自举版 main.ls 对齐）：
//   缺兜底 return 的判定必须用「所有路径都离开」(stmt_always_exits)，
//   而不是「存在任一 return」(control_body_has_return)，否则 or 链局部 return
//   会被误判成已兜底。三个函数逐行对齐 C 侧。
ls_bit64 stmt_always_exits(Parser *p, ls_bit64 n);
ls_bit64 body_has_stop_or(Parser *p, ls_bit64 n){
    or (n == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, n);
    or (kind == AST_STOP_OR) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n2 = ast_child_count(p, n);
        ls_bit64 bi = 0;
        loop (; bi < n2 ; ; ;) {
            or (body_has_stop_or(p, ast_child(p, n, bi)) == 1) { return 1; };
            bi = bi + 1;
        }
        return 0;
    };
    or (kind == AST_IF) {
        or (body_has_stop_or(p, ast_get_child1(p, n)) == 1) { return 1; };
        or (body_has_stop_or(p, ast_get_child2(p, n)) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n3 = ast_child_count(p, n);
        ls_bit64 ci = 0;
        loop (; ci < n3 ; ; ;) {
            ls_bit64 br = ast_child(p, n, ci);
            or (br != 0) {
                or (body_has_stop_or(p, ast_get_child2(p, br)) == 1) { return 1; };
            };
            ci = ci + 1;
        }
        return 0;
    };
    return 0;
}

ls_bit64 expr_truthy_const(Parser *p, ls_bit64 n){
    or (n == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, n);
    or (k == AST_INT_LIT) {
        or (ast_get_int(p, n) != 0) { return 1; };
        return 0;
    };
    or (k == AST_IDENT) {
        ls_bit64 np = ast_get_name_ptr(p, n);
        ls_bit64 nl = ast_get_name_len(p, n);
        or (np != 0 && util_str_eq(np, nl, "ls_true", 7) == 1) { return 1; };
        return 0;
    };
    return 0;
}

ls_bit64 stmt_always_exits(Parser *p, ls_bit64 n){
    or (n == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, n);
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_EXPR_STMT) {
        return stmt_always_exits(p, ast_get_child1(p, n));
    };
    or (kind == AST_BLOCK) {
        ls_bit64 cnt = ast_child_count(p, n);
        or (cnt <= 0) { return 0; };
        ls_bit64 i = 0;
        loop (; i < cnt ; ; ;) {
            or (stmt_always_exits(p, ast_child(p, n, i)) == 1) { return 1; };
            i = i + 1;
        }
        return 0;
    };
    or (kind == AST_IF) {
        ls_bit64 thn = ast_get_child1(p, n);
        ls_bit64 els = ast_get_child2(p, n);
        or (els == 0) { return 0; };
        or (stmt_always_exits(p, thn) == 1 && stmt_always_exits(p, els) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 nb = ast_child_count(p, n);
        ls_bit64 j = 0;
        loop (; j < nb ; ; ;) {
            ls_bit64 b = ast_child(p, n, j);
            or (b != 0) {
                or (ast_get_kind(p, b) == AST_OR_BRANCH) {
                    ls_bit64 bb = ast_get_child2(p, b);
                    or (bb != 0) {
                        or (body_has_stop_or(p, bb) == 1) { return 0; };
                    };
                };
            };
            j = j + 1;
        }
        j = 0;
        loop (; j < nb ; ; ;) {
            ls_bit64 br = ast_child(p, n, j);
            or (br != 0) {
                or (ast_get_kind(p, br) == AST_OR_BRANCH) {
                    ls_bit64 cnd = ast_get_child1(p, br);
                    ls_bit64 bdy = ast_get_child2(p, br);
                    or (expr_truthy_const(p, cnd) == 1 && stmt_always_exits(p, bdy) == 1) {
                        return 1;
                    };
                };
            };
            j = j + 1;
        }
        return 0;
    };
    return 0;
}

ls_bit64 find_fallthrough_stmt(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, node);
    or (kind == AST_BLOCK) {
        ls_bit64 fn = ast_child_count(p, node);
        or (fn <= 0) { return 0; };
        ls_bit64 fi = 0;
        loop (; fi < fn ; ; ;) {
            or (stmt_always_exits(p, ast_child(p, node, fi)) == 1) { return 0; };
            fi = fi + 1;
        }
        ls_bit64 last = ast_child(p, node, fn - 1);
        ls_bit64 inner = find_fallthrough_stmt(p, last);
        or (inner != 0) { return inner; };
        return last;
    };
    or (kind == AST_IF) { return node; };
    or (kind == AST_OR_CHAIN) { return node; };
    return node;
}
ls_bit64 control_build_block(IrBuilder *ib, ls_bit64 ast_id);


// 块
ls_bit64 control_build_block(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    symtab_var_scope_push(ib);
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 st = ast_child(p, ast_id, i);
        control_build_stmt(ib, st);
        i = i + 1;
    }
    // ⚠️ 这里**故意不** symtab_var_scope_pop：control_build_loop / func_build 走
    // 自管理的作用域，已有各自 pop；control_build_block 的 push 会随所在函数结束一起失效。
    return 0;
}
ls_bit64 control_build_if(IrBuilder *ib, ls_bit64 ast_id);


// if / else
ls_bit64 control_build_if(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 cond_id = ast_get_child1(p, ast_id);
    ls_bit64 then_id = ast_get_child2(p, ast_id);
    ls_bit64 else_id = ast_get_child3(p, ast_id);

    ls_bit64_symbol cond = expr_build(ib, cond_id);
    or (cond < 0) { return 0 - 1; };

    ls_bit64 l_else = ir_new_label(ib, ib.current_func);
    ls_bit64 l_end  = ir_new_label(ib, ib.current_func);

    ir_emit_jump_if_not(ib, ib.current_func, cond, l_else);
    or (then_id != 0) { control_build_stmt(ib, then_id); };
    ir_emit_jump(ib, ib.current_func, l_end);
    ir_emit_label(ib, ib.current_func, l_else);
    or (else_id != 0) { control_build_stmt(ib, else_id); };
    ir_emit_label(ib, ib.current_func, l_end);
    return 0;
}
ls_bit64 control_build_loop(IrBuilder *ib, ls_bit64 ast_id);


// for
ls_bit64 control_build_loop(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 init_id = ast_get_child1(p, ast_id);
    ls_bit64 cond_id = ast_get_child2(p, ast_id);
    ls_bit64 step_id = ast_get_child3(p, ast_id);
    ls_bit64 body_id = ast_get_child4(p, ast_id);

    symtab_var_scope_push(ib);
    or (init_id != 0) { control_build_stmt(ib, init_id); };

    ls_bit64 l_cond = ir_new_label(ib, ib.current_func);
    ls_bit64 l_body = ir_new_label(ib, ib.current_func);
    ls_bit64 l_end  = ir_new_label(ib, ib.current_func);

    // ============================================================
    // classify_for_extra（照 C 版 ir_builder.c）
    //   返回值：
    //     0 = 常量假（先判断后执行）
    //     1 = 常量真（先执行后判断，do-while）
    //     2 = 变量（不支持）
    //     3 = 无 extra（先判断后执行）
    // ============================================================
    ls_bit64 extra_id = ast_get_int(p, ast_id);   // ← 从 ast_int 拿
    ls_bit64 extra_kind = 3;                       // 默认 = 无 extra
    or (extra_id != 0) {
        ls_bit64 ek = ast_get_kind(p, extra_id);
        or (ek == AST_INT_LIT) {
            ls_bit64 ev = ast_get_int(p, extra_id);
            or (ev != 0) { extra_kind = 1; };   // 常量真
            or (ev == 0) { extra_kind = 0; };   // 常量假
        };
        or (ek == AST_IDENT) {
            ls_bit64 en_ptr = ast_get_name_ptr(p, extra_id);
            ls_bit64 en_len = ast_get_name_len(p, extra_id);
            or (util_str_eq(en_ptr, en_len, "LS_TRUE", 7) == 1)    { extra_kind = 1; };
            or (util_str_eq(en_ptr, en_len, "LS_FALSE", 8) == 1)   { extra_kind = 0; };
            or (util_str_eq(en_ptr, en_len, "LS_UNKNOWN", 10) == 1) { extra_kind = 1; };
        };
    };

    // extra_kind == TOK_IDENT：变量，暂不支持
    or (extra_kind == TOK_IDENT) {
        ib.status = 1;
        return 0 - 1;
    };

    // 保存 loop_end_label 供 loopStop 使用
    ls_bit64 saved_loop_end = ib.loop_end_label;
    ib.loop_end_label = l_end;

    // extra_kind == 0 或 3：先判断后执行
    // extra_kind == 1：先执行后判断（do-while，不生成前置 JUMP）
    or (extra_kind != 1) {
        ir_emit_jump(ib, ib.current_func, l_cond);
    };

    // body
    ir_emit_label(ib, ib.current_func, l_body);
    or (body_id != 0) {
        symtab_var_scope_push(ib);
        control_build_stmt(ib, body_id);
        symtab_var_scope_pop(ib);
    };

    // step
    or (step_id != 0) { control_build_stmt(ib, step_id); };

    // cond
    ir_emit_label(ib, ib.current_func, l_cond);
    or (cond_id != 0) {
        ls_bit64_symbol cond = expr_build(ib, cond_id);
        or (cond >= 0) {
            ir_emit_jump_if(ib, ib.current_func, cond, l_body);
        };
    };
    or (cond_id == 0) {
        ir_emit_jump(ib, ib.current_func, l_body);
    };

    ir_emit_label(ib, ib.current_func, l_end);

    ib.loop_end_label = saved_loop_end;
    symtab_var_scope_pop(ib);
    return 0;
}
ls_bit64 control_build_or_chain(IrBuilder *ib, ls_bit64 ast_id);


// or 链
ls_bit64 control_build_or_chain(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    // 可分派的链走 switch 态
    or (ast_get_flags(p, ast_id) >= AST_FLAG_OR_SWITCH) {
        return control_build_or_chain_switch(ib, ast_id);
    };

    ls_bit64 l_end = ir_new_label(ib, ib.current_func);

    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 branch = ast_child(p, ast_id, i);
        ls_bit64 cond_id = ast_get_child1(p, branch);
        ls_bit64 body_id = ast_get_child2(p, branch);

        ls_bit64_symbol cond = expr_build(ib, cond_id);
        or (cond >= 0) {
            ls_bit64 l_next = ir_new_label(ib, ib.current_func);
            ls_bit64 saved_this_next = ib.or_chain_next_label;
            ib.or_chain_next_label = l_next;

            ir_emit_jump_if_not(ib, ib.current_func, cond, l_next);
            or (body_id != 0) { control_build_stmt(ib, body_id); };
            ir_emit_jump(ib, ib.current_func, l_end);
            ir_emit_label(ib, ib.current_func, l_next);

            ib.or_chain_next_label = saved_this_next;
        };
        i = i + 1;
    }
    ir_emit_label(ib, ib.current_func, l_end);

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}
ls_bit64 control_build_or_chain_switch(IrBuilder *ib, ls_bit64 ast_id);


// ============================================================
// or 链 → switch 态（与 C 版 control_build_or_chain_switch 逐项对齐）
//
//   SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
//   LABEL arm0 ; body0 ; JUMP end
//   LABEL arm1 ; body1 ; JUMP end
//   LABEL rest          ← 没命中任何臂
//   LABEL end
//
// 「所有臂常量都相同」时只发射第 0 臂（分派永远只选中它）。
// ============================================================
ls_bit64 control_build_or_chain_switch(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 l_end = ir_new_label(ib, ib.current_func);

    ls_bit64 n = ast_child_count(p, ast_id);

    // 全部臂常量相同 → 分派只会选中第 0 臂
    ls_bit64 all_same = 1;
    ls_bit64 b0 = ast_child(p, ast_id, 0);
    ls_bit64 c0 = ast_get_child2(p, ast_get_child1(p, b0));
    ls_bit64 k0 = ast_get_int(p, c0);
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        ls_bit64 bi = ast_child(p, ast_id, i);
        ls_bit64 ki = ast_get_int(p, ast_get_child2(p, ast_get_child1(p, bi)));
        or (ki != k0) { all_same = 0; i = n; };
        or (ki == k0) { i = i + 1; };
    }
    or (all_same == 1) { n = 1; };

    // 1. 被分派的值
    ls_bit64 cond0 = ast_get_child1(p, b0);
    ls_bit64 sel_id = ast_get_child1(p, cond0);
    ls_bit64 sel = expr_build(ib, sel_id);
    or (sel < 0) { return 0; };

    // 2. 每个臂的 body 入口标签
    ls_bit64 body_labels[64];
    i = 0;
    loop (; i < n ; ; ;) {
        body_labels[i] = ir_new_label(ib, ib.current_func);
        i = i + 1;
    }
    ls_bit64 l_rest = ir_new_label(ib, ib.current_func);

    // 3. 分派头
    ls_bit64 sw_idx = ir_emit(ib, ib.current_func, IR_SWITCH);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[sw_idx] = sel;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bi__2 = ast_child(p, ast_id, i);
        ls_bit64 ki__2 = ast_get_int(p, ast_get_child2(p, ast_get_child1(p, bi__2)));
        ls_bit64 case_idx = ir_emit(ib, ib.current_func, IR_CASE);
        ls_bit64 *imm_arr[] = is.imm;
        ls_bit64 *lp_arr[] = is.label_ptr;
        ls_bit64 *ll_arr[] = is.label_len;
        imm_arr[case_idx] = body_labels[i];
        ls_mem *buf = ls_alloc(32);
        ls_bit64 *bp[] = buf;
        ls_bit64 len = control_switch_int_to_dec(bp, 32, ki__2);
        lp_arr[case_idx] = buf;
        ll_arr[case_idx] = len;
        i = i + 1;
    }

    ls_bit64 def_idx = ir_emit(ib, ib.current_func, IR_DEFAULT);
    ls_bit64 *imm_arr2[] = is.imm;
    imm_arr2[def_idx] = l_rest;
    ir_emit(ib, ib.current_func, IR_END_SWITCH);

    // 4. 各臂 body
    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bi__3 = ast_child(p, ast_id, i);
        ls_bit64 body_id = ast_get_child2(p, bi__3);
        ir_emit_label(ib, ib.current_func, body_labels[i]);
        or (body_id != 0) { control_build_stmt(ib, body_id); };
        ir_emit_jump(ib, ib.current_func, l_end);
        i = i + 1;
    }

    // 5. 默认落点 + 结束
    ir_emit_label(ib, ib.current_func, l_rest);
    ir_emit_label(ib, ib.current_func, l_end);

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}
ls_bit64 control_build_return(IrBuilder *ib, ls_bit64 ast_id);


// 返回
ls_bit64 control_build_return(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 expr_id = ast_get_child1(p, ast_id);
    ls_bit64_symbol src = 0 - 1;

    // ★ 穿透：return @funA(x) 就直接「真调用 funA(x)」，返回值即 funA 的返回。
    //   contract_func_build_call 已发 PARAM + CALL 并返回 dst vreg，无需额外处理。
    //   防递归靠扫描器本身不递归（只登记名字），调用展开只发生一次。
    //
    // ★ 自动补齐：return f(a)（普通调用，全无表达式）→ 编译器自动当 @f(a) 处理
    //   条件：f 是穿透目标 && 所有实参无表达式 && 不是 @ 形式
    or (expr_id != 0) {
        ls_bit64 auto_ok = 0;
        or (ast_get_kind(p, expr_id) == AST_CALL) {
            or (func_call_args_plain(p, expr_id) == 1) {
                ls_bit64 ac = ast_get_child1(p, expr_id);
                or (ac != 0 && ast_get_kind(p, ac) == AST_IDENT) {
                    ls_bit64 anp = ast_get_name_ptr(p, ac);
                    ls_bit64 anl = ast_get_name_len(p, ac);
                    or (func_traversal_has(anp, anl) == 1) {
                        auto_ok = 1;
                    };
                };
            };
        };

        or (auto_ok == 1) {
            // 自动补齐：把 return f(a,b) 当协议调用发射（打印 + PARAM + CALL）
            src = func_expr_build_auto_protocol_call(ib, expr_id);
        };
        or (auto_ok == 0) {
            src = expr_build(ib, expr_id);
        };
    };
    /* ENSURE 检查（每个 return 各生成一次，不合并） */
    or (1) {
        s41_return_ensure(ib, ib.current_func_node, src);
    };
    ir_emit_ret(ib, ib.current_func, src);
    return 0;
}
ls_bit64 control_build_stmt(IrBuilder *ib, ls_bit64 ast_id);

// 语句分发
ls_bit64 control_build_stmt(IrBuilder *ib, ls_bit64 ast_id){
    or (ast_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 kind = ast_get_kind(p, ast_id);

    or (kind == AST_BLOCK)     { return control_build_block(ib, ast_id); }
    or (kind == AST_VAR_DECL)  { return var_array_struct_build_decl(ib, ast_id); }
    or (kind == AST_ASSIGN)    { return control_assign_build(ib, ast_id); }
    or (kind == AST_RETURN)    {return control_build_return(ib, ast_id);}
    or (kind == AST_RETURN_CONTRACT) { return contract_build_return(ib, ast_id); }
    or (kind == AST_IF)        { return control_build_if(ib, ast_id); }
    or (kind == AST_FOR)       { return control_build_loop(ib, ast_id); }
    or (kind == AST_OR_CHAIN)  { return control_build_or_chain(ib, ast_id); }
    or (kind == AST_EXPR_STMT) {
        ls_bit64 e = ast_get_child1(p, ast_id);
        or (e != 0 && ast_get_kind(p, e) == AST_ASSIGN) {
            return control_assign_build(ib, e);
        };
        or (e != 0 && ast_get_kind(p, e) == AST_CALL_CONTRACT) {
            return contract_func_build_call(ib, e);
        };
        expr_build(ib, e);
        return 0;
    }
    or (kind == AST_BREAK) {
        or (ib.loop_end_label >= 0 && ib.loop_end_label < 65535) {
            ir_emit_jump(ib, ib.current_func, ib.loop_end_label);
        };
        return 0;
    }
    or (kind == AST_STOP_OR) {
        or (ib.or_chain_next_label >= 0 && ib.or_chain_next_label < 65535) {
            ir_emit_jump(ib, ib.current_func, ib.or_chain_next_label);
        };
        return 0;
    };
    // 兜底：对齐 C 版 ir_builder.c 的 default: expr_build(...)
    // 语句级 @f(...) 直接返回 AST_CALL_CONTRACT（不包 EXPR_STMT），
    // kind=34 落到这里，必须走 expr_build 才能生成 PARAM + CALL。
    expr_build(ib, ast_id);
    return 0;
}

ls_bit64 control_check_block(Sema *s, Parser *p, ls_bit64 blk,TypeStr *fn_ret_ts){
    // 进块 scope（depth=2+）
    symtab_push_scope(s.st);

    ls_bit64 n = ast_child_count(p, blk);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 stmt = ast_child(p, blk, i);
        ls_bit64 ks = ast_get_kind(p, stmt);
        or (ks == AST_VAR_DECL) {
            var_array_struct_check_decl_local(s, p, stmt);
        };
        or (ks == AST_IF) {
            control_check_if_body(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_FOR) {
            control_check_for_body(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_BLOCK) {
            control_check_block(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_CALL_CONTRACT) {
            expr_check(s, p, stmt);
        };
        or (ks == AST_RETURN_CONTRACT) {
            contract_check_return(s, p, stmt, fn_ret_ts);
        };
        or (ks == AST_EXPR_STMT) {
            ls_bit64 e = ast_get_child1(p, stmt);
            or (ast_get_kind(p, e) == AST_ASSIGN) {
                control_assign_check(s, p, e);
            } or (1) {
                expr_check(s, p, e);
            };
        };
        or (ks == AST_RETURN) {
            control_check_return(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_ASSIGN) {
            control_assign_check(s, p, stmt);
        };
        or (ks == AST_OR_CHAIN) {
            s.in_or_chain = s.in_or_chain + 1;
            ls_bit64 n_or = ast_child_count(p, stmt);
            ls_bit64 jo = 0;
            loop (; jo < n_or ; ; ;) {
                ls_bit64 branch = ast_child(p, stmt, jo);
                ls_bit64 body2 = ast_get_child2(p, branch);

                // ===== 检查：同一个 or 块内不能同时有 orNext + loopStop / return =====
                or (body2 != 0) {
                    ls_bit64 nb = ast_child_count(p, body2);
                    ls_bit64 has_stop_or = 0;
                    ls_bit64 has_break   = 0;
                    ls_bit64 has_return  = 0;
                    ls_bit64 jb = 0;
                    loop (; jb < nb ; ; ;) {
                        ls_bit64 st2 = ast_child(p, body2, jb);
                        ls_bit64 k2 = ast_get_kind(p, st2);
                        or (k2 == AST_STOP_OR) { has_stop_or = 1; };
                        or (k2 == AST_BREAK)   { has_break   = 1; };
                        or (k2 == AST_RETURN)  { has_return  = 1; };
                        jb = jb + 1;
                    }
                    or (has_stop_or == 1 && has_break == 1) {
                        ls_bit64 msg_len = ls_strlen("orNext 和 loopStop 不能同时出现在同一个 or 块中");
                        err_sema_add(s, ast_get_line(p, branch), ast_get_col(p, branch),
                                    "orNext 和 loopStop 不能同时出现在同一个 or 块中", msg_len);
                    };
                    or (has_stop_or == 1 && has_return == 1) {
                        ls_bit64 msg_len__2 = ls_strlen("orNext 和 return 不能同时出现在同一个 or 块中");
                        err_sema_add(s, ast_get_line(p, branch), ast_get_col(p, branch),
                                    "orNext 和 return 不能同时出现在同一个 or 块中", msg_len__2);
                    };
                };

                or (body2 != 0) { control_check_block(s, p, body2,fn_ret_ts); };
                jo = jo + 1;
            }
            s.in_or_chain = s.in_or_chain - 1;
        };
        or (ks == AST_STOP_OR) {
            or (s.in_or_chain == 0) {
                err_sema_add(s, ast_get_line(p, stmt), ast_get_col(p, stmt),
                               "orNext outside or chain", 23);
            };
        };

        i = i + 1;
    }

    symtab_pop_scope(s.st);
    return 0;
}

ls_bit64 control_check_for_body(Sema *s, Parser *p, ls_bit64 stmt,TypeStr *fn_ret_ts){
    symtab_push_scope(s.st);

    ls_bit64 init = ast_get_child1(p, stmt);
    or (init != 0) {
        or (ast_get_kind(p, init) == AST_VAR_DECL) {
            var_array_struct_check_decl_local(s, p, init);
        };
    };

    ls_bit64 body = ast_get_child4(p, stmt);
    or (body != 0) { control_check_block(s, p, body,fn_ret_ts); };

    symtab_pop_scope(s.st);
    return 0;
}


ls_bit64 control_check_if_body(Sema *s, Parser *p, ls_bit64 stmt,TypeStr *fn_ret_ts){
    ls_bit64 then_blk = ast_get_child2(p, stmt);
    or (then_blk != 0) { control_check_block(s, p, then_blk,fn_ret_ts); };
    ls_bit64 else_blk = ast_get_child3(p, stmt);
    or (else_blk != 0) { control_check_block(s, p, else_blk,fn_ret_ts); };
    return 0;
}


/* v2.0 方案 A：单模块全量检查（声明 + 函数体）
 *   注意：多模块编译时必须先对所有依赖模块调 control_check_module_decls，
 *   再统一调 control_check_module_bodies —— 否则主模块引用依赖的函数会报未定义。 */
ls_bit64 control_check_module(Sema *s, Parser *p, ls_bit64 ast_id){
    control_check_module_decls(s, p, ast_id);
    control_check_module_bodies(s, p, ast_id);
    return 0;
}

/* 只查函数体（符号表已由 control_check_module_decls 建好，不再 push/pop） */
ls_bit64 control_check_module_bodies(Sema *s, Parser *p, ls_bit64 ast_id){
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = ast_get_kind(p, d);
        or (kd == AST_FUNC_DECL) {
            /* ★ 2026-12-05（ENSURE 返回值变量语义）：有 ENSURE 的函数，编译器在函数
               作用域最前建好同名返回值变量。C 版（sema.c:2370 is_void）判 void 时
               用 ret_type->u.type.name，而带 ENSURE 的函数 ret_type 走 AST_TYPE 判定
               会出现重复「函数可能未返回值」误报 —— 这里用 bit13 标记先放宽，
               真实返回类型在 check_return 里照旧。 */
            ls_bit64 ef_b = ast_get_flags(p, d);
            ls_bit64 ens_b = ast_get_child4(p, d);
            ls_bit64 rn_b = ast_get_child5(p, d);
            or (ens_b != 0 && rn_b != 0) {
                or ((ef_b & AST_FLAG_FUNC_ENSURE_RET_IMPLICIT) == 0) {
                    ast_set_flags(p, d, ef_b + AST_FLAG_FUNC_ENSURE_RET_IMPLICIT);
                };
            };
            func_check_body(s, p, d);
        };
        i = i + 1;
    }
    return 0;
}

/* 只收集顶层声明（不查函数体）：依赖模块先跑这个，符号进同一张表
 *   ⚠️ 不 push/pop scope —— 调用方负责先 push_scope 一次（scope 0 = 全局），
 *      所有模块的顶层声明都落在 scope 0，主模块才能看到依赖的符号。 */
ls_bit64 control_check_module_decls(Sema *s, Parser *p, ls_bit64 ast_id);


// ============================================================
// 阶段 3-②③：函数集合收集 + top2 两阶段回填 + 集合校验
// ============================================================

// 名字是否在给定清单里
ls_bit64 name_in_list(ls_bit64 ptr, ls_bit64 len, ls_bit64 *ptrs, ls_bit64 *lens, ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        or (lens[i] == len && util_str_eq(ptrs[i], len, ptr, len) == 1) { return 1; };
        i = i + 1;
    }
    return 0;
}




ls_bit64 control_check_module_decls(Sema *s, Parser *p, ls_bit64 ast_id){
    // 本模块所有顶层符号都归这个 Parser 所有。
    //   后面的 func_expr_check_call 会按符号的 sym_parser 去查参数，不再拿当前 p。
    SymTab *cst = s.st;
    cst.cur_parser = p;


    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = ast_get_kind(p, d);
        or (kd == AST_STRUCT_DECL) { struct_check_decl(p, s.st, d); };
        or (kd == AST_ENUM_DECL) { enum_check_decl(p, s.st, d); };
        or (kd == AST_TYPEDEF_DECL) { struct_typedef_check(p, s.st, d); };
        or (kd == AST_FUNC_DECL) {
            func_check_decl_s1(s, p, s.st, d);
        };
        or (kd == AST_VAR_DECL)  { var_array_struct_check_decl_s1(p, s.st, d); };
        i = i + 1;
    }

    return 0;
}


// ============================================================
// check_return（只递归 expr_check，不做返回类型匹配）
// ============================================================
ls_bit64 control_check_return(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts){
    ls_bit64 expr_id = ast_get_child1(p, id);


    // 返回类型匹配
    or (fn_ret_ts != 0) {
        ls_bit64 is_void = (util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "void", 4) == 1 ||
                            util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "ls_void", 7) == 1);
        or (is_void == 1) {
            or (expr_id != 0) {
                err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                               "void 函数不能 return 值", 28);
            };
            return 0;
        };
        or (expr_id == 0) {
            err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                           "非 void 函数必须 return 值", 32);
            return 0;
        };
        TypeStr *et = expr_check(s, p, expr_id);



        or (et != 0 && type_compat(et, fn_ret_ts) != 1) {
            // return 类型不匹配
            err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                           "return type mismatch", 20);
        };
    };

    or (expr_id != 0) {
        expr_check(s, p, expr_id);
    };
    return 0;
}
ls_bit64 control_or_chain_body_has_stop_or(Parser *p, ls_bit64 body);


ls_bit64 control_or_chain_body_has_stop_or(Parser *p, ls_bit64 body){
    or (body == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, body);
    or (k == AST_STOP_OR) { return 1; };
    or (k == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, body);
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            or (control_or_chain_body_has_stop_or(p, ast_child(p, body, i)) == 1) { return 1; };
            i = i + 1;
        }
        return 0;
    };
    or (k == AST_IF) {
        or (control_or_chain_body_has_stop_or(p, ast_get_child2(p, body)) == 1) { return 1; };
        or (control_or_chain_body_has_stop_or(p, ast_get_child3(p, body)) == 1) { return 1; };
        return 0;
    };
    or (k == AST_FOR) {
        return control_or_chain_body_has_stop_or(p, ast_get_child3(p, body));
    };
    or (k == AST_OR_CHAIN) {
        ls_bit64 n__2 = ast_child_count(p, body);
        ls_bit64 i__2 = 0;
        ls_bit64 b = 0;
        loop (; i__2 < n__2 ; ; ;) {
            b = ast_child(p, body, i__2);
            or (b != 0) {
                or (control_or_chain_body_has_stop_or(p, ast_get_child2(p, b)) == 1) { return 1; };
            };
            i__2 = i__2 + 1;
        }
        return 0;
    };
    return 0;
}
ls_bit64 control_or_chain_body_is_terminal(Parser *p, ls_bit64 body);


ls_bit64 control_or_chain_body_is_terminal(Parser *p, ls_bit64 body){
    or (body == 0) { return 0; };
    or (ast_get_kind(p, body) != AST_BLOCK) { return 0; };
    ls_bit64 n = ast_child_count(p, body);
    or (n == 0) { return 0; };
    ls_bit64 last = ast_child(p, body, n - 1);
    or (last == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, last);
    or (k == AST_RETURN) { return 1; };
    or (k == AST_BREAK) { return 1; };
    return 0;
}
ls_bit64 control_or_chain_cond_is_eq_ident_int(Parser *p, ls_bit64 cond);


// ============================================================
// or 链 → switch 分派标记（与 C 版 parser.c 逐项对齐）
// ============================================================
ls_bit64 control_or_chain_cond_is_eq_ident_int(Parser *p, ls_bit64 cond){
    or (ast_get_kind(p, cond) != AST_BINARY) { return 0; };
    or (ast_get_op(p, cond) != AST_OP_EQ) { return 0; };
    ls_bit64 lhs = ast_get_child1(p, cond);
    ls_bit64 rhs = ast_get_child2(p, cond);
    or (lhs == 0 || rhs == 0) { return 0; };
    or (ast_get_kind(p, lhs) != AST_IDENT) { return 0; };
    or (ast_get_kind(p, rhs) != AST_INT_LIT) { return 0; };
    return 1;
}
ls_bit64 control_or_chain_mark_dispatch(Parser *p, ls_bit64 chain);


ls_bit64 control_or_chain_mark_dispatch(Parser *p, ls_bit64 chain){
    ls_bit64 n = ast_child_count(p, chain);
    or (n < 3) { return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b = ast_child(p, chain, i);
        or (b == 0) { return 0; };
        or (control_or_chain_cond_is_eq_ident_int(p, ast_get_child1(p, b)) == 0) { return 0; };
        or (control_or_chain_body_has_stop_or(p, ast_get_child2(p, b)) == 1) { return 0; };
        i = i + 1;
    }
    ast_set_flags(p, chain, ast_get_flags(p, chain) + AST_FLAG_OR_SWITCH);

    ls_bit64 unreachable = 0;
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b__2 = ast_child(p, chain, i);
        or (b__2 != 0) {
            or (unreachable == 1) {
                ast_set_flags(p, b__2, ast_get_flags(p, b__2) + AST_FLAG_OR_DEAD);
            };
            or (control_or_chain_body_is_terminal(p, ast_get_child2(p, b__2)) == 1) {
                unreachable = 1;
            };
        };
        i = i + 1;
    }
    return 0;
}
ls_bit64 control_parse_block(Parser *p);


// ============================================================
// 语句
// ============================================================
ls_bit64 control_parse_block(Parser *p){

    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    or (tok_cur_kind(p) != TOK_LBRACE) {
        err_parser_set(p, line, col, "expected '{'", 10);
        return 0;
    };
    tok_advance(p);
    ls_bit64 blk = ast_new(p,AST_BLOCK, line, col);
    // 无名语言不支持空块 {}（空函数体同罪）。
    // 需要「无条件执行」语义 → 用 or (1) { ... };
    // 报错文案直接静态写死在这里（走 err_parser_set_ex，字段直接吃字面量地址）。
    ls_bit64 blk_empty = 0;
    or (tok_cur_kind(p) == TOK_RBRACE) { blk_empty = 1; };
    or (blk_empty == 1) {
        err_parser_set_ex(p, line, col,
                     "无名语言不支持空块 '{}'（空函数体同理）。", 59,
                     "原因：空块里一条语句都没有，等于什么也不做。\n需要无条件执行时，用 or (1) { ... };\n", 114);
        return 0;
    };
    loop (; tok_cur_kind(p) != TOK_RBRACE && tok_cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 s = control_parse_stmt(p);
        or (s == 0) { return 0; };
        ast_add_child(p, blk, s);
    }
    tok_expect(p, TOK_RBRACE, "expected '}'", 10);
    return blk;
}
ls_bit64 control_parse_expr_stmt(Parser *p);


ls_bit64 control_parse_expr_stmt(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 e = expr_parse(p);
    or (e == 0) { return 0; };
    tok_expect(p, TOK_SEMI, "expected ';'", 10);
    // v3.0：@fun(...) 作语句时直接返回契约节点，不包 EXPR_STMT
    or (e != 0 && ast_get_kind(p, e) == AST_CALL_CONTRACT) { return e; };
    ls_bit64 sid = ast_new(p, AST_EXPR_STMT, line, col);
    ast_set_child1(p, sid, e);
    return sid;
}
ls_bit64 control_parse_for(Parser *p);

 
ls_bit64 control_parse_for(Parser *p){
    // 4 段报错共用的 hint 缓冲（无名语言没有块作用域，声明一次即可）
    ls_bit64 hs_len = 0;
    ls_bit64 hs_p = 0;

    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    tok_expect(p, TOK_LPAREN, "expected '('", 10);
    /* init */
    ls_bit64 init = 0;
    or (tok_cur_kind(p) != TOK_SEMI) {
        or (tok_cur_kind(p) == TOK_KW_CONST) {   /* const */
            tok_advance(p);
            init = var_array_struct_parse_decl_c_style_no_semi(p,1);
        };
        or (init == 0 && tok_cur_kind(p) == TOK_IDENT) {
            ls_bit64 pk = tok_peek_kind(p, 1);
            or (pk == TOK_IDENT) {
                init = var_array_struct_parse_decl_c_style_no_semi(p,0);
            };
            or (pk == TOK_STAR) {
                init = var_array_struct_parse_decl_c_style_no_semi(p,0);
            };
        };
        or (tok_cur_kind(p) == TOK_KW_LS_MEM) {   /* ls_mem */
            init = var_array_struct_parse_decl_c_style_no_semi(p,0);
        };
        or (init == 0) {
            ls_bit64 e0 = expr_parse(p);
            or (e0 == 0) { return 0; };
            ls_bit64 stmt = ast_new(p, AST_EXPR_STMT, line, col);
            ast_set_child1(p, stmt, e0);
            init = stmt;
        };
    };
        or (tok_cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len__2 = 277;
        ls_mem *hs_mb = ls_ar_alloc_t(hs_len__2 + 1);
        ls_bit64 hs_p__2 = hs_mb;
        ls_memcpy(hs_p__2 + 0, "loop 是四段式，固定 3 或 4 个分号：", 48);
        ls_memcpy(hs_p__2 + 48, "  loop (init; cond; step;)         ← 3 个，省略 extra", 60);
        ls_memcpy(hs_p__2 + 108, "  loop (init; cond; step; extra;)  ← 4 个，含 extra", 57);
        ls_memcpy(hs_p__2 + 165, "示例：", 10);
        ls_memcpy(hs_p__2 + 175, "  loop (i = 0; i < 10; i = i + 1;) { ... }", 43);
        ls_memcpy(hs_p__2 + 218, "  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while", 59);
        ls_memcpy(hs_p__2 + 277, "", 1);
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                      "loop 括号内分号数不对", 29,
                      hs_p__2, hs_len__2);
        return 0;
    };
    tok_advance(p);


    /* cond */
    ls_bit64 cond = 0;
    or (tok_cur_kind(p) != TOK_SEMI) {
        cond = expr_parse(p);
        or (cond == 0) { return 0; };
    };
        or (tok_cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len__3 = 277;
        ls_mem *hs_mb__2 = ls_ar_alloc_t(hs_len__3 + 1);
        ls_bit64 hs_p__3 = hs_mb__2;
        ls_memcpy(hs_p__3 + 0, "loop 是四段式，固定 3 或 4 个分号：", 48);
        ls_memcpy(hs_p__3 + 48, "  loop (init; cond; step;)         ← 3 个，省略 extra", 60);
        ls_memcpy(hs_p__3 + 108, "  loop (init; cond; step; extra;)  ← 4 个，含 extra", 57);
        ls_memcpy(hs_p__3 + 165, "示例：", 10);
        ls_memcpy(hs_p__3 + 175, "  loop (i = 0; i < 10; i = i + 1;) { ... }", 43);
        ls_memcpy(hs_p__3 + 218, "  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while", 59);
        ls_memcpy(hs_p__3 + 277, "", 1);
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                      "loop 括号内分号数不对", 29,
                      hs_p__3, hs_len__3);
        return 0;
    };
    tok_advance(p);


    /* step */
    ls_bit64 step = 0;
    or (tok_cur_kind(p) != TOK_SEMI) {
        step = expr_parse(p);
        or (step == 0) { return 0; };
        ls_bit64 stmt2 = ast_new(p, AST_EXPR_STMT, line, col);
        ast_set_child1(p, stmt2, step);
        step = stmt2;
    };
        or (tok_cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len__4 = 277;
        ls_mem *hs_mb__3 = ls_ar_alloc_t(hs_len__4 + 1);
        ls_bit64 hs_p__4 = hs_mb__3;
        ls_memcpy(hs_p__4 + 0, "loop 是四段式，固定 3 或 4 个分号：", 48);
        ls_memcpy(hs_p__4 + 48, "  loop (init; cond; step;)         ← 3 个，省略 extra", 60);
        ls_memcpy(hs_p__4 + 108, "  loop (init; cond; step; extra;)  ← 4 个，含 extra", 57);
        ls_memcpy(hs_p__4 + 165, "示例：", 10);
        ls_memcpy(hs_p__4 + 175, "  loop (i = 0; i < 10; i = i + 1;) { ... }", 43);
        ls_memcpy(hs_p__4 + 218, "  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while", 59);
        ls_memcpy(hs_p__4 + 277, "", 1);
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                      "loop 括号内分号数不对", 29,
                      hs_p__4, hs_len__4);
        return 0;
    };
    tok_advance(p);


    /* extra：第 4 段，与 init/cond/step 同在括号内
     *   0 / 省略 → 先判断后执行（loop / while）
     *   1 / LS_TRUE / LS_UNKNOWN → 先执行后判断（do-while）
     *   其它常量 → 先判断后执行；变量 → 报错 */
    ls_bit64 extra = 0;
    or (tok_cur_kind(p) == TOK_SEMI) {
        tok_advance(p);                 /* 空 extra：loop (a; b; c; ;) */
    };
    or (tok_cur_kind(p) != TOK_SEMI && tok_cur_kind(p) != TOK_RPAREN) {
        extra = expr_parse(p);
        or (extra == 0) { return 0; };
            or (tok_cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len__5 = 277;
        ls_mem *hs_mb__4 = ls_ar_alloc_t(hs_len__5 + 1);
        ls_bit64 hs_p__5 = hs_mb__4;
        ls_memcpy(hs_p__5 + 0, "loop 是四段式，固定 3 或 4 个分号：", 48);
        ls_memcpy(hs_p__5 + 48, "  loop (init; cond; step;)         ← 3 个，省略 extra", 60);
        ls_memcpy(hs_p__5 + 108, "  loop (init; cond; step; extra;)  ← 4 个，含 extra", 57);
        ls_memcpy(hs_p__5 + 165, "示例：", 10);
        ls_memcpy(hs_p__5 + 175, "  loop (i = 0; i < 10; i = i + 1;) { ... }", 43);
        ls_memcpy(hs_p__5 + 218, "  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while", 59);
        ls_memcpy(hs_p__5 + 277, "", 1);
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                      "loop 括号内分号数不对", 29,
                      hs_p__5, hs_len__5);
        return 0;
    };
    tok_advance(p);

    };

    tok_expect(p, TOK_RPAREN, "expected ')'", 10);

    ls_bit64 body = control_parse_block(p);
    or (body == 0) { return 0; };

    // ★ 2026-12-04：标记「刚解析完 loop」，parse_stmt 下一条见裸 ';' 报精准错误
    p.just_closed_loop = 1;

    ls_bit64 nid = ast_new(p,AST_FOR, line, col);
    or (init != 0)  { ast_set_child1(p, nid, init); };
    or (cond != 0)  { ast_set_child2(p, nid, cond); };
    or (step != 0)  { ast_set_child3(p, nid, step); };
    ast_set_child4(p, nid, body);
    or (extra != 0) { ast_set_child5(p, nid, extra); };
    or (extra != 0) { ast_set_int(p, nid, extra); };
    return nid;
}
ls_bit64 control_parse_if(Parser *p);


ls_bit64 control_parse_if(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
    ls_bit64 hi_len = 203;
    ls_mem *hi_mb = ls_ar_alloc_t(hi_len + 1);
    ls_bit64 hi_p = hi_mb;
    ls_memcpy(hi_p + 0, "正确写法：", 16);
    ls_memcpy(hi_p + 16, "  if (C) { A } else { B }", 26);
    ls_memcpy(hi_p + 42, "  → or (C) { A }", 19);
    ls_memcpy(hi_p + 61, "    or (1) { B };", 18);
    ls_memcpy(hi_p + 79, "", 1);
    ls_memcpy(hi_p + 80, "else if 链：", 15);
    ls_memcpy(hi_p + 95, "  if (C1) { A1 } else if (C2) { A2 } else { A3 }", 49);
    ls_memcpy(hi_p + 144, "  → or (C1) { A1 }", 21);
    ls_memcpy(hi_p + 165, "    or (C2) { A2 }", 19);
    ls_memcpy(hi_p + 184, "    or (1)  { A3 };", 19);
    ls_memcpy(hi_p + 203, "", 1);
    err_parser_set_ex(p, line, col,"if 已废弃，请用 or 链（if(C){A}else{B} → or(C){A}or(1){B};）", 71,hi_p, hi_len);
    return 0;
}
ls_bit64 control_parse_or_chain(Parser *p);


ls_bit64 control_parse_or_chain(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    ls_bit64 chain = ast_new(p, AST_OR_CHAIN, line, col);
    loop (; tok_cur_kind(p) == TOK_KW_OR ; ; ;) {
        tok_advance(p);
        tok_expect(p, TOK_LPAREN, "expected '('", 10);
        ls_bit64 cond = expr_parse(p);
        or (cond == 0) { return 0; };
        tok_expect(p, TOK_RPAREN, "expected ')'", 10);
        ls_bit64 body = control_parse_block(p);
        or (body == 0) { return 0; };
        ls_bit64 branch = ast_new(p, AST_OR_BRANCH, line, col);
        ast_set_child1(p, branch, cond);
        ast_set_child2(p, branch, body);
        ast_add_child(p, chain, branch);
        or (tok_cur_kind(p) == TOK_SEMI) {
            tok_advance(p);
            loopStop;
        };
        or (tok_cur_kind(p) != TOK_KW_OR) {
            // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
            ls_bit64 ho_len = 285;
            ls_mem *ho_mb = ls_ar_alloc_t(ho_len + 1);
            ls_bit64 ho_p = ho_mb;
            ls_memcpy(ho_p + 0, "原因：or 链中间不能插入其它语句。", 49);
            ls_memcpy(ho_p + 49, "正确写法 A（整条链结束）：", 39);
            ls_memcpy(ho_p + 88, "  or (C1) { A1 }", 17);
            ls_memcpy(ho_p + 105, "  or (C2) { A2 };   ← 加 ; 结束整链", 43);
            ls_memcpy(ho_p + 148, "", 1);
            ls_memcpy(ho_p + 149, "正确写法 B（两条独立链）：", 39);
            ls_memcpy(ho_p + 188, "  or (C1) { A1 };   ← 链 1 结束", 37);
            ls_memcpy(ho_p + 225, "  其它语句;", 16);
            ls_memcpy(ho_p + 241, "  or (C2) { A2 };   ← 链 2 开始/结束", 43);
            ls_memcpy(ho_p + 284, "", 1);
            err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                          "or chain must end with ';'", 26,
                          ho_p, ho_len);
            return 0;
        };
    }

    // 整条链收集完成后，判定能否按比较值分派（switch 态）
    control_or_chain_mark_dispatch(p, chain);

    return chain;
}
ls_bit64 control_parse_return(Parser *p);


ls_bit64 control_parse_return(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    /* 返回契约 return @(P); —— 契约的事交给契约区 */
    or (tok_cur_kind(p) == TOK_AT) { return contract_parse_return(p); };
    ls_bit64 expr = 0;
    or (tok_cur_kind(p) != TOK_SEMI) {
        expr = expr_parse(p);
        or (expr == 0) { return 0; };
    };
    tok_expect(p, TOK_SEMI, "expected ';'", 10);
    ls_bit64 rid = ast_new(p, AST_RETURN, line, col);
    or (expr != 0) { ast_set_child1(p, rid, expr); };
    return rid;
}
ls_bit64 control_parse_stmt(Parser *p);


// 语句分发：按当前 token 种类分流（详见各分支函数）
ls_bit64 control_parse_stmt(Parser *p){

    ls_bit64 k = tok_cur_kind(p);

    // ★ 2026-12-04：`loop (...) { ... };` —— loop 后多写的 ';'。
    //   loop 刚结束、紧跟裸 ';' 时就地拦截，精准指到该分号。
    or (p.just_closed_loop == 1) {
        p.just_closed_loop = 0;
        or (k == TOK_SEMI) {
            ls_bit64 hs_len_l = 128;
            ls_mem *hs_mb_l = ls_ar_alloc_t(hs_len_l + 1);
            ls_bit64 hs_p_l = hs_mb_l;
            ls_memcpy(hs_p_l + 0, "loop (...) { ... } 本身已是完整语句，尾部不要加分号： ", 71);
            ls_memcpy(hs_p_l + 71, "  ✗ loop (...) { ... }; ", 26);
            ls_memcpy(hs_p_l + 97, "  ✓ loop (...) { ... }", 24);
            ls_memcpy(hs_p_l + 121, "", 1);
            err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                              "loop 循环体后不能写 ';'", 29, hs_p_l, 121);
            return 0;
        };
    };

    or (k == TOK_KW_CONST)   { return control_parse_stmt_const(p); };
    or (k == TOK_LBRACE)     { return control_parse_block(p); };
    or (k == TOK_KW_BREAK)   { return control_parse_stmt_loopstop(p); };
    or (k == TOK_KW_OR_NEXT) { return control_parse_stmt_ornext(p); };
    or (k == TOK_AT)         { return contract_parse_stmt_at(p); };
    or (k == TOK_KW_IF)      { return control_parse_if(p); };
    or (k == TOK_KW_FOR)     { return control_parse_for(p); };
    or (k == TOK_KW_OR)      { return control_parse_or_chain(p); };
    or (k == TOK_KW_RETURN)  { return control_parse_return(p); };
    or (k == TOK_KW_LS_VOID) { return err_parse_void_var(p); };
    or (k == TOK_KW_LS_MEM)  { return var_array_struct_parse_decl_c_style(p,0); };
    or (k == TOK_IDENT)      { return control_parse_stmt_ident(p); };

    return control_parse_expr_stmt(p);
}
ls_bit64 control_parse_stmt_const(Parser *p);


// const 声明语句：const 后走 C 风格声明
ls_bit64 control_parse_stmt_const(Parser *p){
    tok_advance(p);
    return var_array_struct_parse_decl_c_style(p,1);
}
ls_bit64 control_parse_stmt_loopstop(Parser *p);


// loopStop 语句（break）
ls_bit64 control_parse_stmt_loopstop(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    tok_expect(p, TOK_SEMI, "expected ';'", 10);
    ls_bit64 nid = ast_new(p, AST_BREAK, line, col);
    return nid;
}
ls_bit64 control_parse_stmt_ornext(Parser *p);


// stop_or 语句（orNext）
ls_bit64 control_parse_stmt_ornext(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);
    tok_expect(p, TOK_SEMI, "expected ';'", 10);
    ls_bit64 nid = ast_new(p, AST_STOP_OR, line, col);
    return nid;
}
ls_bit64 control_parse_stmt_ident(Parser *p);


// IDENT 开头：C 风格变量声明 或 表达式
ls_bit64 control_parse_stmt_ident(Parser *p){
    ls_bit64 pk = tok_peek_kind(p, 1);

    /* a b; → 一定是声明 */
    or (pk == TOK_IDENT) {
        return var_array_struct_parse_decl_c_style(p,0);
    };

    /* a * ...; → 一律当声明（无名语言语法里 a*b 语句开头无意义） */
    or (pk == TOK_STAR) {
        return var_array_struct_parse_decl_c_style(p,0);
    };

    /* 其他 → 表达式 */
    return control_parse_expr_stmt(p);
}
ls_bit64 contract_parse_stmt_at(Parser *p);


// 语句级 @（函数契约 / 非法 @）
ls_bit64 contract_parse_stmt_at(Parser *p){
    or (tok_peek_kind(p, 1) == TOK_LPAREN) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "语句级的 @(条件) 不成立：变量契约必须写在变量声明里", 74,
                     "正确写法：T x = @(条件)(初值);", 39);
        return 0;
    };
    or (tok_peek_kind(p, 2) == TOK_LPAREN) {
        /* ★ 修：语句级函数契约 @funA(x); 的 ';' 必须在这里消费。
         *   否则 parse_stmt 返回后，parse_block 的 while 看到 ';'，
         *   走 parse_expr_stmt → parse_expr → parse_primary 兜底，
         *   报 "expected expression" 在 ';' 位置（line X:10）。 */
        ls_bit64 cc = contract_func_parse_call(p);
        tok_expect(p, TOK_SEMI, "expected ';'", 12);
        return cc;
    };
    err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                 "非法的 '@'：函数契约必须写成 @函数名(传参)", 59,
                 "正确写法：@funA(x) / return @(条件); / T x = @(条件)(初值);", 70);
    return 0;
}
ls_bit64 err_parse_void_var(Parser *p);


// void / ls_void 不能声明变量
ls_bit64 err_parse_void_var(Parser *p){
    err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
              "void/ls_void 不能声明变量", 31);
    return 0;
}
ls_bit64 control_switch_int_to_dec(ls_bit64 buf, ls_bit64 cap, ls_bit64 v);


ls_bit64 control_switch_int_to_dec(ls_bit64 buf, ls_bit64 cap, ls_bit64 v){
    ls_bit64 *b[] = buf;
    // ⚠️ uv/nd/j 必须是有符号：ls_bit64 无符号，v < 0 恒 false、
    //    nd 会无限增长写爆 tmp[24]，j >= 0 恒真读出野指针。
    ls_bit64_symbol neg = 0;
    ls_bit64_symbol uv = v;
    or (uv < 0) { neg = 1; uv = 0 - uv; };

    ls_bit64 tmp[24];
    ls_bit64_symbol nd = 0;
    or (uv == 0) { tmp[0] = 48; nd = 1; };
    loop (; uv > 0 ; ; ;) {
        tmp[nd] = (uv % 10) + 48;
        uv = uv / 10;
        nd = nd + 1;
    }

    ls_bit64_symbol pos = 0;
    or (neg == 1) { b[0] = 45; pos = 1; };
    ls_bit64_symbol j = nd - 1;
    loop (; j >= 0 ; ; ;) {
        b[pos] = tmp[j];
        pos = pos + 1;
        j = j - 1;
    }
    b[pos] = 0;
    // pos 恒 >= 0，按无符号返回（无名语言不做有符号↔无符号隐式转换）
    ls_bit64 rlen = 0;
    or (pos >= 0) { rlen = pos; };
    return rlen;
}

// ============================================================
// codegen_func / codegen_module
// ============================================================
// switch 态（or 链分派）——与 C 版 codegen_emit_switch_block 逐项对齐
//
// 输入：SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
// 输出：稠密走跳转表（段内偏移表），稀疏走 cmp+je 直落
// ============================================================

// 十进制字符串（带可选负号）→ 整数。用于把 CASE 标签里的比较常量还原成数值。
ls_bit64 control_switch_str_to_int(ls_bit64 p, ls_bit64 len){
    or (len <= 0) { return 0; };
    ls_bit64 *buf[] = p;
    ls_bit64 neg = 0;
    ls_bit64 i = 0;
    ls_bit64 c0 = buf[0];
    or (c0 == 45) { neg = 1; i = 1; };   // '-'
    ls_bit64 v = 0;
    ls_bit64 c = 0;
    ls_bit64 done = 0;
    loop (; i < len ; ; ;) {
        c = buf[i];
        or (done == 0) {
            or (c < 48) { done = 1; };
            or (c > 57) { done = 1; };
            or (done == 0) {
                v = v * 10 + (c - 48);
                i = i + 1;
            };
        };
        or (done == 1) { i = len; };
    }
    or (neg == 1) { v = 0 - v; };
    return v;
}

/*
 * 区 14：契约
 * 边界：契约解析/检查/构建、契约开关、契约谓词、契约扫描、契约 .proof 输出
 * 前缀：contract_，跨类：contract_func_*（契约+函数）、contract_var_*（契约+变量）
 */

ls_bit64 contract_build_return(IrBuilder *ib, ls_bit64 ast_id);


// 返回契约 return @(P);
//   求值 P → 可折叠则查真假（sema 已裁决，这里不重复）→ 不可折叠发守卫 → 登记
ls_bit64 contract_build_return(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 cond = ast_child(p, ast_id, 0);
    or (cond == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };

    ls_bit64 src = expr_build(ib, cond);
    or (src == 0 - 1) { return 0 - 1; };

    // 契约失败返回语义：
    //   or (R != a/b) { return 0; } else { return R; }
    // 失败返回的 vreg：0
    ls_bit64 zero_v = ir_new_vreg(ib, ib.current_func);
    ir_emit_mov_imm(ib, ib.current_func, zero_v, 0);

    or (contract_pred_is_foldable(ib, cond) == 0) {
        // 不可折叠 → 运行期守卫（imm = 失败返回的 vreg）
        ls_bit64 sb = util_strbuf_new();
        expr_to_str_buf(p, cond, sb);
        ls_bit64 *sbp[] = sb;
        ir_emit_contract_check(ib, ib.current_func, src, 0,
                                  sbp[0], sbp[1], zero_v);
    };

    contract_record_simple(ib, cond, 0, 0, 8);

    // 成功：返回被检查的值（谓词 lhs）；非比较谓词返回 1
    ls_bit64 ret_v = 0 - 1;
    or (ast_get_kind(p, cond) == AST_BINARY) {
        ret_v = expr_build(ib, ast_get_child1(p, cond));
    };
    or (ret_v < 0) {
        ret_v = ir_new_vreg(ib, ib.current_func);
        ir_emit_mov_imm(ib, ib.current_func, ret_v, 1);
    };
    ir_emit_ret(ib, ib.current_func, ret_v);
    return 0;
}
ls_bit64 contract_check_return(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts);


// 返回契约：return @(P);
ls_bit64 contract_check_return(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts){
    ls_bit64 cond = ast_child(p, id, 0);
    or (cond == 0) {
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "返回契约缺少谓词", 24);
        return 0;
    };

    // 返回契约不能用于 void 函数
    or (fn_ret_ts != 0) {
        ls_bit64 is_void = (util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "void", 4) == 1 ||
                            util_str_eq(fn_ret_ts.ptr, fn_ret_ts.len, "ls_void", 7) == 1);
        or (is_void == 1) {
            err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                           "ls_void 函数不能用返回契约", 35);
            return 0;
        };
    };

    or (contract_pred_has_at(p, cond) == 1) {
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "谓词内不能出现 @", 23);
        return 0;
    };

    // 形态校验：单一比较
    ls_bit64 ck = ast_get_kind(p, cond);
    ls_bit64 ok = 0;
    or (ck == AST_BINARY && operator_is_cmp_op(ast_get_op(p, cond)) == 1) { ok = 1; };
    or (ck == AST_CALL && operator_is_bool_pred_call(s, p, cond) == 1) { ok = 1; };
    or (ok == 0) {
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "返回契约的谓词形态不合法：只允许单一比较或布尔返回函数调用", 87);
        return 0;
    };

    expr_check(s, p, cond);

    // 编译期可折叠 → 直接判真假
    ls_bit64 foldable = 0;
    ls_bit64 fold_val = 0;
    ls_bit64 fr = operator_fold_pred_literal(s, p, cond, &foldable, &fold_val);
    or (foldable == 1 && fold_val == 0) {
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       "返回契约违反：条件在编译期求值为假", 51);
    };
    return 0;
}


// 函数协议 @名(传参列表) 的 IR 构造（v3.0 协议版）
//   路径 A（全无表达式）：求值全部传参 → 协议打印 → PARAM/CALL
//   路径 B（有表达式）：逐个传参，有表达式的按契约走（可折叠→折叠；不可→CONTRACT_CHECK）
ls_bit64 contract_func_build_call(IrBuilder *ib, ls_bit64 ast_id);


// 分发器：前置校验 → 探测 → 路径 A / 路径 B
ls_bit64 contract_func_build_call(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee = ast_get_child1(p, ast_id);
    ls_bit64 args_blk = ast_get_child2(p, ast_id);
    or (callee == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 n_args = ast_get_int(p, ast_id);
    or (args_blk == 0 || n_args <= 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };

    // 分流：有表达式 → 路径 B；全无表达式 → 路径 A
    ls_bit64 has_any_expr = contract_func_build_call_probe_expr(p, args_blk, n_args);
    or (has_any_expr == 0) {
        return contract_func_build_call_path_a(ib, ast_id);
    };
    return contract_func_build_call_path_b(ib, ast_id);
}
// 纯读：只判断每个传参是否含表达式，不分配 vreg，不发射 IR
// 返回 1 = 至少一个传参含表达式（走路径 B）；0 = 全部无表达式（走路径 A）
ls_bit64 contract_func_build_call_probe_expr(Parser *p, ls_bit64 args_blk, ls_bit64 n_args);


// 纯读：探测传参列表是否含表达式（原 has_any_expr 计算段）
ls_bit64 contract_func_build_call_probe_expr(Parser *p, ls_bit64 args_blk, ls_bit64 n_args){
    ls_bit64 has_any_expr = 0;
    ls_bit64 probe_i = 0;
    loop (; probe_i < n_args ; ; ;) {
        ls_bit64 probe_arg = ast_child(p, args_blk, probe_i);
        or (probe_arg != 0) {
            or (expr_arg_has_expr(p, probe_arg) == 1) { has_any_expr = 1; };
        };
        probe_i = probe_i + 1;
    }
    return has_any_expr;
}
// 路径 A（全无表达式）：求值全部传参 → 协议打印 → PARAM/CALL
ls_bit64 contract_func_build_call_path_a(IrBuilder *ib, ls_bit64 ast_id);


// 路径 A：全无表达式 → 三阶段（求值收集 → 协议打印 → PARAM）+ 浮点标记 + CALL
//   结构与自举侧 build_call_contract 一致。
ls_bit64 contract_func_build_call_path_a(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee = ast_get_child1(p, ast_id);
    ls_bit64 args_blk = ast_get_child2(p, ast_id);
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee);
    ls_bit64 fname_len = ast_get_name_len(p, callee);
    ls_bit64 n_args = ast_get_int(p, ast_id);

    // 阶段 1：求值全部传参（PARAM / 打印都挪到循环外）
    //   原因同路径 B：PARAM 直接写 rdi/rsi/rdx，
    //   而 PROTOCOL_PRINT 内部 call _ls_print_int_fd 会冲掉这些寄存器
    ls_bit64 *av_arr = ls_alloc(8 * n_args);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        ls_bit64_symbol arg_v = 0;
        or (arg != 0) {
            arg_v = expr_build(ib, arg);
            or (arg_v == 0 - 1) { return 0 - 1; };
        };
        av_arr[ai] = arg_v;
        ai = ai + 1;
    }

    // 阶段 2：协议打印（所有传参求值完）
    or (contract_switch_protocol_print_enabled() == 1) {
        ls_bit64 pi = 0;
        loop (; pi < n_args ; ; ;) {
            ir_emit_protocol_print(ib, ib.current_func, av_arr[pi],
                                      fname_ptr, fname_len, pi);
            pi = pi + 1;
        }
    };

    // 阶段 3：写实参寄存器（紧随 CALL，期间不得再插入任何 call）
    ls_bit64 qj = 0;
    loop (; qj < n_args ; ; ;) {
        ir_emit_param(ib, ib.current_func, qj, av_arr[qj]);
        qj = qj + 1;
    }

    // 返回类型（浮点标记）—— 与路径 B L9592 起逐字一致
    ls_bit64 ret_is_float = 0;
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64 j = symtab_lookup_global(st, fname_ptr, fname_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[j] == SYM_FUNC) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 fn_node = sn[j];
                or (fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL) {
                    ls_bit64 rt = ast_get_child3(p, fn_node);
                    or (rt != 0 && ast_get_kind(p, rt) == AST_TYPE) {
                        ls_bit64 tn_ptr = ast_get_name_ptr(p, rt);
                        ls_bit64 tn_len = ast_get_name_len(p, rt);
                        or (util_str_eq(tn_ptr, tn_len, "ls_bit16_bit16", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit32_bit32", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit8_bit23", 18) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit11_bit52", 19) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit64_bit64", 14) == 1) {
                            ret_is_float = 1;
                        };
                    };
                };
            };
        };
    };

    ls_bit64 dst2 = ir_new_vreg(ib, ib.current_func);
    or (ret_is_float == 1) {
        ir_vreg_set_float(ib, ib.current_func, dst2);
    };
    ir_emit_call(ib, ib.current_func, dst2, fname_ptr, fname_len);
    return dst2;
}
// 路径 B（有表达式）：逐参求值 + 契约守卫 + PROTOCOL_PRINT + PARAM + CALL
ls_bit64 contract_func_build_call_path_b(IrBuilder *ib, ls_bit64 ast_id);


// 路径 B：有表达式 → av_arr 暂存 → 打印 → PARAM → CALL（含返回类型浮点标记）
ls_bit64 contract_func_build_call_path_b(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee = ast_get_child1(p, ast_id);
    ls_bit64 args_blk = ast_get_child2(p, ast_id);
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee);
    ls_bit64 fname_len = ast_get_name_len(p, callee);
    ls_bit64 n_args = ast_get_int(p, ast_id);
    // 逐个传参处理（先求值，PARAM 稍后统一发射）
    ls_bit64 *av_arr = ls_alloc(8 * n_args);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        or (arg != 0) {
            ls_bit64 has_expr = expr_arg_has_expr(p, arg);
            ls_bit64 arg_ast = arg;
            or (has_expr == 1) {
                // 传参 = 谓词（形态 A 取比较左侧 / 形态 B 取唯一实参）
                ls_bit64 ak = ast_get_kind(p, arg);
                ls_bit64 inner = 0;
                or (ak == AST_BINARY) { inner = ast_get_child1(p, arg); };
                or (ak == AST_CALL) { inner = ast_child(p, arg, 0); };
                or (inner != 0) { arg_ast = inner; };
            };

            // 求传参值（每个传参只求一次）
            ls_bit64_symbol arg_v = expr_build(ib, arg_ast);
            or (arg_v < 0) { return 0 - 1; };

            or (has_expr == 1) {
                // 运行期守卫（全字面量在 sema 已裁决，这里不再生成）
                ls_bit64 need_guard = 1;
                or (contract_pred_operands_literal(p, arg) == 1) { need_guard = 0; };
                or (need_guard == 1) {
                    ls_bit64_symbol cond_v = expr_build(ib, arg);
                    or (cond_v < 0) { return 0 - 1; };

                    ls_bit64 sb = util_strbuf_new();
                    expr_to_str_buf(p, arg, sb);
                    ls_bit64 *sbp[] = sb;
                    ls_bit64 cond_hash = 0;
                    or (sbp[1] > 0) { cond_hash = util_hash_fnv1a_64(sbp[0], sbp[1]); };

                    ir_emit_contract_check(ib, ib.current_func,
                                              cond_v, arg_v,
                                              fname_ptr, fname_len, cond_hash);
                };

                // 该传参进 .proof（type=7）
                contract_func_record_call(ib, arg, fname_ptr, fname_len, arg_ast, 7);
            };

            // 只记录 vreg，PARAM / 打印都挪到循环外
            //   原因：PARAM 直接写 rdi/rsi/rdx，而 PROTOCOL_PRINT 内部
            //   call _ls_print_int_fd 会冲掉这些调用者保存寄存器
            av_arr[ai] = arg_v;
        };
        ai = ai + 1;
    }

    // 阶段 2：协议打印（所有传参求值完）
    or (contract_switch_protocol_print_enabled() == 1) {
        ls_bit64 pi = 0;
        loop (; pi < n_args ; ; ;) {
            ir_emit_protocol_print(ib, ib.current_func, av_arr[pi],
                                      fname_ptr, fname_len, pi);
            pi = pi + 1;
        }
    };

    // 阶段 3：写实参寄存器（紧随 CALL，期间不得再插入任何 call）
    ls_bit64 qj = 0;
    loop (; qj < n_args ; ; ;) {
        ir_emit_param(ib, ib.current_func, qj, av_arr[qj]);
        qj = qj + 1;
    }

    // 返回类型（浮点标记）
    ls_bit64 ret_is_float = 0;
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64 j = symtab_lookup_global(st, fname_ptr, fname_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[j] == SYM_FUNC) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 fn_node = sn[j];
                or (fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL) {
                    ls_bit64 rt = ast_get_child3(p, fn_node);
                    or (rt != 0 && ast_get_kind(p, rt) == AST_TYPE) {
                        ls_bit64 tn_ptr = ast_get_name_ptr(p, rt);
                        ls_bit64 tn_len = ast_get_name_len(p, rt);
                        or (util_str_eq(tn_ptr, tn_len, "ls_bit16_bit16", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit32_bit32", 14) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit8_bit23", 18) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit1_bit11_bit52", 19) == 1 ||
                            util_str_eq(tn_ptr, tn_len, "ls_bit64_bit64", 14) == 1) {
                            ret_is_float = 1;
                        };
                    };
                };
            };
        };
    };

    ls_bit64 dst = ir_new_vreg(ib, ib.current_func);
    or (ret_is_float == 1) {
        ir_vreg_set_float(ib, ib.current_func, dst);
    };
    ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}
ls_bit64 contract_func_check_call(Sema *s, Parser *p, ls_bit64 id){
    SymTab *tab = s.st;
    ls_bit64 callee = ast_get_child1(p, id);
    ls_bit64 fname_ptr = ast_get_name_ptr(p, callee);
    ls_bit64 fname_len = ast_get_name_len(p, callee);

    // ---- 步骤 1：函数存在性 ----
    ls_bit64 j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        ErrMsg *msg = err_make_msg(p, "undefined function '", 20,
                                   fname_ptr, fname_len, "'", 1);
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       msg.ptr, msg.len);
        return 0;
    };
    ls_bit64 *sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        ErrMsg *msg__2 = err_make_msg(p, "'", 1, fname_ptr, fname_len,
                                   "' 不是函数，不能用在 @ 后", 35);
        err_sema_add(s, ast_get_line(p, id), ast_get_col(p, id),
                       msg__2.ptr, msg__2.len);
        return 0;
    };

    // ---- 步骤 2/3/4：逐传参 ----
    ls_bit64 args_blk = ast_get_child2(p, id);
    or (args_blk == 0) { return 0; };
    ls_bit64 n_args = ast_get_int(p, id);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        or (arg != 0) {
            // 步骤 3：符号检查（所有传参都做）
            expr_check(s, p, arg);

            ls_bit64 has_expr = expr_arg_has_expr(p, arg);
            // @funA(getFive()) —— 传参是普通函数调用
            //   （返回非 ls_bool）时，它不是判断表达式，只是一个值
            //   → 按「无表达式」处理，向内穿透 + 打印。
            //   而 @funA(is_ok(x))（返回 ls_bool）仍是形态 B 谓词。
            or (has_expr == 1 && ast_get_kind(p, arg) == AST_CALL) {
                or (operator_is_bool_pred_call(s, p, arg) == 0) { has_expr = 0; };
            };

            or (has_expr == 1) {
                // 步骤 2：形态校验（只对有表达式的传参）
                //   形态 A：最外层二元比较（传参 = 左操作数）
                //   形态 B：单实参 ls_bool 返回函数调用（传参 = 唯一实参）
                ls_bit64 ak = ast_get_kind(p, arg);
                ls_bit64 is_cmp = 0;
                or (ak == AST_BINARY) { is_cmp = operator_is_cmp_op(ast_get_op(p, arg)); };
                ls_bit64 is_pred = 0;
                or (ak == AST_CALL) { is_pred = operator_is_bool_pred_call(s, p, arg); };
                ls_bit64 form_ok = is_cmp + is_pred;
                or (form_ok == 0) {
                    err_sema_add_ex(s, ast_get_line(p, arg), ast_get_col(p, arg),
                                      "函数协议的传参表达式形态不合法：只允许单一比较或布尔返回函数调用", 96,
                                      "正确写法 @funA(x != 0, b)；复合条件请拆成单一判断", 65);
                    ai = ai + 1;
                };

                or (form_ok != 0) {
                    // 步骤 4：编译期常量裁决（仅形态 A 可折叠）
                    ls_bit64 is_pure = 0;
                    or (ak == AST_BINARY) {
                        is_pure = 1;
                        ls_bit64 l = ast_get_child1(p, arg);
                        ls_bit64 r = ast_get_child2(p, arg);
                        or (!(operator_const_operand_ok(s, p, l) == 1)) { is_pure = 0; };
                        or (!(operator_const_operand_ok(s, p, r) == 1)) { is_pure = 0; };
                    };

                    or (is_pure == 1) {
                        ls_mem *dctx_m = ls_alloc(40);
                        EvalCtx *ectx = dctx_m;
                        ectx.param_names = 0;
                        ectx.param_name_lens = 0;
                        ectx.param_const_vals = 0;
                        ectx.n_params = 0;
                        ls_mem *rv_m = ls_alloc(8);
                        ls_bit64 *rv = rv_m;
                        ls_bit64 ok = operator_fold_const_expr(s, p, arg, ectx, rv_m);
                        or (ok == 1 && rv[0] == 0) {
                            ErrMsg *msg__3 = err_make_msg(p, "函数协议违反：调用 '", 29,
                                                       fname_ptr, fname_len,
                                                       "' 时传参条件编译期求值为假", 38);
                            err_sema_add(s, ast_get_line(p, arg), ast_get_col(p, arg),
                                           msg__3.ptr, msg__3.len);
                        };
                    };
                };
            };
        };
        ai = ai + 1;
    }

    return 0;
}
ls_bit64 contract_func_parse_call(Parser *p);


// 函数协议 @名(传参列表)
//   用户写： @funA(x)      @funB(a, b)      @Cc(a != 0, b)
//   AST 槽位：child1 = callee(IDENT)，child2 = AST_BLOCK（传参列表）
//             ast_int = 传参个数
//             bit10 = 有传参折叠不了需运行期守卫
//             bit11 = 传参中有表达式（全无 → 打印 + 穿透）
ls_bit64 contract_func_parse_call(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);   // 消费 '@'

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set_ex(p, line, col,
                     "语句级的 @ 后必须是函数名", 36,
                     "正确写法：@funA(x)；return 后用 return @(条件);", 57);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    or (tok_cur_kind(p) != TOK_LPAREN) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "@函数名 后必须紧跟 '('", 30,
                     "正确写法：@funA(x) 或 @funA(a, b)", 39);
        return 0;
    };
    tok_advance(p);   // '('

    // 传参列表
    ls_bit64 args_blk = ast_new(p, AST_BLOCK, line, col);
    ls_bit64 has_expr = 0;
    ls_bit64 n_args = 0;

    or (tok_cur_kind(p) == TOK_RPAREN) {
        err_parser_set_ex(p, line, col,
                     "函数协议必须至少有一个传参", 39,
                     "协议的目的是检查输入传参，零传参无意义", 57);
        return 0;
    };

    loop (; tok_cur_kind(p) != TOK_RPAREN && tok_cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 arg = expr_parse(p);
        or (arg == 0) { return 0; };
        ast_add_child(p, args_blk, arg);
        n_args = n_args + 1;
        or (expr_arg_has_expr(p, arg) == 1) { has_expr = 1; };
        // 分隔：逗号 → 吃掉落；右括号 → 结束；其它 → 报错
        ls_bit64 ck = tok_cur_kind(p);
        or (ck == TOK_COMMA) { tok_advance(p); };
        ls_bit64 bad = 0;
        or (ck != TOK_COMMA) { bad = 1; };
        or (ck == TOK_RPAREN) { bad = 0; };
        or (bad == 1) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected ')'", 10);
            return 0;
        };
    }
    or (tok_cur_kind(p) != TOK_RPAREN) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected ')'", 10);
        return 0;
    };
    tok_advance(p);   // ')'

    /* callee 节点（独立 IDENT，供 IR 取函数名） */
    ls_bit64 callee = ast_new(p, AST_IDENT, line, col);
    ast_set_name(p, callee, name_ptr, name_len);

    ls_bit64 nid = ast_new(p, AST_CALL_CONTRACT, line, col);
    ast_set_name(p, nid, name_ptr, name_len);
    ast_set_child1(p, nid, callee);
    ast_set_child2(p, nid, args_blk);
    ast_set_int(p, nid, n_args);
    ast_set_flags(p, nid, AST_FLAG_CONTRACT_RUNTIME);
    or (has_expr == 1) { ast_set_flags(p, nid, AST_FLAG_CONTRACT_HAS_EXPR); };
    return nid;
}



// ============================================================
// v3.0 调用点契约 @fun(cond) 的 IR 构造
//   传参从谓词里提取：形态 A 取比较左侧，形态 B 取谓词函数唯一实参
//   带 AST_FLAG_CONTRACT_RUNTIME 时先发 IR_CONTRACT_CHECK 守卫
// ============================================================
// v3.0：把 @fun(cond) 调用点契约记进当前函数的 .proof 通道（type=2）
//   cond_text = 谓词原文；msg = 传参表达式原文
//   契约块按需分配（原逻辑只在 cq_cnt > 0 时分配，@fun 不进 cq 队列）
ls_bit64 contract_func_record_call(IrBuilder *ib, ls_bit64 cond_ast,
                              ls_bit64 fname_ptr, ls_bit64 fname_len,
                              ls_bit64 arg_ast, ls_bit64 ctype){
    Parser *p = ib.p;
    // --no-contract-bin：契约不编进二进制，@fun 记录也整块跳过
    or (contract_switch_emit_enabled() == 0) { return 0; };

    ls_bit64 fid = ib.current_func;
    or (!(fid != 0xFFFF)) { return 0; };

    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnnc[] = fs.n_contracts;
    ls_bit64 nc = fnnc[fid];
    or (nc >= 32) { return 0; };            // 对齐 C 版上限

    // 契约块懒分配（32 * 8 * 8 字节）
    ls_bit64 *cs_arr[] = fs.contracts_start;
    ls_bit64 cblk = cs_arr[fid];
    or (cblk == 0) {
        cblk = ls_alloc(2048);
        or (cblk == 0) { return 0; };
        cs_arr[fid] = cblk;
    };
    ls_bit64 *cb[] = cblk;

    // cond_text
    ls_bit64 sb = util_strbuf_new();
    expr_to_str_buf(p, cond_ast, sb);
    ls_bit64 *sbp[] = sb;
    ls_bit64 cond_ptr = sbp[0];
    ls_bit64 cond_len = sbp[1];

    // msg = 传参表达式原文
    ls_bit64 mb = util_strbuf_new();
    expr_to_str_buf(p, arg_ast, mb);
    ls_bit64 *mbp[] = mb;
    ls_bit64 mptr = mbp[0];
    ls_bit64 mlen = mbp[1];

    ls_bit64 cond_hash = 0;
    or (cond_len > 0) { cond_hash = util_hash_fnv1a_64(cond_ptr, cond_len); };

    // 被调函数的签名 hash
    ls_bit64 fsh_val = 0;
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64 j = symtab_lookup_global(st, fname_ptr, fname_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[j] == SYM_FUNC) {
                ls_bit64 *sn[] = st.sym_node;
                ls_bit64 fn_node = sn[j];
                or (fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL) {
                    fsh_val = func_compute_sig_hash(ib, fn_node,
                                                    fname_ptr, fname_len);
                };
            };
        };
    };

    // contract_hash = fname + type + cond_text + msg 的 FNV-1a
    ls_bit64 ch = 14695981039346656037;
    ls_bit64 k = 0;
    loop (; k < fname_len ; ; ;) {
        ch = ch ^ ls_char_at(fname_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    }
    ch = ch ^ ctype;
    ch = ch * 1099511628211;
    k = 0;
    loop (; k < cond_len ; ; ;) {
        ch = ch ^ ls_char_at(cond_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    }
    k = 0;
    loop (; k < mlen ; ; ;) {
        ch = ch ^ ls_char_at(mptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    }

    cb[nc * 8 + 0] = ctype;
    cb[nc * 8 + 1] = cond_ptr;
    cb[nc * 8 + 2] = cond_len;
    cb[nc * 8 + 3] = mptr;
    cb[nc * 8 + 4] = mlen;
    cb[nc * 8 + 5] = cond_hash;
    cb[nc * 8 + 6] = ch;
    cb[nc * 8 + 7] = fsh_val;

    fnnc[fid] = nc + 1;
    return 0;
}
ls_bit64 contract_parse_at_cond(Parser *p);


// ------------------------------------------------------------
// 契约独立解析区（横向分解：契约的事在契约区做完，做完就回调用点）
//
//   @funA(a, b)    语句开头 → AST_CALL_CONTRACT   child1=callee, child2=args
//   return @(P);   return 后 → AST_RETURN_CONTRACT child1=P
//   T x = @(P)E;   '=' 后    → AST_VAR_CONTRACT    child1=P, child2=E
// 三者共用 @(P) 解析器；节点都带 AST_FLAG_CONTRACT_RUNTIME
// ------------------------------------------------------------

// @(P)：前提 tok_cur_kind == TOK_AT，只消费 '@' '(' P ')'
ls_bit64 contract_parse_at_cond(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);
    tok_advance(p);   // '@'

    or (tok_cur_kind(p) != TOK_LPAREN) {
        err_parser_set_ex(p, line, col,
                     "契约的 @ 后必须紧跟 '('", 31,
                     "正确写法：@(条件)", 24);
        return 0;
    };
    tok_advance(p);   // '('
    // 谓词内部禁止再出现 @（嵌套契约无意义）
    or (tok_cur_kind(p) == TOK_AT) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "谓词内不能出现 @", 23,
                     "谓词只能是单一比较或布尔返回函数调用", 54);
        return 0;
    };
    ls_bit64 cond = expr_parse(p);
    or (cond == 0) { return 0; };
    or (tok_cur_kind(p) != TOK_RPAREN) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "契约谓词缺少 ')'", 22,
                     "正确写法：@(条件)", 24);
        return 0;
    };
    tok_advance(p);   // ')'
    return cond;
}
ls_bit64 contract_parse_return(Parser *p);


// ------------------------------------------------------------
// return 之后的 @ 分派
//
//   return @(        → 返回契约 AST_RETURN_CONTRACT
//   return @字母...  → 函数契约 AST_CALL_CONTRACT（当 return 的表达式用）
//   其它             → 报错
//
// 守门员已在 lexer 层保证：@ 后只可能是 '(' 或字母/下划线开头的名字。
// 所以这里只需要两种分支。
// ------------------------------------------------------------
// 返回契约：已消费 return，tok_cur_kind == TOK_AT
ls_bit64 contract_parse_return(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col  = tok_cur_col(p);

    or (tok_peek_kind(p, 1) == TOK_IDENT) {
        // return @funA(...) —— 函数契约当返回值
        ls_bit64 cc = contract_func_parse_call(p);
        or (cc == 0) { return 0; };
        tok_expect(p, TOK_SEMI, "expected ';'", 10);
        ls_bit64 rn = ast_new(p, AST_RETURN, line, col);
        ast_set_child1(p, rn, cc);
        return rn;
    };

    ls_bit64 cond = contract_parse_at_cond(p);
    or (cond == 0) { return 0; };
    or (tok_cur_kind(p) != TOK_SEMI) {
        err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                     "返回契约后必须紧跟 ';'", 31,
                     "正确写法：return @(条件);", 32);
        return 0;
    };
    tok_advance(p);   // ';'
    ls_bit64 nid = ast_new(p, AST_RETURN_CONTRACT, line, col);
    ast_add_child(p, nid, cond);
    ast_set_flags(p, nid, AST_FLAG_CONTRACT_RUNTIME);
    return nid;
}
ls_bit64 contract_pred_const_node_is_literal(Parser *p, ls_bit64 node);

ls_bit64 contract_pred_const_node_is_literal(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    or (ast_get_kind(p, node) == AST_INT_LIT) { return 1; };
    return 0;
}
ls_bit64 contract_pred_contains_ident(Parser *p, ls_bit64 node, ls_bit64 name_ptr, ls_bit64 name_len);


// 谓词是否引用了 init 表达式里出现的任一变量
ls_bit64 contract_pred_contains_ident(Parser *p, ls_bit64 node,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    or (node == 0) { return 0; };
    or (ast_get_kind(p, node) == AST_IDENT) {
        ls_bit64 np = ast_get_name_ptr(p, node);
        ls_bit64 nl = ast_get_name_len(p, node);
        or (nl != name_len) { return 0; };
        ls_bit64 eqi = 0;
        loop (; eqi < nl ; ; ;) {
            or (ls_char_at(np, eqi) != ls_char_at(name_ptr, eqi)) { return 0; };
            eqi = eqi + 1;
        }
        return 1;
    };
    // ⚠️ 表达式节点（BINARY/CALL 等）用 ast_set_child1/2 挂载，
    //    不进 ast_children_start 数组 → 不能走 ast_child_count/ast_child。
    //    这里统一按 child1/child2/child3 遍历。
    or (contract_pred_contains_ident(p, ast_get_child1(p, node), name_ptr, name_len) == 1) { return 1; };
    or (contract_pred_contains_ident(p, ast_get_child2(p, node), name_ptr, name_len) == 1) { return 1; };
    or (contract_pred_contains_ident(p, ast_get_child3(p, node), name_ptr, name_len) == 1) { return 1; };
    return 0;
}
ls_bit64 contract_pred_has_at(Parser *p, ls_bit64 node);


// 函数协议 @名(传参列表) 语义检查（v3.0 协议版）
//   传参无表达式（IDENT / 字面量 / 下标 / 成员 / 解引用 / 强转）→ 只做符号检查
//   传参有表达式（二元 / 一元 / 调用 / 取址）→ 形态校验 + 常量裁决
//   全无表达式 → 打印 + 穿透（IR 层处理），sema 只验函数存在性
// ------------------------------------------------------------
// 契约 Sema 区（横向分解）
//   返回契约 return @(P);
//   变量契约 T x = @(P)(E);
//   编译期可折叠且为假 → 直接报错，不进 IR
// ------------------------------------------------------------

// 谓词里不许出现 @（防御性检查）
ls_bit64 contract_pred_has_at(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    or (ast_get_kind(p, node) == AST_CALL_CONTRACT) { return 1; };
    or (ast_get_kind(p, node) == AST_RETURN_CONTRACT) { return 1; };
    or (ast_get_kind(p, node) == AST_VAR_CONTRACT) { return 1; };
    // 表达式节点走 child1/2/3（不进 ast_children 数组）
    or (contract_pred_has_at(p, ast_get_child1(p, node)) == 1) { return 1; };
    or (contract_pred_has_at(p, ast_get_child2(p, node)) == 1) { return 1; };
    or (contract_pred_has_at(p, ast_get_child3(p, node)) == 1) { return 1; };
    return 0;
}
ls_bit64 contract_pred_is_foldable(IrBuilder *ib, ls_bit64 cond);


// 谓词能否编译期折叠（三个契约共用）
//   1 = 能折叠（不生成运行期守卫）
//   0 = 不能折叠（必须生成 IR_CONTRACT_CHECK）
// 判定：整数字面量比较，或两边都是 const
ls_bit64 contract_pred_is_foldable(IrBuilder *ib, ls_bit64 cond){
    Parser *p = ib.p;
    or (cond == 0) { return 0; };
    ls_bit64 ck = ast_get_kind(p, cond);
    or (ck == AST_INT_LIT) { return 1; };
    or (ck != AST_BINARY) { return 0; };
    ls_bit64 op = ast_get_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = ast_get_child1(p, cond);
    ls_bit64 r = ast_get_child2(p, cond);
    or (contract_pred_const_node_is_literal(p, l) == 0) { return 0; };
    or (contract_pred_const_node_is_literal(p, r) == 0) { return 0; };
    return 1;
}


// ============================================================
// v3.0 调用点契约 @fun(cond) 的 sema
//   谓词允许副作用。编译器只保证谓词在守卫点求值一次，
//   副作用发生几次、值怎么变，由程序员负责。
//   编译期可折叠时谓词不进入生成代码，副作用不发生；
//   不可折叠时运行期求值一次，副作用发生一次。
//   详见 agreement.md「谓词求值与副作用」。
// ============================================================
// IR 侧折叠判定：比较两侧都必须是整数字面量（不做符号表查询，最保守最可靠）
ls_bit64 contract_pred_operands_literal(Parser *p, ls_bit64 cond){
    ls_bit64 ck = ast_get_kind(p, cond);
    or (ck != AST_BINARY) { return 0; };
    ls_bit64 op = ast_get_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = ast_get_child1(p, cond);
    ls_bit64 r = ast_get_child2(p, cond);
    or (l == 0 || ast_get_kind(p, l) != AST_INT_LIT) { return 0; };
    or (r == 0 || ast_get_kind(p, r) != AST_INT_LIT) { return 0; };
    return 1;
}
ls_bit64 contract_pred_refs_any_of(Parser *p, ls_bit64 cond, ls_bit64 init);


ls_bit64 contract_pred_refs_any_of(Parser *p, ls_bit64 cond, ls_bit64 init){
    or (cond == 0) { return 0; };
    or (init == 0) { return 0; };
    or (contract_pred_has_at(p, cond) == 1) { return 0; };
    or (ast_get_kind(p, init) == AST_IDENT) {
        ls_bit64 np = ast_get_name_ptr(p, init);
        ls_bit64 nl = ast_get_name_len(p, init);
        return contract_pred_contains_ident(p, cond, np, nl);
    };
    or (contract_pred_contains_ident(p, cond,
                           ast_get_name_ptr(p, init),
                           ast_get_name_len(p, init)) == 1) { return 1; };
    or (contract_pred_refs_any_of(p, cond, ast_get_child1(p, init)) == 1) { return 1; };
    or (contract_pred_refs_any_of(p, cond, ast_get_child2(p, init)) == 1) { return 1; };
    return 0;
}
ls_bit64 contract_record_simple(IrBuilder *ib, ls_bit64 cond_ast, ls_bit64 target_ptr, ls_bit64 target_len, ls_bit64 ctype);


// ------------------------------------------------------------
// 契约 IR 区（横向分解）：返回契约 / 变量契约
//   ctype = 7 函数契约 @funA(传参)
//   ctype = 8 返回契约 return @(P);
//   ctype = 9 变量契约 T x = @(P)(E);
// 守卫统一走 IR_CONTRACT_CHECK；登记统一走 contract_record_simple → .proof
// ------------------------------------------------------------

// 返回契约 / 变量契约共用的登记（不带 msg 字段）
ls_bit64 contract_record_simple(IrBuilder *ib, ls_bit64 cond_ast,
                                ls_bit64 target_ptr, ls_bit64 target_len,
                                ls_bit64 ctype){
    Parser *p = ib.p;
    or (contract_switch_emit_enabled() == 0) { return 0; };

    ls_bit64 fid = ib.current_func;
    or (!(fid != 0xFFFF)) { return 0; };

    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnnc[] = fs.n_contracts;
    ls_bit64 nc = fnnc[fid];
    or (nc >= 32) { return 0; };

    ls_bit64 *cs_arr[] = fs.contracts_start;
    ls_bit64 cblk = cs_arr[fid];
    or (cblk == 0) {
        cblk = ls_alloc(2048);
        or (cblk == 0) { return 0; };
        cs_arr[fid] = cblk;
    };
    ls_bit64 *cb[] = cblk;

    ls_bit64 sb = util_strbuf_new();
    expr_to_str_buf(p, cond_ast, sb);
    ls_bit64 *sbp[] = sb;
    ls_bit64 cond_ptr = sbp[0];
    ls_bit64 cond_len = sbp[1];

    ls_bit64 cond_hash = 0;
    or (cond_len > 0) { cond_hash = util_hash_fnv1a_64(cond_ptr, cond_len); };

    // contract_hash = target + type + cond_text
    ls_bit64 ch = 14695981039346656037;
    ls_bit64 k = 0;
    loop (; k < target_len ; ; ;) {
        ch = ch ^ ls_char_at(target_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    }
    ch = ch ^ ctype;
    ch = ch * 1099511628211;
    k = 0;
    loop (; k < cond_len ; ; ;) {
        ch = ch ^ ls_char_at(cond_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    }

    cb[nc * 8 + 0] = ctype;
    cb[nc * 8 + 1] = cond_ptr;
    cb[nc * 8 + 2] = cond_len;
    cb[nc * 8 + 3] = target_ptr;
    cb[nc * 8 + 4] = target_len;
    cb[nc * 8 + 5] = cond_hash;
    cb[nc * 8 + 6] = ch;
    cb[nc * 8 + 7] = 0;

    fnnc[fid] = nc + 1;
    return 0;
}

// v3.1 strict-contract：递归扫描函数体，找契约节点
//   *out_call_c = 1 表示有函数契约 @f(...)
//   *out_ret_c  = 1 表示有返回契约 return @(P);
// 注意：表达式节点（BINARY/UNARY/CALL/ASSIGN 等）的子节点走 child1/2/3，
//       不进 ast_children_start 数组，所以要单独递归。
ls_bit64 contract_scan_in_body(Parser *p, ls_bit64 node,
                                ls_bit64 *out_call_c, ls_bit64 *out_ret_c){
    or (node == 0) { return 0; };
    ls_bit64 k = ast_get_kind(p, node);

    or (k == AST_CALL_CONTRACT) {
        ls_bit64 *oc[] = out_call_c;
        oc[0] = 1;
    };
    or (k == AST_RETURN_CONTRACT) {
        ls_bit64 *ort[] = out_ret_c;
        ort[0] = 1;
    };

    // 先走 children 数组（block/stmt 的语句列表、FUNC 的 PARAM 列表等）
    ls_bit64 n = ast_child_count(p, node);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        contract_scan_in_body(p, ast_child(p, node, i), out_call_c, out_ret_c);
        i = i + 1;
    }

    // 再走 child1/2/3（表达式节点、IF/FOR/OR_CHAIN 等）
    contract_scan_in_body(p, ast_get_child1(p, node), out_call_c, out_ret_c);
    contract_scan_in_body(p, ast_get_child2(p, node), out_call_c, out_ret_c);
    contract_scan_in_body(p, ast_get_child3(p, node), out_call_c, out_ret_c);

    return 0;
}

ls_bit64 contract_switch_check_enabled(){
    return g_contract_check;
}

ls_bit64 contract_switch_emit_enabled(){
    return g_contract_emit;
}

ls_bit64 contract_switch_get_check(Sema *s){
    or (s == 0) { return 0; };
    return s.check_contract;
}

ls_bit64 contract_switch_get_emit(Sema *s){
    // @no 时忽略 @yes_bin
    or (s == 0) { return 0; };
    or (s.check_contract == 0) { return 0; };
    return s.emit_contract;
}

ls_bit64 contract_switch_protocol_print_enabled(){
    return g_protocol_print;
}

ls_bit64 contract_switch_set_flags(Sema *s, ls_bit64 check, ls_bit64 emit){
    or (s == 0) { return 0; };
    s.check_contract = check;
    s.emit_contract = emit;
    g_contract_check = check;
    or (check != 0 && emit != 0) { g_contract_emit = 1; };
    or (check == 0 || emit == 0) { g_contract_emit = 0; };
    return 0;
}

ls_bit64 contract_switch_set_protocol_print(ls_bit64 on){
    or (on != 0) { g_protocol_print = 1; };
    or (on == 0) { g_protocol_print = 0; };
    return 0;
}

ls_bit64 contract_switch_set_strict(Sema *s, ls_bit64 strict){
    or (s == 0) { return 0; };
    or (strict != 0) { g_contract_strict = 1; };
    or (strict == 0) { g_contract_strict = 0; };
    return 0;
}

ls_bit64 contract_switch_strict_enabled(){
    return g_contract_strict;
}
ls_bit64 contract_var_build(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 name_ptr, ls_bit64 name_len);


// 变量契约 T x = @(P)(E);
//   调用前 var_array_struct_build_decl 已：登记 vreg → 求初始值写回
//   这里：求谓词（可引用 x）→ 不可折叠发守卫 → 登记
ls_bit64 contract_var_build(IrBuilder *ib, ls_bit64 ast_id,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    Parser *p = ib.p;
    ls_bit64 cond = ast_child(p, ast_id, 0);
    or (cond == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };

    ls_bit64 src = expr_build(ib, cond);
    or (src < 0) { return 0 - 1; };

    or (contract_pred_is_foldable(ib, cond) == 0) {
        ls_bit64 sb = util_strbuf_new();
        expr_to_str_buf(p, cond, sb);
        ls_bit64 *sbp[] = sb;
        // 变量契约失败：没有返回值可退 → ls_exit(1)（imm = -1）
        ir_emit_contract_check(ib, ib.current_func, src, 0,
                                  sbp[0], sbp[1], 0 - 1);
    };

    contract_record_simple(ib, cond, name_ptr, name_len, 9);
    return 0;
}
ls_bit64 contract_var_check(Sema *s, Parser *p, ls_bit64 cid, ls_bit64 name_ptr, ls_bit64 name_len);


// 变量契约：T x = @(P)(E);   （已在外部 symtab_insert 登记 x）
ls_bit64 contract_var_check(Sema *s, Parser *p, ls_bit64 cid,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 cond = ast_child(p, cid, 0);
    or (cond == 0) {
        err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                       "变量契约缺少谓词", 24);
        return 0;
    };

    or (contract_pred_has_at(p, cond) == 1) {
        err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                       "谓词内不能出现 @", 23);
        return 0;
    };

    // 谓词引用校验：
    //   无初始值 T x = @(P);        → 谓词必须引用 x 自己
    //   有初始值 T x = @(P)(E);     → 谓词必须引用 E 里出现的某个变量
    ls_bit64 init_node = ast_child(p, cid, 1);
    or (init_node == 0) {
        or (contract_pred_contains_ident(p, cond, name_ptr, name_len) == 0) {
            err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                           "变量契约的谓词必须引用被声明变量", 48);
            return 0;
        };
    };
    or (init_node != 0) {
        // 纯字面量谓词（可折叠）不受引用约束，交给下面的折叠检查
        ls_bit64 foldable0 = 0;
        ls_bit64 fold_val0 = 0;
        operator_fold_pred_literal(s, p, cond, &foldable0, &fold_val0);
        // v3.1：有初始值时，谓词引用 x 自身也合法。
        // x 已在 var_array_struct_check_decl_local 里 symtab_insert 登记过，
        // 谓词可以在 x 求值后检查 x 的值（如 T v = @(v < 37)(a[id]);）。
        // 规则从「必须引用 E 里变量」放宽为「引用 x 自身 OR E 里变量」。
        ls_bit64 refs_self = contract_pred_contains_ident(p, cond, name_ptr, name_len);
        ls_bit64 refs_init = contract_pred_refs_any_of(p, cond, init_node);
        or (foldable0 == 0 && refs_self == 0 && refs_init == 0) {
            err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                           "变量契约的谓词必须引用初始值里的变量", 54);
            return 0;
        };
        or (foldable0 == 1 && fold_val0 == 0) {
            err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                           "变量契约违反：初始值在编译期求值不满足条件", 63);
            return 0;
        };
    };

    ls_bit64 ck = ast_get_kind(p, cond);
    ls_bit64 ok = 0;
    or (ck == AST_BINARY && operator_is_cmp_op(ast_get_op(p, cond)) == 1) { ok = 1; };
    or (ck == AST_CALL && operator_is_bool_pred_call(s, p, cond) == 1) { ok = 1; };
    or (ok == 0) {
        err_sema_add(s, ast_get_line(p, cid), ast_get_col(p, cid),
                       "变量契约的谓词形态不合法：只允许单一比较或布尔返回函数调用", 87);
        return 0;
    };

    expr_check(s, p, cond);

    // 初始值也要检查
    ls_bit64 init = ast_child(p, cid, 1);
    or (init != 0) { expr_check(s, p, init); };
    return 0;
}
ls_bit64 contract_var_parse(Parser *p);


// 变量契约：'=' 已消费，tok_cur_kind == TOK_AT
//   T x = @(P)(E);   初始值必须用括号包住
//   T x = @(P);      无初始值（依赖形参）
ls_bit64 contract_var_parse(Parser *p){
    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col  = tok_cur_col(p);
    ls_bit64 cond = contract_parse_at_cond(p);
    or (cond == 0) { return 0; };

    ls_bit64 init = 0;
    or (tok_cur_kind(p) == TOK_LPAREN) {
        tok_advance(p);
        init = expr_parse(p);
        or (init == 0) { return 0; };
        or (tok_cur_kind(p) != TOK_RPAREN) {
            err_parser_set_ex(p, tok_cur_line(p), tok_cur_col(p),
                         "变量契约的初始值缺少 ')'", 34,
                         "正确写法：T x = @(条件)(初始值);", 42);
            return 0;
        };
        tok_advance(p);
    };

    ls_bit64 nid = ast_new(p, AST_VAR_CONTRACT, line, col);
    ast_add_child(p, nid, cond);
    or (init != 0) { ast_add_child(p, nid, init); };
    ast_set_flags(p, nid, AST_FLAG_CONTRACT_RUNTIME);
    return nid;
}


/*
 * 区 15：中间表示发射
 * 边界：IrBuilder 生命周期、SoA 扩容、vreg/label 分配、指令发射、IR dump、模块级变量登记
 * 前缀：ir_，跨类：无（IR 层内部，被 flow_ 调用）
 */


// 内部：把 inst 挂到 fn.head/tail（照 C 版 append_inst）
ls_bit64 ir_append_inst(IrBuilder *ib, ls_bit64 fid, ls_bit64 inst_idx){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnh[] = fs.head;
    ls_bit64 *fnt[] = fs.tail;

    IrInstSoA *is = ib.insts;
    ls_bit64 *next[] = is.next;

    // inst->next = NULL（0）
    next[inst_idx] = 0;

    or (fnh[fid] == 0) {
        fnh[fid] = inst_idx;
        fnt[fid] = inst_idx;
    };
    or (fnh[fid] != 0) {
        ls_bit64 old_tail = fnt[fid];
        or (old_tail == inst_idx) { return inst_idx; };
        next[old_tail] = inst_idx;
        fnt[fid] = inst_idx;
    };
    return inst_idx;
}









// 创建 IrBuilder（初始化所有 SoA）
IrBuilder *ir_builder_new(ls_bit64 init_cap){
    ls_mem *ibm = ls_alloc_p(512);
    IrBuilder *ib = ibm;

    // ===== 3 个 SoA =====
    ls_mem *mm = ls_alloc_p(512);
    ib.modules = mm;
    ls_mem *fm = ls_alloc_p(512);
    ib.funcs = fm;
    ls_mem *im = ls_alloc_p(512);
    ib.insts = im;

    ls_bit64 bytes = init_cap * 8;

    // ===== IrModuleSoA =====
    IrModuleSoA *ms = ib.modules;
    ms.name_ptr     = ls_alloc_p(bytes);
    ms.name_len     = ls_alloc_p(bytes);
    ms.funcs_start  = ls_alloc_p(bytes);
    ms.funcs_count  = ls_alloc_p(bytes);
    ms.n_modules    = 0;
    ms.cap_modules  = init_cap;

    // 模块级变量（.data）：每模块 128 个槽
    ls_bit64 gbytes = init_cap * 128 * 8;
    ms.g_names_ptr  = ls_alloc_p(gbytes);
    ms.g_names_len  = ls_alloc_p(gbytes);
    ms.g_sizes      = ls_alloc_p(gbytes);
    ms.g_has_init   = ls_alloc_p(gbytes);
    ms.g_init_vals  = ls_alloc_p(gbytes);
    ms.g_counts     = ls_alloc_p(bytes);

    // ===== IrFuncSoA =====
    IrFuncSoA *fs = ib.funcs;
    fs.name_ptr             = ls_alloc_p(bytes);
    fs.name_len             = ls_alloc_p(bytes);
    fs.n_params             = ls_alloc_p(bytes);
    fs.n_locals             = ls_alloc_p(bytes);
    fs.next_vreg            = ls_alloc_p(bytes);
    fs.next_label           = ls_alloc_p(bytes);
    fs.head                 = ls_alloc_p(bytes);
    fs.tail                 = ls_alloc_p(bytes);
    fs.n_contracts          = ls_alloc_p(bytes);
    fs.func_sig_hash        = ls_alloc_p(bytes);
    fs.vreg_sizes_start     = ls_alloc_p(bytes);
    fs.vreg_is_float_start  = ls_alloc_p(bytes);
    fs.vreg_is_unsigned_start = ls_alloc_p(bytes);
    fs.vreg_width_start     = ls_alloc_p(bytes);
    fs.contracts_start      = ls_alloc_p(bytes);
    fs.n_funcs              = 0;
    fs.cap_funcs            = init_cap;
    fs.vreg_sizes_cap       = VREG_CAP;

    // ===== IrInstSoA =====
    // 注意：n_insts 从 0 起，但 inst 索引从 1 起用，所以 cap 要 +1
    IrInstSoA *is = ib.insts;
    ls_bit64 icap = init_cap + 1;
    ls_bit64 ibytes = icap * 8;
    is.op        = ls_alloc_p(ibytes);
    is.dst       = ls_alloc_p(ibytes);
    is.src1      = ls_alloc_p(ibytes);
    is.src2      = ls_alloc_p(ibytes);
    is.imm       = ls_alloc_p(ibytes);
    is.label_ptr = ls_alloc_p(ibytes);
    is.label_len = ls_alloc_p(ibytes);
    is.next      = ls_alloc_p(ibytes);
    is.n_insts   = 0;
    is.cap_insts = icap;

    // ===== 其他 =====
    ib.init_cap             = init_cap;
    ib.st                   = 0;

    // var_map / scope 初始化
    ib.p = 0;
    ib.var_name_ptr = 0;
    ib.var_name_len = 0;
    ib.var_vreg = 0;
    ib.var_struct_sym = 0;
    ib.var_is_pointer = 0;
    ib.var_n_dims = 0;
    ib.var_dims_start = 0;
    ib.var_elem_size = 0;
    ib.n_vars = 0;
    ib.cap_vars = 0;
    
    ib.scope_var_start = 0;
    ib.scope_var_end = 0;
    ib.n_scopes = 0;
    ib.cap_scopes = 0;

    ib.current_func         = 65535;
    ib.current_func_node    = 0;
    ib.current_label        = 0;
    ib.or_chain_end_label   = 65535;
    ib.or_chain_next_label  = 65535;
    ib.loop_end_label       = 65535;
    ib.status               = 0;
    ib.err_msg_ptr          = 0;
    ib.err_msg_len          = 0;

    return ib;
}

// 单函数 dump（照 C 版 ir_dump_func）
ls_bit64 ir_dump_func(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[]  = fs.name_ptr;
    ls_bit64 *fnl[]  = fs.name_len;
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 *fnh[]  = fs.head;

    // "func NAME (n_params=N, n_vregs=V, n_labels=L)\n"
    ls_emit_print_str("func ");
    ls_print_str(fnp[fid], fnl[fid]);
    ls_emit_print_str(" (n_params=");
    ir_dump_int(fnp2[fid]);
    ls_emit_print_str(", n_vregs=");
    ir_dump_int(fnv[fid]);
    ls_emit_print_str(", n_labels=");
    ir_dump_int(fnlb[fid]);
    ls_emit_print_str(")");
    ls_print_ln();

    // 遍历 inst 链表
    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;

    ls_bit64 cur = fnh[fid];
    loop (; cur != 0 ; ; ;) {
        ir_dump_inst(ib, cur);
        cur = next_arr[cur];
    }

    ls_print_ln();
    return 0;
}

// 单条指令 dump（照 C 版 ir_dump_inst + 补 default 分支）
ls_bit64 ir_dump_inst(IrBuilder *ib, ls_bit64 inst_idx){
    or (inst_idx == 0) { return 0; };

    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[]        = is.op;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;

    ls_bit64 op       = op_arr[inst_idx];
    ls_bit64 dst = dst_arr[inst_idx];
    // 自举坑：
    // 早期 src1/src2 用 -1 当「无」的哨兵，但 ls_bit64 无符号，`src1 < 0`
    // 恒假 → IR_MOV 永远走「有 src1」分支，imm 整段被跳过，表现为
    // 「所有整数字面量编译成 0」。
    // 现方案：哨兵 = BUILD_ERR（0xFFFFFFFFFFFFFFFF），判断 = `== BUILD_ERR`。
    // ⚠️ imm 不是哨兵字段（0 是合法立即数），判「有无操作数」只看 src1/src2。
    ls_bit64 src1 = src1_arr[inst_idx];
    ls_bit64 src2 = src2_arr[inst_idx];
    ls_bit64 imm      = imm_arr[inst_idx];  // ⚠️ 不是哨兵：0 是合法立即数/label/param，判有无只看 src1/src2
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64 lbl_len  = label_len_arr[inst_idx];

    // "  %-12s"：2 空格 + op 名 + 右填充到 12
    ls_emit_print_str("  ");
    ls_bit64 op_ptr = ir_op_name_ptr(op);
    ls_bit64 op_len = ir_op_name_len(op);
    ls_print_str(op_ptr, op_len);
    or (op_len < 12) {
        ir_dump_pad(12 - op_len);
    };
    or (op_len >= 12) {
        ir_dump_pad(1);
    };

    // ===== 按 op dump =====
    or (op == 0) {    // NOP
        or (1) { ls_emit_print_str("nop"); };
    }

    or (op == 50) {   // CONTRACT_CHECK（调用点契约守卫）
        ls_emit_print_str("v");
        ir_dump_int(src2);
        ls_emit_print_str(" if proto ");
        or (lbl_ptr != 0) { ls_print_str(lbl_ptr, lbl_len); };
        ls_emit_print_str("(cond=v");
        ir_dump_int(src1);
        ls_emit_print_str(")");
    }

    or (op == 1) {    // MOV
        or (src1 != BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(dst);
            ls_emit_print_str(" = v");
            ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(dst);
            ls_emit_print_str(" = ");
            ir_dump_int(imm);
        };
    }
    or (op == 2) {    // LOAD
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = *v");
        ir_dump_int(src1);
    }
    or (op == 3) {    // STORE
        ls_emit_print_str("*v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
    }
    or (op == 4) {    // ADDR
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = &v");
        ir_dump_int(src1);
    }
    or (op == 5) {    // ADD
        ls_emit_print_str("v");
        ir_dump_int(dst);
        or (src2 != BUILD_ERR) {
            ls_emit_print_str(" = v");
            ir_dump_int(src1);
            ls_emit_print_str(", v");
            ir_dump_int(src2);
        };
        or (src2 == BUILD_ERR) {
            ls_emit_print_str(" = v");
            ir_dump_int(src1);
            ls_emit_print_str(" + ");
            ir_dump_int(imm);
        };
    }
    or (op == 6) {    // SUB
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 7) {    // MUL
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 8) {    // DIV
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 9) {    // MOD
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 10) {   // NEG
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = -v");
        ir_dump_int(src1);
    }
    // ===== 浮点（C 版走 default，补）=====
    or (op == 11) {   // MOV_F
        or (src1 != BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(dst);
            ls_emit_print_str(" = v");
            ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(dst);
            ls_emit_print_str(" = ");
            ls_print_str(lbl_ptr, lbl_len);
        };
    }
    or (op == 12) {   // ADD_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 13) {   // SUB_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 14) {   // MUL_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 15) {   // DIV_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 16) {   // F2I
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = (int)v");
        ir_dump_int(src1);
    }
    or (op == 17) {   // CMP_EQ_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 18) {   // CMP_NE_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 19) {   // CMP_LT_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 20) {   // CMP_GT_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 21) {   // CMP_LE_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 22) {   // CMP_GE_F
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    // ===== 位运算（C 版走 default，补）=====
    or (op == 23) {   // AND
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 24) {   // OR
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 25) {   // XOR
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 26) {   // NOT
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = ~v");
        ir_dump_int(src1);
    }
    or (op == 27) {   // SHL
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 28) {   // SHR
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    // ===== 比较 =====
    or (op == 29) {   // CMP_EQ
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 30) {   // CMP_NE
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 31) {   // CMP_LT
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 32) {   // CMP_GT
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 33) {   // CMP_LE
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    or (op == 34) {   // CMP_GE
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ir_dump_int(src1);
        ls_emit_print_str(", v");
        ir_dump_int(src2);
    }
    // ===== 控制流 =====
    or (op == 35) {   // LABEL
        ls_emit_print_str(".L");
        ir_dump_int(imm);
        ls_emit_print_str(":");
    }
    or (op == 36) {   // JUMP
        ls_emit_print_str(".L");
        ir_dump_int(imm);
    }
    or (op == 37) {   // JUMP_IF
        ls_emit_print_str("v");
        ir_dump_int(src1);
        ls_emit_print_str(", .L");
        ir_dump_int(imm);
    }
    or (op == 38) {   // JUMP_IF_NOT
        ls_emit_print_str("!v");
        ir_dump_int(src1);
        ls_emit_print_str(", .L");
        ir_dump_int(imm);
    }
    // ===== 函数 =====
    or (op == 39) {   // PARAM
        ls_emit_print_str("param[");
        ir_dump_int(imm);
        ls_emit_print_str("] = v");
        ir_dump_int(src1);
    }
    or (op == 40) {   // CALL
        or (dst != BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(dst);
            ls_emit_print_str(" = call ");
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str("?");
            };
        };
        or (dst == BUILD_ERR) {
            ls_emit_print_str("call ");
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str("?");
            };
        };
    }
    or (op == 41) {   // RET
        or (src1 != BUILD_ERR) {
            ls_emit_print_str("v");
            ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str("void");
        };
    }
    // ===== STR（C 版走 default，补）=====
    or (op == 42) {   // STR
        ls_emit_print_str("v");
        ir_dump_int(dst);
        ls_emit_print_str(" = \"");
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str(lbl_ptr, lbl_len);
        };
        ls_emit_print_str("\"");
    }
    // 兜底（不该走到，43 个 op 全覆盖了）
    or (1) {
        ls_emit_print_str("? (op=");
        ir_dump_int(op);
        ls_emit_print_str(")");
    };

    ls_print_ln();
    return 0;
}

// 输出整数（含负数，dst/src1/src2 可能是 -1）
ls_bit64 ir_dump_int(ls_bit64 x){
    or (x < 0) {
        ls_emit_print_str("-");
        ls_print_int(0 - x);
        return 0;
    };
    ls_print_int(x);
    return 0;
}


// 整模块 dump（照 C 版 ir_dump_module）
ls_bit64 ir_dump_module(IrBuilder *ib, ls_bit64 mid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mnp[] = ms.name_ptr;
    ls_bit64 *mnl[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // "module NAME (n_funcs=N)\n\n"
    ls_emit_print_str("module ");
    ls_print_str(mnp[mid], mnl[mid]);
    ls_emit_print_str(" (n_funcs=");
    ir_dump_int(mfc[mid]);
    ls_emit_print_str(")");
    ls_print_ln();
    ls_print_ln();

    // 遍历 func（funcs_start 到 funcs_start+count）
    ls_bit64 start = mfs[mid];
    ls_bit64 cnt   = mfc[mid];
    ls_bit64 i = 0;
    loop (; i < cnt ; ; ;) {
        ir_dump_func(ib, start + i);
        i = i + 1;
    }
    return 0;
}

// 输出 n 个空格（模拟 fprintf("%-12s") 的右填充）
ls_bit64 ir_dump_pad(ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_emit_print_str(" ");
        i = i + 1;
    }
    return 0;
}

// 发射一条指令（照 C 版 ir_emit）
ls_bit64 ir_emit(IrBuilder *ib, ls_bit64 fid, ls_bit64 op){
    ls_bit64 idx = ir_inst_new(ib);
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[] = is.op;
    op_arr[idx] = op;
    return ir_append_inst(ib, fid, idx);
}

// 发射立即数加法（照 C 版 ir_emit_add_imm）
ls_bit64 ir_emit_add_imm(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 dst, ls_bit64 src1, ls_bit64 imm_val){
    ls_bit64 idx = ir_emit(ib, fid, IR_ADD);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = BUILD_ERR;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射取地址（照 C 版 ir_emit_addr）
ls_bit64 ir_emit_addr(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, IR_ADDR);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射二元指令（照 C 版 ir_emit_binary）
ls_bit64 ir_emit_binary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                           ls_bit64 dst, ls_bit64 src1, ls_bit64 src2){
    ls_bit64 idx = ir_emit(ib, fid, op);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = src2;
    return idx;
}

// 发射调用（照 C 版 ir_emit_call）
ls_bit64 ir_emit_call(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 fname_ptr, ls_bit64 fname_len){
    ls_bit64 idx = ir_emit(ib, fid, IR_CALL);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    imm_arr[idx]       = 0;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// v3.0：调用点契约守卫
//   src1 = 条件 vreg，src2 = 传参 vreg
//   label_ptr/len = 函数名（报错消息用），imm = 谓词文本 hash
ls_bit64 ir_emit_contract_check(IrBuilder *ib, ls_bit64 fid,
                                   ls_bit64 cond_v, ls_bit64 arg_v,
                                   ls_bit64 fname_ptr, ls_bit64 fname_len,
                                   ls_bit64 cond_hash){
    ls_bit64 idx = ir_emit(ib, fid, IR_CONTRACT_CHECK);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    ls_bit64 *imm_arr[]       = is.imm;
    src1_arr[idx]      = cond_v;
    src2_arr[idx]      = arg_v;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    imm_arr[idx]       = cond_hash;
    return idx;
}

// 发射浮点二元指令（照 C 版 ir_emit_float_binary）
ls_bit64 ir_emit_float_binary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                                 ls_bit64 dst, ls_bit64 src1, ls_bit64 src2){
    return ir_emit_binary(ib, fid, op, dst, src1, src2);
}

// 发射浮点常量（照 C 版 ir_emit_float_const）
// 文本存 label_ptr/len，codegen 用 strtod 转 double
ls_bit64 ir_emit_float_const(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 dst, ls_bit64 text_ptr, ls_bit64 text_len){
    ls_bit64 idx = ir_emit(ib, fid, IR_MOV_F);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    src1_arr[idx]      = BUILD_ERR;
    label_ptr_arr[idx] = text_ptr;
    label_len_arr[idx] = text_len;
    return idx;
}

// 发射浮点复制（照 C 版 ir_emit_float_mov）
ls_bit64 ir_emit_float_mov(IrBuilder *ib, ls_bit64 fid,
                              ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, IR_MOV_F);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射浮点转整数（照 C 版 ir_emit_float_to_int）
ls_bit64 ir_emit_float_to_int(IrBuilder *ib, ls_bit64 fid,
                                 ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, IR_F2I);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 模块级变量地址：dst = &label（照 C 版 ir_emit_global）
ls_bit64 ir_emit_global(IrBuilder *ib, ls_bit64 fid,
                           ls_bit64 dst, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 idx = ir_emit(ib, fid, IR_GLOBAL);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = name_ptr;
    label_len_arr[idx] = name_len;
    return idx;
}

// 发射整数转浮点（I2F）
ls_bit64 ir_emit_int_to_float(IrBuilder *ib, ls_bit64 fid,
                                 ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, IR_I2F);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射跳转（照 C 版 ir_emit_jump）
ls_bit64 ir_emit_jump(IrBuilder *ib, ls_bit64 fid, ls_bit64 label){
    ls_bit64 idx = ir_emit(ib, fid, IR_JUMP);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(cond)（照 C 版 ir_emit_jump_if）
ls_bit64 ir_emit_jump_if(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 cond, ls_bit64 label){
    ls_bit64 idx = ir_emit(ib, fid, IR_JUMP_IF);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(!cond)（照 C 版 ir_emit_jump_if_not）
ls_bit64 ir_emit_jump_if_not(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 cond, ls_bit64 label){
    ls_bit64 idx = ir_emit(ib, fid, IR_JUMP_IF_NOT);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射标签（照 C 版 ir_emit_label）
ls_bit64 ir_emit_label(IrBuilder *ib, ls_bit64 fid, ls_bit64 label){
    ls_bit64 idx = ir_emit(ib, fid, IR_LABEL);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

ls_bit64 ir_emit_load(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 addr){
    return ir_emit_load_width(ib, fid, dst, addr, 8);
}

ls_bit64 ir_emit_load_width(IrBuilder *ib, ls_bit64 fid,
                               ls_bit64 dst, ls_bit64 addr, ls_bit64 width){
    ls_bit64 idx = ir_emit(ib, fid, IR_LOAD);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = addr;
    imm_arr[idx] = width;
    return idx;
}

ls_bit64 ir_emit_mov(IrBuilder *ib, ls_bit64 fid,
                        ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, IR_MOV);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    imm_arr[idx] = 0;
    return idx;
}

// 发射立即数移动（照 C 版 ir_emit_mov_imm）
ls_bit64 ir_emit_mov_imm(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 dst, ls_bit64 imm_val){
    ls_bit64 idx = ir_emit(ib, fid, IR_MOV);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = BUILD_ERR;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射参数（照 C 版 ir_emit_param）
ls_bit64 ir_emit_param(IrBuilder *ib, ls_bit64 fid,
                          ls_bit64 idx_param, ls_bit64 src){
    ls_bit64 idx = ir_emit(ib, fid, IR_PARAM);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = src;
    imm_arr[idx] = idx_param;
    return idx;
}

// 发射协议打印（src1 = 传参值 vreg，label = 被调函数名，imm = 传参序号）
ls_bit64 ir_emit_protocol_print(IrBuilder *ib, ls_bit64 fid,
                                   ls_bit64 src, ls_bit64 fname_ptr,
                                   ls_bit64 fname_len, ls_bit64 arg_idx){
    ls_bit64 idx = ir_emit(ib, fid, IR_PROTOCOL_PRINT);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    src1_arr[idx]      = src;
    imm_arr[idx]       = arg_idx;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// 发射返回（照 C 版 ir_emit_ret）
// src = -1 表示 void
ls_bit64 ir_emit_ret(IrBuilder *ib, ls_bit64 fid, ls_bit64 src){
    ls_bit64 idx = ir_emit(ib, fid, IR_RET);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[idx] = src;
    return idx;
}

// 发射无操作数指令（照 C 版 ir_emit_simple）
ls_bit64 ir_emit_simple(IrBuilder *ib, ls_bit64 fid, ls_bit64 op){
    return ir_emit(ib, fid, op);
}

ls_bit64 ir_emit_store(IrBuilder *ib, ls_bit64 fid,
                          ls_bit64 addr, ls_bit64 val){
    return ir_emit_store_width(ib, fid, addr, val, 8);
}

ls_bit64 ir_emit_store_width(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 addr, ls_bit64 val, ls_bit64 width){
    ls_bit64 idx = ir_emit(ib, fid, IR_STORE);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = addr;
    src1_arr[idx] = val;
    imm_arr[idx] = width;
    return idx;
}

// 发射字符串常量（照 C 版 ir_emit_str）
// 文本存 label_ptr/len，转义由调用方处理
ls_bit64 ir_emit_str(IrBuilder *ib, ls_bit64 fid,
                        ls_bit64 dst, ls_bit64 str_ptr, ls_bit64 str_len){
    ls_bit64 idx = ir_emit(ib, fid, IR_STR);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = str_ptr;
    label_len_arr[idx] = str_len;
    return idx;
}

// 前置声明：ir_emit_trunc 里要标 vreg 无符号位，定义在文件更后面
ls_bit64 ir_vreg_set_unsigned(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 v);

// 发射寄存器移动（照 C 版 ir_emit_mov）
// TRUNC：按宽度截断/扩展。imm=宽度字节, src2=有符号(1)/零扩展(0)
ls_bit64 ir_emit_trunc(IrBuilder *ib, ls_bit64 fid, ls_bit64 dst,
                          ls_bit64 src1, ls_bit64 width, ls_bit64 is_signed){
    ls_bit64 idx = ir_emit(ib, fid, IR_TRUNC);
    or (idx == 0) { return 0; };
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = is_signed;
    imm_arr[idx] = width;
    /* ★ 2026-12-05（对齐 C 版 codegen_x86_64.c:2860 左右：比较/右移按 vreg 符号性选 setcc）
       截断/零扩展后目标 vreg 的「值」已是无符号语义（高位清零），
       必须把 dst 的 vreg 标成无符号，否则后续比较会走 setge（有符号）→ 符号位被当符号。
       实测踩坑：ENSURE:(r >= 0) 里 r=0-a，r 的 vreg 是 SUB 结果继承形参 a 的无符号位，
       但 is_signed 扩展后 dst 没标无符号 → `r >= 0` 变成 setge → 恒真 → 契约永不触发。 */
    or (is_signed == 0) {
        ir_vreg_set_unsigned(ib, fid, dst, 1);
    };
    return idx;
}

// 发射一元指令（照 C 版 ir_emit_unary）
ls_bit64 ir_emit_unary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                          ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ir_emit(ib, fid, op);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 懒分配每函数的附加块（which: 0=vreg_sizes 1=vreg_is_float 2=vreg_is_unsigned 3=vreg_width）
// 三张表统一按 VREG_CAP 长度分配（VREG_BLOCK_BYTES = 65536）。
// ★ 大工程（main.ls 自身近万函数）必须懒分配，否则 万 × 192KB 会耗尽分配器。
ls_bit64 ir_func_alloc_block(IrBuilder *ib, ls_bit64 fid, ls_bit64 which){
    IrFuncSoA *fs = ib.funcs;
    ls_mem *nb = ls_alloc_p(VREG_BLOCK_BYTES);
    or (nb == 0) {
        or (!(ib.status && IB_ERR_BUILD_FUNC)){ib.status = ib.status | IB_ERR_BUILD_FUNC;};
        return 0;
    };
    ls_bit64 i = 0;
    loop (; i < VREG_CAP ; ; ;) {
        ls_bit64 *bp[] = nb;
        bp[i] = 0;
        i = i + 1;
    }
    or (which == 0) {
        ls_bit64 *fnvs[] = fs.vreg_sizes_start;
        fnvs[fid] = nb;
    };
    or (which == 1) {
        ls_bit64 *fnvf[] = fs.vreg_is_float_start;
        fnvf[fid] = nb;
    };
    or (which == 2) {
        ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
        fnuu[fid] = nb;
    };
    or (which == 3) {
        ls_bit64 *fnw[] = fs.vreg_width_start;
        fnw[fid] = nb;
    };
    return 0;
}


// 创建 IrFunc（返回 func 索引）
// 语义照 C 版 ls_ir_func_create：
//   next_vreg=0, next_label=0, head=0, tail=0, n_contracts=0, func_sig_hash=0
//   vreg_sizes 块 8192 字节全 0
//   vreg_is_float 块 8192 字节全 0
//   contracts 块 2048 字节全 0
ls_bit64 ir_func_create(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len, ls_bit64 n_params){
    ir_func_ensure_cap(ib);

    IrFuncSoA *fs = ib.funcs;
    ls_bit64 fid = fs.n_funcs;

    // 先取所有字段到局部变量（无名语言规则：不能 ib.fs[i]）
    ls_bit64 *fnp[]   = fs.name_ptr;
    ls_bit64 *fnl[]   = fs.name_len;
    ls_bit64 *fnp2[]  = fs.n_params;
    ls_bit64 *fnl2[]  = fs.n_locals;
    ls_bit64 *fnv[]   = fs.next_vreg;
    ls_bit64 *fnlb[]  = fs.next_label;
    ls_bit64 *fnh[]   = fs.head;
    ls_bit64 *fnt[]   = fs.tail;
    ls_bit64 *fnnc[]  = fs.n_contracts;
    ls_bit64 *fnsh[]  = fs.func_sig_hash;
    ls_bit64 *fnvs[]  = fs.vreg_sizes_start;
    ls_bit64 *fnvf[]  = fs.vreg_is_float_start;
    ls_bit64 *fnuu[]  = fs.vreg_is_unsigned_start;
    ls_bit64 *fnc[]   = fs.contracts_start;

    fnp[fid]  = name_ptr;
    fnl[fid]  = name_len;
    fnp2[fid] = n_params;
    fnl2[fid] = 0;
    fnv[fid]  = 0;
    fnlb[fid] = 0;
    fnh[fid]  = 0;
    fnt[fid]  = 0;
    fnnc[fid] = 0;
    fnsh[fid] = 0;

    // vreg 附属块全部懒分配（默认 NULL = 全 0 / 全有符号）
    // 大工程（main.ls 自身近万函数）若每函数预分配 8192×3 会耗尽分配器
    fnvs[fid] = 0;   // vreg_sizes
    fnvf[fid] = 0;   // vreg_is_float
    fnuu[fid] = 0;   // vreg_is_unsigned
    fnc[fid]  = 0;   // contracts

    fs.n_funcs = fid + 1;
    return fid;
}

// 扩容：IrFunc SoA（ir_func_create 内部调用）
ls_bit64 ir_func_ensure_cap(IrBuilder *ib){
    IrFuncSoA *fs = ib.funcs;
    or (fs.n_funcs < fs.cap_funcs) { return 0; };
    ls_bit64 new_cap = fs.cap_funcs * 2;
    ls_bit64 old_bytes = fs.cap_funcs * 8;
    ls_bit64 new_bytes = new_cap * 8;

    fs.name_ptr             = util_arr_grow_persistent(fs.name_ptr,             old_bytes, new_bytes);
    fs.name_len             = util_arr_grow_persistent(fs.name_len,             old_bytes, new_bytes);
    fs.n_params             = util_arr_grow_persistent(fs.n_params,             old_bytes, new_bytes);
    fs.n_locals             = util_arr_grow_persistent(fs.n_locals,             old_bytes, new_bytes);
    fs.next_vreg            = util_arr_grow_persistent(fs.next_vreg,            old_bytes, new_bytes);
    fs.next_label           = util_arr_grow_persistent(fs.next_label,           old_bytes, new_bytes);
    fs.head                 = util_arr_grow_persistent(fs.head,                 old_bytes, new_bytes);
    fs.tail                 = util_arr_grow_persistent(fs.tail,                 old_bytes, new_bytes);
    fs.n_contracts          = util_arr_grow_persistent(fs.n_contracts,          old_bytes, new_bytes);
    fs.func_sig_hash        = util_arr_grow_persistent(fs.func_sig_hash,        old_bytes, new_bytes);
    fs.vreg_sizes_start     = util_arr_grow_persistent(fs.vreg_sizes_start,     old_bytes, new_bytes);
    fs.vreg_is_float_start  = util_arr_grow_persistent(fs.vreg_is_float_start,  old_bytes, new_bytes);
    fs.vreg_is_unsigned_start = util_arr_grow_persistent(fs.vreg_is_unsigned_start, old_bytes, new_bytes);
    fs.vreg_width_start     = util_arr_grow_persistent(fs.vreg_width_start,     old_bytes, new_bytes);
    fs.contracts_start      = util_arr_grow_persistent(fs.contracts_start,      old_bytes, new_bytes);
    fs.cap_funcs = new_cap;
    return 0;
}

// ============================================================
// IrBuilder 生命周期 / 扩容
//
// 语义严格照 C 版 src/ir/ir.c：
//   ls_ir_module_create  → ir_module_create
//   ls_ir_func_create    → ir_func_create
//   ir_emit 的 append → ir_inst_ensure_cap（append 前调）
//   扩容逻辑             → ir_func_ensure_cap / ir_inst_ensure_cap
//
// 无名语言 SoA 写法：
//   - "ib.field[i]" 非法 → "ls_bit64 *f[] = ib.field; f[i] = ..."
//   - 不用 {0,0,...} 初始化列表 → 循环清零
// ============================================================

// 扩容：IrInst 池（append 前调用）
ls_bit64 ir_inst_ensure_cap(IrBuilder *ib){
    IrInstSoA *is = ib.insts;
    or (is.n_insts + 1 < is.cap_insts) { return 0; };
    ls_bit64 new_cap = is.cap_insts * 2;
    ls_bit64 old_bytes = is.cap_insts * 8;
    ls_bit64 new_bytes = new_cap * 8;

    is.op        = util_arr_grow_persistent(is.op,        old_bytes, new_bytes);
    is.dst       = util_arr_grow_persistent(is.dst,       old_bytes, new_bytes);
    is.src1      = util_arr_grow_persistent(is.src1,      old_bytes, new_bytes);
    is.src2      = util_arr_grow_persistent(is.src2,      old_bytes, new_bytes);
    is.imm       = util_arr_grow_persistent(is.imm,       old_bytes, new_bytes);
    is.label_ptr = util_arr_grow_persistent(is.label_ptr, old_bytes, new_bytes);
    is.label_len = util_arr_grow_persistent(is.label_len, old_bytes, new_bytes);
    is.next      = util_arr_grow_persistent(is.next,      old_bytes, new_bytes);
    is.cap_insts = new_cap;
    return 0;
}




// ============================================================
// IR 指令发射器（28 个函数）
//
// 语义严格照 C 版 src/ir/ir.c：
//   ir_emit       → ir_emit
//   ir_emit_simple → ir_emit_simple
//   ...
//
// 无名语言 SoA 写法：
//   - inst 索引从 1 起（0 = NULL）
//   - "ib.x[i]" 非法 → "ls_bit64 *f[] = ib.x; f[i] = ..."
//   - "p.x.y" 非法 → 先取字段到局部
//   - 不用 {0,0,...} 初始化列表 → 循环清零
// ============================================================

// 内部：分配一个空 inst，返回 inst 索引
// 语义：n_insts++ 后返回新索引；所有字段设默认值
ls_bit64 ir_inst_new(IrBuilder *ib){
    IrInstSoA *is = ib.insts;
    ir_inst_ensure_cap(ib);

    ls_bit64 idx = is.n_insts + 1;   // 从 1 起
    is.n_insts = idx;

    // 取字段到局部
    ls_bit64 *op[]        = is.op;
    ls_bit64 *dst[]       = is.dst;
    ls_bit64 *src1[]      = is.src1;
    ls_bit64 *src2[]      = is.src2;
    ls_bit64 *imm[]       = is.imm;
    ls_bit64 *label_ptr[] = is.label_ptr;
    ls_bit64 *label_len[] = is.label_len;
    ls_bit64 *next[]      = is.next;

    // 默认值（照 C 版 ir_emit 的 calloc 语义）
    op[idx]        = 0;       // IR_NOP
    dst[idx]       = BUILD_ERR;   // 无 dst（哨兵，非 -1）
    src1[idx]      = BUILD_ERR;
    src2[idx]      = BUILD_ERR;
    imm[idx]       = 0;
    label_ptr[idx] = 0;
    label_len[idx] = 0;
    next[idx]      = 0;

    return idx;
}

// ============================================================
// 把 func 加入模块（照 C 版 ir_module_add_func）
// 语义：mfc[mid]++；func 索引隐式连续（funcs_start[mid] 起）
// ============================================================
ls_bit64 ir_module_add_func(IrBuilder *ib, ls_bit64 mid, ls_bit64 fid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfc[] = ms.funcs_count;
    mfc[mid] = mfc[mid] + 1;
    return 0;
}

// ============================================================
// 模块级变量（.data）登记 —— 照 C 版 IrModule.globals
// ============================================================

// 给模块 mid 追加一个全局变量。每模块最多 128 个。
ls_bit64 ir_module_add_global(IrBuilder *ib, ls_bit64 mid,
                                 ls_bit64 name_ptr, ls_bit64 name_len,
                                 ls_bit64 size, ls_bit64 is_open){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *gcnt[] = ms.g_counts;
    or (gcnt[mid] >= 128) { return 0 - 1; };
    ls_bit64 k = gcnt[mid];

    ls_bit64 *gnp[] = ms.g_names_ptr;
    ls_bit64 *gnl[] = ms.g_names_len;
    ls_bit64 *gsz[] = ms.g_sizes;
    ls_bit64 *ghi[] = ms.g_has_init;
    ls_bit64 *giv[] = ms.g_init_vals;

    gnp[mid * 128 + k] = name_ptr;
    gnl[mid * 128 + k] = name_len;
    gsz[mid * 128 + k] = size;
    ghi[mid * 128 + k] = 0;
    giv[mid * 128 + k] = 0;
    gcnt[mid] = k + 1;
    return k;
}
ls_bit64 ir_module_build(IrBuilder *ib, ls_bit64 ast_id);


// 模块：创建 → 收类型声明 → 扫穿透 → 构建函数 → 退出 scope
ls_bit64 ir_module_build(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = ast_get_name_ptr(p, ast_id);
    ls_bit64 name_len = ast_get_name_len(p, ast_id);

    ls_bit64 mid = ir_module_create(ib, name_ptr, name_len);

    // ★ push 与 pop 必须成对：漏 pop 会导致 symtab_lookup_global 查不到
    //   （主模块顶层声明会落到错误的 scope）。
    symtab_push_scope(ib.st);
    ir_module_collect_type_decls(ib, mid, ast_id);
    ir_module_scan_trav_targets(ib, ast_id);
    ir_module_build_funcs(ib, mid, ast_id);
    symtab_pop_scope(ib.st);

    return mid;
}
ls_bit64 ir_module_collect_type_decls(IrBuilder *ib, ls_bit64 mid, ls_bit64 ast_id);


// 阶段 1：遍历顶层声明，把类型/函数/变量插入 SymTab（全局 scope）
ls_bit64 ir_module_collect_type_decls(IrBuilder *ib, ls_bit64 mid, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl = ast_child(p, ast_id, i);
        ls_bit64 dk = ast_get_kind(p, decl);
        or (dk == AST_STRUCT_DECL) {
            SymTab *st_local = ib.st;
            ls_bit64 sc = st_local.cur_depth - 1;

            ls_bit64 dn_ptr = ast_get_name_ptr(p, decl);
            ls_bit64 dn_len = ast_get_name_len(p, decl);
            ls_bit64 si = symtab_insert5(st_local, SYM_TYPE, dn_ptr, dn_len, decl);
            symtab_set_type(st_local, si, p);
            symtab_set_scope(st_local, si, sc);
            symtab_set_const(st_local, si, 0, 0);

            ls_bit64 en = ast_child_count(p, decl);
            ls_bit64 ej = 0;
            loop (; ej < en ; ; ;) {
                ls_bit64 ev = ast_child(p, decl, ej);
                ls_bit64 evn_ptr = ast_get_name_ptr(p, ev);
                ls_bit64 evn_len = ast_get_name_len(p, ev);
                ls_bit64 evv = ast_get_int(p, ev);
                ls_bit64 si2 = symtab_insert5(st_local, SYM_CONST, evn_ptr, evn_len, decl);
                symtab_set_type(st_local, si2, 0);
                symtab_set_scope(st_local, si2, sc);
                symtab_set_const(st_local, si2, evv, 1);
                ej = ej + 1;
            }
        };
        or (dk == AST_TYPEDEF_DECL) {
            SymTab *st_local__2 = ib.st;
            ls_bit64 sc__2 = st_local__2.cur_depth - 1;
            ls_bit64 dn_ptr__2 = ast_get_name_ptr(p, decl);
            ls_bit64 dn_len__2 = ast_get_name_len(p, decl);
            ls_bit64 si__2 = symtab_insert5(st_local__2, SYM_TYPE, dn_ptr__2, dn_len__2, decl);
            symtab_set_type(st_local__2, si__2, p);
            symtab_set_scope(st_local__2, si__2, sc__2);
            symtab_set_const(st_local__2, si__2, 0, 0);
        };
        or (dk == AST_ENUM_DECL) {
            // 1. 插入枚举类型名（SYM_TYPE）
            SymTab *st_local__3 = ib.st;
            ls_bit64 sc__3 = st_local__3.cur_depth - 1;

            ls_bit64 dn_ptr__3 = ast_get_name_ptr(p, decl);
            ls_bit64 dn_len__3 = ast_get_name_len(p, decl);
            ls_bit64 si__3 = symtab_insert5(st_local__3, SYM_TYPE, dn_ptr__3, dn_len__3, decl);
            symtab_set_type(st_local__3, si__3, p);
            symtab_set_scope(st_local__3, si__3, sc__3);
            symtab_set_const(st_local__3, si__3, 0, 0);





            // 2. 插入每个枚举值（SYM_CONST）
            ls_bit64 en__2 = ast_child_count(p, decl);
            ls_bit64 ej__2 = 0;
            loop (; ej__2 < en__2 ; ; ;) {
                ls_bit64 ev__2 = ast_child(p, decl, ej__2);
                ls_bit64 evn_ptr__2 = ast_get_name_ptr(p, ev__2);
                ls_bit64 evn_len__2 = ast_get_name_len(p, ev__2);
                ls_bit64 evv__2 = ast_get_int(p, ev__2);
                ls_bit64 si2__2 = symtab_insert5(st_local__3, SYM_CONST, evn_ptr__2, evn_len__2, decl);
                symtab_set_type(st_local__3, si2__2, 0);
                symtab_set_scope(st_local__3, si2__2, sc__3);
                symtab_set_const(st_local__3, si2__2, evv__2, 1);
                ej__2 = ej__2 + 1;
            }
        };
        or (dk == AST_FUNC_DECL) {
            SymTab *st_local__4 = ib.st;
            ls_bit64 sc__4 = st_local__4.cur_depth - 1;
            ls_bit64 dn_ptr__4 = ast_get_name_ptr(p, decl);
            ls_bit64 dn_len__4 = ast_get_name_len(p, decl);
            ls_bit64 si__4 = symtab_insert5(st_local__4, SYM_FUNC, dn_ptr__4, dn_len__4, decl);
            symtab_set_type(st_local__4, si__4, p);
            symtab_set_scope(st_local__4, si__4, sc__4);
            symtab_set_const(st_local__4, si__4, 0, 0);
        };
        // 顶层变量声明（AST_VAR_DECL）：
        //   const + 整数字面量 → SYM_CONST
        //   其它（可变变量 / 数组）→ SYM_VAR，并登记到模块 globals（.data）
        or (dk == AST_VAR_DECL) {
            ls_bit64 dn_ptr__5 = ast_get_name_ptr(p, decl);
            ls_bit64 dn_len__5 = ast_get_name_len(p, decl);
            ls_bit64 init_id = ast_get_child2(p, decl);
            ls_bit64 is_cst = var_get_is_const(p, decl);
            // const + 编译期常量表达式 → SYM_CONST（0 - 1 / 1 << 8 也能折叠）
            ls_bit64 cval = 0;
            ls_bit64 cval_ok = 0;
            or (is_cst == 1 && init_id != 0) {
                cval_ok = operator_fold_const_int(p, init_id, &cval);
            };
            or (is_cst == 1 && cval_ok == 1) {
                SymTab *st_local__5 = ib.st;
                ls_bit64 sc__5 = st_local__5.cur_depth - 1;
                ls_bit64 si__5 = symtab_insert5(st_local__5, SYM_CONST, dn_ptr__5, dn_len__5, decl);
                symtab_set_type(st_local__5, si__5, p);
                symtab_set_scope(st_local__5, si__5, sc__5);
                symtab_set_const(st_local__5, si__5, cval, 1);
            };
            // const 但不是常量表达式 → 也登记为 SYM_CONST（无折叠值），保持不可改语义
            or (is_cst == 1 && cval_ok == 0) {
                SymTab *st_local__6 = ib.st;
                ls_bit64 sc__6 = st_local__6.cur_depth - 1;
                ls_bit64 si__6 = symtab_insert5(st_local__6, SYM_CONST, dn_ptr__5, dn_len__5, decl);
                symtab_set_type(st_local__6, si__6, p);
                symtab_set_scope(st_local__6, si__6, sc__6);
                symtab_set_const(st_local__6, si__6, 0, 0);
            };
            or (is_cst != 1) {
                SymTab *st_local__7 = ib.st;
                ls_bit64 sc__7 = st_local__7.cur_depth - 1;
                ls_bit64 si__7 = symtab_insert5(st_local__7, SYM_VAR, dn_ptr__5, dn_len__5, decl);
                symtab_set_type(st_local__7, si__7, p);
                symtab_set_scope(st_local__7, si__7, sc__7);
                symtab_set_const(st_local__7, si__7, 0, 0);

                // 数组维度 + 大小
                ls_bit64 tsize = 8;
                ls_bit64 type_id = ast_get_child1(p, decl);
                or (type_id != 0 && ast_get_kind(p, type_id) == AST_TYPE) {
                    ls_bit64 asz = array_get_size(p, type_id);
                    or (asz > 0) { tsize = asz * 8; };
                };
                // 记录模块级数组维度数，供 expr_build_ident 判断「裸名 = 首地址」
                ls_bit64 ndn = 0;
                or (type_id != 0 && ast_get_kind(p, type_id) == AST_TYPE) {
                    ndn = array_get_n_dims(p, type_id);
                };
                or (ndn > 8) { ndn = 8; };
                symtab_set_dims_n(st_local__7, si__7, ndn);
                ir_module_add_global(ib, mid, dn_ptr__5, dn_len__5, tsize, 0);
                or (tsize == 8 && init_id != 0 && ast_get_kind(p, init_id) == AST_INT_LIT) {
                    ir_module_set_global_init(ib, mid, ast_get_int(p, init_id));
                };
            };
        };
        i = i + 1;
    }
    return 0;
}
ls_bit64 ir_module_scan_trav_targets(IrBuilder *ib, ls_bit64 ast_id);


// 阶段 2：先扫一遍，找出所有「全无表达式协议调用点」的被调函数 → 穿透集合
ls_bit64 ir_module_scan_trav_targets(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    // ★ 方案 B：先扫一遍，找出所有「全无表达式协议调用点」的被调函数 → 穿透集合
    //   必须在 func_build 之前，否则被调函数已编译完，来不及改写 return
    func_traversal_reset();
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 sdecl = ast_child(p, ast_id, i);
        or (ast_get_kind(p, sdecl) == AST_FUNC_DECL) {
            func_scan_traversal_targets(p, ast_get_child2(p, sdecl));
        };
        i = i + 1;
    }
    return 0;
}
ls_bit64 ir_module_build_funcs(IrBuilder *ib, ls_bit64 mid, ls_bit64 ast_id);


// 阶段 3：遍历函数声明逐个 func_build，登记到模块
ls_bit64 ir_module_build_funcs(IrBuilder *ib, ls_bit64 mid, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    // 再 func_build
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl = ast_child(p, ast_id, i);
        or (ast_get_kind(p, decl) == AST_FUNC_DECL) {
            IrFuncSoA *fs_before = ib.funcs;
            ls_bit64 n_before = fs_before.n_funcs;
            func_build(ib, decl);
            IrFuncSoA *fs_after = ib.funcs;
            ls_bit64 n_after = fs_after.n_funcs;
            or (n_after > n_before) {
                ir_module_add_func(ib, mid, n_before);
            };
        };
        i = i + 1;
    }
    return 0;
}

// 创建 IrModule（返回 module 索引）
ls_bit64 ir_module_create(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len){
    IrModuleSoA *ms = ib.modules;
    or (ms.n_modules >= ms.cap_modules) {
        // 模块数超出自报错（不静默返回 0，避免把 mid=0 误当合法模块）
        or (!(ib.status && IB_ERR_BUILD_MODULE)){ib.status = ib.status | IB_ERR_BUILD_MODULE;};
        return 0;
    };
    ls_bit64 mid = ms.n_modules;
    ls_bit64 *mp[] = ms.name_ptr;
    ls_bit64 *ml[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // ⚠️ 无名语言不支持 ib.funcs.n_funcs（p.x.y），先取到局部
    IrFuncSoA *fs2 = ib.funcs;
    ls_bit64 cur_n_funcs = fs2.n_funcs;

    mp[mid]  = name_ptr;
    ml[mid]  = name_len;
    mfs[mid] = cur_n_funcs;      // func 起点 = 当前 func 数
    mfc[mid] = 0;
    ms.n_modules = mid + 1;
    return mid;
}

// 给「刚登记的」全局变量设初值
ls_bit64 ir_module_set_global_init(IrBuilder *ib, ls_bit64 mid, ls_bit64 val){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *gcnt[] = ms.g_counts;
    ls_bit64 *ghi[] = ms.g_has_init;
    ls_bit64 *giv[] = ms.g_init_vals;
    or (gcnt[mid] <= 0) { return 0 - 1; };
    ls_bit64 k = gcnt[mid] - 1;
    ghi[mid * 128 + k] = 1;
    giv[mid * 128 + k] = val;
    return k;
}

// 分配 label（照 C 版 ir_new_label）
ls_bit64 ir_new_label(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 v = fnlb[fid];
    fnlb[fid] = v + 1;
    return v;
}

// 分配 vreg（照 C 版 ir_new_vreg）
//
// ★ 越界必须报错，不能静默返回：旧实现 `or (v < 1024) { vs[v] = 8; }` 在 v >= 1024 时
//   只递增 next_vreg 而不分配栈槽，codegen 侧 ra_slot[v] 读到越界的 0 →
//   整条指令退化成 movq $0 → 生成的二进制静默算错（实测 300 个变量返回 43）。
ls_bit64 ir_new_vreg(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;

    ls_bit64 v = fnv[fid];
    or (v >= VREG_CAP) {
        or (!(ib.status && IB_ERR_BUILD_FUNC)){ib.status = ib.status | IB_ERR_BUILD_FUNC;};
        return 0;
    };
    fnv[fid] = v + 1;

    or (fnvs[fid] == 0) { ir_func_alloc_block(ib, fid, 0); };
    ls_bit64 *vs[] = fnvs[fid];
    vs[v] = 8;
    return v;
}

ls_bit64 ir_op_name_len(ls_bit64 op){
    or (op == 0)  { return 3; }    // NOP
    or (op == 1)  { return 3; }    // MOV
    or (op == 2)  { return 4; }    // LOAD
    or (op == 3)  { return 5; }    // STORE
    or (op == 4)  { return 4; }    // ADDR
    or (op == 5)  { return 3; }    // ADD
    or (op == 6)  { return 3; }    // SUB
    or (op == 7)  { return 3; }    // MUL
    or (op == 8)  { return 3; }    // DIV
    or (op == 9)  { return 3; }    // MOD
    or (op == 10) { return 3; }    // NEG
    or (op == 11) { return 5; }    // MOV_F
    or (op == 12) { return 5; }    // ADD_F
    or (op == 13) { return 5; }    // SUB_F
    or (op == 14) { return 5; }    // MUL_F
    or (op == 15) { return 5; }    // DIV_F
    or (op == 16) { return 3; }    // F2I
    or (op == 17) { return 8; }    // CMP_EQ_F
    or (op == 18) { return 8; }    // CMP_NE_F
    or (op == 19) { return 8; }    // CMP_LT_F
    or (op == 20) { return 8; }    // CMP_GT_F
    or (op == 21) { return 8; }    // CMP_LE_F
    or (op == 22) { return 8; }    // CMP_GE_F
    or (op == 23) { return 3; }    // AND
    or (op == 24) { return 2; }    // OR
    or (op == 25) { return 3; }    // XOR
    or (op == 26) { return 3; }    // NOT
    or (op == 27) { return 3; }    // SHL
    or (op == 28) { return 3; }    // SHR
    or (op == 29) { return 6; }    // CMP_EQ
    or (op == 30) { return 6; }    // CMP_NE
    or (op == 31) { return 6; }    // CMP_LT
    or (op == 32) { return 6; }    // CMP_GT
    or (op == 33) { return 6; }    // CMP_LE
    or (op == 34) { return 6; }    // CMP_GE
    or (op == 35) { return 5; }    // LABEL
    or (op == 36) { return 4; }    // JUMP
    or (op == 37) { return 7; }    // JUMP_IF
    or (op == 38) { return 11;}    // JUMP_IF_NOT
    or (op == 39) { return 5; }    // PARAM
    or (op == 40) { return 4; }    // CALL
    or (op == 41) { return 3; }    // RET
    or (op == 42) { return 3; };    // STR
    or (op == 50) { return 14; };
    return 7;                        // UNKNOWN
}

// ============================================================
// op 名表（43 项，逐项和 C 版 ir.c 的 op_names[] 对齐）
// 无名语言字符串 = ptr + len，所以拆 ptr / len 两个函数
// ============================================================

ls_bit64 ir_op_name_ptr(ls_bit64 op){
    or (op == 0)  { return "NOP"; }
    or (op == 1)  { return "MOV"; }
    or (op == 2)  { return "LOAD"; }
    or (op == 3)  { return "STORE"; }
    or (op == 4)  { return "ADDR"; }
    or (op == 5)  { return "ADD"; }
    or (op == 6)  { return "SUB"; }
    or (op == 7)  { return "MUL"; }
    or (op == 8)  { return "DIV"; }
    or (op == 9)  { return "MOD"; }
    or (op == 10) { return "NEG"; }
    or (op == 11) { return "MOV_F"; }
    or (op == 12) { return "ADD_F"; }
    or (op == 13) { return "SUB_F"; }
    or (op == 14) { return "MUL_F"; }
    or (op == 15) { return "DIV_F"; }
    or (op == 16) { return "F2I"; }
    or (op == 17) { return "CMP_EQ_F"; }
    or (op == 18) { return "CMP_NE_F"; }
    or (op == 19) { return "CMP_LT_F"; }
    or (op == 20) { return "CMP_GT_F"; }
    or (op == 21) { return "CMP_LE_F"; }
    or (op == 22) { return "CMP_GE_F"; }
    or (op == 23) { return "AND"; }
    or (op == 24) { return "OR"; }
    or (op == 25) { return "XOR"; }
    or (op == 26) { return "NOT"; }
    or (op == 27) { return "SHL"; }
    or (op == 28) { return "SHR"; }
    or (op == 29) { return "CMP_EQ"; }
    or (op == 30) { return "CMP_NE"; }
    or (op == 31) { return "CMP_LT"; }
    or (op == 32) { return "CMP_GT"; }
    or (op == 33) { return "CMP_LE"; }
    or (op == 34) { return "CMP_GE"; }
    or (op == 35) { return "LABEL"; }
    or (op == 36) { return "JUMP"; }
    or (op == 37) { return "JUMP_IF"; }
    or (op == 38) { return "JUMP_IF_NOT"; }
    or (op == 39) { return "PARAM"; }
    or (op == 40) { return "CALL"; }
    or (op == 41) { return "RET"; }
    or (op == 42) { return "STR"; }
    or (op == 50) { return "CONTRACT_CHECK"; };
    return "UNKNOWN";
}

// 设置 vreg 大小（照 C 版 ir_set_vreg_size）
ls_bit64 ir_set_vreg_size(IrBuilder *ib, ls_bit64 fid,
                             ls_bit64 vreg, ls_bit64 size){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    or (fnvs[fid] == 0) { ir_func_alloc_block(ib, fid, 0); };
    ls_bit64 *vs[] = fnvs[fid];
    vs[vreg] = size;
    return 0;
}

// 把一块每函数 vreg 附属表从 old_cap 扩到 new_cap（按 8 字节/项）。
// 返回新块地址（数值，与 ls_alloc_p 返回值同为指针值）；分配失败返回 0（调用方保留旧块）。
ls_bit64 ir_vreg_block_grow(ls_bit64 old, ls_bit64 old_cap, ls_bit64 new_cap){
    ls_bit64 new_bytes = new_cap * 8;
    ls_mem *np = ls_alloc_p(new_bytes);
    or (np == 0) { return 0; };
    or (old != 0) {
        or (old_cap > 0) { ls_memcpy(np, old, old_cap * 8); };
    };
    ls_bit64 *r[] = np;
    return r[0];
}

ls_bit64 ir_vreg_get_float(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { return 0; };
    ls_bit64 *vf[] = fnvf[fid];
    return vf[vreg];
}

ls_bit64 ir_vreg_get_unsigned(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    or (fnuu[fid] == 0) { return 0; };
    ls_bit64 *vu[] = fnuu[fid];
    return vu[vreg];
}

ls_bit64 ir_vreg_get_width(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnw[] = fs.vreg_width_start;
    or (fnw[fid] == 0) { return 0; };
    ls_bit64 *vw[] = fnw[fid];
    return vw[vreg];
}


ls_bit64 ir_vreg_set_float(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { ir_func_alloc_block(ib, fid, 1); };
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = 1;
    return 0;
}

// 显式设置浮点标记（0/1）
ls_bit64 ir_vreg_set_float_v(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 v){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { ir_func_alloc_block(ib, fid, 1); };
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = v;
    return 0;
}
// 无符号标记（本编译单元内局部变量 / 字面量）
ls_bit64 ir_vreg_set_unsigned(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 v){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    or (fnuu[fid] == 0) { ir_func_alloc_block(ib, fid, 2); };
    ls_bit64 *vu[] = fnuu[fid];
    vu[vreg] = v;
    return 0;
}

// 窄整数宽度登记（1/2/4 字节；0 表示没登记/8 宽）
ls_bit64 ir_vreg_set_width(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 w){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnw[] = fs.vreg_width_start;
    or (fnw[fid] == 0) { ir_func_alloc_block(ib, fid, 3); };
    ls_bit64 *vw[] = fnw[fid];
    vw[vreg] = w;
    return 0;
}
/*
 * 区 16：诊断
 * 边界：Parser 错误、Sema 错误、错误消息构造、诊断报警、AST/符号表 dump
 * 前缀：err_ / diag_，跨类：无
 */

// token dump（对齐 C 版 src/main.c 的 --dump-tokens）
//   C 版格式： "行:列: 名字" + IDENT 附 '原文' + INT_LIT 附数值
//   移植自自举版 main_ls/main.ls 的 tok_kind_str / dump_tokens_all
ls_bit64 diag_tok_kind_str(ls_bit64 k){
    or (k == TOK_EOF)           { return "EOF"; };
    or (k == TOK_ERROR)         { return "ERROR"; };
    or (k == TOK_IDENT)         { return "IDENT"; };
    or (k == TOK_INT_LIT)       { return "INT_LIT"; };
    or (k == TOK_STRING_LIT)    { return "STRING_LIT"; };
    or (k == TOK_FLOAT_LIT)     { return "FLOAT_LIT"; };
    or (k == TOK_KW_LS_VOID)    { return "ls_void"; };
    or (k == TOK_KW_LS_MEM)     { return "ls_mem"; };
    or (k == TOK_KW_STRUCT)     { return "bitGroup"; };
    or (k == TOK_KW_ENUM)       { return "bitSort"; };
    or (k == TOK_KW_RESERVED)   { return "reserved"; };
    or (k == TOK_KW_TYPEDEF)    { return "bitNickName"; };
    or (k == TOK_KW_CONST)      { return "const"; };
    or (k == TOK_KW_BREAK)      { return "loopStop"; };
    or (k == TOK_KW_RETURN)     { return "return"; };
    or (k == TOK_KW_SIZEOF)     { return "sizeof"; };
    or (k == TOK_KW_EXTERN)     { return "extern"; };
    or (k == TOK_KW_INLINE)     { return "inline"; };
    or (k == TOK_KW_IF)         { return "if"; };
    or (k == TOK_KW_ELSE)       { return "else"; };
    or (k == TOK_KW_FOR)        { return "loop"; };
    or (k == TOK_KW_OR)         { return "or"; };
    or (k == TOK_KW_OR_NEXT)    { return "orNext"; };
    or (k == TOK_KW_MODULE)     { return "module"; };
    or (k == TOK_KW_IMPORT)     { return "import"; };
    or (k == TOK_KW_OPEN)       { return "open"; };
    or (k == TOK_KW_REQUIRE)    { return "REQUIRE"; };
    or (k == TOK_KW_ENSURE)     { return "ENSURE"; };
    or (k == TOK_LPAREN)        { return "("; };
    or (k == TOK_RPAREN)        { return ")"; };
    or (k == TOK_LBRACE)        { return "{"; };
    or (k == TOK_RBRACE)        { return "}"; };
    or (k == TOK_LBRACKET)      { return "["; };
    or (k == TOK_RBRACKET)      { return "]"; };
    or (k == TOK_SEMI)          { return ";"; };
    or (k == TOK_COMMA)         { return ","; };
    or (k == TOK_DOT)           { return "."; };
    or (k == TOK_ARROW)         { return "->"; };
    or (k == TOK_COLON)         { return ":"; };
    or (k == TOK_AT)            { return "@"; };
    or (k == TOK_PLUS)          { return "+"; };
    or (k == TOK_MINUS)         { return "-"; };
    or (k == TOK_STAR)          { return "*"; };
    or (k == TOK_SLASH)         { return "/"; };
    or (k == TOK_PERCENT)       { return "%"; };
    or (k == TOK_ASSIGN)        { return "="; };
    or (k == TOK_EQ)            { return "=="; };
    or (k == TOK_NE)            { return "!="; };
    or (k == TOK_LT)            { return "<"; };
    or (k == TOK_GT)            { return ">"; };
    or (k == TOK_LE)            { return "<="; };
    or (k == TOK_GE)            { return ">="; };
    or (k == TOK_AMP)           { return "&"; };
    or (k == TOK_PIPE)          { return "|"; };
    or (k == TOK_CARET)         { return "^"; };
    or (k == TOK_TILDE)         { return "~"; };
    or (k == TOK_SHL)           { return "<<"; };
    or (k == TOK_SHR)           { return ">>"; };
    or (k == TOK_AND)           { return "&&"; };
    or (k == TOK_OR)            { return "||"; };
    or (k == TOK_NOT)           { return "!"; };
    or (k == TOK_QUESTION)      { return "?"; };
    or (k == TOK_PLUS_ASSIGN)   { return "+="; };
    or (k == TOK_MINUS_ASSIGN)  { return "-="; };
    or (k == TOK_STAR_ASSIGN)   { return "*="; };
    or (k == TOK_SLASH_ASSIGN)  { return "/="; };
    or (k == TOK_PERCENT_ASSIGN){ return "%="; };
    or (k == TOK_AMP_ASSIGN)    { return "&="; };
    or (k == TOK_PIPE_ASSIGN)   { return "|="; };
    or (k == TOK_CARET_ASSIGN)  { return "^="; };
    or (k == TOK_SHL_ASSIGN)    { return "<<="; };
    or (k == TOK_SHR_ASSIGN)    { return ">>="; };
    return "UNKNOWN";
}

// 对齐 C 版格式： "行:列: 名字"（IDENT 补 '原文'，INT_LIT 补数值）
ls_bit64 diag_dump_tokens_all(Parser *p){
    ls_bit64 j = 0;
    loop (; j < p.tok_count ; ; ;) {
        ls_bit64 k = tok_get_kind(p, j);
        or (k == TOK_EOF) { loopStop; };
        ls_print_int(tok_get_line(p, j));
        ls_emit_print_str(":");
        ls_print_int(tok_get_col(p, j));
        ls_emit_print_str(": ");
        ls_emit_print_str(diag_tok_kind_str(k));
        or (k == TOK_IDENT) {
            ls_bit64 sp = tok_get_str_ptr(p, j);
            ls_bit64 sl = tok_get_str_len(p, j);
            or (sp != 0 && sl > 0) {
                ls_emit_print_str(" '");
                ls_print_str_fd(1, sp, sl);
                ls_emit_print_str("'");
            };
        };
        or (k == TOK_INT_LIT) {
            ls_emit_print_str(" ");
            ls_print_int(tok_get_int(p, j));
        };
        ls_print_ln();
        j = j + 1;
    }
    return 0;
}

ls_bit64 diag_check_cmp_neg(Parser *p, ls_bit64 ast_id, ls_bit64 lhs_id, ls_bit64 rhs_id, ls_bit64 op,ls_bit64 fn_node);


// 检查一次比较：`<ident> <op> <negative literal>`
// 只在「左侧是标识符 + 右侧是负数字面量 + 标识符是无符号类型」时报警。
// 不改任何生成结果，只写 stderr。
ls_bit64 diag_check_cmp_neg(Parser *p, ls_bit64 ast_id,
                            ls_bit64 lhs_id, ls_bit64 rhs_id, ls_bit64 op,
                            ls_bit64 fn_node){
    ls_bit64 is_cmp = 0;
    or (op == AST_OP_LT) { is_cmp = 1; };
    or (op == AST_OP_GT) { is_cmp = 1; };
    or (op == AST_OP_LE) { is_cmp = 1; };
    or (op == AST_OP_GE) { is_cmp = 1; };
    or (is_cmp == 0) { return 0; };

    or (ast_get_kind(p, rhs_id) != AST_INT_LIT) { return 0; };
    ls_bit64_symbol rv = ast_get_int(p, rhs_id);
    // 只对「0 或负数」报警：
    //   v < 0   无符号下恒假（util_str_to_double_bits 死循环就是这个）
    //   v >= 0  无符号下恒真
    //   v < -1  同上
    // 与正数比较（v < 100）是合法的，不报。
    // 注意 == / != 不在此列（与 0 判等是常规写法）。
    or (rv > 0) { return 0; };
    ls_bit64 neg_zero_lit = 0;
    or (rv < 0) { neg_zero_lit = 1; };
    or (rv == 0) { neg_zero_lit = 1; };
    or (neg_zero_lit == 0) { return 0; };

    or (ast_get_kind(p, lhs_id) != AST_IDENT) { return 0; };
    ls_bit64 lnp = ast_get_name_ptr(p, lhs_id);
    ls_bit64 lnl = ast_get_name_len(p, lhs_id);
    or (lnl <= 0) { return 0; };

    ls_bit64 ttp = 0;
    ls_bit64 ttl = 0;
    or (diag_lookup_type(lnp, lnl, &ttp, &ttl) != 1) { return 0; };
    or (type_is_unsigned_strict(ttp, ttl) != 1) { return 0; };

    // 检查：行 列: `类型` `变量` `rhs_id`
    ls_bit64 *al[] = p.ast_line;
    ls_bit64 *ac[] = p.ast_col;
    ls_print_str_fd(2, "检查:", 7);
    ls_print_int_fd(2, al[ast_id]);
    ls_print_str_fd(2, "行", 3);
    ls_print_int_fd(2, ac[ast_id]);
    ls_print_str_fd(2, "列:", 4);
    // ★ 函数名（fn_node 是 AST_FUNC_DECL 节点）
    or (fn_node != 0 && ast_get_kind(p, fn_node) == AST_FUNC_DECL) {
        ls_bit64 fnp = ast_get_name_ptr(p, fn_node);
        ls_bit64 fnl = ast_get_name_len(p, fn_node);
        or (fnl > 0) {
            ls_print_str_fd(2, fnp, fnl);
            ls_print_str_fd(2, " ", 1);
        };
    };
    ls_print_str_fd(2, ttp, ttl);//变量类型名
    ls_print_str_fd(2, " ",1);
    ls_print_str_fd(2, lnp, lnl);//变量名
    ls_print_str_fd(2, " ",1);
    ls_print_int_fd(2, rv);
    ls_print_str_fd(2, "\n", 1);
    return 0;
}
ls_bit64 diag_dump_ast(Parser *p, ls_bit64 id, ls_bit64 indent);


ls_bit64 diag_dump_ast(Parser *p, ls_bit64 id, ls_bit64 indent){
    or (id == 0) { return 0; };
    ls_bit64 kind = ast_get_kind(p, id);

    or (kind == 1) {
        ls_emit_print_str("MODULE ");
        util_print_name(p, id);
        ls_print_ln();
        ls_bit64 n = ast_child_count(p, id);
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            diag_dump_indent(1);
            diag_dump_ast(p, ast_child(p, id, i), indent + 1);
            i = i + 1;
        }
        return 0;
    };

    or (kind == TOK_IDENT) {
        ls_emit_print_str("IMPORT ");
        util_print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_INT_LIT) {
        ls_bit64 flags = ast_get_flags(p, id);
        ls_bit64 is_forward = (flags & AST_FLAG_FUNC_IS_FORWARD) / AST_FLAG_FUNC_IS_FORWARD;
        ls_bit64 is_open = (flags & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
        or (is_open != 0) { ls_emit_print_str("FUNC open "); };
        or (is_open == 0) { ls_emit_print_str("FUNC "); };
        util_print_name(p, id);
        or (is_forward != 0) { ls_emit_print_str(" (forward)"); };
        ls_emit_print_str(" (");
        ls_bit64 n__2 = ast_child_count(p, id);
        ls_bit64 cnt = 0;
        ls_bit64 i__2 = 0;
        loop (; i__2 < n__2 ; ; ;) {
            ls_bit64 cid = ast_child(p, id, i__2);
            or (ast_get_kind(p, cid) == AST_PARAM) { cnt = cnt + 1; };
            i__2 = i__2 + 1;
        }
        ls_print_int(cnt);
        ls_emit_print_str(" params)");
        ls_print_ln();
        i__2 = 0;
        loop (; i__2 < n__2 ; ; ;) {
            diag_dump_indent(1);
            diag_dump_ast(p, ast_child(p, id, i__2), indent + 1);
            i__2 = i__2 + 1;
        }
        ls_bit64 body = ast_get_child2(p, id);
        or (body != 0) {
            diag_dump_indent(1);
            diag_dump_ast(p, body, indent + 1);
        };
        return 0;
    };

    or (kind == TOK_STRING_LIT) {
        ls_emit_print_str("VAR ");
        util_print_name(p, id);
        ls_print_ln();
        ls_bit64 c2 = ast_get_child2(p, id);
        or (c2 != 0) {
            diag_dump_indent(1);
            diag_dump_ast(p, c2, indent + 1);
        };
        return 0;
    };

    or (kind == TOK_FLOAT_LIT) {
        ls_emit_print_str("PARAM ");
        util_print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_LS_VOID) {
        ls_bit64 n__3 = ast_child_count(p, id);
        ls_emit_print_str("BLOCK (");
        ls_print_int(n__3);
        ls_emit_print_str(" stmts)");
        ls_print_ln();
        ls_bit64 i__3 = 0;
        loop (; i__3 < n__3 ; ; ;) {
            diag_dump_indent(1);
            diag_dump_ast(p, ast_child(p, id, i__3), indent + 1);
            i__3 = i__3 + 1;
        }
        return 0;
    };

    or (kind == TOK_KW_LS_MEM) {
        ls_emit_print_str("RETURN");
        ls_print_ln();
        ls_bit64 c1 = ast_get_child1(p, id);
        or (c1 != 0) {
            diag_dump_indent(1);
            diag_dump_ast(p, c1, indent + 1);
        };
        return 0;
    };

    or (kind == TOK_KW_STRUCT) {
        ls_emit_print_str("IF");
        ls_print_ln();
        diag_dump_indent(1);
        ls_emit_print_str("cond:");
        ls_print_ln();
        diag_dump_indent(2);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        diag_dump_indent(1);
        ls_emit_print_str("then:");
        ls_print_ln();
        diag_dump_indent(2);
        diag_dump_ast(p, ast_get_child2(p, id), indent + 1);
        ls_bit64 c3 = ast_get_child3(p, id);
        or (c3 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("else:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c3, indent + 1);
        };
        return 0;
    };

    or (kind == TOK_KW_ENUM) {
        ls_emit_print_str("FOR");
        ls_print_ln();
        ls_bit64 c1__2 = ast_get_child1(p, id);
        or (c1__2 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("init:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c1__2, indent + 1);
        };
        ls_bit64 c2__2 = ast_get_child2(p, id);
        or (c2__2 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("cond:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c2__2, indent + 1);
        };
        ls_bit64 c3__2 = ast_get_child3(p, id);
        or (c3__2 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("step:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c3__2, indent + 1);
        };
        ls_bit64 c5 = ast_get_child5(p, id);
        or (c5 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("extra:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c5, indent + 1);
        };
        ls_bit64 c4 = ast_get_child4(p, id);
        or (c4 != 0) {
            diag_dump_indent(1);
            ls_emit_print_str("body:");
            ls_print_ln();
            diag_dump_indent(2);
            diag_dump_ast(p, c4, indent + 1);
        };
        return 0;
    };

    or (kind == TOK_KW_RESERVED) {
        ls_emit_print_str("(OR_CHAIN)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_TYPEDEF) {
        ls_emit_print_str("(OR_BRANCH)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_CONST) {
        ls_bit64 op = ast_get_op(p, id);
        ls_emit_print_str("ASSIGN ");
        or (op == 22) { ls_emit_print_str("="); };
        or (op == 23) { ls_emit_print_str("+="); };
        or (op == 24) { ls_emit_print_str("-="); };
        or (op == 25) { ls_emit_print_str("*="); };
        or (op == 26) { ls_emit_print_str("/="); };
        or (op == 27) { ls_emit_print_str("%="); };
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_BREAK) {
        ls_emit_print_str("EXPR_STMT");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_RETURN) {
        ls_emit_print_str("(BREAK)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_SIZEOF) {
        ls_emit_print_str("STOP_OR_CHAIN");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_EXTERN) {
        ls_emit_print_str("STRUCT ");
        util_print_name(p, id);
        ls_emit_print_str(" (");
        ls_bit64 n__4 = ast_child_count(p, id);
        ls_print_int(n__4);
        ls_emit_print_str(" fields)");
        ls_print_ln();
        ls_bit64 i__4 = 0;
        loop (; i__4 < n__4 ; ; ;) {
            diag_dump_indent(1);
            diag_dump_ast(p, ast_child(p, id, i__4), indent + 1);
            i__4 = i__4 + 1;
        }
        return 0;
    };

    or (kind == TOK_KW_INLINE) {
        ls_emit_print_str("(ENUM_DECL)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_IF) {
        ls_emit_print_str("(TYPEDEF_DECL)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_ELSE) {
        ls_emit_print_str("MEMBER");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        ls_emit_print_str("  .");
        util_print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_FOR) {
        ls_emit_print_str("ADDR");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_OR) {
        ls_emit_print_str("DEREF");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_OR_NEXT) {
        ls_emit_print_str("SUBSCRIPT");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_MODULE) {
        ls_bit64 op__2 = ast_get_op(p, id);
        ls_emit_print_str("BINARY ");
        or (op__2 == 1)  { ls_emit_print_str("+"); };
        or (op__2 == 2)  { ls_emit_print_str("-"); };
        or (op__2 == 3)  { ls_emit_print_str("*"); };
        or (op__2 == 4)  { ls_emit_print_str("/"); };
        or (op__2 == 5)  { ls_emit_print_str("%"); };
        or (op__2 == 7)  { ls_emit_print_str("&"); };
        or (op__2 == 8)  { ls_emit_print_str("|"); };
        or (op__2 == 9)  { ls_emit_print_str("^"); };
        or (op__2 == 11) { ls_emit_print_str("<<"); };
        or (op__2 == 12) { ls_emit_print_str(">>"); };
        or (op__2 == 13) { ls_emit_print_str("&&"); };
        or (op__2 == 14) { ls_emit_print_str("||"); };
        or (op__2 == 16) { ls_emit_print_str("=="); };
        or (op__2 == 17) { ls_emit_print_str("!="); };
        or (op__2 == 18) { ls_emit_print_str("<"); };
        or (op__2 == 19) { ls_emit_print_str(">"); };
        or (op__2 == 20) { ls_emit_print_str("<="); };
        or (op__2 == 21) { ls_emit_print_str(">="); };
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_IMPORT) {
        ls_emit_print_str("UNARY -");
        ls_print_ln();
        diag_dump_indent(1);
        diag_dump_ast(p, ast_get_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_OPEN) {
        ls_emit_print_str("CALL (");
        ls_bit64 n__5 = ast_child_count(p, id);
        ls_print_int(n__5);
        ls_emit_print_str(" args)");
        ls_print_ln();
        ls_bit64 c1__3 = ast_get_child1(p, id);
        or (c1__3 != 0) {
            diag_dump_indent(1);
            diag_dump_ast(p, c1__3, indent + 1);
        };
        ls_bit64 i__5 = 0;
        loop (; i__5 < n__5 ; ; ;) {
            diag_dump_indent(1);
            diag_dump_ast(p, ast_child(p, id, i__5), indent + 1);
            i__5 = i__5 + 1;
        }
        return 0;
    };

    or (kind == TOK_LPAREN) {
        ls_emit_print_str("IDENT ");
        util_print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_RPAREN) {
        ls_emit_print_str("INT ");
        ls_print_int(ast_get_int(p, id));
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_LBRACE) {
        ls_emit_print_str("(FLOAT_LIT)");
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_RBRACE) {
        ls_emit_print_str("TYPE ");
        util_print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_LBRACKET) {
        ls_emit_print_str("STRING \"");
        ls_bit64 sptr = ast_get_name_ptr(p, id);
        ls_bit64 slen = ast_get_name_len(p, id);
        ls_bit64 i__6 = 0;
        loop (; i__6 < slen ; ; ;) {
            ls_bit64 c = ls_char_at(sptr, i__6);
            ls_bit64 handled = 0;
            or (c == 92 && i__6 + 1 < slen) {
                ls_bit64 nc = ls_char_at(sptr, i__6 + 1);
                or (nc == 110) { ls_print_ln(); i__6 = i__6 + 2; handled = 1; };
                or (nc == 116) { ls_emit_print_str("\t"); i__6 = i__6 + 2; handled = 1; };
                or (nc == 34)  { ls_emit_print_str("\""); i__6 = i__6 + 2; handled = 1; };
                or (nc == 92)  { ls_emit_print_str("\\"); i__6 = i__6 + 2; handled = 1; };
            };
            or (handled == 0) {
                ls_print_str(sptr + i__6, 1);
                i__6 = i__6 + 1;
            };
        }
        ls_emit_print_str("\"");
        ls_print_ln();
        return 0;
    };

    ls_emit_print_str("(");
    ls_print_int(kind);
    ls_emit_print_str(")");
    ls_print_ln();
    return 0;
}
ls_bit64 diag_dump_indent(ls_bit64 n);


// ============================================================
// diag_dump_ast（对齐 C 版 ls_ast_dump）
// ============================================================
ls_bit64 diag_dump_indent(ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_emit_print_str("  ");
        i = i + 1;
    }
    return 0;
}

// ============================================================
// diag_dump_symtab —— 对齐 C 版 ls_symtab_dump
//   === Symbol Table ===
//   scope depth=N n_symbols=M
//     [i] KIND       name  depth=N
// ============================================================
ls_bit64 diag_dump_symtab(Parser *p, SymTab *st){
    ls_emit_print_str("=== Symbol Table ===\n");

    // 数 scope 0 的符号
    ls_bit64 n_in_scope0 = 0;
    ls_bit64 j = 0;
    ls_bit64 ss[] = st.sym_scope;
    loop (; j < st.n_syms ; ; ;) {
        or (ss[j] == 0) { n_in_scope0 = n_in_scope0 + 1; };
        j = j + 1;
    }

    ls_emit_print_str("scope depth=");
    ls_print_int(0);
    ls_emit_print_str(" n_symbols=");
    ls_print_int(n_in_scope0);
    ls_print_ln();

    // 打印 scope 0 的符号
    j = 0;
    ls_bit64 local_i = 0;
    loop (; j < st.n_syms ; ; ;) {
        or (ss[j] == 0) {
            ls_emit_print_str("  [");
            ls_print_int(local_i);
            ls_emit_print_str("] ");

            ls_bit64 sk[] = st.sym_kind;
            ls_bit64 k = sk[j];
            ls_bit64 kn = symtab_kind_name(k);
            ls_bit64 knl = symtab_kind_name_len(k);
            ls_print_str(kn, knl);
            // ⚠️ 必须 ls_bit64_symbol：ls_bit64 无符号，-1 会变成 2^64-1 → 死循环
            ls_bit64_symbol pad = 10 - knl;
            or (pad < 0) { pad = 0; };
            ls_bit64 pi = 0;
            loop (; pi < pad ; ;) { ls_emit_print_str(" "); pi = pi + 1; }
            ls_emit_print_str(" ");

            ls_bit64 snp[] = st.sym_name_ptr;
            ls_bit64 snl[] = st.sym_name_len;
            ls_bit64 nlen = snl[j];
            ls_print_str(snp[j], nlen);
            // ⚠️ 必须 ls_bit64_symbol（同上）
            ls_bit64_symbol n_pad = 6 - nlen;
            or (n_pad < 0) { n_pad = 0; };
            ls_bit64 np_i = 0;
            loop (; np_i < n_pad ; ;) { ls_emit_print_str(" "); np_i = np_i + 1; }
            ls_emit_print_str(" depth=");
            ls_print_int(0);
            ls_print_ln();

            local_i = local_i + 1;
        };
        j = j + 1;
    }
    return 0;
}

// 从后往前找（后声明的同名变量遮蔽前面的），找到返回 1
ls_bit64 diag_lookup_type(ls_bit64 name_ptr, ls_bit64 name_len,
                          ls_bit64 *out_tp, ls_bit64 *out_tl){
    or (g_diag_name_ptr == 0) { return 0; };
    ls_bit64 i = g_diag_n;
    loop (; i > 0 ; ; ;) {
        i = i - 1;
        ls_bit64 off = i * 8;
        ls_bit64 *nl[] = g_diag_name_len + off;
        or (nl[0] == name_len) {
            ls_bit64 *np[] = g_diag_name_ptr + off;
            or (util_str_eq(np[0], nl[0], name_ptr, name_len) == 1) {
                ls_bit64 *tp[] = g_diag_type_ptr + off;
                ls_bit64 *tl[] = g_diag_type_len + off;
                *out_tp = tp[0];
                *out_tl = tl[0];
                return 1;
            };
        };
    }
    return 0;
}
ls_bit64 diag_record(ls_bit64 name_ptr, ls_bit64 name_len, ls_bit64 type_ptr, ls_bit64 type_len);


ls_bit64 diag_record(ls_bit64 name_ptr, ls_bit64 name_len,
                     ls_bit64 type_ptr, ls_bit64 type_len){
    or (name_len <= 0) { return 0; };
    or (g_diag_n >= 2048) { return 0; };
    or (g_diag_name_ptr == 0) { return 0; };
    or (g_diag_n >= DIAG_CAP) { return 0; };
    ls_bit64 i = g_diag_n;
    ls_bit64 off = i * 8;
    ls_bit64 *np[] = g_diag_name_ptr + off;
    np[0] = name_ptr;
    ls_bit64 *nl[] = g_diag_name_len + off;
    nl[0] = name_len;
    ls_bit64 *tp[] = g_diag_type_ptr + off;
    tp[0] = type_ptr;
    ls_bit64 *tl[] = g_diag_type_len + off;
    tl[0] = type_len;
    g_diag_n = i + 1;
    return 0;
}
ls_bit64 diag_reset();


// 首次调用时分配 4 张表（各 DIAG_CAP * 8 字节），之后只清计数。
ls_bit64 diag_reset(){
    or (g_diag_name_ptr == 0) {
        g_diag_name_ptr = ls_alloc(DIAG_CAP * 8);
        g_diag_name_len = ls_alloc(DIAG_CAP * 8);
        g_diag_type_ptr = ls_alloc(DIAG_CAP * 8);
        g_diag_type_len = ls_alloc(DIAG_CAP * 8);
    };
    g_diag_n = 0;
    return 0;
}

// 拼错误消息：prefix + name + suffix，返回 msg_ptr，msg_len 通过参数返回
// 只用于 "check_ident 未定义 'x'"（前缀 + 名字 + 后缀）
ErrMsg *err_make_msg(Parser *p,
                     ls_bit64 prefix_ptr, ls_bit64 prefix_len,
                     ls_bit64 name_ptr,   ls_bit64 name_len,
                     ls_bit64 suffix_ptr, ls_bit64 suffix_len){
    ls_bit64 plen = ls_strlen(prefix_ptr);   // ← 不用 prefix_len，用 strlen
    ls_bit64 slen = ls_strlen(suffix_ptr);   // ← 不用 suffix_len
    ls_bit64 total = plen + name_len + slen;
    ls_mem *buf = ls_alloc(total + 1);
    ls_bit64 bp = buf;
    ls_memcpy(bp, prefix_ptr, plen);
    ls_memcpy(bp + plen, name_ptr, name_len);
    ls_memcpy(bp + plen + name_len, suffix_ptr, slen);
    ls_mem *em = ls_alloc(16);
    ErrMsg *msg = em;
    msg.ptr = bp;
    msg.len = total;
    return msg;

}

// ============================================================
// 错误
// ============================================================
ls_bit64 err_parser_set(Parser *p, ls_bit64 line, ls_bit64 col,
                   ls_bit64 msg_ptr, ls_bit64 msg_len){
    or (p.status != 0) { return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = msg_ptr;
    p.err_msg_len = ls_strlen(msg_ptr);
    p.status = 1;
    return 0;
}

// ===== v2.0 hint（sync_v2_hint.py）=====
// v2.0：带「正确写法示例」的报错（C 版 err_parser_set_ex 的 .ls 实现）
//   msg / hint 都是 (ptr, len)；len 传 0 表示「没有 hint」
//   ⚠️ 只在 status == 0 时生效（与 err_parser_set 一致：只记第一个错误）
ls_bit64 err_parser_set_ex(Parser *p, ls_bit64 line, ls_bit64 col,
                      ls_bit64 msg_ptr, ls_bit64 msg_len,
                      ls_bit64 hint_ptr, ls_bit64 hint_len){
    or (p.status != 0) { return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = msg_ptr;
    p.err_msg_len = msg_len;
    p.err_hint_ptr = hint_ptr;
    p.err_hint_len = hint_len;
    p.status = 1;
    return 0;
}

// 通用编译（-S / -c / -o）
//
// ⚠️ 无名语言函数参数上限 11 个，超了静默丢参（envp 被吃掉 → 第二层自举 rc=1）。
// 所以 -S 的输出目标直接复用 output 参数，不额外加参数、也不用全局变量。
// 与 C 版 src/main.c:164 一致：opts->asm_path = emit_asm_only ? output : "a.s"
// v2.0：打印 hint（字面量里已含真换行，直接写 stderr）
ls_bit64 err_print_hint(ls_bit64 p, ls_bit64 n){
    ls_print_str_fd(2, p, n);
    return 0;
}

ls_bit64 err_sema_add(Sema *s, ls_bit64 line, ls_bit64 col,
                        ls_bit64 msg_ptr, ls_bit64 msg_len){
    return err_sema_add_ex(s, line, col, msg_ptr, msg_len, 0, 0);
}

/* v2.0：带「正确写法示例」的报错（hint_ptr == 0 表示无） */
ls_bit64 err_sema_add_ex(Sema *s, ls_bit64 line, ls_bit64 col,
                           ls_bit64 msg_ptr, ls_bit64 msg_len,
                           ls_bit64 hint_ptr, ls_bit64 hint_len){
    err_sema_ensure_cap(s);
    ls_bit64 idx = s.n_errors;
    ls_bit64 el[]  = s.err_line;
    ls_bit64 ec[]  = s.err_col;
    ls_bit64 emp[] = s.err_msg_ptr;
    ls_bit64 eml[] = s.err_msg_len;
    ls_bit64 ehp[] = s.err_hint_ptr;
    ls_bit64 ehl[] = s.err_hint_len;
    el[idx]  = line;
    ec[idx]  = col;
    emp[idx] = msg_ptr;
    eml[idx] = msg_len;
    ehp[idx] = hint_ptr;
    ehl[idx] = hint_len;
    s.n_errors = idx + 1;
    return 0;
}

ls_bit64 err_sema_ensure_cap(Sema *s){
    or (s.n_errors < s.cap_errors) { return 0; };
    ls_bit64 new_cap = s.cap_errors * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = s.cap_errors * 8;
    ls_bit64 new_bytes = new_cap * 8;
    s.err_line    = util_arr_grow(s.err_line,    old_bytes, new_bytes);
    s.err_col     = util_arr_grow(s.err_col,     old_bytes, new_bytes);
    s.err_msg_ptr = util_arr_grow(s.err_msg_ptr, old_bytes, new_bytes);
    s.err_msg_len = util_arr_grow(s.err_msg_len, old_bytes, new_bytes);
    s.err_hint_ptr = util_arr_grow(s.err_hint_ptr, old_bytes, new_bytes);
    s.err_hint_len = util_arr_grow(s.err_hint_len, old_bytes, new_bytes);
    s.cap_errors = new_cap;
    return 0;
}



/*
 * 区 17：主流程
 * 边界：Loader 收集模块、Parser 构造、Sema 构造、编译流程、clang 调用、代码生成、main
 * 前缀：flow_ / loader_ / parser_ / sema_ / codegen_，跨类：无
 */



ls_bit64 codegen_add_string(Codegen *cg, ls_bit64 val_ptr, ls_bit64 val_len){
    or (cg.n_strings >= cg.cap_strings) {
        ls_bit64 new_cap = cg.cap_strings * 2;
        or (new_cap == 0) { new_cap = 8; };
        ls_bit64 old_bytes = cg.cap_strings * 8;
        ls_bit64 new_bytes = new_cap * 8;
        cg.str_ptr = util_arr_grow(cg.str_ptr, old_bytes, new_bytes);
        cg.str_len = util_arr_grow(cg.str_len, old_bytes, new_bytes);
        cg.cap_strings = new_cap;
    };
    // 拷到 Arena（不 free）
    ls_mem *copy = ls_alloc(val_len + 1);
    or (val_len > 0) {
        ls_memcpy(copy, val_ptr, val_len);
    };
    ls_bit64 *sp[] = cg.str_ptr;
    ls_bit64 *sl[] = cg.str_len;
    sp[cg.n_strings] = copy;
    sl[cg.n_strings] = val_len;
    cg.n_strings = cg.n_strings + 1;
    return cg.n_strings - 1;
}

// ============================================================
// codegen_all —— 遍历所有 module（照 C 版 codegen_module）
// 和 codegen_module 的区别：
//   - codegen_module：只处理 mid 一个 module（--codegen_emit-asm 单文件时用）
//   - codegen_all：处理 ib 所有 module（--codegen_emit-asm 多文件时用）
// 语义和 C 版 codegen_module(cg, funcs, n_funcs) 完全对齐
// ============================================================
ls_bit64 codegen_all(Codegen *cg, IrBuilder *ib){
    codegen_emit_str(cg, "    .text\n");
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;
    ls_bit64 nm = ms.n_modules;
    IrFuncSoA *fs = ib.funcs;

    // 1. 遍历所有 module 的所有 func
    ls_bit64 m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start = mfs[m];
        ls_bit64 cnt = mfc[m];
        ls_bit64 i = 0;
        loop (; i < cnt ; ; ;) {
            codegen_func(cg, ib, start + i);
            i = i + 1;
        }
        m = m + 1;
    }

    // 2. 字符串常量表（和 codegen_module 一样，但需要收集所有 func 的 str）
    // 注意：字符串常量在 cg.str_* 里，跨函数共享（codegen_func 里 codegen_add_string）
    or (cg.n_strings > 0) {
        codegen_emit_str(cg, "\n    .section __TEXT,__cstring,cstring_literals\n");
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            codegen_emit_str(cg, ".Lstr_");
            ls_print_int_fd(cg.out_fd, si);
            codegen_emit_str(cg, ":\n");
            codegen_emit_str(cg, "    .asciz \"");
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { ls_print_str_fd(cg.out_fd, "\\\"", 2); };
                or (c == 92)  { codegen_emit_str(cg, "\\\\"); };
                or (c == 10)  { codegen_emit_str(cg, "\\n"); };   // 转义成字面 \n
                or (c == 9)   { codegen_emit_str(cg, "\\t"); };
                or (c == 13)  { codegen_emit_str(cg, "\\r"); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            }
            ls_print_str_fd(cg.out_fd, "\"\n", 2);
            si = si + 1;
        }
    };

    // 2.5 模块级变量（.data）—— 照 C 版 ls_codegen_globals
    ls_bit64 gm = 0;
    loop (; gm < nm ; ; ;) {
        codegen_globals_module(cg, ib, gm);
        gm = gm + 1;
    }

    // 3. .proof 段（遍历所有 module 的所有 func）
    ls_bit64 has_proof = 0;
    m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start__2 = mfs[m];
        ls_bit64 cnt__2 = mfc[m];
        ls_bit64 fi = 0;
        loop (; fi < cnt__2 ; ; ;) {
            ls_bit64 fid2 = start__2 + fi;
            ls_bit64 *fnc[] = fs.n_contracts;
            or (fnc[fid2] > 0) { has_proof = 1; };
            fi = fi + 1;
        }
        m = m + 1;
    }

    or (has_proof == 1) {
        codegen_emit_str(cg, "\n    .section __TEXT,__proof\n");
        ls_print_str_fd(cg.out_fd, "    .ascii \"LSPROOF1\"\n", 22);
        codegen_emit_str(cg, "    .long 1\n");

        // 总契约数
        ls_bit64 total = 0;
        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start__3 = mfs[m];
            ls_bit64 cnt__3 = mfc[m];
            ls_bit64 fi__2 = 0;
            loop (; fi__2 < cnt__3 ; ; ;) {
                ls_bit64 fid2__2 = start__3 + fi__2;
                ls_bit64 *fnc2[] = fs.n_contracts;
                total = total + fnc2[fid2__2];
                fi__2 = fi__2 + 1;
            }
            m = m + 1;
        }
        codegen_emit_str(cg, "    .long ");
        ls_print_int_fd(cg.out_fd, total);
        codegen_emit_str(cg, "\n");

        // 每个 func 的每个契约
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 *fnsh[] = fs.func_sig_hash;
        ls_bit64 *fncs[] = fs.contracts_start;

        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start__4 = mfs[m];
            ls_bit64 cnt__4 = mfc[m];
            ls_bit64 fi2 = 0;
            loop (; fi2 < cnt__4 ; ; ;) {
                ls_bit64 fid2__3 = start__4 + fi2;
                ls_bit64 *fnc3[] = fs.n_contracts;
                ls_bit64 nc = fnc3[fid2__3];
                ls_bit64 cbase = fncs[fid2__3];
                ls_bit64 fname_ptr = fnp[fid2__3];
                ls_bit64 fname_len = fnl[fid2__3];
                ls_bit64 fsh = fnsh[fid2__3];
                ls_bit64 ci = 0;
                loop (; ci < nc ; ; ;) {
                    ls_bit64 *cb[] = cbase;
                    ls_bit64 ctype = cb[ci * 8 + 0];
                    ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                    ls_bit64 ccond_len = cb[ci * 8 + 2];
                    ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                    ls_bit64 cmsg_len = cb[ci * 8 + 4];
                    ls_bit64 ccond_hash = cb[ci * 8 + 5];
                    ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                    ls_bit64 cfsh = cb[ci * 8 + 7];

                    codegen_emit_str(cg, "    .short ");
                    ls_print_int_fd(cg.out_fd, fname_len);
                    codegen_emit_str(cg, "\n");
                    codegen_emit_str(cg, "    .ascii \"");
                    ls_bit64 fni = 0;
                    loop (; fni < fname_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                        fni = fni + 1;
                    }
                    ls_print_str_fd(cg.out_fd, "\"\n", 2);

                    codegen_emit_str(cg, "    .quad ");
                    ls_nprint_uint_to(cg.out_fd, cfsh);
                    codegen_emit_str(cg, "\n");

                    codegen_emit_str(cg, "    .quad ");
                    ls_nprint_uint_to(cg.out_fd, ccontract_hash);
                    codegen_emit_str(cg, "\n");

                    codegen_emit_str(cg, "    .byte ");
                    or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };
                    or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };
                    or (ctype == 2) { ls_print_int_fd(cg.out_fd, 5); };
                    codegen_emit_str(cg, "\n");
                    codegen_emit_str(cg, "    .ascii \"");
                    or (ctype == 0) { codegen_emit_str(cg, "guard"); };
                    or (ctype == 1) { codegen_emit_str(cg, "ensure"); };
                    or (ctype == 2) { codegen_emit_str(cg, "proto"); };
                    ls_print_str_fd(cg.out_fd, "\"\n", 2);

                    codegen_emit_str(cg, "    .short ");
                    ls_print_int_fd(cg.out_fd, ccond_len);
                    codegen_emit_str(cg, "\n");
                    codegen_emit_str(cg, "    .ascii \"");
                    ls_bit64 cti = 0;
                    loop (; cti < ccond_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                        cti = cti + 1;
                    }
                    ls_print_str_fd(cg.out_fd, "\"\n", 2);

                    codegen_emit_str(cg, "    .quad ");
                    ls_nprint_uint_to(cg.out_fd, ccond_hash);
                    codegen_emit_str(cg, "\n");

                    codegen_emit_str(cg, "    .short ");
                    ls_print_int_fd(cg.out_fd, cmsg_len);
                    codegen_emit_str(cg, "\n");
                    codegen_emit_str(cg, "    .ascii \"");
                    // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                    or (cmsg_ptr != 0) {
                        ls_bit64 mi = 0;
                        loop (; mi < cmsg_len ; ; ;) {
                            ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                            mi = mi + 1;
                        }
                    };
                    ls_print_str_fd(cg.out_fd, "\"\n", 2);

                    ci = ci + 1;
                }
                fi2 = fi2 + 1;
            }
            m = m + 1;
        }
        ls_print_str_fd(cg.out_fd, "    .ascii \"LSPROOFE\"\n", 22);
    };

    return 0;
}

// ============================================================
// codegen_create / destroy / error / err_parser_set
// ============================================================
Codegen *codegen_create(ls_bit64 out_fd, ls_bit64 emit_comments){
    ls_mem *cgm = ls_alloc(512);
    Codegen *cg = cgm;
    cg.out_fd = out_fd;
    cg.verbose = 0;
    cg.emit_comments = emit_comments;
    cg.stack_align = 1;
    cg.label_counter = 0;
    cg.current_func_ptr = 0;
    cg.current_func_len = 0;
    cg.current_fn_idx = 0;

    ls_bit64 cap = 64;
    ls_bit64 bytes = cap * 8;
    ls_mem *m;
    m = ls_alloc(bytes); cg.str_ptr = m;
    m = ls_alloc(bytes); cg.str_len = m;
    cg.n_strings = 0;
    cg.cap_strings = cap;

    // 与 IR 层 VREG_CAP 必须同步：codegen_emit_prologue 按 vreg 索引写 ra_slot/ra_size
    ls_bit64 ra_cap = VREG_CAP;
    ls_bit64 ra_bytes = ra_cap * 8;
    m = ls_alloc(ra_bytes); cg.ra_slot = m;
    m = ls_alloc(ra_bytes); cg.ra_size = m;
    // 清零
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 *rz[] = cg.ra_size;
    ls_bit64 i = 0;
    loop (; i < ra_cap ; ; ;) {
        rs[i] = 0;
        rz[i] = 8;
        i = i + 1;
    }
    cg.ra_frame_size = 0;
    cg.ra_max_vreg = 0;

    cg.err_msg_ptr = 0;
    cg.err_msg_len = 0;

    return cg;
}

ls_bit64 codegen_destroy(Codegen *cg){
    // Arena 分配，不 free
    return 0;
}

ls_bit64 codegen_emit(Codegen *cg, ls_bit64 fmt_ptr, ls_bit64 fmt_len){
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    return 0;
}

ls_bit64 codegen_emit_comment(Codegen *cg, ls_bit64 fmt_ptr, ls_bit64 fmt_len){
    or (cg.emit_comments == 0) { return 0; };
    codegen_emit_str(cg, "    # function ");
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    codegen_emit_str(cg, "\n");
    return 0;
}


// ============================================================
// codegen_emit_epilogue（照 C 版 codegen_emit_epilogue）
// 函数尾声：leave; ret
// ============================================================
ls_bit64 codegen_emit_epilogue(Codegen *cg){
    codegen_emit_str(cg, "    leave\n");
    codegen_emit_str(cg, "    ret");        // 不含 \n
    codegen_emit_str(cg, "\n");                      // 输出 \n
    return 0;
}

// ============================================================
// codegen_emit_escaped_ascii（照 C 版 codegen_emit_escaped_ascii）
// 输出 .ascii "..."（转义 " \ \n \t \r）
// ============================================================
ls_bit64 codegen_emit_escaped_ascii(Codegen *cg, ls_bit64 s_ptr, ls_bit64 s_len){
    codegen_emit_str(cg, "    .ascii \"");
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 34)  { ls_print_str_fd(cg.out_fd, "\\\"", 2); };
        or (c == 92)  { codegen_emit_str(cg, "\\\\"); };
        or (c == 10)  { codegen_emit_str(cg, "\\n"); };   // 转义成字面 \n
        or (c == 9)   { codegen_emit_str(cg, "\\t"); };
        or (c == 13)  { codegen_emit_str(cg, "\\r"); };
        or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
            ls_print_str_fd(cg.out_fd, s_ptr + i, 1);
        };
        i = i + 1;
    }
    ls_print_str_fd(cg.out_fd, "\"\n", 2);
    return 0;
}


// codegen_emit_inst（照 C 版 codegen_emit_inst）
// 单条 IR 指令翻译
// ============================================================
ls_bit64 codegen_emit_inst(Codegen *cg, IrBuilder *ib, ls_bit64 inst_idx){
    or (inst_idx == 0) { return 0; };

    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[]        = is.op;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;

    ls_bit64 op       = op_arr[inst_idx];
    ls_bit64 dst = dst_arr[inst_idx];
    // 自举坑：
    // 早期 src1/src2 用 -1 当「无」的哨兵，但 ls_bit64 无符号，`src1 < 0`
    // 恒假 → IR_MOV 永远走「有 src1」分支，imm 整段被跳过，表现为
    // 「所有整数字面量编译成 0」。
    // 现方案：哨兵 = BUILD_ERR（0xFFFFFFFFFFFFFFFF），判断 = `== BUILD_ERR`。
    // ⚠️ imm 不是哨兵字段（0 是合法立即数），判「有无操作数」只看 src1/src2。
    ls_bit64 src1 = src1_arr[inst_idx];
    ls_bit64 src2 = src2_arr[inst_idx];
    ls_bit64 imm      = imm_arr[inst_idx];  // ⚠️ 不是哨兵：0 是合法立即数/label/param，判有无只看 src1/src2
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64 lbl_len  = label_len_arr[inst_idx];

    // ===== 10 个基础 op =====
    or (op == IR_NOP) {
        codegen_emit_str(cg, "    nop\n");
        return 0;
    };
    or (op == IR_LABEL) {
        codegen_emit_label(cg, imm);
        return 0;
    };
    or (op == IR_JUMP) {
        codegen_emit_str(cg, "    jmp .L_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, imm);
        codegen_emit_str(cg, "\n");
        return 0;
    };
    or (op == IR_JUMP_IF) {
        codegen_load_vreg(cg, 0, src1);   // 0 = RAX
        codegen_emit_str(cg, "    test %rax, %rax\n");
        codegen_emit_str(cg, "    jne .L_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, imm);
        codegen_emit_str(cg, "\n");
        return 0;
    };
    or (op == IR_JUMP_IF_NOT) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    test %rax, %rax\n");
        codegen_emit_str(cg, "    je .L_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, imm);
        codegen_emit_str(cg, "\n");
        return 0;
    };
    or (op == IR_MOV) {
        or (src1 != BUILD_ERR) {
            codegen_load_vreg(cg, 0, src1);   // RAX
            codegen_store_vreg(cg, dst, 0);
        };
        or (src1 == BUILD_ERR) {
            codegen_emit_str(cg, "    movq $");
            ls_print_int_fd(cg.out_fd, imm);
            codegen_emit_str(cg, ", %rax\n");
            codegen_store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_TRUNC) {
        // 显式强转 / 窄类型赋值：按宽度截断并扩展
        codegen_load_vreg(cg, 0, src1);
        or (imm == 1 && src2 == 1) { codegen_emit_str(cg, "    movsbq %al, %rax\n"); };
        or (imm == 1 && src2 != 1) { codegen_emit_str(cg, "    movzbq %al, %rax\n"); };
        or (imm == 2 && src2 == 1) { codegen_emit_str(cg, "    movswq %ax, %rax\n"); };
        or (imm == 2 && src2 != 1) { codegen_emit_str(cg, "    movzwq %ax, %rax\n"); };
        or (imm == 4 && src2 == 1) { codegen_emit_str(cg, "    movslq %eax, %rax\n"); };
        or (imm == 4 && src2 != 1) { codegen_emit_str(cg, "    movl %eax, %eax\n"); };
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== v3.0：调用点契约守卫 =====
    //   cond_v(src1) != 0 → 放行；否则 stderr 打消息 → ls_exit(1)
    //   ⚠️ 这里不能用 rdi/rsi 直接拼缓冲区（会被调度器/闭包写回踩掉），
    //   改走 codegen_add_string 生成的 .Lstr_N 常量，和普通字符串同段输出。
    or (op == IR_CONTRACT_CHECK) {
        // 谓词求值一次
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    test %rax, %rax\n");
        codegen_emit_str(cg, "    jne .Lccok_");
        ls_print_int_fd(cg.out_fd, inst_idx);
        codegen_emit_str(cg, "\n");

        // 消息常量："contract violation: <cond_text>\n"
        //   label_ptr/label_len 存的是谓词原文（三种契约统一）
        ls_mem *mb_m = ls_alloc(lbl_len + 64);
        ls_bit64 mb = mb_m;
        ls_memcpy(mb, "contract violation: ", 20);
        ls_bit64 ml = 20;
        or (lbl_len > 0) {
            ls_memcpy(mb + ml, lbl_ptr, lbl_len);
            ml = ml + lbl_len;
        };
        ls_memcpy(mb + ml, "\n", 1);
        ml = ml + 1;
        ls_bit64 mid = codegen_add_string(cg, mb, ml);

        codegen_emit_str(cg, "    lea .Lstr_");
        ls_print_int_fd(cg.out_fd, mid);
        codegen_emit_str(cg, "(%rip), %rsi\n");      // buf = rsi
        codegen_emit_str(cg, "    mov $2, %rdi\n");   // fd = rdi (stderr)
        codegen_emit_str(cg, "    mov $");
        ls_print_int_fd(cg.out_fd, ml);
        codegen_emit_str(cg, ", %rdx\n");
        codegen_emit_str(cg, "    call _ls_print_str_fd\n");
        // imm >= 0：守卫失败 → 返回该 vreg（返回契约：return 0）
        // imm <  0：守卫失败 → ls_exit(1)（调用点契约：直接终止）
        // ★ imm 是 ls_bit64（无符号），v < 0 恒假 → 用符号位掩码判
        ls_bit64 imm_neg = imm & 0x8000000000000000;
        or (imm_neg == 0) {
            codegen_load_vreg(cg, 0, imm);
            codegen_emit_str(cg, "    leave\n");
            codegen_emit_str(cg, "    ret\n");
        };
        or (imm_neg != 0) {
            codegen_emit_str(cg, "    mov $1, %rdi\n");
            codegen_emit_str(cg, "    call _ls_exit\n");
        };

        codegen_emit_str(cg, ".Lccok_");
        ls_print_int_fd(cg.out_fd, inst_idx);
        codegen_emit_str(cg, ":\n");
        return 0;
    };
    // ===== v3.0：协议打印（--protocol-print）=====
    //   运行时输出：[proto] <被调函数名>#<序号> = <传参值>\n
    //   走 codegen_add_string 取静态前缀，值用 _ls_print_int_fd 直接打
    or (op == IR_PROTOCOL_PRINT) {
        // 前缀："[proto] " + 函数名 + "#" + 序号 + " = "
        ls_mem *pb_m = ls_alloc(lbl_len + 64);
        ls_bit64 pb = pb_m;
        ls_memcpy(pb, "[proto] ", 8);
        ls_bit64 pl = 8;
        or (lbl_len > 0) {
            ls_memcpy(pb + pl, lbl_ptr, lbl_len);
            pl = pl + lbl_len;
        };
        ls_memcpy(pb + pl, "#", 1);
        pl = pl + 1;
        // 序号（十进制，小整数直接一位位生成）
        pl = pl + util_int_to_dec_digits(pb + pl, imm);
        ls_memcpy(pb + pl, " = ", 3);
        pl = pl + 3;
        ls_bit64 pid = codegen_add_string(cg, pb, pl);

        codegen_emit_str(cg, "    lea .Lstr_");
        ls_print_int_fd(cg.out_fd, pid);
        codegen_emit_str(cg, "(%rip), %rsi\n");
        codegen_emit_str(cg, "    mov $2, %rdi\n");
        codegen_emit_str(cg, "    mov $");
        ls_print_int_fd(cg.out_fd, pl);
        codegen_emit_str(cg, ", %rdx\n");
        codegen_emit_str(cg, "    call _ls_print_str_fd\n");

        // 传参值（idx 用 imm 区分，打印为 #N 已含在值前）
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    mov %rax, %rsi\n");
        codegen_emit_str(cg, "    mov $2, %rdi\n");
        codegen_emit_str(cg, "    call _ls_print_int_fd\n");

        // 换行
        ls_bit64 nid = codegen_add_string(cg, "\n", 1);
        codegen_emit_str(cg, "    lea .Lstr_");
        ls_print_int_fd(cg.out_fd, nid);
        codegen_emit_str(cg, "(%rip), %rsi\n");
        codegen_emit_str(cg, "    mov $2, %rdi\n");
        codegen_emit_str(cg, "    mov $1, %rdx\n");
        codegen_emit_str(cg, "    call _ls_print_str_fd\n");
        return 0;
    };
    or (op == IR_LOAD) {
        codegen_load_vreg(cg, 0, src1);   // RAX = addr
        codegen_emit_str(cg, "    mov (%rax), %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_STORE) {
        codegen_load_vreg(cg, 0, dst);    // RAX = addr
        codegen_load_vreg(cg, 1, src1);   // RCX = val
        codegen_emit_str(cg, "    mov %rcx, (%rax)\n");
        return 0;
    };
    or (op == IR_ADD) {
        codegen_load_vreg(cg, 0, src1);   // RAX
        or (src2 != BUILD_ERR) {
            codegen_load_vreg(cg, 1, src2);   // RCX
            codegen_emit_str(cg, "    add %rcx, %rax\n");
        };
        or (src2 == BUILD_ERR) {
            codegen_emit_str(cg, "    add $");
            ls_print_int_fd(cg.out_fd, imm);
            codegen_emit_str(cg, ", %rax\n");
        };
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_ADDR) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 off = rs[src1];
        ls_bit64 size = rz[src1];
        ls_bit64 base = off;
        codegen_emit_str(cg, "    lea ");
        ls_print_int_fd(cg.out_fd, base);
        codegen_emit_str(cg, "(%rbp), %rax");
        codegen_emit_str(cg, "\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_SUB) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    sub %rcx, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    imul %rcx, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_RET) {
        or (src1 != BUILD_ERR) {
            codegen_load_vreg(cg, 0, src1);   // RAX
            // 浮点返回值：rax → xmm0
            ls_bit64 is_f = ir_vreg_get_float(ib, cg.current_fn_idx, src1);
            or (is_f == 1) {
                codegen_emit_str(cg, "    movq %rax, %xmm0\n");
            };
        };
        codegen_emit_epilogue(cg);
        return 0;
    };

    // ===== DIV / MOD / NEG =====
    or (op == IR_DIV) {
        codegen_load_vreg(cg, 0, src1);   // RAX
        codegen_load_vreg(cg, 1, src2);   // RCX
        // 无符号 → xorl %edx（零扩展）+ div；否则 cqo + idiv
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    xorl %edx, %edx\n");
            codegen_emit_str(cg, "    div %rcx\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    cqo\n");
            codegen_emit_str(cg, "    idiv %rcx\n");
        };
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MOD) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    xorl %edx, %edx\n");
            codegen_emit_str(cg, "    div %rcx\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    cqo\n");
            codegen_emit_str(cg, "    idiv %rcx\n");
        };
        codegen_store_vreg(cg, dst, 2);   // RDX
        return 0;
    };
    or (op == IR_NEG) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    neg %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== AND / OR / XOR / NOT / SHL / SHR =====
    or (op == IR_AND) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    and %rcx, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_OR) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    or %rcx, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_XOR) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    xor %rcx, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_NOT) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    not %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHL) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    shl %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHR) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    shr %cl, %rax\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    sar %cl, %rax\n");
        };
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== 比较（CMP_EQ / CMP_NE / CMP_LT / CMP_GT / CMP_LE / CMP_GE）=====
    or (op == IR_CMP_EQ) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        codegen_emit_str(cg, "    sete %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        codegen_emit_str(cg, "    setne %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    setb %cl\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    setl %cl\n");
        };
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    seta %cl\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    setg %cl\n");
        };
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    setbe %cl\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    setle %cl\n");
        };
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE) {
        codegen_load_vreg(cg, 0, src1);
        codegen_load_vreg(cg, 1, src2);
        codegen_emit_str(cg, "    cmp %rcx, %rax\n");
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            codegen_emit_str(cg, "    setae %cl\n");
        };
        or (ir_vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            codegen_emit_str(cg, "    setge %cl\n");
        };
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== 函数 =====
    or (op == IR_PARAM) {
        ls_bit64 idx = imm;
        // 判断浮点参数：用 vreg_is_float（C 版靠 inst->label == "f"，自举版靠 vreg_is_float）
        ls_bit64 is_f__2 = ir_vreg_get_float(ib, cg.current_fn_idx, src1);
        or (is_f__2 == 1) {
            // 浮点参数走 xmm0-xmm7
            or (idx < 8) {
                codegen_load_vreg(cg, 0, src1);   // RAX
                codegen_emit_str(cg, "    movq %rax, %xmm");
                ls_print_int_fd(cg.out_fd, idx);
                codegen_emit_str(cg, "\n");
            };
            return 0;
        };
        // 整数参数
        or (idx == 0) { codegen_load_vreg(cg, 7, src1); };   // rdi = 7
        or (idx == 1) { codegen_load_vreg(cg, 6, src1); };   // rsi = 6
        or (idx == 2) { codegen_load_vreg(cg, 2, src1); };   // rdx = 2
        or (idx == 3) { codegen_load_vreg(cg, 1, src1); };   // rcx = 1
        or (idx == 4) { codegen_load_vreg(cg, 8, src1); };   // r8 = 8
        or (idx == 5) { codegen_load_vreg(cg, 9, src1); };   // r9 = 9
        // 6+ 栈传参：第 7 个起用 push（与 C 版 codegen 一致）
        or (idx >= 6) {
            codegen_load_vreg(cg, 0, src1);   // RAX
            codegen_emit_str(cg, "    push %rax");
            codegen_emit_str(cg, "\n");
        };
        return 0;
    };
    or (op == IR_CALL) {
        codegen_emit_str(cg, "    call _");
        or (lbl_ptr != 0) {
            ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        };
        codegen_emit_str(cg, "\n");
        or (dst != BUILD_ERR) {
            // 浮点返回值：xmm0 → rax
            ls_bit64 is_f__3 = ir_vreg_get_float(ib, cg.current_fn_idx, dst);
            or (is_f__3 == 1) {
                codegen_emit_str(cg, "    movq %xmm0, %rax\n");
            };
            codegen_store_vreg(cg, dst, 0);
        };
        return 0;
    };

    // ===== 浮点算术 / 比较 =====
    or (op == IR_MOV_F) {
        or (lbl_ptr != 0) {
            ls_bit64 bits = util_str_to_double_bits(lbl_ptr, lbl_len);
            codegen_emit_str(cg, "    movabs $");            // 12（不是 13）
            ls_print_int_fd(cg.out_fd, bits);
            codegen_emit_str(cg, ", %rax\n");
            codegen_store_vreg(cg, dst, 0);
        };
        or (lbl_ptr == 0 && src1 != BUILD_ERR) {
            codegen_load_vreg(cg, 0, src1);
            codegen_store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_ADD_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    addsd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    movq %xmm0, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SUB_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    subsd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    movq %xmm0, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    mulsd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    movq %xmm0, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_DIV_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    divsd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    movq %xmm0, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_F2I) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_emit_str(cg, "    cvttsd2si %xmm0, %rax\n");   // 26（不是 25）
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_EQ_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");    // 25（不是 23）
        codegen_emit_str(cg, "    sete %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    setne %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    setb %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    seta %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    setbe %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE_F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    movq %rax, %xmm0\n");
        codegen_load_vreg(cg, 0, src2);
        codegen_emit_str(cg, "    movq %rax, %xmm1\n");
        codegen_emit_str(cg, "    ucomisd %xmm1, %xmm0\n");
        codegen_emit_str(cg, "    setae %cl\n");
        codegen_emit_str(cg, "    movzbq %cl, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_STR) {
        ls_bit64 str_id = codegen_add_string(cg, lbl_ptr, lbl_len);
        codegen_emit_str(cg, "    lea .Lstr_");
        ls_print_int_fd(cg.out_fd, str_id);
        codegen_emit_str(cg, "(%rip), %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_I2F) {
        codegen_load_vreg(cg, 0, src1);
        codegen_emit_str(cg, "    cvtsi2sd %rax, %xmm0\n");
        codegen_emit_str(cg, "    movq %xmm0, %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_GLOBAL) {
        codegen_emit_str(cg, "    lea _");
        ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        codegen_emit_str(cg, "(%rip), %rax\n");
        codegen_store_vreg(cg, dst, 0);
        return 0;
    };

    // switch 分派区的指令由 codegen_emit_switch_block 整段消费，这里只吞掉
    or (op == IR_SWITCH) { return 0; };
    or (op == IR_CASE) { return 0; };
    or (op == IR_DEFAULT) { return 0; };
    or (op == IR_END_SWITCH) { return 0; };

    // 兜底
    codegen_emit_str(cg, "    # unknown op\n");

    // 补其他 33 个 op


    return 0;
}

ls_bit64 codegen_emit_label(Codegen *cg, ls_bit64 label){
    codegen_emit_str(cg, ".L_");
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    codegen_emit_str(cg, "_");
    ls_print_int_fd(cg.out_fd, label);
    codegen_emit_str(cg, ":\n");
    return 0;
}

// ============================================================
// codegen_emit_prologue（照 C 版 codegen_emit_prologue）
// 函数序言：push rbp; mov rsp, rbp; sub $frame, rsp; 参数搬栈槽
// ============================================================
ls_bit64 codegen_emit_prologue(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[] = fs.next_vreg;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    ls_bit64 vs_null = 0;
    or (fnvs[fid] == 0) { vs_null = 1; };
    ls_bit64 *vs[] = fnvs[fid];

    // 1. 算 max_vreg + 分配栈槽（按 vreg_sizes 累加）
    ls_bit64 max_vreg = fnv[fid];
    ls_bit64 off = 0;
    // ★ 越界即报错：ra_slot/ra_size 容量为 VREG_CAP，超了会写出界
    or (max_vreg >= VREG_CAP) {
        codegen_set_error(cg, "单函数 vreg 数超过 VREG_CAP", 33);
        return 0;
    };
    ls_bit64 i = 0;
    loop (; i <= max_vreg ; ; ;) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 sz = 8;
        or (vs_null == 0) { sz = vs[i]; };
        or (sz < 8) { sz = 8; };
        off = off + sz;
        rs[i] = 0 - off;
        rz[i] = sz;
        i = i + 1;
    }
    cg.ra_max_vreg = max_vreg;
    cg.ra_frame_size = (off + 15) / 16 * 16;

    // 2. 输出函数序言
    codegen_emit_str(cg, "\n");
    codegen_emit_str(cg, "    .globl _");
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    codegen_emit_str(cg, "\n");
    codegen_emit_str(cg, "_");
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    codegen_emit_str(cg, ":\n");
    codegen_emit_str(cg, "    push %rbp");
    codegen_emit_str(cg, "\n");
    codegen_emit_str(cg, "    mov %rsp, %rbp");
    codegen_emit_str(cg, "\n");
    codegen_emit_str(cg, "    sub $");
    ls_print_int_fd(cg.out_fd, cg.ra_frame_size);
    codegen_emit_str(cg, ", %rsp");
    codegen_emit_str(cg, "\n");

    // 3. 参数从物理寄存器搬到栈槽
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 np = fnp2[fid];
    // 先数一下整数参数总数（栈参数偏移要用）
    ls_bit64 n_int_total = 0;
    ls_bit64 pj = 0;
    loop (; pj < np ; ; ;) {
        ls_bit64 *fnvf0[] = fs.vreg_is_float_start;
        ls_bit64 is_f0 = 0;
        or (fnvf0[fid] != 0) {
            ls_bit64 *vf0[] = fnvf0[fid];
            is_f0 = vf0[pj];
        };
        or (is_f0 == 0) { n_int_total = n_int_total + 1; };
        pj = pj + 1;
    }
    ls_bit64 int_idx = 0;
    ls_bit64 float_idx = 0;
    ls_bit64 pi = 0;
    loop (; pi < np ; ; ;) {
        ls_bit64 *rs2[] = cg.ra_slot;
        ls_bit64 offp = rs2[pi];
        ls_bit64 *fnvf[] = fs.vreg_is_float_start;
        ls_bit64 is_float = 0;
        or (fnvf[fid] != 0) {
            ls_bit64 *vf[] = fnvf[fid];
            is_float = vf[pi];
        };
        or (is_float == 1) {
            or (float_idx < 8) {
                codegen_emit_str(cg, "    movq %xmm");
                ls_print_int_fd(cg.out_fd, float_idx);
                codegen_emit_str(cg, ", ");
                ls_print_int_fd(cg.out_fd, offp);
                codegen_emit_str(cg, "(%rbp)\n");
                float_idx = float_idx + 1;
            };
        };
        or (is_float == 0) {
            or (int_idx < 6) {
                codegen_emit_str(cg, "    mov %");
                or (int_idx == 0) { codegen_emit_str(cg, "rdi"); };
                or (int_idx == 1) { codegen_emit_str(cg, "rsi"); };
                or (int_idx == 2) { codegen_emit_str(cg, "rdx"); };
                or (int_idx == 3) { codegen_emit_str(cg, "rcx"); };
                or (int_idx == 4) { codegen_emit_str(cg, "r8"); };
                or (int_idx == 5) { codegen_emit_str(cg, "r9"); };
                codegen_emit_str(cg, ", ");
                ls_print_int_fd(cg.out_fd, offp);
                codegen_emit_str(cg, "(%rbp)\n");
            };
            // 第 7+ 个整数参数：调用方按 param[0..] 顺序 push，
            // 越靠后的参数地址越低。第 6 个（首个栈参数）在 16(%rbp)。
            or (int_idx >= 6) {
                codegen_emit_str(cg, "    mov ");
                ls_print_int_fd(cg.out_fd, 16 + (n_int_total - 1 - int_idx) * 8);
                codegen_emit_str(cg, "(%rbp), %rax\n");
                codegen_emit_str(cg, "    mov %rax, ");
                ls_print_int_fd(cg.out_fd, offp);
                codegen_emit_str(cg, "(%rbp)\n");
            };
            int_idx = int_idx + 1;
        };
        pi = pi + 1;
    }

    return 0;
}


// ============================================================
// codegen_emit / codegen_emit_label / codegen_emit_comment
// 注：无名语言没有 vfprintf，codegen_emit 只输出纯文本（调用方拼好格式）
// ============================================================
ls_bit64 codegen_emit_str(Codegen *cg, ls_bit64 s_ptr){
    ls_bit64 n = ls_strlen(s_ptr);
    return ls_print_str_fd(cg.out_fd, s_ptr, n);
}

ls_bit64 codegen_emit_switch_block(Codegen *cg, IrBuilder *ib, ls_bit64 sw_idx){
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[]        = is.op;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    ls_bit64 *next_arr[]      = is.next;

    ls_bit64 sel = src1_arr[sw_idx];

    // 收集 CASE（最多 64 个）：key 用 label 文本转数字
    ls_bit64 keys[64];
    ls_bit64 labels[64];
    ls_bit64 n = 0;
    ls_bit64 label_default = 0 - 1;

    ls_bit64 cur = next_arr[sw_idx];
    loop (; cur != 0 && op_arr[cur] == IR_CASE ; ; ;) {
        or (n < 64) {
            keys[n]   = control_switch_str_to_int(label_ptr_arr[cur], label_len_arr[cur]);
            labels[n] = imm_arr[cur];
            n = n + 1;
        };
        cur = next_arr[cur];
    }
    or (cur != 0 && op_arr[cur] == IR_DEFAULT) {
        label_default = imm_arr[cur];
        cur = next_arr[cur];
    }
    or (cur != 0 && op_arr[cur] == IR_END_SWITCH) {
        cur = next_arr[cur];
    }

    // 没有活臂 → 不生成任何跳转
    or (n == 0) { return cur; };

    // 求 min / max
    ls_bit64 kmin = keys[0];
    ls_bit64 kmax = keys[0];
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        or (keys[i] < kmin) { kmin = keys[i]; };
        or (keys[i] > kmax) { kmax = keys[i]; };
        i = i + 1;
    }
    ls_bit64 span = kmax - kmin;

    // 稠密：臂数 >= 4，跨度 <= 4096 且 <= 4*臂数
    ls_bit64 dense = 0;
    or (n >= 4 && span <= 4096 && span <= n * 4) { dense = 1; };

    codegen_load_vreg(cg, 0, sel);   // RAX = 被分派值

    or (dense == 1) {
        ls_bit64 jt_id = cg.label_counter;
        cg.label_counter = jt_id + 1;

        codegen_emit_str(cg, "    sub $");
        ls_print_int_fd(cg.out_fd, kmin);
        codegen_emit_str(cg, ", %rax\n");
        codegen_emit_str(cg, "    cmp $");
        ls_print_int_fd(cg.out_fd, span);
        codegen_emit_str(cg, ", %rax\n");
        codegen_emit_str(cg, "    ja .L_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, label_default);
        codegen_emit_str(cg, "\n");
        codegen_emit_str(cg, "    lea .Ljt_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, jt_id);
        codegen_emit_str(cg, "(%rip), %rcx\n");
        codegen_emit_str(cg, "    mov (%rcx,%rax,8), %rax\n");
        codegen_emit_str(cg, "    add %rcx, %rax\n");
        codegen_emit_str(cg, "    jmp *%rax\n");

        // 跳转表：段内偏移（.quad 目标 - 表基址），macOS 才不会全零
        codegen_emit_str(cg, ".p2align 3\n");
        codegen_emit_str(cg, ".Ljt_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, jt_id);
        codegen_emit_str(cg, ":\n");

        ls_bit64 v = kmin;
        loop (; v <= kmax ; ; ;) {
            ls_bit64 target = label_default;
            ls_bit64 j = 0;
            loop (; j < n ; ; ;) {
                or (keys[j] == v) { target = labels[j]; j = n; };
                or (keys[j] != v) { j = j + 1; };
            }
            codegen_emit_str(cg, "    .quad .L_");
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            codegen_emit_str(cg, "_");
            ls_print_int_fd(cg.out_fd, target);
            codegen_emit_str(cg, " - .Ljt_");
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            codegen_emit_str(cg, "_");
            ls_print_int_fd(cg.out_fd, jt_id);
            codegen_emit_str(cg, "\n");
            v = v + 1;
        }
        return cur;
    };

    // 稀疏：cmp + je 直落
    i = 0;
    loop (; i < n ; ; ;) {
        codegen_emit_str(cg, "    cmp $");
        ls_print_int_fd(cg.out_fd, keys[i]);
        codegen_emit_str(cg, ", %rax\n");
        codegen_emit_str(cg, "    je .L_");
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        codegen_emit_str(cg, "_");
        ls_print_int_fd(cg.out_fd, labels[i]);
        codegen_emit_str(cg, "\n");
        i = i + 1;
    }
    codegen_emit_str(cg, "    jmp .L_");
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    codegen_emit_str(cg, "_");
    ls_print_int_fd(cg.out_fd, label_default);
    codegen_emit_str(cg, "\n");

    return cur;
}

ls_bit64 codegen_error(Codegen *cg){
    // 简化：返回固定错误
    return 0;
}

ls_bit64 codegen_func(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnh[] = fs.head;

    cg.current_func_ptr = fnp[fid];
    cg.current_func_len = fnl[fid];
    cg.current_fn_idx = fid;

    codegen_emit_comment(cg, fnp[fid], fnl[fid]);
    codegen_emit_prologue(cg, ib, fid);

    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;
    ls_bit64 *iop[] = is.op;
    ls_bit64 cur = fnh[fid];
    // 死代码跳过（对齐 C 版 inst_is_unreachable）：
    // JUMP / RET 之后的非 LABEL 指令不发射；LABEL 必须照常发射并清除该状态
    ls_bit64 prev_op = 0 - 1;
    loop (; cur != 0 ; ; ;) {
        // SWITCH 块整段消费，跳到 END_SWITCH 之后
        or (iop[cur] == IR_SWITCH) {
            cur = codegen_emit_switch_block(cg, ib, cur);
            prev_op = IR_END_SWITCH;
        };
        or (iop[cur] != IR_SWITCH) {
            ls_bit64 skip = 0;
            or (iop[cur] != IR_LABEL) {
                or (prev_op == IR_JUMP) { skip = 1; };
                or (prev_op == IR_RET)  { skip = 1; };
            };
            or (skip == 0) {
                codegen_emit_inst(cg, ib, cur);
                or (iop[cur] == IR_LABEL) { prev_op = 0 - 1; };
                or (iop[cur] != IR_LABEL) { prev_op = iop[cur]; };
            };
            cur = next_arr[cur];
        };
    }

    // 兜底：函数体最后一条不是 RET 时补一个默认 return 0（对齐 C 版）
    ls_bit64 tail_op = 0 - 1;
    ls_bit64 *ftl[] = fs.tail;
    or (ftl[fid] != 0) {
        ls_bit64 *iop__2[] = is.op;
        tail_op = iop__2[ftl[fid]];
    };
    or (tail_op != IR_RET) {
        codegen_emit_str(cg, "    movq $0, %rax\n");
        codegen_emit_str(cg, "    leave\n");
        codegen_emit_str(cg, "    ret\n");
    };

    return 0;
}

// 输出某模块的 .data 段（照 C 版 ls_codegen_globals）
ls_bit64 codegen_globals_module(Codegen *cg, IrBuilder *ib, ls_bit64 mid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *gcnt[] = ms.g_counts;
    ls_bit64 n = gcnt[mid];
    or (n <= 0) { return 0; };

    ls_bit64 *gnp[] = ms.g_names_ptr;
    ls_bit64 *gnl[] = ms.g_names_len;
    ls_bit64 *gsz[] = ms.g_sizes;
    ls_bit64 *ghi[] = ms.g_has_init;
    ls_bit64 *giv[] = ms.g_init_vals;

    codegen_emit_str(cg, "\n    .data\n");
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1; ;) {
        ls_bit64 idx = mid * 128 + k;
        codegen_emit_str(cg, "    .p2align 3\n_");
        ls_print_str_fd(cg.out_fd, gnp[idx], gnl[idx]);
        codegen_emit_str(cg, ":\n");
        or (ghi[idx] == 1 && gsz[idx] == 8) {
            codegen_emit_str(cg, "    .quad ");
            ls_print_int_fd(cg.out_fd, giv[idx]);
            codegen_emit_str(cg, "\n");
        };
        or (ghi[idx] != 1 || gsz[idx] != 8) {
            codegen_emit_str(cg, "    .space ");
            ls_print_int_fd(cg.out_fd, gsz[idx]);
            codegen_emit_str(cg, "\n");
        };
    }
    return n;
}


// ============================================================
// codegen_load_vreg / codegen_store_vreg
// ============================================================
ls_bit64 codegen_load_vreg(Codegen *cg, ls_bit64 dst_reg, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) {
        codegen_emit_str(cg, "    movq $0, %");
        codegen_reg_name_fd(cg.out_fd, dst_reg);
        codegen_emit_str(cg, "\n");
        return 0;
    };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) {
        codegen_emit_str(cg, "    movq $0, %");
        codegen_reg_name_fd(cg.out_fd, dst_reg);
        codegen_emit_str(cg, "\n");
        return 0;
    };
    codegen_emit_str(cg, "    mov ");
    ls_print_int_fd(cg.out_fd, off);
    codegen_emit_str(cg, "(%rbp), %");
    codegen_reg_name_fd(cg.out_fd, dst_reg);
    codegen_emit_str(cg, "\n");
    return 0;
}

ls_bit64 codegen_module(Codegen *cg, IrBuilder *ib, ls_bit64 mid){
    codegen_emit_str(cg, "    .text\n");
    
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;
    ls_bit64 start = mfs[mid];
    ls_bit64 cnt = mfc[mid];
    IrFuncSoA *fs = ib.funcs;      
    ls_bit64 *fnp[] = fs.name_ptr; 
    ls_bit64 *fnl[] = fs.name_len;

    ls_bit64 i = 0;
    loop (; i < cnt ; ; ;) {
        ls_bit64 fid = start + i;
        codegen_func(cg, ib, fid);
        i = i + 1;
    }

    // 字符串常量
    or (cg.n_strings > 0) {
        codegen_emit_str(cg, "\n    .section __TEXT,__cstring,cstring_literals\n");
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            codegen_emit_str(cg, ".Lstr_");
            ls_print_int_fd(cg.out_fd, si);
            codegen_emit_str(cg, ":\n");
            codegen_emit_str(cg, "    .asciz \"");
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { ls_print_str_fd(cg.out_fd, "\\\"", 2); };
                or (c == 92)  { codegen_emit_str(cg, "\\\\"); };
                or (c == 10)  { codegen_emit_str(cg, "\\n"); };   // 转义成字面 \n
                or (c == 9)   { codegen_emit_str(cg, "\\t"); };
                or (c == 13)  { codegen_emit_str(cg, "\\r"); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            }
            ls_print_str_fd(cg.out_fd, "\"\n", 2);
            si = si + 1;
        }
    };

    // .proof 段（契约证明 v2）
    ls_bit64 has_proof = 0;
    ls_bit64 fi2 = 0;
    loop (; fi2 < cnt ; ; ;) {
        ls_bit64 fid2 = start + fi2;
        ls_bit64 *fnc[] = fs.n_contracts;
        or (fnc[fid2] > 0) { has_proof = 1; };
        fi2 = fi2 + 1;
    }
    or (has_proof == 1) {
        codegen_emit_str(cg, "\n    .section __TEXT,__proof\n");
        ls_print_str_fd(cg.out_fd, "    .ascii \"LSPROOF1\"\n", 22);
        codegen_emit_str(cg, "    .long 1\n");
        // 总契约数
        ls_bit64 total = 0;
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2__2 = start + fi2;
            ls_bit64 *fnc2[] = fs.n_contracts;
            total = total + fnc2[fid2__2];
            fi2 = fi2 + 1;
        }
        codegen_emit_str(cg, "    .long ");
        ls_print_int_fd(cg.out_fd, total);
        codegen_emit_str(cg, "\n");
        // 每个契约
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2__3 = start + fi2;
            // 契约数
            ls_bit64 *fnc3[] = fs.n_contracts;
            ls_bit64 nc = fnc3[fid2__3];
            // 契约块
            ls_bit64 *fncs[] = fs.contracts_start;
            ls_bit64 cbase = fncs[fid2__3];
            // 函数名
            ls_bit64 fname_ptr = fnp[fid2__3];
            ls_bit64 fname_len = fnl[fid2__3];
            // 函数签名哈希
            ls_bit64 *fnsh[] = fs.func_sig_hash;
            ls_bit64 fsh = fnsh[fid2__3];
            ls_bit64 ci = 0;
            loop (; ci < nc ; ; ;) {
                // 契约结构：type / cond_text / msg / cond_hash / contract_hash / func_sig_hash
                // 每个契约 8 个 ls_bit64（64 字节）
                ls_bit64 *cb[] = cbase;
                ls_bit64 ctype = cb[ci * 8 + 0];
                ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                ls_bit64 ccond_len = cb[ci * 8 + 2];
                ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                ls_bit64 cmsg_len = cb[ci * 8 + 4];
                ls_bit64 ccond_hash = cb[ci * 8 + 5];
                ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                // 函数名
                codegen_emit_str(cg, "    .short ");
                ls_print_int_fd(cg.out_fd, fname_len);
                codegen_emit_str(cg, "\n");
                codegen_emit_str(cg, "    .ascii \"");
                ls_bit64 fni = 0;
                loop (; fni < fname_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                    fni = fni + 1;
                }
                ls_print_str_fd(cg.out_fd, "\"\n", 2);
                // func_sig_hash
                codegen_emit_str(cg, "    .quad ");
                ls_nprint_uint_to(cg.out_fd, fsh);
                codegen_emit_str(cg, "\n");
                // contract_hash
                codegen_emit_str(cg, "    .quad ");
                ls_nprint_uint_to(cg.out_fd, ccontract_hash);
                codegen_emit_str(cg, "\n");
                // type
                codegen_emit_str(cg, "    .byte ");
                or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };  // guard 5
                or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };  // ensure 6
                or (ctype == 2) { ls_print_int_fd(cg.out_fd, 5); };  // proto 5
                codegen_emit_str(cg, "\n");
                codegen_emit_str(cg, "    .ascii \"");
                or (ctype == 0) { codegen_emit_str(cg, "guard"); };
                or (ctype == 1) { codegen_emit_str(cg, "ensure"); };
                or (ctype == 2) { codegen_emit_str(cg, "proto"); };
                ls_print_str_fd(cg.out_fd, "\"\n", 2);
                // cond_text
                codegen_emit_str(cg, "    .short ");
                ls_print_int_fd(cg.out_fd, ccond_len);
                codegen_emit_str(cg, "\n");
                codegen_emit_str(cg, "    .ascii \"");
                ls_bit64 cti = 0;
                loop (; cti < ccond_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                    cti = cti + 1;
                }
                ls_print_str_fd(cg.out_fd, "\"\n", 2);
                // cond_hash
                codegen_emit_str(cg, "    .quad ");
                ls_nprint_uint_to(cg.out_fd, ccond_hash);
                codegen_emit_str(cg, "\n");
                // msg
                codegen_emit_str(cg, "    .short ");
                ls_print_int_fd(cg.out_fd, cmsg_len);
                codegen_emit_str(cg, "\n");
                codegen_emit_str(cg, "    .ascii \"");
                // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                or (cmsg_ptr != 0) {
                    ls_bit64 mi = 0;
                    loop (; mi < cmsg_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                        mi = mi + 1;
                    }
                };
                ls_print_str_fd(cg.out_fd, "\"\n", 2);
                ci = ci + 1;
            }
            fi2 = fi2 + 1;
        }
        ls_print_str_fd(cg.out_fd, "    .ascii \"LSPROOFE\"\n", 22);
    };

    return 0;
}
// ============================================================
// 寄存器名
// RAX=0, RCX=1, RDX=2, RBX=3, RSP=4, RBP=5, RSI=6, RDI=7
// ============================================================
ls_bit64 codegen_reg_name_fd(ls_bit64 fd, ls_bit64 reg){
    or (reg == 0) { ls_print_str_fd(fd, "rax", 3); return 0; }
    or (reg == 1) { ls_print_str_fd(fd, "rcx", 3); return 0; }
    or (reg == 2) { ls_print_str_fd(fd, "rdx", 3); return 0; }
    or (reg == 3) { ls_print_str_fd(fd, "rbx", 3); return 0; }
    or (reg == 4) { ls_print_str_fd(fd, "rsp", 3); return 0; }
    or (reg == 5) { ls_print_str_fd(fd, "rbp", 3); return 0; }
    or (reg == 6) { ls_print_str_fd(fd, "rsi", 3); return 0; }
    or (reg == 7) { ls_print_str_fd(fd, "rdi", 3); return 0; }
    or (reg == 8) { ls_print_str_fd(fd, "r8", 2); return 0; }
    or (reg == 9) { ls_print_str_fd(fd, "r9", 2); return 0; };
    or (1) { return 0; };
}

ls_bit64 codegen_set_error(Codegen *cg, ls_bit64 msg_ptr, ls_bit64 msg_len){
    cg.err_msg_ptr = msg_ptr;
    cg.err_msg_len = msg_len;
    return 0;
}

ls_bit64 codegen_store_vreg(Codegen *cg, ls_bit64 vreg, ls_bit64 src_reg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) { return 0; };
    codegen_emit_str(cg, "    mov %");
    codegen_reg_name_fd(cg.out_fd, src_reg);
    codegen_emit_str(cg, ", ");
    ls_print_int_fd(cg.out_fd, off);
    codegen_emit_str(cg, "(%rbp)\n");
    return 0;
}
ls_bit64 flow_compile(ls_bit64 input, ls_bit64 input_len,
                      ls_bit64 output,
                      ls_bit64 emit_asm_only, ls_bit64 emit_obj_only,
                      ls_bit64 diag_dump_ast, ls_bit64 dump_tokens, ls_bit64 dump_sema,
                      ls_bit64 verbose, ls_bit64 envp){
    // v2.0 契约开关：flow_compile 已 10 参，逼近 11 参上限（超了静默丢参）
    //   → 开关走模块级全局 g_contract_check / g_contract_emit，由 main 解析参数时写好
    ls_bit64 fd = ls_open(input, 0, 0);
    or (fd < 0) {
        ls_emit_print_str("error: cannot open file: ");
        ls_emit_print_str(input);
        ls_emit_print_str("\n");
        return 1;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    Parser *p = parser_new(buf, n, 256);
    lex_tokenize(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_emit_print_str(p.err_msg_ptr);
        ls_emit_print_str(" at ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        return 1;
    };
    // --dump-tokens：词法成功后打印全部 token（对齐 C 版 --dump-tokens）
    or (dump_tokens == 1) {
        diag_dump_tokens_all(p);
        return 0;
    };
    // 阶段计时探针
    // or (emit_asm_only == 2) { return 0; };
    ls_bit64 ast_id = parser_parse_module(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_emit_print_str(p.err_msg_ptr);
        ls_emit_print_str(" at line ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        or (p.err_hint_ptr != 0) {
            err_print_hint(p.err_hint_ptr, p.err_hint_len);
            ls_emit_print_str("\n");
        };
        return 1;
    };
    // or (emit_asm_only == 3) { return 0; };

    // ===== v2.0 方案 A：语义检查（从 sema.ls 移植）=====
    //   走独立 SymTab（sema 侧不共享 IR 的符号表，避免互相污染）
    or (diag_dump_ast == 1) {
        ls_emit_print_str("=== AST ===\n");
        diag_dump_ast(p, ast_id, 0);
    };

    IrBuilder *ib = ir_builder_new(256);
    SymTab *st = symtab_new();
    ib.st = st;

    // 先构建依赖模块（import 的库），让它们的符号进入 SymTab，
    // 再构建主模块——否则主模块引用跨模块类型/函数时查不到符号。
    Loader *ld = loader_new();
    loader_collect_modules(ld, input, input_len);
    ls_bit64 dm = 0;
    loop (; dm < ld.n_mods ; ; ;) {
        ls_bit64 *dp[] = ld.mod_paths;
        ls_bit64 *dl[] = ld.mod_path_lens;
        ls_bit64 dpath = dp[dm];
        ls_bit64 dpath_len = dl[dm];
        or (dpath_len != input_len || util_str_eq(dpath, dpath_len, input, input_len) == 0) {
            ls_bit64 dfd = ls_open(dpath, 0, 0);
            or (dfd >= 0) {
                ls_mem *dbm = ls_alloc(1048576);
                ls_bit64 dbuf = dbm;
                ls_bit64 dn = ls_read(dfd, dbuf, 1048576);
                ls_close(dfd);
                Parser *dp2 = parser_new(dbuf, dn, 256);
                lex_tokenize(dp2);
                or (dp2.status == 0) {
                    ls_bit64 dast = parser_parse_module(dp2);
                    or (dp2.status == 0) {
                        ib.p = dp2;
                        ir_module_build(ib, dast);
                    };
                };
            };
        };
        dm = dm + 1;
    }

    // 上面循环里每个依赖模块都改过 ib.p = dp2，
    //   循环结束后 **必须恢复成主模块的 p**。
    //   否则下面 ir_module_build(ib, ast_id) 会拿「最后一个依赖模块的 Parser」
    //   去解释主模块的 ast_id → AST id 空间错位 →
    //   主模块自己的 open const / 变量全部查不到（LS_MEM_PAGE_SIZE 就是这个）。
    ib.p = p;

    // ===== v2.0 方案 A：语义检查 =====
    //   两遍走：① 所有模块（依赖在前）只收顶层声明 → 同一张 scope 0
    //           ② 只查函数体（此时跨模块符号都可见）
    //   独立 SymTab，不与 IR 的 st 共享，避免互相污染。
    SymTab *sst = symtab_new();
    Sema *sema = sema_new(sst);
    // v2.0：应用命令行契约开关（全局变量，见 flow_compile 头部说明）
    contract_switch_set_flags(sema, g_contract_check, g_contract_emit);
    symtab_push_scope(sst);                    // scope 0 = 全局，跨模块共用

    ls_bit64 smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp[] = ld.mod_paths;
        ls_bit64 *sdl[] = ld.mod_path_lens;
        ls_bit64 spath = sdp[smi];
        ls_bit64 slen = sdl[smi];
        or (slen != input_len || util_str_eq(spath, slen, input, input_len) == 0) {
            ls_bit64 sfd = ls_open(spath, 0, 0);
            or (sfd >= 0) {
                ls_mem *sbm = ls_alloc(1048576);
                ls_bit64 sbuf = sbm;
                ls_bit64 sn2 = ls_read(sfd, sbuf, 1048576);
                ls_close(sfd);
                Parser *sp = parser_new(sbuf, sn2, 256);
                lex_tokenize(sp);
                or (sp.status == 0) {
                    ls_bit64 sast = parser_parse_module(sp);
                    or (sp.status == 0) { control_check_module_decls(sema, sp, sast); };
                };
            };
        };
        smi = smi + 1;
    }
    control_check_module_decls(sema, p, ast_id);

    // 第二遍：所有函数体
    smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp2[] = ld.mod_paths;
        ls_bit64 *sdl2[] = ld.mod_path_lens;
        ls_bit64 spath2 = sdp2[smi];
        ls_bit64 slen2 = sdl2[smi];
        or (slen2 != input_len || util_str_eq(spath2, slen2, input, input_len) == 0) {
            ls_bit64 sfd2 = ls_open(spath2, 0, 0);
            or (sfd2 >= 0) {
                ls_mem *sbm2 = ls_alloc(1048576);
                ls_bit64 sbuf2 = sbm2;
                ls_bit64 sn3 = ls_read(sfd2, sbuf2, 1048576);
                ls_close(sfd2);
                Parser *sp2 = parser_new(sbuf2, sn3, 256);
                lex_tokenize(sp2);
                or (sp2.status == 0) {
                    ls_bit64 sast2 = parser_parse_module(sp2);
                    or (sp2.status == 0) { control_check_module_bodies(sema, sp2, sast2); };
                };
            };
        };
        smi = smi + 1;
    }
    control_check_module_bodies(sema, p, ast_id);

    or (sema.n_errors > 0) {
        ls_bit64 ei = 0;
        ls_bit64 *el[] = sema.err_line;
        ls_bit64 *ec[] = sema.err_col;
        ls_bit64 *emp[] = sema.err_msg_ptr;
        ls_bit64 *ehp[] = sema.err_hint_ptr;
        ls_bit64 *ehl[] = sema.err_hint_len;
        loop (; ei < sema.n_errors ; ; ;) {
            ls_emit_print_str("error: ");
            ls_print_int(el[ei]);
            ls_emit_print_str(":");
            ls_print_int(ec[ei]);
            ls_emit_print_str(": ");
            ls_print_str(emp[ei], ls_strlen(emp[ei]));
            ls_emit_print_str("\n");
            or (ehp[ei] != 0) {
                ls_print_str(ehp[ei], ehl[ei]);
                ls_emit_print_str("\n");
            };
            ei = ei + 1;
        }
        return 1;
    };

    // 主模块
    ib.p = p;
    ls_bit64 mid = ir_module_build(ib, ast_id);
    // or (emit_asm_only == 4) { return 0; };

    or ((ib.status & 0xFFFF) != 0) {          // ← 改成位掩码检查
        ls_emit_print_str("error: build IR failed, status=");
        ls_print_uint(ib.status);
        ls_emit_print_str("\n");
        // 打印具体失败位
        or ((ib.status & IB_ERR_BUILD_IDENT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_IDENT\n");
        };
        or ((ib.status & IB_ERR_BUILD_BINARY) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_BINARY\n");
        };
        or ((ib.status & IB_ERR_BUILD_CALL) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_CALL\n");
        };
        or ((ib.status & IB_ERR_BUILD_MEMBER) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_MEMBER\n");
        };
        or ((ib.status & IB_ERR_BUILD_SUBSCRIPT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_SUBSCRIPT\n");
        };
        or ((ib.status & IB_ERR_BUILD_ASSIGN) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_ASSIGN\n");
        };
        or ((ib.status & IB_ERR_BUILD_ADDR) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_ADDR\n");
        };
        or ((ib.status & IB_ERR_BUILD_UNARY) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_UNARY\n");
        };
        or ((ib.status & IB_ERR_BUILD_STMT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_STMT\n");
        };
        return 1;
    };

    or (ib.status != 0) {
        ls_emit_print_str("error: build IR failed\n");
        return 1;
    };

        // -S：只出 .s，写到 output（与 C 版 opts->asm_path = output 一致）
    or (emit_asm_only == 1) {
        ls_bit64 sfd__2 = ls_open(output, 0x601, 420);
        or (sfd__2 < 0) {
            ls_emit_print_str("error: cannot create .s\n");
            return 1;
        };
        Codegen *cg = codegen_create(sfd__2, 1);
        codegen_all(cg, ib);
        ls_close(sfd__2);
        return 0;
    };

    // -c / -o：代码生成直接写入 .s 文件（不经 stdout 重定向，避免 fd 操作时序问题）
    ls_bit64 tmp_asm = "/tmp/lsc_tmp.s";
    ls_bit64 tmp_obj = "/tmp/lsc_tmp.o";

    ls_bit64 asm_fd = ls_open(tmp_asm, 0x601, 420);
    or (asm_fd < 0) {
        ls_emit_print_str("error: cannot create .s\n");
        return 1;
    };

    // 不用 dup2：codegen 直接用 out_fd 写文件
    // （_start 无 crt 时 dup2 重定向在 macOS 上有未解的平台怪癖）
    Codegen *cg__2 = codegen_create(asm_fd, 1);
    codegen_all(cg__2, ib);
    ls_close(asm_fd);

    or (emit_obj_only == 1) {
        return flow_run_clang_assemble(tmp_asm, output, envp);
    };

    ls_bit64 rc1 = flow_run_clang_assemble(tmp_asm, tmp_obj, envp);
    or (rc1 != 0) { return 1; };
    return flow_run_clang_link(tmp_obj, output, envp);
}

// --dump-ir 分支（从原 main 里提取）
ls_bit64 flow_dump_ir(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    loader_collect_modules(l, fpath, fpath_len);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64 mpath_len = ml[li];

        ls_bit64 fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        lex_tokenize(p);
        ls_bit64 ast_id = parser_parse_module(p);
        or (p.status != 0) { return 1; };

        IrBuilder *ib = ir_builder_new(256);
        ib.p = p;
        SymTab *st = symtab_new();
        ib.st = st;
        ls_bit64 mid = ir_module_build(ib, ast_id);

        or (ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 1;
        };

        ir_dump_module(ib, mid);
        li = li + 1;
    }
    return 0;
}



// ============================================================
// 辅助函数
// ============================================================

// --codegen_emit-asm 分支（从原 main 里提取）
ls_bit64 flow_emit_asm(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    loader_collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64 mpath_len = ml[li];

        ls_bit64 fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        lex_tokenize(p);
        ls_bit64 ast_id = parser_parse_module(p);
        or (p.status != 0) { return 1; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = ir_module_build(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 1;
        };

        li = li + 1;
    }

    Codegen *cg = codegen_create(0, 1);
    codegen_all(cg, big_ib);
    return 0;
}



// ============================================================
// 手工构造 43 条 inst（覆盖 IrOp 全部 op）
// 只在 --manual-ir 时调用
// ============================================================
ls_bit64 flow_manual_ir_test(){
    IrBuilder *ib = ir_builder_new(256);
    ls_bit64 mid = ir_module_create(ib, "test", 4);
    ls_bit64 fid = ir_func_create(ib, "main", 4, 0);
    ir_module_add_func(ib, mid, fid);

    ls_bit64 v0 = ir_new_vreg(ib, fid);
    ls_bit64 v1 = ir_new_vreg(ib, fid);
    ls_bit64 v2 = ir_new_vreg(ib, fid);
    ls_bit64 l0 = ir_new_label(ib, fid);
    ls_bit64 l1 = ir_new_label(ib, fid);

    // ===== 43 个 op 全覆盖（按 IrOp 数值 0..42）=====
    // 0  NOP
    ir_emit_simple(ib, fid, IR_NOP);
    // 1  MOV (imm)
    ir_emit_mov_imm(ib, fid, v0, 42);
    // 1  MOV (reg)
    ir_emit_mov(ib, fid, v1, v0);
    // 2  LOAD
    ir_emit_load(ib, fid, v2, v0);
    // 3  STORE
    ir_emit_store(ib, fid, v0, v1);
    // 4  ADDR
    ir_emit_addr(ib, fid, v2, v0);
    // 5  ADD (reg, reg)
    ir_emit_binary(ib, fid, IR_ADD, v2, v0, v1);
    // 5  ADD (imm)
    ir_emit_add_imm(ib, fid, v2, v0, 8);
    // 6  SUB
    ir_emit_binary(ib, fid, IR_SUB, v2, v0, v1);
    // 7  MUL
    ir_emit_binary(ib, fid, IR_MUL, v2, v0, v1);
    // 8  DIV
    ir_emit_binary(ib, fid, IR_DIV, v2, v0, v1);
    // 9  MOD
    ir_emit_binary(ib, fid, IR_MOD, v2, v0, v1);
    // 10 NEG
    ir_emit_unary(ib, fid, IR_NEG, v2, v0);
    // 11 MOV_F (reg)
    ir_emit_float_mov(ib, fid, v2, v0);
    // 11 MOV_F (const)
    ir_emit_float_const(ib, fid, v2, "3.14", 4);
    // 12 ADD_F
    ir_emit_float_binary(ib, fid, IR_ADD_F, v2, v0, v1);
    // 13 SUB_F
    ir_emit_float_binary(ib, fid, IR_SUB_F, v2, v0, v1);
    // 14 MUL_F
    ir_emit_float_binary(ib, fid, IR_MUL_F, v2, v0, v1);
    // 15 DIV_F
    ir_emit_float_binary(ib, fid, IR_DIV_F, v2, v0, v1);
    // 16 F2I
    ir_emit_float_to_int(ib, fid, v2, v0);
    // 17 CMP_EQ_F
    ir_emit_float_binary(ib, fid, IR_CMP_EQ_F, v2, v0, v1);
    // 18 CMP_NE_F
    ir_emit_float_binary(ib, fid, IR_CMP_NE_F, v2, v0, v1);
    // 19 CMP_LT_F
    ir_emit_float_binary(ib, fid, IR_CMP_LT_F, v2, v0, v1);
    // 20 CMP_GT_F
    ir_emit_float_binary(ib, fid, IR_CMP_GT_F, v2, v0, v1);
    // 21 CMP_LE_F
    ir_emit_float_binary(ib, fid, IR_CMP_LE_F, v2, v0, v1);
    // 22 CMP_GE_F
    ir_emit_float_binary(ib, fid, IR_CMP_GE_F, v2, v0, v1);
    // 23 AND
    ir_emit_binary(ib, fid, IR_AND, v2, v0, v1);
    // 24 OR
    ir_emit_binary(ib, fid, IR_OR, v2, v0, v1);
    // 25 XOR
    ir_emit_binary(ib, fid, IR_XOR, v2, v0, v1);
    // 26 NOT
    ir_emit_unary(ib, fid, IR_NOT, v2, v0);
    // 27 SHL
    ir_emit_binary(ib, fid, IR_SHL, v2, v0, v1);
    // 28 SHR
    ir_emit_binary(ib, fid, IR_SHR, v2, v0, v1);
    // 29 CMP_EQ
    ir_emit_binary(ib, fid, IR_CMP_EQ, v2, v0, v1);
    // 30 CMP_NE
    ir_emit_binary(ib, fid, IR_CMP_NE, v2, v0, v1);
    // 31 CMP_LT
    ir_emit_binary(ib, fid, IR_CMP_LT, v2, v0, v1);
    // 32 CMP_GT
    ir_emit_binary(ib, fid, IR_CMP_GT, v2, v0, v1);
    // 33 CMP_LE
    ir_emit_binary(ib, fid, IR_CMP_LE, v2, v0, v1);
    // 34 CMP_GE
    ir_emit_binary(ib, fid, IR_CMP_GE, v2, v0, v1);
    // 35 LABEL
    ir_emit_label(ib, fid, l0);
    // 36 JUMP
    ir_emit_jump(ib, fid, l1);
    // 37 JUMP_IF
    ir_emit_jump_if(ib, fid, v0, l0);
    // 38 JUMP_IF_NOT
    ir_emit_jump_if_not(ib, fid, v0, l1);
    // 39 PARAM
    ir_emit_param(ib, fid, 0, v0);
    // 40 CALL
    ir_emit_call(ib, fid, v2, "foo", 3);
    // 41 RET (reg)
    ir_emit_ret(ib, fid, v0);
    // 41 RET (void)
    ir_emit_ret(ib, fid, 0 - 1);
    // 42 STR
    ir_emit_str(ib, fid, v2, "hello", 5);

    // label l1 也 codegen_emit 一下（避免 l1 悬空）
    ir_emit_label(ib, fid, l1);

    ir_dump_module(ib, mid);
    return 0;
}

// ============================================================
// 编译流程（写 .s → clang -c → ld）
// ============================================================

// 汇编：clang -c asm_path -o obj_path
ls_bit64 flow_run_clang_assemble(ls_bit64 asm_path, ls_bit64 obj_path, ls_bit64 envp){
    // clang -c -o obj asm
    ls_mem *argv_buf = ls_alloc(6 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0] = "/usr/bin/clang";
    argv_arr[1] = "-c";
    argv_arr[2] = "-o";
    argv_arr[3] = obj_path;
    argv_arr[4] = asm_path;
    argv_arr[5] = 0;

    ls_mem *envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_execve("/usr/bin/clang", argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_mem *status_m = ls_alloc(8);
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid(pid, status_m, 0);
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    return 1;
}

ls_bit64 flow_run_clang_link(ls_bit64 obj_path, ls_bit64 out_path, ls_bit64 envp){
    // clang -o out -nostartfiles -Wl,-e,start -Wl,-arch,x86_64
    //   -Wl,-platform_version,macos,13.0,13.0
    //   runtime/start.o ... runtime/process.o runtime/platform.o obj_path
    ls_mem *argv_buf = ls_alloc(30 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0]  = "/usr/bin/clang";
    argv_arr[1]  = "-o";
    argv_arr[2]  = out_path;
    argv_arr[3]  = "-nostartfiles";
    // ★ 必须显式指定入口 = _start：加了 -nostartfiles 后 ld 默认把 _main 当入口（LC_MAIN
    //   entryoff 指向 _main），runtime/start.s 的 _start 虽然进了二进制却从不执行，
    //   _main 的 ret 会返回到 rsp 上的随机地址 → 返回值错乱（实测 n>=257 变量返回 n-256）。
    argv_arr[4]  = "-Wl,-e,_start";
    // 目标程序栈大小：裸 LC_MAIN 默认 stacksize=0，主线程栈受限。
    // 显式给 16MB，足够任何正常函数。
    argv_arr[5]  = "-Wl,-stack_size,0x1000000";
    argv_arr[6]  = "-Wl,-ld_classic";
    argv_arr[7]  = "-Wl,-arch,x86_64";
    argv_arr[8]  = "-Wl,-platform_version,macos,13.0,13.0";
    argv_arr[9]  = "runtime/start.o";
    argv_arr[10] = "runtime/syscall.o";
    argv_arr[11] = "runtime/print.o";
    argv_arr[12] = "runtime/string.o";
    argv_arr[13] = "runtime/arena.o";
    argv_arr[14] = "runtime/file.o";
    argv_arr[15] = "runtime/args.o";
    argv_arr[16] = "runtime/mem.o";
    argv_arr[17] = "runtime/process.o";
    argv_arr[18] = "runtime/platform.o";
    argv_arr[19] = obj_path;
    argv_arr[20] = 0;

    // envp: PATH 必须有，否则 clang 找不到工具链
    ls_mem *envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_execve("/usr/bin/clang", argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_mem *status_m = ls_alloc(8);
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid(pid, status_m, 0);
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    return 1;
}

// 第一遍：收集模块名 + 重名检测 + 循环 import
ls_bit64 loader_collect_modules(Loader *l, ls_bit64 path, ls_bit64 path_len){

    // 1. 读文件
    ls_bit64 fd = ls_open(path, 0, 0);
    or (fd < 0) {
        ls_emit_print_str("error: cannot open file: ");
        ls_bit64 i = 0;
        loop (; i < path_len ; ;) { ls_print_str(path + i, 1); i = i + 1; }
        ls_print_ln();
        return 0;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    // 2. lex_tokenize
    Parser *p = parser_new(buf, n, 256);
    lex_tokenize(p);

    // 3. 扫 module 名
    or (tok_cur_kind(p) != TOK_KW_MODULE) {   // module
        ls_emit_print_str("error: expected 'module' in: ");
        ls_bit64 i__2 = 0;
        loop (; i__2 < path_len ; ;) { ls_print_str(path + i__2, 1); i__2 = i__2 + 1; }
        ls_print_ln();
        return 0;
    };
    tok_advance(p);
    or (tok_cur_kind(p) != TOK_IDENT) {   // IDENT
        ls_emit_print_str("error: expected module name\n");
        return 0;
    };
    ls_bit64 mod_name_ptr = tok_cur_str_ptr(p);
    ls_bit64 mod_name_len = tok_cur_str_len(p);
    tok_advance(p);
    // 跳过 ';'
    or (tok_cur_kind(p) == TOK_SEMI) { tok_advance(p); };
    // 4. 查 visited（重名 / 循环 import）
    ls_bit64 i__3 = 0;
    loop (; i__3 < l.n_visited ; ; ;) {
        ls_bit64 *vn_ptr[] = l.visited_names;
        ls_bit64 *vn_len[] = l.visited_name_lens;
        or (vn_len[i__3] == mod_name_len) {
            or (util_str_eq(vn_ptr[i__3], vn_len[i__3], mod_name_ptr, mod_name_len) == 1) {
                ls_bit64 *vp_ptr[] = l.visited_paths;
                ls_bit64 *vp_len[] = l.visited_path_lens;
                // 同一文件 → 循环 import，跳过
                or (vp_len[i__3] == path_len) {
                    or (util_str_eq(vp_ptr[i__3], vp_len[i__3], path, path_len) == 1) {
                        return 0;
                    };
                };
                // 不同文件 → 重名报错
                ls_emit_print_str("error: module name '");
                ls_bit64 k = 0;
                loop (; k < mod_name_len ; ;) { ls_print_str(mod_name_ptr + k, 1); k = k + 1; }
                ls_emit_print_str("' defined in two files\n");
                return 0;
            };
        };
        i__3 = i__3 + 1;
    }

    // 5. 存 visited
    ls_bit64 vi = l.n_visited;
    ls_bit64 *vn_ptr__2[] = l.visited_names;
    ls_bit64 *vn_len__2[] = l.visited_name_lens;
    ls_bit64 *vp_ptr__2[] = l.visited_paths;
    ls_bit64 *vp_len__2[] = l.visited_path_lens;
    vn_ptr__2[vi] = mod_name_ptr;
    vn_len__2[vi] = mod_name_len;
    vp_ptr__2[vi] = path;
    vp_len__2[vi] = path_len;
    l.n_visited = l.n_visited + 1;

    // 6. 扫 import，递归
    ls_bit64 dir_len = loader_dir_len_of(path, path_len);
    loop (; tok_cur_kind(p) == TOK_KW_IMPORT ; ; ;) {   // import
        tok_advance(p);
        or (tok_cur_kind(p) != TOK_IDENT) {
            ls_emit_print_str("error: expected import name\n");
            return 0;
        };
        ls_bit64 imp_ptr = tok_cur_str_ptr(p);
        ls_bit64 imp_len = tok_cur_str_len(p);
        tok_advance(p);
        // 跳过 ';'
        or (tok_cur_kind(p) == TOK_SEMI) { tok_advance(p); };

        // 拼路径
        ls_bit64 full_ptr = loader_make_import_path(path, dir_len, imp_ptr, imp_len);
        ls_bit64 full_len = dir_len + imp_len + 3;   // dir + name + ".ls"


        // 递归
        loader_collect_modules(l, full_ptr, full_len);
    }

    // 7. 存 loaded（后序，dump 顺序）
    ls_bit64 mi = l.n_mods;
    ls_bit64 *mp[] = l.mod_names;
    ls_bit64 *ml[] = l.mod_name_lens;
    ls_bit64 *mt[] = l.mod_paths;
    ls_bit64 *mtl[] = l.mod_path_lens;
    ls_bit64 *ma[] = l.mod_asts;

    mp[mi] = mod_name_ptr;
    ml[mi] = mod_name_len;
    mt[mi] = path;
    mtl[mi] = path_len;
    ma[mi] = 0;   // 第二遍填
    l.n_mods = l.n_mods + 1;

    return 0;
}


// 找 path 最后一个 '/'，返回目录长度（不含 '/'）
ls_bit64 loader_dir_len_of(ls_bit64 path, ls_bit64 len){
    ls_bit64 i = 0;
    ls_bit64 last = 0;
    loop (; i < len ; ; ;) {
        or (ls_char_at(path, i) == 47) { last = i + 1; };   // '/' = 47
        i = i + 1;
    }
    return last;
}



// 从 path 取目录部分（到最后一个 '/'），拼 X.ls
// 返回新分配的字符串（Arena），存到 *out_ptr/*out_len
ls_bit64 loader_make_import_path(ls_bit64 dir_ptr, ls_bit64 dir_len,
                          ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 ext_len = 3;   // ".ls"
    ls_bit64 total = dir_len + name_len + ext_len;
    ls_mem *buf = ls_alloc(total + 1);
    ls_bit64 bp = buf;

    // 复制目录
    or (dir_len > 0) {
        ls_memcpy(bp, dir_ptr, dir_len);
    };
    // 复制名字
    ls_memcpy(bp + dir_len, name_ptr, name_len);
    // 加 ".ls"
    ls_memcpy(bp + dir_len + name_len, ".ls", 3);

    // *out_ptr = bp;
    // *out_len = total;
    return bp;
}


Loader *loader_new(){
    ls_mem *lm = ls_alloc_p(256);
    Loader *l = lm;

    ls_bit64 cap = 64;
    ls_bit64 bytes = cap * 8;

    ls_mem *m;
    m = ls_alloc_p(bytes); l.parsers          = m;
    m = ls_alloc_p(bytes); l.mod_asts         = m;
    m = ls_alloc_p(bytes); l.mod_names        = m;
    m = ls_alloc_p(bytes); l.mod_name_lens    = m;
    m = ls_alloc_p(bytes); l.mod_paths        = m;
    m = ls_alloc_p(bytes); l.mod_path_lens    = m;
    l.n_mods = 0;
    l.cap_mods = cap;

    m = ls_alloc_p(bytes); l.visited_names     = m;
    m = ls_alloc_p(bytes); l.visited_name_lens = m;
    m = ls_alloc_p(bytes); l.visited_paths     = m;
    m = ls_alloc_p(bytes); l.visited_path_lens = m;
    l.n_visited = 0;
    l.cap_visited = cap;
    return l;
}


// 第二遍：按 loaded 顺序 parse + dump
ls_bit64 loader_parse_and_dump(Loader *l){
    // 1. parse 每个模块
    ls_bit64 i = 0;
    loop (; i < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 path = mp[i];
        ls_bit64 path_len = ml[i];

        ls_bit64 fd = ls_open(path, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 0;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        lex_tokenize(p);
        ls_bit64 ast_id = parser_parse_module(p);

        or (p.status != 0) {
            ls_emit_print_str("error in: ");
            ls_bit64 k = 0;
            loop (; k < path_len ; ;) { ls_print_str(path + k, 1); k = k + 1; }
            ls_print_ln();
            return 0;
        };

        // 存 Parser* 和 AST
        ls_bit64 *ps[] = l.parsers;
        ls_bit64 *ma[] = l.mod_asts;
        ps[i] = p;
        ma[i] = ast_id;
        i = i + 1;
    }

    // 2. dump 每个模块（按 mod_asts 顺序）
    i = 0;
    loop (; i < l.n_mods ; ; ;) {
        ls_bit64 *ps__2[] = l.parsers;
        ls_bit64 *ma__2[] = l.mod_asts;
        ls_bit64 *mt[] = l.mod_paths;
        ls_bit64 *mtl[] = l.mod_path_lens;

        Parser *p__2 = ps__2[i];
        ls_bit64 ast_id__2 = ma__2[i];

        ls_emit_print_str("=== AST: ");
        ls_bit64 k__2 = 0;
        loop (; k__2 < mtl[i] ; ;) { ls_print_str(mt[i] + k__2, 1); k__2 = k__2 + 1; }
        ls_emit_print_str(" ===\n");

        diag_dump_ast(p__2, ast_id__2, 0);
        i = i + 1;
    }

    return 0;
}

// ============================================================
// 初始化
// ============================================================
Parser *parser_new(ls_bit64 src, ls_bit64 src_len, ls_bit64 init_cap){
    /* Parser 结构体分配 2048 字节（92 个 ls_bit64 字段 = 736 字节，
       留足余量；不足会越界写静默破坏相邻内存）。 */
    ls_mem *pm = ls_alloc(2048);
    Parser *p = pm;
    p.src = src;
    p.src_len = src_len;
    p.pos = 0;
    p.line = 1;
    p.col = 1;
    p.tok_pos = 0;

    ls_bit64 cap = init_cap;
    ls_bit64 bytes = cap * 8;

    ls_mem *m;
    m = ls_alloc(bytes); p.tok_kind    = m;
    m = ls_alloc(bytes); p.tok_offset  = m;
    m = ls_alloc(bytes); p.tok_line    = m;
    m = ls_alloc(bytes); p.tok_col     = m;
    m = ls_alloc(bytes); p.tok_int     = m;
    m = ls_alloc(bytes); p.tok_str_ptr = m;
    m = ls_alloc(bytes); p.tok_str_len = m;
    p.tok_count = 0;
    p.tok_cap = cap;

    p.err_line = 0;
    p.err_col = 0;
    p.err_msg_ptr = 0;
    p.err_msg_len = 0;
    p.status = 0;
    p.just_closed_loop = 0;

    ls_bit64 acap = init_cap;
    ls_bit64 abytes = acap * 8;
    m = ls_alloc_p(abytes); p.ast_kind       = m;
    m = ls_alloc_p(abytes); p.ast_line       = m;
    m = ls_alloc_p(abytes); p.ast_col        = m;
    m = ls_alloc_p(abytes); p.ast_name_ptr   = m;
    m = ls_alloc_p(abytes); p.ast_name_len   = m;
    m = ls_alloc_p(abytes); p.ast_child1     = m;
    m = ls_alloc_p(abytes); p.ast_child2     = m;
    m = ls_alloc_p(abytes); p.ast_child3     = m;
    m = ls_alloc_p(abytes); p.ast_child4     = m;
    m = ls_alloc_p(abytes); p.ast_child5     = m;
    m = ls_alloc_p(abytes); p.ast_int        = m;
    m = ls_alloc_p(abytes); p.ast_op         = m;
    m = ls_alloc_p(abytes); p.ast_flags      = m;
    m = ls_alloc_p(abytes); p.ast_children_start = m;
    m = ls_alloc_p(abytes); p.ast_children_count = m;
    m = ls_alloc_p(abytes); p.ast_children_cap_per = m;

    m = ls_alloc_p(abytes); p.ast_array_dims_start = m;
    m = ls_alloc_p(abytes); p.ast_n_dims = m;
    m = ls_alloc_p(abytes); p.ast_array_size = m;

    p.ast_count = 1;
    p.ast_cap = acap;
    p.ast_children_count_total = 0;
    p.ast_children_cap = acap * 4;

    /* ★ 新增：TypeNameSet 初始化 */
    p.type_name_ptrs = ls_alloc(128);
    p.type_name_lens = ls_alloc(128);
    p.n_type_names = 0;
    p.cap_type_names = 16;

    /* FUNC 契约存储 */
    p.func_req_start = ls_alloc(abytes);
    p.func_req_count = ls_alloc(abytes);
    // ★ C2：ls_alloc 不清零，契约数组无写入点，必须先清零
    ls_memset(p.func_req_start, 0, abytes);
    ls_memset(p.func_req_count, 0, abytes);
    p.req_cond    = ls_alloc(128);
    p.req_msg_ptr = ls_alloc(128);
    p.req_msg_len = ls_alloc(128);
    p.req_is_pre  = ls_alloc(128);
    /* v2.0：契约类型声明形态新列 */
    p.req_is_type_form = ls_alloc(128);
    p.req_type_ast     = ls_alloc(128);
    p.req_init_ast     = ls_alloc(128);
    p.req_name_ptr     = ls_alloc(128);
    p.req_name_len     = ls_alloc(128);
    ls_memset(p.req_cond,         0, 128);
    ls_memset(p.req_msg_ptr,      0, 128);
    ls_memset(p.req_msg_len,      0, 128);
    ls_memset(p.req_is_pre,       0, 128);
    ls_memset(p.req_is_type_form, 0, 128);
    ls_memset(p.req_type_ast,     0, 128);
    ls_memset(p.req_init_ast,     0, 128);
    ls_memset(p.req_name_ptr,     0, 128);
    ls_memset(p.req_name_len,     0, 128);
    p.n_reqs = 0;
    p.cap_reqs = 16;

    /* 语法 v2 伪函数状态初始化 */
    p.pseudo_top_found = 0;
    p.pseudo_top_n = 0;
    p.pseudo_top_error = 0;
    p.ensure_before_module = 0;
    ls_mem *ptm = ls_alloc(4 * 8);
    p.pseudo_top_idx = ptm;
    ls_memset(p.pseudo_top_idx, 0, 4 * 8);
    ls_mem *ptam = ls_alloc(4 * 8);
    p.pseudo_top_ast = ptam;
    ls_memset(p.pseudo_top_ast, 0, 4 * 8);

    /* ★ 伪函数清单容量：collect 上限 4096，必须按 4096 分配（8 字节/槽） */
    ls_bit64 pcap = 4096;
    ls_bit64 pbytes = 4096 * 8;
    p.decl_type_ptrs = ls_alloc(pbytes);
    p.decl_type_lens = ls_alloc(pbytes);
    p.n_decl_types = 0;
    p.cap_decl_types = pcap;

    p.open_func_ptrs = ls_alloc(pbytes);
    p.open_func_lens = ls_alloc(pbytes);
    p.n_open_funcs = 0;
    p.cap_open_funcs = pcap;

    p.priv_func_ptrs = ls_alloc(pbytes);
    p.priv_func_lens = ls_alloc(pbytes);
    p.n_priv_funcs = 0;
    p.cap_priv_funcs = pcap;

    p.fwd_func_ptrs = ls_alloc(pbytes);
    p.fwd_func_lens = ls_alloc(pbytes);
    p.fwd_func_local = ls_alloc(pbytes);
    ls_memset(p.fwd_func_local, 0, pbytes);
    p.n_fwd_funcs = 0;
    p.cap_fwd_funcs = pcap;

    p.pseudo_tmp_n = ls_alloc(8);
    p.def_func_ptrs = ls_alloc(pbytes);
    p.def_func_lens = ls_alloc(pbytes);
    p.n_def_funcs = 0;
    p.cap_def_funcs = pcap;

    /* 预置内置类型 */
    struct_typename_add(p, "ls_bit8", 7);
    struct_typename_add(p, "ls_bit8_symbol", 14);
    struct_typename_add(p, "ls_bit16", 8);
    struct_typename_add(p, "ls_bit16_symbol", 15);
    struct_typename_add(p, "ls_bit32", 8);
    struct_typename_add(p, "ls_bit32_symbol", 15);
    struct_typename_add(p, "ls_bit64", 8);
    struct_typename_add(p, "ls_bit64_symbol", 15);
    struct_typename_add(p, "ls_bit16_bit16", 14);
    struct_typename_add(p, "ls_bit32_bit32", 14);
    struct_typename_add(p, "ls_bool", 7);
    struct_typename_add(p, "ls_mem", 6);
    struct_typename_add(p, "ls_bit64_size", 13);
    struct_typename_add(p, "ls_bit64_symbol_size", 20);
    struct_typename_add(p, "ls_bit64_symbol_ptrdiff", 23);
    struct_typename_add(p, "ls_bit64_uintptr", 16);
    struct_typename_add(p, "ls_bit64_uint", 13);
    struct_typename_add(p, "ls_bit64_symbol_intptr", 22);
    struct_typename_add(p, "ls_bit128", 9);
    struct_typename_add(p, "ls_bit128_symbol", 16);
    struct_typename_add(p, "ls_bit256", 9);
    struct_typename_add(p, "ls_bit256_symbol", 16);
    struct_typename_add(p, "ls_bit512", 9);
    struct_typename_add(p, "ls_bit512_symbol", 16);
    struct_typename_add(p, "ls_bit64_bit64", 14);



    return p;
}
// ============================================================
// 语法 v2 伪函数
//
// 文件头必须按下列顺序出现 4 个函数定义（伪函数）：
//   1) FALSE_FUNC_this_document_all_data_types_top1()
//   2) FALSE_FUNC_this_document_front_statement_functions_top2()
//   3) FALSE_FUNC_this_document_open_or_header_functions_list_top3()
//   4) FALSE_FUNC_this_document_remaining_functions_list_top4()
//
// 顺序固定为 top1 → top2 → top3 → top4
//   长度按 ASCII 实测：44 / 55 / 59 / 54
//
// 语义：
//   top1 —— 本文件全部类型名清单
//   top2 —— 前置声明（跨文件调用需要）
//   top3 —— 本文件所有 open 函数（导出）名清单
//   top4 —— 本文件所有私有函数名清单
//
// 为什么 top1 在最后：top1 要列出全部类型，类型声明区
// （bitSort / extern / struct）本来就在文件头，先扫类型再列清单更自然。
// ============================================================
ls_bit64 pseudo_name_slot(ls_bit64 ptr, ls_bit64 len);
ls_bit64 pseudo_top_scan(Parser *p);


// 判断一个名字是哪个伪函数：返回文件顺序号 1..4（top1=1, top2=2, top3=3, top4=4）
// 名字用新长名，顺序 top1 → top2 → top3 → top4
//   长度按 ASCII 实测：44 / 55 / 59 / 54（勿手抄，改动前先 printf|wc -c 复核）
ls_bit64 pseudo_name_slot(ls_bit64 ptr, ls_bit64 len){
    or (len == 44 && util_str_eq(ptr, 44, "FALSE_FUNC_this_document_all_data_types_top1", 44) == 1) { return 1; };
    or (len == 55 && util_str_eq(ptr, 55, "FALSE_FUNC_this_document_front_statement_functions_top2", 55) == 1) { return 2; };
    or (len == 59 && util_str_eq(ptr, 59, "FALSE_FUNC_this_document_open_or_header_functions_list_top3", 59) == 1) { return 3; };
    or (len == 54 && util_str_eq(ptr, 54, "FALSE_FUNC_this_document_remaining_functions_list_top4", 54) == 1) { return 4; };
    return 0;
}


// 扫描文件头 16384 token，检查四伪函数存在性 / 顺序 / 位置
// 返回 1 = 通过（或不需要检查），0 = 报错
ls_bit64 pseudo_top_scan(Parser *p){
    ls_bit64 limit = p.tok_count;
    or (limit > 16384) { limit = 16384; };

    ls_bit64 last_slot = 0;
    ls_bit64 i = 0;
    // 找每个伪函数定义： IDENT name '(' ')' '{'
    // 只认「函数定义」形态（名字后紧跟 '('），且必须是头部区间内
    loop (; i + 4 < limit ; ; ;) {
        ls_bit64 kind_i = tok_get_kind(p, i);
        ls_bit64 slot = 0;
        or (kind_i == TOK_IDENT) {
            ls_bit64 np = tok_get_str_ptr(p, i);
            ls_bit64 nl = tok_get_str_len(p, i);
            slot = pseudo_name_slot(np, nl);
        };
        or (slot != 0 && tok_get_kind(p, i + 1) == TOK_LPAREN) {
            // 顺序校验：必须严格递增
            or (slot <= last_slot) {
                err_parser_set(p, tok_get_line(p, i), tok_get_col(p, i),"伪函数顺序错误：必须是 top1 → top2 → top3 → top4", 65);
                p.pseudo_top_error = 1;
                return 0;
            };
            last_slot = slot;
            ls_bit64 bitv = 1;
            ls_bit64 s2 = 1;
            loop (s2 = 1; s2 < slot ; s2 = s2 + 1; ;) { bitv = bitv * 2; }
            p.pseudo_top_found = p.pseudo_top_found + bitv;
            p.pseudo_top_n = p.pseudo_top_n + 1;
            ls_bit64 *pi = p.pseudo_top_idx;
            ls_bit64 s3 = slot - 1;
            pi[s3] = i;
            i = i + 4;      // 跳过 IDENT ( ) { ，下一轮从函数体内开始
        };
        or (slot == 0 || tok_get_kind(p, i + 1) != TOK_LPAREN) { i = i + 1; };
    }

    // 存在性
    //   bit0=top3 bit1=top4 bit2=top2 bit3=top1
    ls_bit64 mask = p.pseudo_top_found;
    // 一个伪函数都没有 → 无需后续位置校验，直接放行
    or (mask == 0) { return 1; };

    // 位置校验：4 个伪函数必须都在第一个「非伪函数」的顶层定义之前。
    //   判据：伪函数最后一个结束位置之后，出现的第一处 IDENT '(' 必须是
    //   类型开头（void/ls_void/ls_mem/struct/enum/typedef），否则报位置错。
    //   简化：只检查「伪函数之间不能夹普通函数定义」——由顺序检查保证；
    //   这里检查 4 个伪函数必须连续出现在头部，中间不能有别的函数定义。
    ls_bit64 max_end = 0;
    ls_bit64 min_start = 0;
    ls_bit64 k = 0;
    loop (k = 0; k < 4 ; k = k + 1; ;) {
        ls_bit64 *pi2 = p.pseudo_top_idx;
        ls_bit64 cur = pi2[k];
        or (k == 0 || cur < min_start) { min_start = cur; };
        or (cur + 5 > max_end) { max_end = cur + 5; };
    }
    // 伪函数之间（min_start.max_end）不允许出现非伪函数定义
    k = min_start;
    loop (; k + 2 < max_end ; ; ;) {
        or (tok_get_kind(p, k) == TOK_IDENT && tok_get_kind(p, k + 1) == TOK_LPAREN) {
            ls_bit64 np2 = tok_get_str_ptr(p, k);
            ls_bit64 nl2 = tok_get_str_len(p, k);
            or (pseudo_name_slot(np2, nl2) == 0) {
                // 只有后面跟 '{' 且不是伪函数，才算「夹了函数定义」
                ls_bit64 j2 = k + 2;
                ls_bit64 dep2 = 1;
                loop (; j2 < max_end ; ; ;) {
                    ls_bit64 kk = tok_get_kind(p, j2);
                    or (kk == TOK_LPAREN) { dep2 = dep2 + 1; };
                    or (kk == TOK_RPAREN) { dep2 = dep2 - 1; };
                    or (dep2 == 0) { j2 = j2 + 1; loopStop; };
                    j2 = j2 + 1;
                }
                or (dep2 == 0 && j2 < max_end && tok_get_kind(p, j2) == TOK_LBRACE) {
                    err_parser_set(p, tok_get_line(p, k), tok_get_col(p, k),"伪函数必须连续位于文件头部（两者之间不能有函数定义）", 78);
                    p.pseudo_top_error = 1;
                    return 0;
                };
            };
        };
        k = k + 1;
    }

    return 1;
}


ls_bit64 parser_parse_module(Parser *p);


// ============================================================
// 伪函数体解析
//
// 伪函数体是「名字清单」：每行一个 IDENT 或一个类型名（可能带 '*'），
// 也允许 `func_name(params);` 形式的前置声明（top2）。
//
//   top1: 类型名清单          ls_bit64 / Parser / SymTab / ...
//   top2: 前置声明清单        ls_bit64 foo(ls_bit64 a);
//   top3: open 函数名清单     util_str_eq / ls_alloc / ...
//   top4: 私有函数名清单      pseud_top_scan / ...
//
// 解析策略：token 级扫描到匹配的 '}'，期间只收集 IDENT，
// 不构建 AST 节点（伪函数体不参与 IR/codegen）。
// ============================================================
ls_bit64 *name_grow(ls_bit64 *old_m, ls_bit64 old_n, ls_bit64 new_cap);
ls_bit64 pseudo_collect_names(Parser *p, ls_bit64 open_brace_pos, ls_bit64 *out_ptrs, ls_bit64 *out_lens, ls_bit64 *inout_n);


// 收集伪函数体里的名字，返回匹配 '}' 的 token 下标
ls_bit64 pseudo_collect_names(Parser *p, ls_bit64 open_brace_pos, ls_bit64 *out_ptrs, ls_bit64 *out_lens, ls_bit64 *inout_n){
    ls_bit64 i = open_brace_pos + 1;
    ls_bit64 depth = 1;
    ls_bit64 n = inout_n[0];
    loop (; i < p.tok_count ; ; ;) {
        ls_bit64 k = tok_get_kind(p, i);
        or (k == TOK_LBRACE) { depth = depth + 1; };
        or (k == TOK_RBRACE) {
            depth = depth - 1;
            or (depth == 0) { i = i + 1; loopStop; };
        };
        or (k == TOK_IDENT) {
            // 只收「后面不是 '('」的名字，避免把调用/声明里的参数名也收进去
            // top2 需要收声明名，其后面就是 '('，所以 top2 特殊处理
            or (n < 4096) {
                ls_bit64 *op = out_ptrs;
                ls_bit64 *ol = out_lens;
                op[n] = tok_get_str_ptr(p, i);
                ol[n] = tok_get_str_len(p, i);
                n = n + 1;
            };
        };
        i = i + 1;
    }
    ls_bit64 *on = inout_n;
    *on = n;
    return i;
}


// 解析 top1：类型名清单
// 返回 1 成功 / 0 失败（已设错误）
ls_bit64 parse_pseudo_top1(Parser *p, ls_bit64 name_tok){
    ls_bit64 brace = name_tok + 3;      // name ( ) {
    or (tok_get_kind(p, brace) != TOK_LBRACE) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),"伪函数 top1 必须有函数体 '{...}'", 51);
        return 0;
    };
    ls_bit64 *nbuf = p.pseudo_tmp_n;
    nbuf[0] = 0;
    ls_bit64 end = pseudo_collect_names(p, brace, p.decl_type_ptrs, p.decl_type_lens, nbuf);
    p.n_decl_types = nbuf[0];
    or (end >= p.tok_count) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),"伪函数 top1 函数体未闭合", 39);
        return 0;
    };
    return 1;
}
// 解析 top2：前置声明清单
ls_bit64 parse_pseudo_top2(Parser *p, ls_bit64 name_tok){
    ls_bit64 brace = name_tok + 3;
    or (tok_get_kind(p, brace) != TOK_LBRACE) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top2 必须有函数体 '{...}'", 51);
        return 0;
    };
    ls_bit64 *nbuf = p.pseudo_tmp_n;
    nbuf[0] = 0;
    ls_bit64 end = pseudo_collect_names(p, brace, p.fwd_func_ptrs, p.fwd_func_lens, nbuf);
    p.n_fwd_funcs = nbuf[0];
    or (end >= p.tok_count) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top2 函数体未闭合", 39);
        return 0;
    };
    return 1;
}
// 解析 top3：open 函数名清单
ls_bit64 parse_pseudo_top3(Parser *p, ls_bit64 name_tok){
    ls_bit64 brace = name_tok + 3;
    or (tok_get_kind(p, brace) != TOK_LBRACE) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top3 必须有函数体 '{...}'", 51);
        return 0;
    };
    ls_bit64 *nbuf = p.pseudo_tmp_n;
    nbuf[0] = 0;
    ls_bit64 end = pseudo_collect_names(p, brace, p.open_func_ptrs, p.open_func_lens, nbuf);
    p.n_open_funcs = nbuf[0];
    or (end >= p.tok_count) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top3 函数体未闭合", 39);
        return 0;
    };
    return 1;
}
// 解析 top4：私有函数名清单
ls_bit64 parse_pseudo_top4(Parser *p, ls_bit64 name_tok){
    ls_bit64 brace = name_tok + 3;
    or (tok_get_kind(p, brace) != TOK_LBRACE) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top4 必须有函数体 '{...}'", 51);
        return 0;
    };
    ls_bit64 *nbuf = p.pseudo_tmp_n;
    nbuf[0] = 0;
    ls_bit64 end = pseudo_collect_names(p, brace, p.priv_func_ptrs, p.priv_func_lens, nbuf);
    p.n_priv_funcs = nbuf[0];
    or (end >= p.tok_count) {
        err_parser_set(p, tok_get_line(p, name_tok), tok_get_col(p, name_tok),
                  "伪函数 top4 函数体未闭合", 39);
        return 0;
    };
    return 1;
}


// ============================================================
// module 解析
// ============================================================
ls_bit64 parser_parse_module(Parser *p){

    ls_bit64 line = tok_cur_line(p);
    ls_bit64 col = tok_cur_col(p);

    /* 方案 A：ENSURE: 在第一行时延迟报 module 缺失
       ★ 必须放在伪函数扫描之前，否则 ENSURE 开头的文件会先报「缺伪函数」 */
    or (tok_cur_kind(p) == TOK_KW_ENSURE) {
        p.ensure_before_module = 1;
        err_parser_set(p, line, col, "expected 'module'", 16);
        return 0;
    };

    /* 语法 v2 伪函数扫描：file头四伪函数存在/顺序/位置
       ★ 只读 token，不改 p.tok_pos。 */
    ls_bit64 top__ = 0;
    or (pseudo_top_scan(p) == 0) { 
        return 0; 
    }or(1){
        top__ = 1;
    };


    or (tok_cur_kind(p) != TOK_KW_MODULE) {
        err_parser_set(p, line, col, "expected 'module'", 16);
        return 0;
    };
    tok_advance(p);

    or (tok_cur_kind(p) != TOK_IDENT) {
        err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected module name", 20);
        return 0;
    };
    ls_bit64 name_ptr = tok_cur_str_ptr(p);
    ls_bit64 name_len = tok_cur_str_len(p);
    tok_advance(p);

    tok_expect(p, TOK_SEMI, "expected ';'", 10);

    ls_bit64 mid = ast_new(p, AST_MODULE, line, col);
    ast_set_name(p, mid, name_ptr, name_len);

    /* 解析伪函数体（收集清单），然后把 tok_pos 推到
       最后一个伪函数之后，主体循环从第一个真实声明开始。
       伪函数默认识别，无条件执行（与上面 pseudo_top_scan 调用一致）。 */
    or (top__ == 1) {
        ls_bit64 *pi3 = p.pseudo_top_idx;
        or ((p.pseudo_top_found & 1) != 0) { or (parse_pseudo_top1(p, pi3[0]) == 0) { return 0; }; };
        or ((p.pseudo_top_found & 2) != 0) { or (parse_pseudo_top2(p, pi3[1]) == 0) { return 0; }; };
        or ((p.pseudo_top_found & 4) != 0) { or (parse_pseudo_top3(p, pi3[2]) == 0) { return 0; }; };
        or ((p.pseudo_top_found & 8) != 0) { or (parse_pseudo_top4(p, pi3[3]) == 0) { return 0; }; };
        ls_bit64 last_end = 0;
        ls_bit64 pz = 0;
        loop (pz = 0; pz < 4 ; pz = pz + 1; ;) {
            or (pi3[pz] > last_end) { last_end = pi3[pz]; };
        }
        or (last_end > 0 && tok_get_kind(p, last_end + 3) == TOK_LBRACE) {
            ls_bit64 dd = 1;
            ls_bit64 pp2 = last_end + 4;
            loop (; dd > 0 && pp2 < p.tok_count ; ; ;) {
                or (tok_get_kind(p, pp2) == TOK_LBRACE) { dd = dd + 1; };
                or (tok_get_kind(p, pp2) == TOK_RBRACE) { dd = dd - 1; };
                pp2 = pp2 + 1;
            }
            p.tok_pos = pp2;
        };
    };

    /* import */
    loop (; tok_cur_kind(p) == TOK_KW_IMPORT ; ; ;) {
        ls_bit64 iline = tok_cur_line(p);
        ls_bit64 icol = tok_cur_col(p);
        tok_advance(p);

        or (tok_cur_kind(p) != TOK_IDENT) {
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "expected module name", 20);
            return 0;
        };
        ls_bit64 mptr = tok_cur_str_ptr(p);
        ls_bit64 mlen = tok_cur_str_len(p);
        tok_advance(p);

        tok_expect(p, TOK_SEMI, "expected ';'", 10);

        ls_bit64 imp = ast_new(p, AST_IMPORT, iline, icol);
        ast_set_name(p, imp, mptr, mlen);
        ast_add_child(p, mid, imp);
    }

    //or(){}后没有";"的命中跳出整个or链。
    loop (; tok_cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 start_pos = p.tok_pos;
        ls_bit64 k = tok_cur_kind(p);
        ls_bit64 is_extern = 0;

        //第一个or链开始
        /* extern */
        or (k == TOK_KW_EXTERN) {
            is_extern = 1;
            tok_advance(p);
            k = tok_cur_kind(p);
        };

        //第二个or链开始
        /* open */
        or (k == TOK_KW_OPEN) {
            tok_advance(p);
            ls_bit64 pk = tok_cur_kind(p);
            ls_bit64 open_done = 0;

            /* open const T x = ...; */
            or (pk == TOK_KW_CONST && open_done == 0) {
                tok_advance(p);
                ls_bit64 v = var_array_struct_parse_decl_c_style(p,1);
                or (v == 0) { return 0; };
                ls_bit64 f0 = ast_get_flags(p, v);
                ast_set_flags(p, v, f0 + AST_FLAG_VAR_IS_OPEN);    // ← bit 3 = is_open
                ast_add_child(p, mid, v);
                open_done = 1;
            };
            /* open bitGroup */
            or (pk == TOK_KW_STRUCT && open_done == 0) {
                ls_bit64 s = struct_parse_decl(p);
                or (s == 0) { return 0; };
                ls_bit64 f = ast_get_flags(p, s);
                ast_set_flags(p, s, f + AST_FLAG_OPEN_IS_OPEN);   /* is_open = 1 */
                ast_add_child(p, mid, s);
                open_done = 1;
            };
            /* open enum */
            or (pk == TOK_KW_ENUM && open_done == 0) {
                ls_bit64 e = enum_parse_decl(p);
                or (e == 0) { return 0; };
                ls_bit64 f__2 = ast_get_flags(p, e);
                ast_set_flags(p, e, f__2 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child(p, mid, e);
                open_done = 1;
            };
            /* open typedef */
            or (pk == TOK_KW_TYPEDEF && open_done == 0) {
                ls_bit64 td = struct_typedef_parse(p);
                or (td == 0) { return 0; };
                ls_bit64 f__3 = ast_get_flags(p, td);
                ast_set_flags(p, td, f__3 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child(p, mid, td);
                open_done = 1;
            };
            /* ★ 2026-12-04：open ENSURE:(cond) T f(...) —— ENSURE 前缀的 open 函数 */
            or (pk == TOK_KW_ENSURE && open_done == 0) {
                ls_bit64 fen = func_parse_decl(p, 0, is_extern, 1);
                or (fen == 0) { return 0; };
                ast_add_child(p, mid, fen);
                open_done = 1;
            };
            /* open 变量 / 数组（内置类型）：open ls_bit64 g = 0; / open ls_bit64 g[8]; */
            or ((pk == TOK_KW_LS_VOID || pk == TOK_KW_LS_MEM || pk == TOK_IDENT) && open_done == 0) {
                ls_bit64 pk1 = tok_peek_kind(p, 1);
                ls_bit64 pk2 = tok_peek_kind(p, 2);
                // 变量 / 数组的判定：名字后面跟 [ = ; 之一
                ls_bit64 is_var = 0;
                or (pk1 == TOK_IDENT && (pk2 == TOK_LBRACKET || pk2 == TOK_ASSIGN || pk2 == TOK_SEMI)) {
                    is_var = 1;
                };
                or (is_var == 1) {
                    ls_bit64 v__2 = var_array_struct_parse_decl_c_style(p, 0);
                    or (v__2 == 0) { return 0; };
                    ls_bit64 f0__2 = ast_get_flags(p, v__2);
                    ast_set_flags(p, v__2, f0__2 + AST_FLAG_VAR_IS_OPEN);
                    ast_add_child(p, mid, v__2);
                    open_done = 1;
                };
                or (is_var == 0) {
                    ls_bit64 fn = func_parse_decl(p, 0, is_extern, 1);
                    or (fn == 0) { return 0; };
                    ast_add_child(p, mid, fn);
                    open_done = 1;
                };
            };
            /* open 后无合法声明 */
            or (open_done == 0) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p),
                          "open 只能用于 const / struct / enum / typedef / 函数", 58);
                return 0;
            };
        };

        //第三个or链开始
        /* static / inline 报错（C 侧匹配入口已删，两边对称）*/
        or (k == TOK_IDENT) {
            ls_bit64 sp = tok_cur_str_ptr(p);
            ls_bit64 sl = tok_cur_str_len(p);
            or (util_str_eq(sp, sl, "static", 6)) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "static 不支持，所有声明默认私有，公有请用 open", 63);
                return 0;
            };
            or (util_str_eq(sp, sl, "inline", 6)) {
                err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "inline 不支持，所有函数默认内联，请删除 inline", 62);
                return 0;
            };
        };

        //第四个or链开始
        /* 函数声明：k==TOK_IDENT（IDENT 类型名）或 k==TOK_KW_LS_VOID/7/8（内置关键字类型）——二选一用 if */
        ls_bit64 is_func_decl = 0;
        or (k == TOK_IDENT) { is_func_decl = 1; };
        or (k == TOK_KW_LS_VOID || k == TOK_KW_LS_MEM) { is_func_decl = 1; };
        /* ENSURE:(...) 开头的函数定义（老语法也支持） */
        or (k == TOK_KW_ENSURE) { is_func_decl = 1; };
        // 类型名（含 typedef 别名 / struct / enum）当返回类型
        //   → 顶层 `Alias name(...)` / `Alias arr[4];` 不能再一律当变量
        or (k == TOK_IDENT) {
            ls_bit64 tn_ptr = tok_cur_str_ptr(p);
            ls_bit64 tn_len = tok_cur_str_len(p);
            or (struct_typename_has(p, tn_ptr, tn_len) == 1) { is_func_decl = 1; };
        };
        or (is_func_decl == 1) {
            /* "类型 名字 (" → 函数；"类型 名字 [ = ;" → 变量/数组 */
            ls_bit64 pk1__2 = tok_peek_kind(p, 1);
            ls_bit64 pk2__2 = tok_peek_kind(p, 2);
            // 变量 / 数组的判定：名字后面跟 [ = ; 之一（且不是 extern）
            ls_bit64 is_var__2 = 0;
            or (is_extern == 0 && pk1__2 == TOK_IDENT && (pk2__2 == TOK_LBRACKET || pk2__2 == TOK_ASSIGN || pk2__2 == TOK_SEMI)) {
                is_var__2 = 1;
            };
            or (is_var__2 == 1) {
                ls_bit64 v__3 = var_array_struct_parse_decl_c_style(p, 0);
                or (v__3 == 0) { return 0; };
                ast_add_child(p, mid, v__3);
            };
            or (is_var__2 == 0) {
                ls_bit64 fn__2 = func_parse_decl(p, 0, is_extern, 0);
                or (fn__2 == 0) { return 0; };
                ast_add_child(p, mid, fn__2);
            };
        };

        //第五个or链开始
        /* struct / enum / typedef */
        or (k == TOK_KW_STRUCT) {
            ls_bit64 s__2 = struct_parse_decl(p);
            or (s__2 == 0) { return 0; };
            ast_add_child(p, mid, s__2);
        }
        or (k == TOK_KW_ENUM) {
            ls_bit64 e__2 = enum_parse_decl(p);
            or (e__2 == 0) { return 0; };
            ast_add_child(p, mid, e__2);
        }
        or (k == TOK_KW_TYPEDEF) {
            ls_bit64 td__2 = struct_typedef_parse(p);
            or (td__2 == 0) { return 0; };
            ast_add_child(p, mid, td__2);
        }
        /* 模块级 const */
        or (k == TOK_KW_CONST) {
            tok_advance(p);
            ls_bit64 v__4 = var_array_struct_parse_decl_c_style(p,1);
            or (v__4 == 0) { return 0; };
            ast_add_child(p, mid, v__4);
        }

        //第六个or链开始
        /* 哨兵 */
        or(p.tok_pos == start_pos){
            err_parser_set(p, tok_cur_line(p), tok_cur_col(p), "函数返回类型的声明缺失", 33);
            return 0;
        };
    }
    return mid;
}



// ============================================================
// Sema：生命周期 + 类型系统 + check_* 全家（从 sema.ls 移植）
//
// main.ls 是 parser → IR → codegen 直通，本区补上语义检查阶段，
// 让 .ls 版编译器能报契约违反、类型错误。
// ============================================================
// ============================================================
// Sema 生命周期 + 错误收集
// ============================================================
Sema *sema_new(SymTab *st){
    ls_mem *sm = ls_alloc(160);
    Sema *s = sm;
    s.st = st;
    s.err_line = 0;
    s.err_col = 0;
    s.err_msg_ptr = 0;
    s.err_msg_len = 0;
    s.err_hint_ptr = 0;
    s.err_hint_len = 0;
    s.n_errors = 0;
    s.cap_errors = 0;
    s.in_or_chain = 0;
    s.check_contract = 1;   // 默认 @yes
    s.emit_contract = 1;    // 默认 @yes_bin
    return s;
}



// ============================================================
// main
// ============================================================
ls_bit64 main(ls_bit64 argc, ls_bit64 argv, ls_bit64 envp){
    ls_arena_init(134217728);
    ls_arena_reset_t();   /* v2.0：入口清 TRANSIENT 层（ls_arena_init 之后） */


    // 无参数 → usage
    or (argc < 2) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
        return 1;
    };

    // 解析参数
    ls_bit64 input = 0;
    ls_bit64 input_len = 0;
    ls_bit64 output = "a.out";
    ls_bit64 emit_asm_only = 0;
    ls_bit64 emit_obj_only = 0;
    ls_bit64 dump_ir = 0;
    ls_bit64 diag_dump_ast_flag = 0;
    ls_bit64 dump_tokens = 0;
    ls_bit64 dump_sema = 0;
    ls_bit64 verbose = 0;
    ls_bit64 help = 0;
    ls_bit64 emit_asm_cmd = 0;
    ls_bit64 dump_ir_cmd = 0;
    ls_bit64 fpath_opt = 0;
    // v2.0 契约开关：默认 @yes + @yes_bin
    ls_bit64 check_contract = 1;
    ls_bit64 emit_contract = 1;
    ls_bit64 strict_contract = 0;   // --strict-contract

    ls_bit64 i = 1;
    loop (; i < argc ; ; ;) {
        ls_bit64 arg = ls_argv_at(argv, i);
        ls_bit64 arg_len = ls_strlen(arg);

        // -o <file>
        or (arg_len == 2 && util_str_eq(arg, 2, "-o", 2) == 1) {
            i = i + 1;
            or (i < argc) { output = ls_argv_at(argv, i);            
            };
        };
        or (arg_len == 2 && util_str_eq(arg, 2, "-S", 2) == 1) { emit_asm_only = 1; };
        or (arg_len == 3 && util_str_eq(arg, 3, "-S2", 3) == 1) { emit_asm_only = 2; };
        or (arg_len == 3 && util_str_eq(arg, 3, "-S3", 3) == 1) { emit_asm_only = 3; };
        or (arg_len == 3 && util_str_eq(arg, 3, "-S4", 3) == 1) { emit_asm_only = 4; };
        or (arg_len == 2 && util_str_eq(arg, 2, "-c", 2) == 1) { emit_obj_only = 1; };
        or (arg_len == 2 && util_str_eq(arg, 2, "-v", 2) == 1) { verbose = 1; };
        or (arg_len == 2 && util_str_eq(arg, 2, "-h", 2) == 1) { help = 1; };
        or (arg_len == 6 && util_str_eq(arg, 6, "--help", 6) == 1) { help = 1; };
        or (arg_len == 10 && util_str_eq(arg, 10, "--dump-ast", 10) == 1) { diag_dump_ast_flag = 1; };
        or (arg_len == 11 && util_str_eq(arg, 11, "--dump-sema", 11) == 1) { dump_sema = 1; };
        // v2.0 契约开关
        or (arg_len == 10 && util_str_eq(arg, 10, "--contract", 10) == 1) {
            check_contract = 1;
            emit_contract = 1;
        };
        or (arg_len == 13 && util_str_eq(arg, 13, "--no-contract", 13) == 1) { check_contract = 0; };
        or (arg_len == 14 && util_str_eq(arg, 14, "--contract-bin", 14) == 1) { emit_contract = 1; };
        or (arg_len == 17 && util_str_eq(arg, 17, "--no-contract-bin", 17) == 1) { emit_contract = 0; };
        or (arg_len == 16 && util_str_eq(arg, 16, "--protocol-print", 16) == 1) { contract_switch_set_protocol_print(1); };
        or (arg_len == 19 && util_str_eq(arg, 19, "--no-protocol-print", 19) == 1) { contract_switch_set_protocol_print(0); };
        or (arg_len == 17 && util_str_eq(arg, 17, "--strict-contract", 17) == 1) { strict_contract = 1; };
        or (arg_len == 13 && util_str_eq(arg, 13, "--dump-tokens", 13) == 1) { dump_tokens = 1; };

        // --codegen_emit-asm / --dump-ir 需要参数
        or (arg_len == 10 && util_str_eq(arg, 10, "--emit-asm", 10) == 1) {
            emit_asm_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };
        or (arg_len == 9 && util_str_eq(arg, 9, "--dump-ir", 9) == 1) {
            dump_ir_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };

        // 其他 → 输入文件
        or (input == 0 && arg_len > 0 && ls_char_at(arg, 0) != 45) {
            input = arg;
            input_len = arg_len;
        };
        i = i + 1;
    }

    // v2.0：把解析出的契约开关写进模块级全局（flow_compile 读它）
    g_contract_check = check_contract;
    or (check_contract != 0 && emit_contract != 0) { g_contract_emit = 1; };
    or (check_contract == 0 || emit_contract == 0) { g_contract_emit = 0; };
    or (strict_contract != 0) { g_contract_strict = 1; };
    g_contract_check = check_contract;

    or (help == 1) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        ls_emit_print_str("       [--contract|--no-contract] [--contract-bin|--no-contract-bin]\n");
        ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
        return 0;
    };

    or (emit_asm_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
            return 1;
        };
        return flow_emit_asm(fpath_opt, ls_strlen(fpath_opt));
    };
    or (dump_ir_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
            return 1;
        };
        return flow_dump_ir(fpath_opt, ls_strlen(fpath_opt));
    };

    or (input == 0) {
        ls_emit_print_str("error: no input file\n");
        ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
        return 1;
    };

    // -S 时 output 就是 .s 路径（默认 "a.out"，与 C 版一致）
    ls_bit64 rc = flow_compile(input, input_len, output, emit_asm_only, emit_obj_only,
                        diag_dump_ast_flag, dump_tokens, dump_sema, verbose, envp);
    ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
    return rc;
}
