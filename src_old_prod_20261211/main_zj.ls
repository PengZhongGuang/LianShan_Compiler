// src/main_ls/main.ls
// 本文件是“自举侧”通过自举层文件一步一步自举上来的自举主文件。
// 自举版编译器主程序（.ls 实现的 lsc）：lexer / parser / sema / IR / codegen 全链，

module main_ls;

// ============================================================
// 自举过渡期错误哨兵
//
// 连山没有 NULL，0 是合法值，不能当错误返回：
// - 用 0 当哨兵 → 合法值 0 和错误返回 0 撞车，且写进缓冲区后
//   在 8 字节对齐处呈现为 "0/" 残留（S6.x 期大量踩坑）
// - 用 0 - 1 当哨兵 → ls_bit64 无符号，`x < 0` 恒假，
//   build_expr 的数百条错误返回路径全部静默失效（S9.5 归档）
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

    /* AST_FUNC_DECL */
    AST_FLAG_FUNC_IS_FORWARD        = 2,        /* bit 1：前向声明（1<<1） */
    AST_FLAG_FUNC_IS_EXTERN         = 4,        /* bit 2：extern（1<<2） */
    AST_FLAG_FUNC_IS_OPEN           = 8,        /* bit 3：open 导出（1<<3） */

    /* AST_STRUCT_DECL / AST_ENUM_DECL / AST_TYPEDEF_DECL 共用 */
    AST_FLAG_OPEN_IS_OPEN           = 1,        /* bit 0：open 导出（1<<0） */

    /* AST_STRUCT_DECL 额外 */
    AST_FLAG_STRUCT_IS_FORWARD      = 2,        /* bit 1：前向声明（1<<1） */

    /* S8.11：or 链 → switch 分派（bit 8/9） */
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

    /* S8.11 or 链分派（switch 态），与 C 版 ir.h 逐项对齐 */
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
    TOK_KW_LS_MEM       = 8,    /* "ls_mem" */
    TOK_KW_STRUCT       = 9,    /* "struct" */
    TOK_KW_ENUM         = 10,   /* "enum" */
    TOK_KW_RESERVED     = 11,   /* 保留：原 "static"（已废弃，占位防止数值漂移） */
    TOK_KW_TYPEDEF      = 12,   /* "typedef" */
    TOK_KW_CONST        = 13,   /* "const" */
    TOK_KW_BREAK        = 14,   /* loopStop */
    TOK_KW_RETURN       = 15,   /* "return" */
    TOK_KW_SIZEOF       = 16,   /* "sizeof"（保留未实现） */
    TOK_KW_EXTERN       = 17,   /* "extern" */
    TOK_KW_INLINE       = 18,   /* "inline"（保留未实现） */
    TOK_KW_IF           = 19,   /* "if" */
    TOK_KW_ELSE         = 20,   /* "else" */
    TOK_KW_FOR          = 21,   /* loop */
    TOK_KW_OR           = 22,   /* "or" */
    TOK_KW_OR_NEXT      = 23,   /* "orNext"（原 stop_or，连山侧改名） */
    TOK_KW_MODULE       = 24,   /* "module" */
    TOK_KW_IMPORT       = 25,   /* "import" */
    TOK_KW_OPEN         = 26,   /* "open" */

    /* ===== 分隔符 ===== */
    TOK_LPAREN          = 27,   /* "(" */
    TOK_RPAREN          = 28,   /* ")" */
    TOK_LBRACE          = 29,   /* "{" */
    TOK_RBRACE          = 30,   /* "}" */
    TOK_LBRACKET        = 31,   /* "[" */
    TOK_RBRACKET        = 32,   /* "]" */
    TOK_SEMI            = 33,   /* ";" */
    TOK_COMMA           = 34,   /* "," */
    TOK_DOT             = 35,   /* "." */
    TOK_ARROW           = 36,   /* "->" */
    TOK_COLON           = 37,   /* ":" */
    TOK_AT              = 38,   /* "@" */

    /* ===== 运算符 ===== */
    TOK_PLUS            = 39,   /* "+" */
    TOK_MINUS           = 40,   /* "-" */
    TOK_STAR            = 41,   /* "*" */
    TOK_SLASH           = 42,   /* "/" */
    TOK_PERCENT         = 43,   /* "%" */
    TOK_ASSIGN          = 44,   /* "=" */
    TOK_EQ              = 45,   /* "==" */
    TOK_NE              = 46,   /* "!=" */
    TOK_LT              = 47,   /* "<" */
    TOK_GT              = 48,   /* ">" */
    TOK_LE              = 49,   /* "<=" */
    TOK_GE              = 50,   /* ">=" */
    TOK_AMP             = 51,   /* "&" */
    TOK_PIPE            = 52,   /* "|" */
    TOK_CARET           = 53,   /* "^" */
    TOK_TILDE           = 54,   /* "~" */
    TOK_SHL             = 55,   /* "<<" */
    TOK_SHR             = 56,   /* ">>" */
    TOK_AND             = 57,   /* "&&" */
    TOK_OR              = 58,   /* "||" */
    TOK_NOT             = 59,   /* "!" */
    TOK_QUESTION        = 60,   /* "?" */

    /* ===== 复合赋值 ===== */
    TOK_PLUS_ASSIGN     = 61,   /* "+=" */
    TOK_MINUS_ASSIGN    = 62,   /* "-=" */
    TOK_STAR_ASSIGN     = 63,   /* "*=" */
    TOK_SLASH_ASSIGN    = 64,   /* "/=" */
    TOK_PERCENT_ASSIGN  = 65,   /* "%=" */

    TOK_AMP_ASSIGN      = 66,   /* "&=" */
    TOK_PIPE_ASSIGN     = 67,   /* "|=" */
    TOK_CARET_ASSIGN    = 68,   /* "^=" */
    TOK_SHL_ASSIGN      = 69,   /* "<<=" */
    TOK_SHR_ASSIGN      = 70,   /* ">>=" */

    TOK_KIND_COUNT      = 71    /* 哨兵：TokenKind 总数 */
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
    AST_SIZE_OF         = 37,   /* sizeof(T)：编译期常量，child1 = AST_TYPE */
    AST_ENSURE_COND     = 40,   /* ★ 2026-12-03：伪节点，child1=cond，挂 ENSURE: 条件（child4/func） */
    AST_KIND_COUNT      = 41    /* 哨兵：AstKind 总数 */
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
extern ls_bit64 ls_print_str(ls_bit64 buf, ls_bit64 len);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
extern ls_bit64 ls_open(ls_bit64 path, ls_bit64 flags, ls_bit64 mode);
extern ls_bit64 ls_read(ls_bit64 fd, ls_bit64 buf, ls_bit64 len);
extern ls_bit64 ls_close(ls_bit64 fd);
extern ls_bit64 ls_argv_at(ls_bit64 argv, ls_bit64 i);
extern ls_bit64 ls_arena_init(ls_bit64 size);
extern ls_bit64 ls_arena_reset_t();   /* v2.0：清 TRANSIENT 层（rt_ar_reset_transient 的对外跳板） */
extern ls_bit64 ls_print_uint(ls_bit64 x);
extern ls_bit64 ls_emit_print_str(ls_bit64 s_ptr);

// 字符串字面量直传 ls_bit8* 形参（对齐 sema.ls 的 put_str）
ls_bit64 put_str(ls_bit64 dst, ls_bit8 *src, ls_bit64 n){
    ls_bit64 sv = src;
    ls_memcpy(dst, sv, n);
    return 0;
}

// 把字符串字面量转成 ls_bit64 指针值（解绑「字面量不能直传 ls_bit64 形参」限制）
ls_bit64 lit_ptr(ls_bit8 *s){
    ls_bit64 sv = s;
    return sv;
}

// 往 dst 写一个字节（对齐 C 版逐字节写，避免 8 字节 store 越界覆盖）
ls_bit64 emit_byte(ls_bit64 dst, ls_bit64 v){
    ls_bit64 tmp = ls_alloc(8);
    ls_bit64 *tp[] = tmp;
    tp[0] = v;
    ls_memcpy(dst, tmp, 1);
    return 0;
}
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

    // S3.3: FUNC 契约存储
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
// SymTab（与 sema.ls 逐项对齐；S5.2 只用查符号 + 插符号）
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

    // ★ 2026-11-10 跨模块修复：当前正在插入符号的 Parser。
    //   插符号前由调用方设好，symtab_insert / symtab_insert5 写进 sym_parser[idx]。
    //   放这里（非 SoA 数组）不影响任何数组字段偏移。
    ls_bit64 cur_parser;

    // 模块级数组维度（仅 SYM_VAR 且声明为数组时有效）
    ls_bit64 *sym_dims_n;
    ls_bit64 *sym_dims;      // 每符号 8 个 int

    // ★ 2026-11-10 跨模块修复：每个符号属于哪个 Parser。
    //   背景：每个模块 parser_new() 一个独立 Parser，但符号表**跨模块共用一张**。
    //   符号里存的 sym_node 是「那个模块 Parser 的 AST id」，
    //   必须配合同一个 Parser 才能 ast_child / ast_child_count。
    //   用当前模块的 p 去数别的模块的 node → id 空间错位 → 参数个数变垃圾
    //   → 报 "function argument count mismatch"（基础库 import ls_platform 全挂）。
    // ★ 与 sym_dims 一样放最末尾，避免改动前面字段偏移。
    ls_bit64 *sym_parser;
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
    ls_bit64 in_or_chain;   // S3.3: 当前是否在 or 链内（orNext 检查）
    // v2.0 契约开关（2026-11-11）：与 C 侧 ls_sema_set_contract_flags 对齐
    //   check_contract : 1 = @yes（默认），0 = @no
    //   emit_contract  : 1 = @yes_bin（默认），0 = @no_bin
    ls_bit64 check_contract;
    ls_bit64 emit_contract;
    // v2.0（2026-11-11）：当前正在检查的函数节点 id（规则 18 用）
    //   与 C 侧 ls_sema_set_current_func / get_current_func 对齐
    //   0 = 不在函数体内
    ls_bit64 cur_func;
    // ★ 2026-12-03（对齐 sema_ls cur_ensure_cond）：当前函数 ENSURE 条件 id
    ls_bit64 cur_ensure_cond;
    ls_bit64 saved_ensure;
}

open bitGroup ErrMsg {
    ls_bit64 ptr;
    ls_bit64 len;
}

open bitGroup TypeStr {
    ls_bit64 ptr;        // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 len;        // 类型名 len
    ls_bit64 depth;      // 指针层数（S3.2 用 flags 近似）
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
// S5.1.1: IR SoA 池（照 parser.ls / sema.ls 的 SoA 风格）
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
//   - module 索引从 0 起（S5.1.1 只 1 个模块）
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
//   附属表契约（S10.1 起统一 VREG_CAP = 8192 上限）：
//     - vreg_sizes / vreg_is_float / vreg_is_unsigned 三张表的有效长度恒为 VREG_CAP，
//       由 vreg_sizes_cap 记录（三表同步扩容，改一处必须三处一起改）。
//     - 懒分配：首次写入某函数时才分配，省掉「万函数 × 192KB」的巨额浪费。
//     - 写入入口 vreg_set_* / ls_ir_new_vreg 内部先 ensure，越界即 set_error。
//     - 读取入口 vreg_get_* 对未初始化的函数返回默认 0，越界返回 0。
//   历史上这里写死 1024，超出部分整段跳过 → codegen 静默算错（已修）。
// ============================================================
open bitGroup IrFuncSoA {
    ls_bit64 *name_ptr;
    ls_bit64 *name_len;
    ls_bit64 *n_params;
    ls_bit64 *n_locals;          // S5.1.1 只清零，S5.2 用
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
// IrBuilder（池管理器；S5.1.1 建池 + 扩容，S5.2 起由 ir_* 系列填充）
//
// 槽位（S5.1.1 只清零，S5.2 起真正使用）：
//   st                     = SymTab（S5.2 填）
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

    // S5.2: AST + 符号表
    Parser      *p;
    SymTab      *st;

    // S5.2: 局部变量 → vreg 映射（SoA，作用域链）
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

    // S5.2: 作用域链
    ls_bit64 *scope_var_start;
    ls_bit64 *scope_var_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    // S5.2: 上下文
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
// S6.2: Codegen 结构（照 C 版 ls_codegen）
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

ls_bit64 sb_new(){
    ls_mem *sbm = ls_alloc(32);
    ls_bit64 sb = sbm;
    ls_bit64 *sbp[] = sb;
    sbp[0] = 0;   // ptr
    sbp[1] = 0;   // len
    sbp[2] = 0;   // cap
    return sb;
}

ls_bit64 sb_append(ls_bit64 sb, ls_bit64 ptr, ls_bit64 len){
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
ls_bit64 ast_op_name_ptr(ls_bit64 op){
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

// ============================================================
// ast_to_str_buf：AST 转文本（写进 StrBuf）
// ============================================================
// 编译期常量求值（与 C 版 sema.c 的 eval_const_int 对齐）
//
// 模块级 const 的初值可以是常量表达式（0 - 1、1 << 8 ...），
// 不必是裸字面量。*out 写结果，返回 1 = 求值成功，0 = 求不出来。
// 支持：INT_LIT / 一元(- ~ !) / 二元(+ - * / % & | ^ << >> 比较 逻辑)
// ============================================================
ls_bit64 eval_const_int(Parser *p, ls_bit64 ast_id, ls_bit64 *out){
    or (ast_id == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, ast_id);

    or (kind == AST_INT_LIT) {
        *out = get_ast_int(p, ast_id);
        return 1;
    };

    or (kind == AST_UNARY) {
        ls_bit64 ov = 0;
        ls_bit64 operand = get_ast_child1(p, ast_id);
        or (eval_const_int(p, operand, &ov) == 0) { return 0; };
        ls_bit64 op = get_ast_op(p, ast_id);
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
        ls_bit64 lhs = get_ast_child1(p, ast_id);
        ls_bit64 rhs = get_ast_child2(p, ast_id);
        or (eval_const_int(p, lhs, &a) == 0) { return 0; };
        or (eval_const_int(p, rhs, &b) == 0) { return 0; };

        ls_bit64 op_x908 = get_ast_op(p, ast_id);
        or (op_x908 == AST_OP_ADD) { *out = a + b; return 1; }
        or (op_x908 == AST_OP_SUB) { *out = a - b; return 1; }
        or (op_x908 == AST_OP_MUL) { *out = a * b; return 1; }
        or (op_x908 == AST_OP_DIV) {
            or (b == 0) { return 0; };
            *out = a / b;
            return 1;
        }
        or (op_x908 == AST_OP_MOD) {
            or (b == 0) { return 0; };
            *out = a % b;
            return 1;
        }
        or (op_x908 == AST_OP_AND) { *out = a & b; return 1; }
        or (op_x908 == AST_OP_OR)  { *out = a | b; return 1; }
        or (op_x908 == AST_OP_XOR) { *out = a ^ b; return 1; }
        or (op_x908 == AST_OP_SHL) { *out = a << b; return 1; }
        or (op_x908 == AST_OP_SHR) { *out = a >> b; return 1; }
        or (op_x908 == AST_OP_EQ) {
            or (a == b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op_x908 == AST_OP_NE) {
            or (a != b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op_x908 == AST_OP_LT) {
            or (a < b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op_x908 == AST_OP_GT) {
            or (a > b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op_x908 == AST_OP_LE) {
            or (a <= b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        }
        or (op_x908 == AST_OP_GE) {
            or (a >= b) { *out = 1; return 1; };
            *out = 0;
            return 1;
        };
        return 0;
    };

    return 0;
}

// ============================================================
ls_bit64 ast_to_str_buf(Parser *p, ls_bit64 ast_id, ls_bit64 sb){
    or (ast_id == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, ast_id);

        or (kind == AST_INT_LIT) {
        ls_bit64 v = get_ast_int(p, ast_id);
        ls_bit64 buf = ls_alloc(32);
        // ⚠️ 必须用有符号：ls_bit64 无符号，v < 0 恒 false
        ls_bit64_symbol neg = 0;
        ls_bit64_symbol sv = v;
        or (sv < 0) { neg = 1; sv = 0 - sv; };
        ls_bit64 nd = 0;
        or (sv == 0) {
            // 写 '0' 到 buf[0]
            ls_bit64 tmp0 = ls_alloc(8);
            ls_bit64 *tp0[] = tmp0;
            tp0[0] = 48;
            ls_memcpy(buf, tmp0, 1);
            nd = 1;
        };
        loop (; sv > 0 ; ; ;) {
            ls_bit64 digit = (sv % 10) + 48;
            ls_bit64 tmp = ls_alloc(8);
            ls_bit64 *tp[] = tmp;
            tp[0] = digit;
            ls_memcpy(buf + nd, tmp, 1);   // 逐字节写
            nd = nd + 1;
            sv = sv / 10;
        };
        or (neg == 1) { sb_append(sb, lit_ptr("-"), 1); };
        ls_bit64 di = nd;
        loop (; di > 0 ; ; ;) {
            di = di - 1;
            sb_append(sb, buf + di, 1);   // 逐字节读
        };
        return 0;
    };

    or (kind == AST_IDENT) {
        ls_bit64 n_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64 n_len = get_ast_name_len(p, ast_id);
        sb_append(sb, n_ptr, n_len);
        return 0;
    }
    or (kind == AST_BINARY) {
        sb_append(sb, lit_ptr("("), 1);
        ls_bit64 lhs = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, lhs, sb);
        sb_append(sb, lit_ptr(" "), 1);
        ls_bit64 op = get_ast_op(p, ast_id);
        ls_bit64 op_ptr = ast_op_name_ptr(op);
        ls_bit64 op_len = ast_op_name_len(op);
        sb_append(sb, op_ptr, op_len);
        sb_append(sb, lit_ptr(" "), 1);
        ls_bit64 rhs = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, rhs, sb);
        sb_append(sb, lit_ptr(")"), 1);
        return 0;
    }
    or (kind == AST_UNARY) {
        sb_append(sb, lit_ptr("("), 1);
        ls_bit64 op_x1025 = get_ast_op(p, ast_id);
        ls_bit64 op_ptr_x1026 = ast_op_name_ptr(op_x1025);
        ls_bit64 op_len_x1027 = ast_op_name_len(op_x1025);
        sb_append(sb, op_ptr_x1026, op_len_x1027);
        ls_bit64 operand = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand, sb);
        sb_append(sb, lit_ptr(")"), 1);
        return 0;
    }
    or (kind == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, callee, sb);
        sb_append(sb, lit_ptr("("), 1);
        ls_bit64 n = ast_child_count(p, ast_id);
        ls_bit64 ai = 0;
        loop (; ai < n ; ; ;) {
            or (ai > 0) { sb_append(sb, lit_ptr(", "), 2); };
            ls_bit64 arg = ast_child(p, ast_id, ai);
            ast_to_str_buf(p, arg, sb);
            ai = ai + 1;
        };
        sb_append(sb, lit_ptr(")"), 1);
        return 0;
    }
    or (kind == AST_CALL_CONTRACT) {
        sb_append(sb, lit_ptr("@"), 1);
        ls_bit64 cc_callee = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, cc_callee, sb);
        sb_append(sb, lit_ptr("("), 1);
        ls_bit64 cc_cond = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, cc_cond, sb);
        sb_append(sb, lit_ptr(")"), 1);
        return 0;
    }
    or (kind == AST_MEMBER_ACCESS) {
        ls_bit64 base = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, base, sb);
        sb_append(sb, lit_ptr("."), 1);
        ls_bit64 f_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64 f_len = get_ast_name_len(p, ast_id);
        sb_append(sb, f_ptr, f_len);
        return 0;
    }
    or (kind == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 arr = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, arr, sb);
        sb_append(sb, lit_ptr("["), 1);
        ls_bit64 idx = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, idx, sb);
        sb_append(sb, lit_ptr("]"), 1);
        return 0;
    }
    or (kind == AST_ADDR) {
        sb_append(sb, lit_ptr("&"), 1);
        ls_bit64 operand_x1079 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_x1079, sb);
        return 0;
    }
    or (kind == AST_DEREF) {
        sb_append(sb, lit_ptr("*"), 1);
        ls_bit64 operand_x1085 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_x1085, sb);
        return 0;
    };

    sb_append(sb, lit_ptr("<expr>"), 6);
    return 0;
}

ls_bit64 ast_op_name_len(ls_bit64 op){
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
// ============================================================
// S6.2: 寄存器名
// RAX=0, RCX=1, RDX=2, RBX=3, RSP=4, RBP=5, RSI=6, RDI=7
// ============================================================
ls_bit64 print_reg_name64_fd(ls_bit64 fd, ls_bit64 reg){
    or (reg == 0) { ls_print_str_fd(fd, lit_ptr("rax"), 3); return 0; }
    or (reg == 1) { ls_print_str_fd(fd, lit_ptr("rcx"), 3); return 0; }
    or (reg == 2) { ls_print_str_fd(fd, lit_ptr("rdx"), 3); return 0; }
    or (reg == 3) { ls_print_str_fd(fd, lit_ptr("rbx"), 3); return 0; }
    or (reg == 4) { ls_print_str_fd(fd, lit_ptr("rsp"), 3); return 0; }
    or (reg == 5) { ls_print_str_fd(fd, lit_ptr("rbp"), 3); return 0; }
    or (reg == 6) { ls_print_str_fd(fd, lit_ptr("rsi"), 3); return 0; }
    or (reg == 7) { ls_print_str_fd(fd, lit_ptr("rdi"), 3); return 0; }
    or (reg == 8) { ls_print_str_fd(fd, lit_ptr("r8"), 2); return 0; }
    or (reg == 9) { ls_print_str_fd(fd, lit_ptr("r9"), 2); return 0; };
    return 0;
}


// ============================================================
// S6.2: emit / emit_label / emit_comment
// 注：连山没有 vfprintf，emit 只输出纯文本（调用方拼好格式）
// ============================================================
ls_bit64 emit_str(Codegen *cg, ls_bit64 s_ptr){
    ls_bit64 n = ls_strlen(s_ptr);
    return ls_print_str_fd(cg.out_fd, s_ptr, n);
}

ls_bit64 emit(Codegen *cg, ls_bit64 fmt_ptr, ls_bit64 fmt_len){
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    return 0;
}

ls_bit64 emit_label(Codegen *cg, ls_bit64 label){
    emit_str(cg, lit_ptr(".L_"));
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    emit_str(cg, lit_ptr("_"));
    ls_print_int_fd(cg.out_fd, label);
    emit_str(cg, lit_ptr(":\n"));
    return 0;
}

ls_bit64 emit_comment(Codegen *cg, ls_bit64 fmt_ptr, ls_bit64 fmt_len){
    or (cg.emit_comments == 0) { return 0; };
    emit_str(cg, lit_ptr("    # function "));
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    emit_str(cg, lit_ptr("\n"));
    return 0;
}


// ============================================================
// S6.2: load_vreg / store_vreg
// ============================================================
ls_bit64 load_vreg(Codegen *cg, ls_bit64 dst_reg, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) {
        emit_str(cg, lit_ptr("    movq $0, %"));
        print_reg_name64_fd(cg.out_fd, dst_reg);
        emit_str(cg, lit_ptr("\n"));
        return 0;
    };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) {
        emit_str(cg, lit_ptr("    movq $0, %"));
        print_reg_name64_fd(cg.out_fd, dst_reg);
        emit_str(cg, lit_ptr("\n"));
        return 0;
    };
    emit_str(cg, lit_ptr("    mov "));
    ls_print_int_fd(cg.out_fd, off);
    emit_str(cg, lit_ptr("(%rbp), %"));
    print_reg_name64_fd(cg.out_fd, dst_reg);
    emit_str(cg, lit_ptr("\n"));
    return 0;
}

ls_bit64 store_vreg(Codegen *cg, ls_bit64 vreg, ls_bit64 src_reg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) { return 0; };
    emit_str(cg, lit_ptr("    mov %"));
    print_reg_name64_fd(cg.out_fd, src_reg);
    emit_str(cg, lit_ptr(", "));
    ls_print_int_fd(cg.out_fd, off);
    emit_str(cg, lit_ptr("(%rbp)\n"));
    return 0;
}

// ============================================================
// S6.2: ls_codegen_create / destroy / error / set_error
// ============================================================
Codegen *ls_codegen_create(ls_bit64 out_fd, ls_bit64 emit_comments){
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

    // 与 IR 层 VREG_CAP 必须同步：emit_prologue 按 vreg 索引写 ra_slot/ra_size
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
    };
    cg.ra_frame_size = 0;
    cg.ra_max_vreg = 0;

    cg.err_msg_ptr = 0;
    cg.err_msg_len = 0;

    return cg;
}

ls_bit64 ls_codegen_destroy(Codegen *cg){
    // Arena 分配，不 free
    return 0;
}

ls_bit64 ls_codegen_error(Codegen *cg){
    // S6.2 简化：返回固定错误
    return 0;
}

ls_bit64 ls_codegen_set_error(Codegen *cg, ls_bit64 msg_ptr, ls_bit64 msg_len){
    cg.err_msg_ptr = msg_ptr;
    cg.err_msg_len = msg_len;
    return 0;
}



// ============================================================
// S6.3: add_string（照 C 版 add_string）
// 字符串常量表（SoA），返回字符串 id
// ============================================================
ls_bit64 emit_dec_digits(ls_bit64 dst, ls_bit64 v);
ls_bit64 add_string(Codegen *cg, ls_bit64 val_ptr, ls_bit64 val_len){
    or (cg.n_strings >= cg.cap_strings) {
        ls_bit64 new_cap = cg.cap_strings * 2;
        or (new_cap == 0) { new_cap = 8; };
        ls_bit64 old_bytes = cg.cap_strings * 8;
        ls_bit64 new_bytes = new_cap * 8;
        cg.str_ptr = grow_arr(cg.str_ptr, old_bytes, new_bytes);
        cg.str_len = grow_arr(cg.str_len, old_bytes, new_bytes);
        cg.cap_strings = new_cap;
    };
    // 拷到 Arena（不 free）
    ls_bit64 copy = ls_alloc(val_len + 1);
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
// S6.3: emit_escaped_ascii（照 C 版 emit_escaped_ascii）
// 输出 .ascii "..."（转义 " \ \n \t \r）
// ============================================================
ls_bit64 emit_escaped_ascii(Codegen *cg, ls_bit64 s_ptr, ls_bit64 s_len){
    emit_str(cg, lit_ptr("    .ascii \""));
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 34)  { ls_print_str_fd(cg.out_fd, lit_ptr("\\\""), 2); };
        or (c == 92)  { emit_str(cg, lit_ptr("\\\\")); };
        or (c == 10)  { emit_str(cg, lit_ptr("\\n")); };   // 转义成字面 \n
        or (c == 9)   { emit_str(cg, lit_ptr("\\t")); };
        or (c == 13)  { emit_str(cg, lit_ptr("\\r")); };
        or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
            ls_print_str_fd(cg.out_fd, s_ptr + i, 1);
        };
        i = i + 1;
    };
    ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
    return 0;
}

// ============================================================
// S6.4: emit_prologue（照 C 版 emit_prologue）
// 函数序言：push rbp; mov rsp, rbp; sub $frame, rsp; 参数搬栈槽
// ============================================================
ls_bit64 emit_prologue(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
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
        ls_codegen_set_error(cg, lit_ptr("单函数 vreg 数超过 VREG_CAP"), 33);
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
    };
    cg.ra_max_vreg = max_vreg;
    cg.ra_frame_size = (off + 15) / 16 * 16;

    // 2. 输出函数序言
    emit_str(cg, lit_ptr("\n"));
    emit_str(cg, lit_ptr("    .globl _"));
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    emit_str(cg, lit_ptr("\n"));
    emit_str(cg, lit_ptr("_"));
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    emit_str(cg, lit_ptr(":\n"));
    emit_str(cg, lit_ptr("    push %rbp"));
    emit_str(cg, lit_ptr("\n"));
    emit_str(cg, lit_ptr("    mov %rsp, %rbp"));
    emit_str(cg, lit_ptr("\n"));
    emit_str(cg, lit_ptr("    sub $"));
    ls_print_int_fd(cg.out_fd, cg.ra_frame_size);
    emit_str(cg, lit_ptr(", %rsp"));
    emit_str(cg, lit_ptr("\n"));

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
    };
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
                emit_str(cg, lit_ptr("    movq %xmm"));
                ls_print_int_fd(cg.out_fd, float_idx);
                emit_str(cg, lit_ptr(", "));
                ls_print_int_fd(cg.out_fd, offp);
                emit_str(cg, lit_ptr("(%rbp)\n"));
                float_idx = float_idx + 1;
            };
        };
        or (is_float == 0) {
            or (int_idx < 6) {
                emit_str(cg, lit_ptr("    mov %"));
                or (int_idx == 0) { emit_str(cg, lit_ptr("rdi")); };
                or (int_idx == 1) { emit_str(cg, lit_ptr("rsi")); };
                or (int_idx == 2) { emit_str(cg, lit_ptr("rdx")); };
                or (int_idx == 3) { emit_str(cg, lit_ptr("rcx")); };
                or (int_idx == 4) { emit_str(cg, lit_ptr("r8")); };
                or (int_idx == 5) { emit_str(cg, lit_ptr("r9")); };
                emit_str(cg, lit_ptr(", "));
                ls_print_int_fd(cg.out_fd, offp);
                emit_str(cg, lit_ptr("(%rbp)\n"));
            };
            // 第 7+ 个整数参数：调用方按 param[0..] 顺序 push，
            // 越靠后的参数地址越低。第 6 个（首个栈参数）在 16(%rbp)。
            or (int_idx >= 6) {
                emit_str(cg, lit_ptr("    mov "));
                ls_print_int_fd(cg.out_fd, 16 + (n_int_total - 1 - int_idx) * 8);
                emit_str(cg, lit_ptr("(%rbp), %rax\n"));
                emit_str(cg, lit_ptr("    mov %rax, "));
                ls_print_int_fd(cg.out_fd, offp);
                emit_str(cg, lit_ptr("(%rbp)\n"));
            };
            int_idx = int_idx + 1;
        };
        pi = pi + 1;
    };

    return 0;
}


// ============================================================
// S6.4: emit_epilogue（照 C 版 emit_epilogue）
// 函数尾声：leave; ret
// ============================================================
ls_bit64 emit_epilogue(Codegen *cg){
    emit_str(cg, lit_ptr("    leave\n"));
    emit_str(cg, lit_ptr("    ret"));        // 不含 \n
    emit_str(cg, lit_ptr("\n"));                      // 输出 \n
    return 0;
}

// ============================================================
// S6.8: strtod_bits —— 十进制文本 → IEEE 754 double 位模式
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
ls_bit64 strtod_bits(ls_bit64 s_ptr, ls_bit64 s_len){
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
    // 见 diag_check_cmp_neg（S9.5 防呆）。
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
    };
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
        };
        or (eneg == 1) { ev = 0 - ev; };
        exp10 = exp10 + ev;
    };

    or (mant == 0) {
        // B 修复：-0 必须保留符号位，否则 "-0" / "-0.0" 会退化成 +0，
        // 打印出来是 "0" 而不是 "-0"，1/x 也给 +inf 而不是 -inf。
        or (neg == 1) {
            ls_bit64 zs = 1;
            zs = zs << 63;
            return zs;
        };
        return 0;
    };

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
    };
    loop (; exp10 < 0 ; ; ;) {
        or (m < 4611686018427387904) {
            m = m * 2;
            e2 = e2 - 1;
        };
        or (m >= 4611686018427387904) {
            m = m / 10;
            exp10 = exp10 + 1;
        };
    };
    loop (; m >= 9007199254740992 ; ; ;) {
        m = m / 2;
        e2 = e2 + 1;
    };
    loop (; m < 4503599627370496 ; ; ;) {
        m = m * 2;
        e2 = e2 - 1;
    };

    ls_bit64_symbol ex = 1023 + e2 + 52;
    or (ex <= 0) {
        // B 修复（次正规数）：原来直接 return 0，把 5e-324 / DBL_MIN
        // 这类正常可表示的值全归零。改为右移构造非规格化数。
        //
        // 当前 m ∈ [2^52, 2^53)，即 m = 1.f * 2^52。
        // 目标：value = m * 2^e2 = (1.f * 2^52) * 2^e2。
        // 非规格化数 value = frac * 2^-1074，故 frac = m * 2^(e2+1074)。
        // e2 + 1074 = 1023 + e2 + 52 - 1 = ex - 1  →  frac = m >> (1 - ex)。
        // ex == 0 时 frac = m >> 1：丢弃的位正是 round-to-even 的粘滞位，
        // 只在「浮点字面量精度」这一项上仍是不精确的（见下方 TODO）。
        ls_bit64_symbol sh = 1 - ex;
        or (sh >= 53) { return 0; };   // 太小，真下溢到 0
        // m 是非负的（mant 只由数字累加），转无符号右移才不会被符号位污染
        ls_bit64 mu = m;
        ls_bit64 frac = mu >> sh;
        or (frac == 0) {
            or (neg == 1) {
                ls_bit64 z0 = 1;
                z0 = z0 << 63;
                return z0;
            };
            return 0;
        };
        or (neg == 1) {
            ls_bit64 sx = 1;
            sx = sx << 63;
            frac = frac | sx;
        };
        return frac;
    };
    or (ex >= 2047) { return 0; };

    ls_bit64 frac_x1630 = m - 4503599627370496;
    ls_bit64 bits = (ex << 52) | frac_x1630;
    or (neg == 1) {
        ls_bit64 sbit = 1;
        sbit = sbit << 63;
        bits = bits | sbit;
    };
    return bits;
}


// S6.5: emit_inst（照 C 版 emit_inst）
// 单条 IR 指令翻译
// ============================================================
ls_bit64 emit_inst(Codegen *cg, IrBuilder *ib, ls_bit64 inst_idx){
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
    // 自举坑（2026-11-06 踩，2026-11-08 根治）：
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

    // ===== S6.5a: 10 个基础 op =====
    or (op == IR_NOP) {
        emit_str(cg, lit_ptr("    nop\n"));
        return 0;
    };
    or (op == IR_LABEL) {
        emit_label(cg, imm);
        return 0;
    };
    or (op == IR_JUMP) {
        emit_str(cg, lit_ptr("    jmp .L_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, imm);
        emit_str(cg, lit_ptr("\n"));
        return 0;
    };
    or (op == IR_JUMP_IF) {
        load_vreg(cg, 0, src1);   // 0 = RAX
        emit_str(cg, lit_ptr("    test %rax, %rax\n"));
        emit_str(cg, lit_ptr("    jne .L_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, imm);
        emit_str(cg, lit_ptr("\n"));
        return 0;
    };
    or (op == IR_JUMP_IF_NOT) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    test %rax, %rax\n"));
        emit_str(cg, lit_ptr("    je .L_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, imm);
        emit_str(cg, lit_ptr("\n"));
        return 0;
    };
    or (op == IR_MOV) {
        or (src1 != BUILD_ERR) {
            load_vreg(cg, 0, src1);   // RAX
            store_vreg(cg, dst, 0);
        };
        or (src1 == BUILD_ERR) {
            emit_str(cg, lit_ptr("    movq $"));
            ls_print_int_fd(cg.out_fd, imm);
            emit_str(cg, lit_ptr(", %rax\n"));
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_TRUNC) {
        // 显式强转 / 窄类型赋值：按宽度截断并扩展
        load_vreg(cg, 0, src1);
        or (imm == 1 && src2 == 1) { emit_str(cg, lit_ptr("    movsbq %al, %rax\n")); };
        or (imm == 1 && src2 != 1) { emit_str(cg, lit_ptr("    movzbq %al, %rax\n")); };
        or (imm == 2 && src2 == 1) { emit_str(cg, lit_ptr("    movswq %ax, %rax\n")); };
        or (imm == 2 && src2 != 1) { emit_str(cg, lit_ptr("    movzwq %ax, %rax\n")); };
        or (imm == 4 && src2 == 1) { emit_str(cg, lit_ptr("    movslq %eax, %rax\n")); };
        or (imm == 4 && src2 != 1) { emit_str(cg, lit_ptr("    movl %eax, %eax\n")); };
        store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== v3.0：调用点契约守卫 =====
    //   cond_v(src1) != 0 → 放行；否则 stderr 打消息 → ls_exit(1)
    //   ⚠️ 这里不能用 rdi/rsi 直接拼缓冲区（会被调度器/闭包写回踩掉），
    //   改走 add_string 生成的 .Lstr_N 常量，和普通字符串同段输出。
    or (op == IR_CONTRACT_CHECK) {
        // 谓词求值一次
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    test %rax, %rax\n"));
        emit_str(cg, lit_ptr("    jne .Lccok_"));
        ls_print_int_fd(cg.out_fd, inst_idx);
        emit_str(cg, lit_ptr("\n"));

        // 消息常量："contract violation: <cond_text>\n"
        //   label_ptr/label_len 存的是谓词原文（三种契约统一）
        ls_mem *mb_m = ls_alloc(lbl_len + 64);
        ls_bit64 mb = mb_m;
        ls_memcpy(mb, lit_ptr("contract violation: "), 20);
        ls_bit64 ml = 20;
        or (lbl_len > 0) {
            ls_memcpy(mb + ml, lbl_ptr, lbl_len);
            ml = ml + lbl_len;
        };
        ls_memcpy(mb + ml, lit_ptr("\n"), 1);
        ml = ml + 1;
        ls_bit64 mid = add_string(cg, mb, ml);

        emit_str(cg, lit_ptr("    lea .Lstr_"));
        ls_print_int_fd(cg.out_fd, mid);
        emit_str(cg, lit_ptr("(%rip), %rsi\n"));      // buf = rsi
        emit_str(cg, lit_ptr("    mov $2, %rdi\n"));   // fd = rdi (stderr)
        emit_str(cg, lit_ptr("    mov $"));
        ls_print_int_fd(cg.out_fd, ml);
        emit_str(cg, lit_ptr(", %rdx\n"));
        emit_str(cg, lit_ptr("    call _ls_print_str_fd\n"));
        // imm >= 0：守卫失败 → 返回该 vreg（返回契约：return 0）
        // imm <  0：守卫失败 → ls_exit(1)（调用点契约：直接终止）
        // ★ imm 是 ls_bit64（无符号），v < 0 恒假 → 用符号位掩码判
        ls_bit64 imm_neg = imm & 0x8000000000000000;
        or (imm_neg == 0) {
            load_vreg(cg, 0, imm);
            emit_str(cg, lit_ptr("    leave\n"));
            emit_str(cg, lit_ptr("    ret\n"));
        };
        or (imm_neg != 0) {
            emit_str(cg, lit_ptr("    mov $1, %rdi\n"));
            emit_str(cg, lit_ptr("    call _ls_exit\n"));
        };

        emit_str(cg, lit_ptr(".Lccok_"));
        ls_print_int_fd(cg.out_fd, inst_idx);
        emit_str(cg, lit_ptr(":\n"));
        return 0;
    };
    // ===== v3.0：协议打印（--protocol-print）=====
    //   运行时输出：[proto] <被调函数名>#<序号> = <传参值>\n
    //   走 add_string 取静态前缀，值用 _ls_print_int_fd 直接打
    or (op == IR_PROTOCOL_PRINT) {
        // 前缀："[proto] " + 函数名 + "#" + 序号 + " = "
        ls_mem *pb_m = ls_alloc(lbl_len + 64);
        ls_bit64 pb = pb_m;
        ls_memcpy(pb, lit_ptr("[proto] "), 8);
        ls_bit64 pl = 8;
        or (lbl_len > 0) {
            ls_memcpy(pb + pl, lbl_ptr, lbl_len);
            pl = pl + lbl_len;
        };
        ls_memcpy(pb + pl, lit_ptr("#"), 1);
        pl = pl + 1;
        // 序号（十进制，小整数直接一位位生成）
        pl = pl + emit_dec_digits(pb + pl, imm);
        ls_memcpy(pb + pl, lit_ptr(" = "), 3);
        pl = pl + 3;
        ls_bit64 pid = add_string(cg, pb, pl);

        emit_str(cg, lit_ptr("    lea .Lstr_"));
        ls_print_int_fd(cg.out_fd, pid);
        emit_str(cg, lit_ptr("(%rip), %rsi\n"));
        emit_str(cg, lit_ptr("    mov $2, %rdi\n"));
        emit_str(cg, lit_ptr("    mov $"));
        ls_print_int_fd(cg.out_fd, pl);
        emit_str(cg, lit_ptr(", %rdx\n"));
        emit_str(cg, lit_ptr("    call _ls_print_str_fd\n"));

        // 传参值（idx 用 imm 区分，打印为 #N 已含在值前）
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    mov %rax, %rsi\n"));
        emit_str(cg, lit_ptr("    mov $2, %rdi\n"));
        emit_str(cg, lit_ptr("    call _ls_print_int_fd\n"));

        // 换行
        ls_bit64 nid = add_string(cg, lit_ptr("\n"), 1);
        emit_str(cg, lit_ptr("    lea .Lstr_"));
        ls_print_int_fd(cg.out_fd, nid);
        emit_str(cg, lit_ptr("(%rip), %rsi\n"));
        emit_str(cg, lit_ptr("    mov $2, %rdi\n"));
        emit_str(cg, lit_ptr("    mov $1, %rdx\n"));
        emit_str(cg, lit_ptr("    call _ls_print_str_fd\n"));
        return 0;
    };
    or (op == IR_LOAD) {
        load_vreg(cg, 0, src1);   // RAX = addr
        emit_str(cg, lit_ptr("    mov (%rax), %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_STORE) {
        load_vreg(cg, 0, dst);    // RAX = addr
        load_vreg(cg, 1, src1);   // RCX = val
        emit_str(cg, lit_ptr("    mov %rcx, (%rax)\n"));
        return 0;
    };
    or (op == IR_ADD) {
        load_vreg(cg, 0, src1);   // RAX
        or (src2 != BUILD_ERR) {
            load_vreg(cg, 1, src2);   // RCX
            emit_str(cg, lit_ptr("    add %rcx, %rax\n"));
        };
        or (src2 == BUILD_ERR) {
            emit_str(cg, lit_ptr("    add $"));
            ls_print_int_fd(cg.out_fd, imm);
            emit_str(cg, lit_ptr(", %rax\n"));
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_ADDR) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 off = rs[src1];
        ls_bit64 size = rz[src1];
        ls_bit64 base = off;
        emit_str(cg, lit_ptr("    lea "));
        ls_print_int_fd(cg.out_fd, base);
        emit_str(cg, lit_ptr("(%rbp), %rax"));
        emit_str(cg, lit_ptr("\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_SUB) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    sub %rcx, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    imul %rcx, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_RET) {
        or (src1 != BUILD_ERR) {
            load_vreg(cg, 0, src1);   // RAX
            // 浮点返回值：rax → xmm0
            ls_bit64 is_f = vreg_get_float(ib, cg.current_fn_idx, src1);
            or (is_f == 1) {
                emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
            };
        };
        emit_epilogue(cg);
        return 0;
    };

    // ===== S6.5b: DIV / MOD / NEG =====
    or (op == IR_DIV) {
        load_vreg(cg, 0, src1);   // RAX
        load_vreg(cg, 1, src2);   // RCX
        // S8.10：无符号 → xorl %edx（零扩展）+ div；否则 cqo + idiv
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    xorl %edx, %edx\n"));
            emit_str(cg, lit_ptr("    div %rcx\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    cqo\n"));
            emit_str(cg, lit_ptr("    idiv %rcx\n"));
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MOD) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    xorl %edx, %edx\n"));
            emit_str(cg, lit_ptr("    div %rcx\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    cqo\n"));
            emit_str(cg, lit_ptr("    idiv %rcx\n"));
        };
        store_vreg(cg, dst, 2);   // RDX
        return 0;
    };
    or (op == IR_NEG) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    neg %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: AND / OR / XOR / NOT / SHL / SHR =====
    or (op == IR_AND) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    and %rcx, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_OR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    or %rcx, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_XOR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    xor %rcx, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_NOT) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    not %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    shl %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    shr %cl, %rax\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    sar %cl, %rax\n"));
        };
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: 比较（CMP_EQ / CMP_NE / CMP_LT / CMP_GT / CMP_LE / CMP_GE）=====
    or (op == IR_CMP_EQ) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        emit_str(cg, lit_ptr("    sete %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        emit_str(cg, lit_ptr("    setne %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    setb %cl\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    setl %cl\n"));
        };
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    seta %cl\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    setg %cl\n"));
        };
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    setbe %cl\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    setle %cl\n"));
        };
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        emit_str(cg, lit_ptr("    cmp %rcx, %rax\n"));
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            emit_str(cg, lit_ptr("    setae %cl\n"));
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            emit_str(cg, lit_ptr("    setge %cl\n"));
        };
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== S6.5b: 函数 =====
    or (op == IR_PARAM) {
        ls_bit64 idx = imm;
        // 判断浮点参数：用 vreg_is_float（C 版靠 inst->label == "f"，自举版靠 vreg_is_float）
        ls_bit64 is_f_x2062 = vreg_get_float(ib, cg.current_fn_idx, src1);
        or (is_f_x2062 == 1) {
            // 浮点参数走 xmm0-xmm7
            or (idx < 8) {
                load_vreg(cg, 0, src1);   // RAX
                emit_str(cg, lit_ptr("    movq %rax, %xmm"));
                ls_print_int_fd(cg.out_fd, idx);
                emit_str(cg, lit_ptr("\n"));
            };
            return 0;
        };
        // 整数参数
        or (idx == 0) { load_vreg(cg, 7, src1); };   // rdi = 7
        or (idx == 1) { load_vreg(cg, 6, src1); };   // rsi = 6
        or (idx == 2) { load_vreg(cg, 2, src1); };   // rdx = 2
        or (idx == 3) { load_vreg(cg, 1, src1); };   // rcx = 1
        or (idx == 4) { load_vreg(cg, 8, src1); };   // r8 = 8
        or (idx == 5) { load_vreg(cg, 9, src1); };   // r9 = 9
        // 6+ 栈传参：第 7 个起用 push（与 C 版 codegen 一致）
        or (idx >= 6) {
            load_vreg(cg, 0, src1);   // RAX
            emit_str(cg, lit_ptr("    push %rax"));
            emit_str(cg, lit_ptr("\n"));
        };
        return 0;
    };
    or (op == IR_CALL) {
        emit_str(cg, lit_ptr("    call _"));
        or (lbl_ptr != 0) {
            ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        };
        emit_str(cg, lit_ptr("\n"));
        or (dst != BUILD_ERR) {
            // 浮点返回值：xmm0 → rax
            ls_bit64 is_f_x2096 = vreg_get_float(ib, cg.current_fn_idx, dst);
            or (is_f_x2096 == 1) {
                emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
            };
            store_vreg(cg, dst, 0);
        };
        return 0;
    };

    // ===== S6.8a: 浮点算术 / 比较 =====
    or (op == IR_MOV_F) {
        or (lbl_ptr != 0) {
            ls_bit64 bits = strtod_bits(lbl_ptr, lbl_len);
            emit_str(cg, lit_ptr("    movabs $"));            // 12（不是 13）
            ls_print_int_fd(cg.out_fd, bits);
            emit_str(cg, lit_ptr(", %rax\n"));
            store_vreg(cg, dst, 0);
        };
        or (lbl_ptr == 0 && src1 != BUILD_ERR) {
            load_vreg(cg, 0, src1);
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_ADD_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    addsd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SUB_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    subsd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    mulsd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_DIV_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    divsd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_F2I) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        emit_str(cg, lit_ptr("    cvttsd2si %xmm0, %rax\n"));   // 26（不是 25）
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_EQ_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));    // 25（不是 23）
        emit_str(cg, lit_ptr("    sete %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    setne %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    setb %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    seta %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    setbe %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE_F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    movq %rax, %xmm0\n"));
        load_vreg(cg, 0, src2);
        emit_str(cg, lit_ptr("    movq %rax, %xmm1\n"));
        emit_str(cg, lit_ptr("    ucomisd %xmm1, %xmm0\n"));
        emit_str(cg, lit_ptr("    setae %cl\n"));
        emit_str(cg, lit_ptr("    movzbq %cl, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_STR) {
        ls_bit64 str_id = add_string(cg, lbl_ptr, lbl_len);
        emit_str(cg, lit_ptr("    lea .Lstr_"));
        ls_print_int_fd(cg.out_fd, str_id);
        emit_str(cg, lit_ptr("(%rip), %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_I2F) {
        load_vreg(cg, 0, src1);
        emit_str(cg, lit_ptr("    cvtsi2sd %rax, %xmm0\n"));
        emit_str(cg, lit_ptr("    movq %xmm0, %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_GLOBAL) {
        emit_str(cg, lit_ptr("    lea _"));
        ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        emit_str(cg, lit_ptr("(%rip), %rax\n"));
        store_vreg(cg, dst, 0);
        return 0;
    };

    // S8.11：switch 分派区的指令由 emit_switch_block 整段消费，这里只吞掉
    or (op == IR_SWITCH) { return 0; };
    or (op == IR_CASE) { return 0; };
    or (op == IR_DEFAULT) { return 0; };
    or (op == IR_END_SWITCH) { return 0; };

    // 兜底
    emit_str(cg, lit_ptr("    # unknown op\n"));

    // S6.5b 补其他 33 个 op


    return 0;
}

// ============================================================
// S6.6: ls_codegen_func / ls_codegen_module
// ============================================================
// S8.11：switch 态（or 链分派）——与 C 版 emit_switch_block 逐项对齐
//
// 输入：SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
// 输出：稠密走跳转表（段内偏移表），稀疏走 cmp+je 直落
// ============================================================

// 十进制字符串（带可选负号）→ 整数。用于把 CASE 标签里的比较常量还原成数值。
ls_bit64 sw_str_to_int(ls_bit64 p, ls_bit64 len){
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
    };
    or (neg == 1) { v = 0 - v; };
    return v;
}

ls_bit64 emit_switch_block(Codegen *cg, IrBuilder *ib, ls_bit64 sw_idx){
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
            keys[n]   = sw_str_to_int(label_ptr_arr[cur], label_len_arr[cur]);
            labels[n] = imm_arr[cur];
            n = n + 1;
        };
        cur = next_arr[cur];
    };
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
    };
    ls_bit64 span = kmax - kmin;

    // 稠密：臂数 >= 4，跨度 <= 4096 且 <= 4*臂数
    ls_bit64 dense = 0;
    or (n >= 4 && span <= 4096 && span <= n * 4) { dense = 1; };

    load_vreg(cg, 0, sel);   // RAX = 被分派值

    or (dense == 1) {
        ls_bit64 jt_id = cg.label_counter;
        cg.label_counter = jt_id + 1;

        emit_str(cg, lit_ptr("    sub $"));
        ls_print_int_fd(cg.out_fd, kmin);
        emit_str(cg, lit_ptr(", %rax\n"));
        emit_str(cg, lit_ptr("    cmp $"));
        ls_print_int_fd(cg.out_fd, span);
        emit_str(cg, lit_ptr(", %rax\n"));
        emit_str(cg, lit_ptr("    ja .L_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, label_default);
        emit_str(cg, lit_ptr("\n"));
        emit_str(cg, lit_ptr("    lea .Ljt_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, jt_id);
        emit_str(cg, lit_ptr("(%rip), %rcx\n"));
        emit_str(cg, lit_ptr("    mov (%rcx,%rax,8), %rax\n"));
        emit_str(cg, lit_ptr("    add %rcx, %rax\n"));
        emit_str(cg, lit_ptr("    jmp *%rax\n"));

        // 跳转表：段内偏移（.quad 目标 - 表基址），macOS 才不会全零
        emit_str(cg, lit_ptr(".p2align 3\n"));
        emit_str(cg, lit_ptr(".Ljt_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, jt_id);
        emit_str(cg, lit_ptr(":\n"));

        ls_bit64 v = kmin;
        loop (; v <= kmax ; ; ;) {
            ls_bit64 target = label_default;
            ls_bit64 j = 0;
            loop (; j < n ; ; ;) {
                or (keys[j] == v) { target = labels[j]; j = n; };
                or (keys[j] != v) { j = j + 1; };
            };
            emit_str(cg, lit_ptr("    .quad .L_"));
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            emit_str(cg, lit_ptr("_"));
            ls_print_int_fd(cg.out_fd, target);
            emit_str(cg, lit_ptr(" - .Ljt_"));
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            emit_str(cg, lit_ptr("_"));
            ls_print_int_fd(cg.out_fd, jt_id);
            emit_str(cg, lit_ptr("\n"));
            v = v + 1;
        };
        return cur;
    };

    // 稀疏：cmp + je 直落
    i = 0;
    loop (; i < n ; ; ;) {
        emit_str(cg, lit_ptr("    cmp $"));
        ls_print_int_fd(cg.out_fd, keys[i]);
        emit_str(cg, lit_ptr(", %rax\n"));
        emit_str(cg, lit_ptr("    je .L_"));
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        emit_str(cg, lit_ptr("_"));
        ls_print_int_fd(cg.out_fd, labels[i]);
        emit_str(cg, lit_ptr("\n"));
        i = i + 1;
    };
    emit_str(cg, lit_ptr("    jmp .L_"));
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    emit_str(cg, lit_ptr("_"));
    ls_print_int_fd(cg.out_fd, label_default);
    emit_str(cg, lit_ptr("\n"));

    return cur;
}

ls_bit64 ls_codegen_func(Codegen *cg, IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnh[] = fs.head;

    cg.current_func_ptr = fnp[fid];
    cg.current_func_len = fnl[fid];
    cg.current_fn_idx = fid;

    emit_comment(cg, fnp[fid], fnl[fid]);
    emit_prologue(cg, ib, fid);

    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;
    ls_bit64 *iop[] = is.op;
    ls_bit64 cur = fnh[fid];
    // 死代码跳过（对齐 C 版 inst_is_unreachable）：
    // JUMP / RET 之后的非 LABEL 指令不发射；LABEL 必须照常发射并清除该状态
    ls_bit64 prev_op = 0 - 1;
    loop (; cur != 0 ; ; ;) {
        // S8.11：SWITCH 块整段消费，跳到 END_SWITCH 之后
        or (iop[cur] == IR_SWITCH) {
            cur = emit_switch_block(cg, ib, cur);
            prev_op = (ls_bit64)IR_END_SWITCH;
        };
        or (iop[cur] != IR_SWITCH) {
            ls_bit64 skip = 0;
            or (iop[cur] != IR_LABEL) {
                or (prev_op == IR_JUMP) { skip = 1; };
                or (prev_op == IR_RET)  { skip = 1; };
            };
            or (skip == 0) {
                emit_inst(cg, ib, cur);
                or (iop[cur] == IR_LABEL) { prev_op = 0 - 1; };
                or (iop[cur] != IR_LABEL) { prev_op = iop[cur]; };
            };
            cur = next_arr[cur];
        };
    };

    // 兜底：函数体最后一条不是 RET 时补一个默认 return 0（对齐 C 版）
    ls_bit64 tail_op = 0 - 1;
    ls_bit64 *ftl[] = fs.tail;
    or (ftl[fid] != 0) {
        ls_bit64 *iop_x2485[] = is.op;
        tail_op = iop_x2485[ftl[fid]];
    };
    or (tail_op != IR_RET) {
        emit_str(cg, lit_ptr("    movq $0, %rax\n"));
        emit_str(cg, lit_ptr("    leave\n"));
        emit_str(cg, lit_ptr("    ret\n"));
    };

    return 0;
}

ls_bit64 ls_codegen_module(Codegen *cg, IrBuilder *ib, ls_bit64 mid){
    emit_str(cg, lit_ptr("    .text\n"));
    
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
        ls_codegen_func(cg, ib, fid);
        i = i + 1;
    };

    // 字符串常量
    or (cg.n_strings > 0) {
        emit_str(cg, lit_ptr("\n    .section __TEXT,__cstring,cstring_literals\n"));
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            emit_str(cg, lit_ptr(".Lstr_"));
            ls_print_int_fd(cg.out_fd, si);
            emit_str(cg, lit_ptr(":\n"));
            emit_str(cg, lit_ptr("    .asciz \""));
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { ls_print_str_fd(cg.out_fd, lit_ptr("\\\""), 2); };
                or (c == 92)  { emit_str(cg, lit_ptr("\\\\")); };
                or (c == 10)  { emit_str(cg, lit_ptr("\\n")); };   // 转义成字面 \n
                or (c == 9)   { emit_str(cg, lit_ptr("\\t")); };
                or (c == 13)  { emit_str(cg, lit_ptr("\\r")); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
            si = si + 1;
        };
    };

    // .proof 段（契约证明 v2）
    ls_bit64 has_proof = 0;
    ls_bit64 fi2 = 0;
    loop (; fi2 < cnt ; ; ;) {
        ls_bit64 fid2 = start + fi2;
        ls_bit64 *fnc[] = fs.n_contracts;
        or (fnc[fid2] > 0) { has_proof = 1; };
        fi2 = fi2 + 1;
    };
    or (has_proof == 1) {
        emit_str(cg, lit_ptr("\n    .section __TEXT,__proof\n"));
        ls_print_str_fd(cg.out_fd, lit_ptr("    .ascii \"LSPROOF1\"\n"), 22);
        emit_str(cg, lit_ptr("    .long 1\n"));
        // 总契约数
        ls_bit64 total = 0;
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_x2564 = start + fi2;
            ls_bit64 *fnc2[] = fs.n_contracts;
            total = total + fnc2[fid2_x2564];
            fi2 = fi2 + 1;
        };
        emit_str(cg, lit_ptr("    .long "));
        ls_print_int_fd(cg.out_fd, total);
        emit_str(cg, lit_ptr("\n"));
        // 每个契约
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_x2575 = start + fi2;
            // 契约数
            ls_bit64 *fnc3[] = fs.n_contracts;
            ls_bit64 nc = fnc3[fid2_x2575];
            // 契约块
            ls_bit64 *fncs[] = fs.contracts_start;
            ls_bit64 cbase = fncs[fid2_x2575];
            // 函数名
            ls_bit64 fname_ptr = fnp[fid2_x2575];
            ls_bit64 fname_len = fnl[fid2_x2575];
            // 函数签名哈希
            ls_bit64 *fnsh[] = fs.func_sig_hash;
            ls_bit64 fsh = fnsh[fid2_x2575];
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
                emit_str(cg, lit_ptr("    .short "));
                ls_print_int_fd(cg.out_fd, fname_len);
                emit_str(cg, lit_ptr("\n"));
                emit_str(cg, lit_ptr("    .ascii \""));
                ls_bit64 fni = 0;
                loop (; fni < fname_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                    fni = fni + 1;
                };
                ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
                // func_sig_hash
                emit_str(cg, lit_ptr("    .quad "));
                ls_nprint_uint_to(cg.out_fd, fsh);
                emit_str(cg, lit_ptr("\n"));
                // contract_hash
                emit_str(cg, lit_ptr("    .quad "));
                ls_nprint_uint_to(cg.out_fd, ccontract_hash);
                emit_str(cg, lit_ptr("\n"));
                // type
                emit_str(cg, lit_ptr("    .byte "));
                or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };  // guard 5
                or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };  // ensure 6
                or (ctype == 2) { ls_print_int_fd(cg.out_fd, 5); };  // proto 5
                emit_str(cg, lit_ptr("\n"));
                emit_str(cg, lit_ptr("    .ascii \""));
                or (ctype == 0) { emit_str(cg, lit_ptr("guard")); };
                or (ctype == 1) { emit_str(cg, lit_ptr("ensure")); };
                or (ctype == 2) { emit_str(cg, lit_ptr("proto")); };
                ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
                // cond_text
                emit_str(cg, lit_ptr("    .short "));
                ls_print_int_fd(cg.out_fd, ccond_len);
                emit_str(cg, lit_ptr("\n"));
                emit_str(cg, lit_ptr("    .ascii \""));
                ls_bit64 cti = 0;
                loop (; cti < ccond_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                    cti = cti + 1;
                };
                ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
                // cond_hash
                emit_str(cg, lit_ptr("    .quad "));
                ls_nprint_uint_to(cg.out_fd, ccond_hash);
                emit_str(cg, lit_ptr("\n"));
                // msg
                emit_str(cg, lit_ptr("    .short "));
                ls_print_int_fd(cg.out_fd, cmsg_len);
                emit_str(cg, lit_ptr("\n"));
                emit_str(cg, lit_ptr("    .ascii \""));
                // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                or (cmsg_ptr != 0) {
                    ls_bit64 mi = 0;
                    loop (; mi < cmsg_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                        mi = mi + 1;
                    };
                };
                ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
                ci = ci + 1;
            };
            fi2 = fi2 + 1;
        };
        ls_print_str_fd(cg.out_fd, lit_ptr("    .ascii \"LSPROOFE\"\n"), 22);
    };

    return 0;
}

// ============================================================
// S6.8: ls_codegen_all —— 遍历所有 module（照 C 版 ls_codegen_module）
// 和 ls_codegen_module 的区别：
//   - ls_codegen_module：只处理 mid 一个 module（--emit-asm 单文件时用）
//   - ls_codegen_all：处理 ib 所有 module（--emit-asm 多文件时用）
// 语义和 C 版 ls_codegen_module(cg, funcs, n_funcs) 完全对齐
// ============================================================
ls_bit64 ls_codegen_all(Codegen *cg, IrBuilder *ib){
    emit_str(cg, lit_ptr("    .text\n"));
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
            ls_codegen_func(cg, ib, start + i);
            i = i + 1;
        };
        m = m + 1;
    };

    // 2. 字符串常量表（和 ls_codegen_module 一样，但需要收集所有 func 的 str）
    // 注意：字符串常量在 cg.str_* 里，跨函数共享（ls_codegen_func 里 add_string）
    or (cg.n_strings > 0) {
        emit_str(cg, lit_ptr("\n    .section __TEXT,__cstring,cstring_literals\n"));
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            emit_str(cg, lit_ptr(".Lstr_"));
            ls_print_int_fd(cg.out_fd, si);
            emit_str(cg, lit_ptr(":\n"));
            emit_str(cg, lit_ptr("    .asciz \""));
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { ls_print_str_fd(cg.out_fd, lit_ptr("\\\""), 2); };
                or (c == 92)  { emit_str(cg, lit_ptr("\\\\")); };
                or (c == 10)  { emit_str(cg, lit_ptr("\\n")); };   // 转义成字面 \n
                or (c == 9)   { emit_str(cg, lit_ptr("\\t")); };
                or (c == 13)  { emit_str(cg, lit_ptr("\\r")); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);
            si = si + 1;
        };
    };

    // 2.5 模块级变量（.data）—— 照 C 版 ls_codegen_globals
    ls_bit64 gm = 0;
    loop (; gm < nm ; ; ;) {
        ls_codegen_globals_module(cg, ib, gm);
        gm = gm + 1;
    };

    // 3. .proof 段（遍历所有 module 的所有 func）
    ls_bit64 has_proof = 0;
    m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start_x2740 = mfs[m];
        ls_bit64 cnt_x2741 = mfc[m];
        ls_bit64 fi = 0;
        loop (; fi < cnt_x2741 ; ; ;) {
            ls_bit64 fid2 = start_x2740 + fi;
            ls_bit64 *fnc[] = fs.n_contracts;
            or (fnc[fid2] > 0) { has_proof = 1; };
            fi = fi + 1;
        };
        m = m + 1;
    };

    or (has_proof == 1) {
        emit_str(cg, lit_ptr("\n    .section __TEXT,__proof\n"));
        ls_print_str_fd(cg.out_fd, lit_ptr("    .ascii \"LSPROOF1\"\n"), 22);
        emit_str(cg, lit_ptr("    .long 1\n"));

        // 总契约数
        ls_bit64 total = 0;
        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_x2761 = mfs[m];
            ls_bit64 cnt_x2762 = mfc[m];
            ls_bit64 fi_x2763 = 0;
            loop (; fi_x2763 < cnt_x2762 ; ; ;) {
                ls_bit64 fid2_x2765 = start_x2761 + fi_x2763;
                ls_bit64 *fnc2[] = fs.n_contracts;
                total = total + fnc2[fid2_x2765];
                fi_x2763 = fi_x2763 + 1;
            };
            m = m + 1;
        };
        emit_str(cg, lit_ptr("    .long "));
        ls_print_int_fd(cg.out_fd, total);
        emit_str(cg, lit_ptr("\n"));

        // 每个 func 的每个契约
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 *fnsh[] = fs.func_sig_hash;
        ls_bit64 *fncs[] = fs.contracts_start;

        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_x2784 = mfs[m];
            ls_bit64 cnt_x2785 = mfc[m];
            ls_bit64 fi2 = 0;
            loop (; fi2 < cnt_x2785 ; ; ;) {
                ls_bit64 fid2_x2788 = start_x2784 + fi2;
                ls_bit64 *fnc3[] = fs.n_contracts;
                ls_bit64 nc = fnc3[fid2_x2788];
                ls_bit64 cbase = fncs[fid2_x2788];
                ls_bit64 fname_ptr = fnp[fid2_x2788];
                ls_bit64 fname_len = fnl[fid2_x2788];
                ls_bit64 fsh = fnsh[fid2_x2788];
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

                    emit_str(cg, lit_ptr("    .short "));
                    ls_print_int_fd(cg.out_fd, fname_len);
                    emit_str(cg, lit_ptr("\n"));
                    emit_str(cg, lit_ptr("    .ascii \""));
                    ls_bit64 fni = 0;
                    loop (; fni < fname_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                        fni = fni + 1;
                    };
                    ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);

                    emit_str(cg, lit_ptr("    .quad "));
                    ls_nprint_uint_to(cg.out_fd, cfsh);
                    emit_str(cg, lit_ptr("\n"));

                    emit_str(cg, lit_ptr("    .quad "));
                    ls_nprint_uint_to(cg.out_fd, ccontract_hash);
                    emit_str(cg, lit_ptr("\n"));

                    emit_str(cg, lit_ptr("    .byte "));
                    or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };
                    or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };
                    or (ctype == 2) { ls_print_int_fd(cg.out_fd, 5); };
                    emit_str(cg, lit_ptr("\n"));
                    emit_str(cg, lit_ptr("    .ascii \""));
                    or (ctype == 0) { emit_str(cg, lit_ptr("guard")); };
                    or (ctype == 1) { emit_str(cg, lit_ptr("ensure")); };
                    or (ctype == 2) { emit_str(cg, lit_ptr("proto")); };
                    ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);

                    emit_str(cg, lit_ptr("    .short "));
                    ls_print_int_fd(cg.out_fd, ccond_len);
                    emit_str(cg, lit_ptr("\n"));
                    emit_str(cg, lit_ptr("    .ascii \""));
                    ls_bit64 cti = 0;
                    loop (; cti < ccond_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                        cti = cti + 1;
                    };
                    ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);

                    emit_str(cg, lit_ptr("    .quad "));
                    ls_nprint_uint_to(cg.out_fd, ccond_hash);
                    emit_str(cg, lit_ptr("\n"));

                    emit_str(cg, lit_ptr("    .short "));
                    ls_print_int_fd(cg.out_fd, cmsg_len);
                    emit_str(cg, lit_ptr("\n"));
                    emit_str(cg, lit_ptr("    .ascii \""));
                    // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                    or (cmsg_ptr != 0) {
                        ls_bit64 mi = 0;
                        loop (; mi < cmsg_len ; ; ;) {
                            ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                            mi = mi + 1;
                        };
                    };
                    ls_print_str_fd(cg.out_fd, lit_ptr("\"\n"), 2);

                    ci = ci + 1;
                };
                fi2 = fi2 + 1;
            };
            m = m + 1;
        };
        ls_print_str_fd(cg.out_fd, lit_ptr("    .ascii \"LSPROOFE\"\n"), 22);
    };

    return 0;
}



// ============================================================
// Token SoA getter
// ============================================================
// 自举坑：`ls_bit64 *tk[] = p.tok_kind; return tk[i];` 在 h1 里会把
// 数组名当「值」用（tk 自增 0 次没问题，但下标记常量折叠会出错），
// 生成的机器码是 imul $0, i 再 add base → 永远读 tk[0]。
// 所以这里一律直接写 p.tok_xxx[i]，不要再经过数组局部变量。
// 指针算术取值：base + i*8 再解引用。
// 自举坑：连山 h1 的 `arr[i]` 生成代码会把 i 折叠成 0，
// 这里用指针自增循环（i 次 +8）绕开下标运算。
// S9.2: O(1) 指针寻址（原 O(i) 步进循环导致 tokenize/parse O(n^2)）
// 依据：/tmp/mt/t1、t2 在 L0/L1 均验证 base + i*8 的 imul 不被折叠
ls_bit64 tok_store_at(ls_bit64 *base, ls_bit64 i, ls_bit64 v){
    ls_bit64 bv = base;
    ls_bit64 cur = bv + i * 8;
    ls_bit64 *pp[] = cur;
    pp[0] = v;
    return 0;
}

ls_bit64 tok_load_at(ls_bit64 *base, ls_bit64 i){
    ls_bit64 bv = base;
    ls_bit64 cur = bv + i * 8;
    ls_bit64 *pp[] = cur;
    return pp[0];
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
    };
    ls_bit64 *pp[] = cur;
    return pp[0];
}

ls_bit64 get_tok_kind(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_kind[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_kind, i);
}
ls_bit64 get_tok_line(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_line[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_line, i);
}
ls_bit64 get_tok_col(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_col[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_col, i);
}
ls_bit64 get_tok_int(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_int[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_int, i);
}
ls_bit64 get_tok_str_ptr(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_str_ptr[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_str_ptr, i);
}
ls_bit64 get_tok_str_len(Parser *p, ls_bit64 i){
    // 自举坑：h1 的数组下标代码生成有缺陷（i 被折叠成 0），
    // 所以不能写 p.tok_str_len[i] / *tk[]=... 形式。
    // 统一走 tok_load_at 的指针算术实现。
    return tok_load_at(p.tok_str_len, i);
}


// ============================================================
// 字符判断（参数 c 是 ASCII 字符码，不是 TokenKind）
// ============================================================
ls_bit64 is_digit(ls_bit64 c){
    or (c >= 48 && c <= 57) { return 1; };   /* '0'-'9' */
    return 0;
}
ls_bit64 is_hex_digit(ls_bit64 c){
    or (c >= 48 && c <= 57) { return 1; };   /* '0'-'9' */
    or (c >= 97 && c <= 102) { return 1; };  /* 'a'-'f' */
    or (c >= 65 && c <= 70) { return 1; };   /* 'A'-'F' */
    return 0;
}
ls_bit64 is_alpha(ls_bit64 c){
    or (c >= 97 && c <= 122) { return 1; };  /* 'a'-'z' */
    or (c >= 65 && c <= 90)  { return 1; };  /* 'A'-'Z' */
    or (c == 95)             { return 1; };  /* '_' */
    return 0;
}
ls_bit64 is_alnum(ls_bit64 c){
    or (is_alpha(c)) { return 1; };
    or (is_digit(c)) { return 1; };
    return 0;
}
ls_bit64 is_space(ls_bit64 c){
    or (c == 32) { return 1; };   /* ' '  */
    or (c == 9)  { return 1; };   /* '\t' */
    or (c == 13) { return 1; };   /* '\r' */
    or (c == 10) { return 1; };   /* '\n' */
    return 0;
}





// ============================================================
// 关键字识别
// ============================================================
ls_bit64 match_kw(ls_bit64 src, ls_bit64 s, ls_bit64 kw, ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 a = ls_char_at(src, s + i);
        ls_bit64 b = ls_char_at(kw, i);
        or (a != b) { return 0; };
        i = i + 1;
    };
    return 1;
}

ls_bit64 str_eq(ls_bit64 sp, ls_bit64 len, ls_bit64 lit, ls_bit64 lit_len){
    or (len != lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < len ; ; ;) {
        ls_bit64 a = ls_char_at(sp, i);
        ls_bit64 b = ls_char_at(lit, i);
        or (a != b) { return 0; };
        i = i + 1;
    };
    return 1;
}



// ============================================================
// S3（从 sema.ls 整体移植）：Sema 生命周期 + 类型系统 + check_* 全家
//
// 为什么要搬进来：
//   main.ls 原来是 parser → IR → codegen 直通，没有语义检查阶段，
//   所以 .ls 版编译器不报契约违反、不报类型错误。
//   本次移植让 main.ls 具备完整的 sema 能力（方案 A）。
// ============================================================
// ============================================================
// S3.1: Sema 生命周期 + 错误收集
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
// v2.0 契约开关（2026-11-11）
//   语义检查 @yes/@no + 是否编进二进制 @yes_bin/@no_bin
//   g_contract_emit 是模块级镜像，供 IR 阶段查询（那层拿不到 Sema）
// ============================================================
ls_bit64 g_contract_emit = 1;
ls_bit64 g_contract_check = 1;

ls_bit64 sema_set_contract_flags(Sema *s, ls_bit64 check, ls_bit64 emit){
    or (s == 0) { return 0; };
    s.check_contract = check;
    s.emit_contract = emit;
    g_contract_check = check;
    or (check != 0 && emit != 0) { g_contract_emit = 1; };
    or (check == 0 || emit == 0) { g_contract_emit = 0; };
    return 0;
}

ls_bit64 sema_check_contract(Sema *s){
    or (s == 0) { return 0; };
    return s.check_contract;
}

ls_bit64 sema_emit_contract(Sema *s){
    // @no 时忽略 @yes_bin
    or (s == 0) { return 0; };
    or (s.check_contract == 0) { return 0; };
    return s.emit_contract;
}

ls_bit64 contract_emit_enabled(){
    return g_contract_emit;
}

// --protocol-print：协议打印开关（默认 0）
//   开：全无表达式的协议调用点会把「调用方@被调方(传参值...)」打印到 stderr
//   关：完全不打印（穿透照旧）
ls_bit64 g_protocol_print = 0;

ls_bit64 protocol_print_enabled(){
    return g_protocol_print;
}

ls_bit64 ir_set_protocol_print(ls_bit64 on){
    or (on != 0) { g_protocol_print = 1; };
    or (on == 0) { g_protocol_print = 0; };
    return 0;
}

ls_bit64 contract_check_enabled(){
    return g_contract_check;
}

// 严格契约模式（--strict-contract），默认 0
//   1 = 强制「必须写」类规则：
//       A/B 已作废（v3.1：@EnterMust / @OutputEnsures 声明方式整体删除）
//   默认关的原因：存量 351 个 open 函数未补契约，一开全工程编不过。
ls_bit64 g_contract_strict = 0;

ls_bit64 sema_set_contract_strict(Sema *s, ls_bit64 strict){
    or (s == 0) { return 0; };
    or (strict != 0) { g_contract_strict = 1; };
    or (strict == 0) { g_contract_strict = 0; };
    return 0;
}

ls_bit64 contract_strict_enabled(){
    return g_contract_strict;
}

// ============================================================
// S3.2: 类型构造 / 判断
// ============================================================
TypeStr *make_type_str(ls_bit64 ptr, ls_bit64 len,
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

TypeStr *type_from_ast(Parser *p, SymTab *st, ls_bit64 type_node){
    or (type_node == 0) {
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    or (get_ast_kind(p, type_node) != AST_TYPE) {
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    ls_bit64 name_ptr = get_ast_name_ptr(p, type_node);
    ls_bit64 name_len = get_ast_name_len(p, type_node);

    /* ← 新增：归一化（保留类型 → 基础类型） */
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit128"), 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit128_symbol"), 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit256"), 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit256_symbol"), 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit512"), 9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit512_symbol"), 16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit64_bit64"), 14) == 1) {
        name_ptr = "ls_bit1_bit11_bit52"; name_len = 19;
    };
    
    ls_bit64 flags = get_ast_flags(p, type_node);
    ls_bit64 depth = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;    /* bit 0-3 = ptr_depth */

    
    // 如果 name 是 typedef，穿透到 base_type
    ls_bit64 tsym0 = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym0 < st.n_syms) {
        ls_bit64 tk0[] = st.sym_kind;
        or (tk0[tsym0] == SYM_TYPE) {
            ls_bit64 sn0[] = st.sym_node;
            ls_bit64 node0 = sn0[tsym0];
            or (node0 != 0 && get_ast_kind(p, node0) == AST_TYPEDEF_DECL) {
                ls_bit64 base_type = get_ast_child1(p, node0);
                TypeStr *base_ts = type_from_ast(p, st, base_type);
                or (base_ts != 0) {
                    return make_type_str(base_ts.ptr, base_ts.len,
                                         base_ts.depth + depth,
                                         base_ts.is_float, base_ts.is_struct);
                };
            };
        };
    };

    ls_bit64 is_float = 0;
    or (str_eq(name_ptr, name_len, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1 ||
        str_eq(name_ptr, name_len, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1 ||
        str_eq(name_ptr, name_len, lit_ptr("ls_bit64_bit64"), 14) == 1) {
        is_float = 1;
    };

    ls_bit64 is_struct = 0;
    ls_bit64 tsym = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym < st.n_syms) {
        ls_bit64 tk[] = st.sym_kind;
        or (tk[tsym] == SYM_TYPE) {
            ls_bit64 sn2[] = st.sym_node;
            ls_bit64 node2 = sn2[tsym];
            or (node2 != 0 && get_ast_kind(p, node2) == AST_STRUCT_DECL) {
                is_struct = 1;
            };
        };
    };



    return make_type_str(name_ptr, name_len, depth, is_float, is_struct);
}

ls_bit64 type_eq(TypeStr *a, TypeStr *b){
    or (a == 0) { return 0; };
    or (b == 0) { return 0; };
    or (a.depth != b.depth) { return 0; };
    or (a.len != b.len) { return 0; };
    or (str_eq(a.ptr, a.len, b.ptr, b.len) != 1) { return 0; };
    return 1;
}

ls_bit64 type_compat_strict(TypeStr *a, TypeStr *b);
ls_bit64 type_compat(TypeStr *a, TypeStr *b){
    or (a == 0) { return 1; };
    or (b == 0) { return 1; };
    or (type_eq(a, b) == 1) { return 1; };

    /* ★ 与 C 版对齐：INT_LIT 和任何类型都兼容（C: if (a||b is ls_int_lit) return TRUE） */
    ls_bit64 a_intlit = str_eq(a.ptr, a.len, lit_ptr("ls_int_lit"), 10);
    ls_bit64 b_intlit = str_eq(b.ptr, b.len, lit_ptr("ls_int_lit"), 10);
    or (a_intlit == 1 || b_intlit == 1) { return 1; };

    ls_bit64 a_mem = (str_eq(a.ptr, a.len, lit_ptr("ls_mem"), 6) == 1 && a.depth > 0);
    ls_bit64 b_mem = (str_eq(b.ptr, b.len, lit_ptr("ls_mem"), 6) == 1 && b.depth > 0);
    or (a_mem == 1 && b.depth > 0) { return 1; };
    or (b_mem == 1 && a.depth > 0) { return 1; };
    or (a_mem == 1 && b_mem == 1) { return 1; };

    // 指针 vs 非指针：非指针是 ls_bit* 兼容（C 版 types_compatible 同款）
    or (a.depth > 0 && b.depth == 0) {
        or (b.len >= 6 && str_prefix(b.ptr, b.len, lit_ptr("ls_bit"), 6) == 1) { return 1; };
    };
    or (b.depth > 0 && a.depth == 0) {
        or (a.len >= 6 && str_prefix(a.ptr, a.len, lit_ptr("ls_bit"), 6) == 1) { return 1; };
    };

    or (a.depth > 0 && b.depth > 0) { return 1; };

    /* 整型之间兼容（含 ls_bool —— 变量初始化/赋值时 bool 与整数互通，
     * 与 C 版一致：C 侧根本不对 init/assign 做类型检查）。
     * ⚠️ ls_bool 不许当函数实参传给 ls_bit* 形参 —— 那条在 check_call_t
     *    里用 type_compat_strict 单独把关，不走这里。 */
    ls_bit64 a_int = (a.len >= 6 && str_prefix(a.ptr, a.len, lit_ptr("ls_bit"), 6) == 1 &&
                      a.depth == 0 && a.is_float == 0);
    ls_bit64 b_int = (b.len >= 6 && str_prefix(b.ptr, b.len, lit_ptr("ls_bit"), 6) == 1 &&
                      b.depth == 0 && b.is_float == 0);
    or (a_int == 1 && b_int == 1) { return 1; };

    or (a.is_float == 1 && b.is_float == 1) { return 1; };

    // 浮点和整数兼容（C 版 F2I 允许）
    or (a.is_float == 1 && b.depth == 0 && b.len >= 6 && str_prefix(b.ptr, b.len, lit_ptr("ls_bit"), 6) == 1) { return 1; };
    or (b.is_float == 1 && a.depth == 0 && a.len >= 6 && str_prefix(a.ptr, a.len, lit_ptr("ls_bit"), 6) == 1) { return 1; };

    return 0;
}


ls_bit64 type_bits(TypeStr *t){
    or (t == 0) { return 64; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_int_lit"), 10) == 1) { return 64; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit8"), 7) == 1) { return 8; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit8_symbol"), 14) == 1) { return 8; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit16"), 8) == 1) { return 16; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit16_symbol"), 15) == 1) { return 16; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit32"), 8) == 1) { return 32; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit32_symbol"), 15) == 1) { return 32; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit64"), 8) == 1) { return 64; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit64_symbol"), 15) == 1) { return 64; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1) { return 32; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1) { return 64; };
    or (str_eq(t.ptr, t.len, lit_ptr("ls_bit64_bit64"), 14) == 1) { return 64; };
    return 64;
}

ls_bit64 sema_ensure_err_cap(Sema *s){
    or (s.n_errors < s.cap_errors) { return 0; };
    ls_bit64 new_cap = s.cap_errors * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = s.cap_errors * 8;
    ls_bit64 new_bytes = new_cap * 8;
    s.err_line    = grow_arr(s.err_line,    old_bytes, new_bytes);
    s.err_col     = grow_arr(s.err_col,     old_bytes, new_bytes);
    s.err_msg_ptr = grow_arr(s.err_msg_ptr, old_bytes, new_bytes);
    s.err_msg_len = grow_arr(s.err_msg_len, old_bytes, new_bytes);
    s.err_hint_ptr = grow_arr(s.err_hint_ptr, old_bytes, new_bytes);
    s.err_hint_len = grow_arr(s.err_hint_len, old_bytes, new_bytes);
    s.cap_errors = new_cap;
    return 0;
}

ls_bit64 sema_add_error(Sema *s, ls_bit64 line, ls_bit64 col,
                        ls_bit64 msg_ptr, ls_bit64 msg_len){
    return sema_add_error_ex(s, line, col, msg_ptr, msg_len, 0, 0);
}

/* v2.0：带「正确写法示例」的报错（hint_ptr == 0 表示无） */
ls_bit64 sema_add_error_ex(Sema *s, ls_bit64 line, ls_bit64 col,
                           ls_bit64 msg_ptr, ls_bit64 msg_len,
                           ls_bit64 hint_ptr, ls_bit64 hint_len){
    sema_ensure_err_cap(s);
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

// 拼错误消息：prefix + name + suffix，返回 msg_ptr，msg_len 通过参数返回
// S3.1 只用于 "check_ident 未定义 'x'"（前缀 + 名字 + 后缀）
ErrMsg *make_err_msg(Parser *p,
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
// S1: SymTab 操作
// KIND 编号用 enum SymbolKind（SYM_NONE / SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST）
// ============================================================





// 插入符号。返回插入的 sym 索引。
// kind 是 SymbolKind：SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST

// 查全局 scope（scope 0）。返回 sym 索引；未找到返回 st.n_syms。

// S3.1: 从内层到外层查符号。返回 sym 索引；未找到返回 st.n_syms。

// KIND 名（对齐 C 版 ls_symbol_kind_name）
ls_bit64 kind_name(ls_bit64 kind){
    or (kind == SYM_NONE)  { return "NONE"; };
    or (kind == SYM_VAR)   { return "VAR"; };
    or (kind == SYM_PARAM) { return "PARAM"; };
    or (kind == SYM_FUNC)  { return "FUNC"; };
    or (kind == SYM_TYPE)  { return "TYPE"; };
    or (kind == SYM_CONST) { return "CONST"; };
    return "UNKNOWN";
}

ls_bit64 kind_name_len(ls_bit64 kind){
    or (kind == SYM_NONE)  { return 4; };   // NONE
    or (kind == SYM_VAR)   { return 3; };   // VAR
    or (kind == SYM_PARAM) { return 5; };   // PARAM
    or (kind == SYM_FUNC)  { return 4; };   // FUNC
    or (kind == SYM_TYPE)  { return 4; };   // TYPE
    or (kind == SYM_CONST) { return 5; };   // CONST
    return 7;   // UNKNOWN
}

// ============================================================
// S1: check_module —— 遍历顶层 decl，插符号
// ============================================================

ls_bit64 check_struct_decl(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64 name_len = get_ast_name_len(p, d);
    symtab_insert(st, (ls_bit64)SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);
    return 0;
}

ls_bit64 check_enum_decl(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64 name_len = get_ast_name_len(p, d);
    symtab_insert(st, (ls_bit64)SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);

    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 v = ast_child(p, d, i);
        ls_bit64 vname_ptr = get_ast_name_ptr(p, v);
        ls_bit64 vname_len = get_ast_name_len(p, v);
        ls_bit64 vval = get_ast_int(p, v);
        symtab_insert(st, (ls_bit64)SYM_CONST, vname_ptr, vname_len, d, 0, vval, 1);
        i = i + 1;
    };
    return 0;
}

ls_bit64 check_typedef_decl(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 alias_ptr = get_ast_name_ptr(p, d);
    ls_bit64 alias_len = get_ast_name_len(p, d);
    ls_bit64 base = get_ast_child1(p, d);
    symtab_insert(st, (ls_bit64)SYM_TYPE, alias_ptr, alias_len, d, base, 0, 0);
    return 0;
}

ls_bit64 check_func_decl_s1(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64 name_len = get_ast_name_len(p, d);

    ls_bit64 existing = symtab_lookup_global(st, name_ptr, name_len);
    or (existing < st.n_syms) {
        ls_bit64 sk[] = st.sym_kind;
        or (sk[existing] == SYM_FUNC) {
            return 0;
        };
    };

    symtab_insert(st, (ls_bit64)SYM_FUNC, name_ptr, name_len, d, 0, 0, 0);
    return 0;
}

// body_has_return：递归扫描函数体，是否存在 AST_RETURN。
// 用于「ls_void 函数不能 return / 非 ls_void 函数必须 return」的整体校验。
ls_bit64 ast_child(Parser *p, ls_bit64 id, ls_bit64 i);
ls_bit64 ast_child_count(Parser *p, ls_bit64 id);
ls_bit64 get_ast_child1(Parser *p, ls_bit64 id);
ls_bit64 get_ast_child2(Parser *p, ls_bit64 id);
ls_bit64 get_ast_child3(Parser *p, ls_bit64 id);
ls_bit64 body_has_return(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, node);
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, node);
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; ; ;) {
            or (hit == 0 && body_has_return(p, ast_child(p, node, i)) == 1) { hit = 1; };
            i = i + 1;
        };
        or (hit == 1) { return 1; };
        return 0;
    };
    or (kind == AST_IF) {
        or (body_has_return(p, get_ast_child1(p, node)) == 1) { return 1; };
        or (body_has_return(p, get_ast_child2(p, node)) == 1) { return 1; };
        or (body_has_return(p, get_ast_child3(p, node)) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_FOR) {
        ls_bit64 n_x3478 = ast_child_count(p, node);
        ls_bit64 i_x3479 = 0;
        ls_bit64 hit_x3480 = 0;
        loop (; i_x3479 < n_x3478 ; ; ;) {
            or (hit_x3480 == 0 && body_has_return(p, ast_child(p, node, i_x3479)) == 1) { hit_x3480 = 1; };
            i_x3479 = i_x3479 + 1;
        };
        or (hit_x3480 == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n_x3489 = ast_child_count(p, node);
        ls_bit64 i_x3490 = 0;
        ls_bit64 hit_x3491 = 0;
        loop (; i_x3490 < n_x3489 ; ; ;) {
            or (hit_x3491 == 0 && body_has_return(p, ast_child(p, node, i_x3490)) == 1) { hit_x3491 = 1; };
            i_x3490 = i_x3490 + 1;
        };
        or (hit_x3491 == 1) { return 1; };
        return 0;
    };
    // OR_BRANCH：child1 = cond，child2 = body。C 侧只扫 body，这里同样只看 body。
    or (kind == AST_OR_BRANCH) {
        return body_has_return(p, get_ast_child2(p, node));
    };
    return 0;
}

// ============================================================
// v3.1 strict-contract 规则 A/B（对齐 C 侧 sema.c / 生产侧 main.ls）
//   规则 A：open + 有参数 → 必须有 函数契约 @f(...) OR 返回契约 return @(P);  (code 51)
//   规则 B：open + 非 ls_void → 必须有 返回契约 return @(P);                 (code 52)
//   ⚠️ 默认关（g_contract_strict = 0），存量 76 个 open 函数未补契约。
//      三侧统一默认 0（爸爸 2026-11-15 10:19 定），仅 --strict-contract 开启。
//   ⚠️ 与 C 侧的差别：连山有 ast_child / ast_child_count 通用访问器，
//      直接遍历 children 即可，不需要按 kind 手写 switch。
//   ★★ 血泪坑：递归函数里**不要传指针参数**。传 `ls_bit64 *out` 递归下去
//      指针会失效（2026-11-15 实测 SIGSEGV 在 config_scan_in_body+65）。
//      → 改成「返回位标志」：bit0 = 有函数契约，bit1 = 有返回契约。
// ============================================================
ls_bit64 contract_scan_in_body(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, node);
    ls_bit64 hit = 0;
    or (k == AST_CALL_CONTRACT)   { hit = hit | 1; };
    or (k == AST_RETURN_CONTRACT) { hit = hit | 2; };
    // 通用 children 数组
    ls_bit64 n = ast_child_count(p, node);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        hit = hit | contract_scan_in_body(p, ast_child(p, node, i));
        i = i + 1;
    };
    // 三个槽位（child1/2/3 与 children 数组不重叠，需都走）
    hit = hit | contract_scan_in_body(p, get_ast_child1(p, node));
    hit = hit | contract_scan_in_body(p, get_ast_child2(p, node));
    hit = hit | contract_scan_in_body(p, get_ast_child3(p, node));
    return hit;
}

ls_bit64 check_strict_contract(Sema *s, Parser *p, ls_bit64 fn_node){
    or (contract_strict_enabled() != 1) { return 0; };
    or (fn_node == 0) { return 0; };
    or (get_ast_kind(p, fn_node) != AST_FUNC_DECL) { return 0; };

    // 只看 open 函数
    ls_bit64 fflags = get_ast_flags(p, fn_node);
    or ((fflags & AST_FLAG_FUNC_IS_OPEN) == 0) { return 0; };

    // 数参数
    ls_bit64 n_params = 0;
    ls_bit64 n = ast_child_count(p, fn_node);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        or (get_ast_kind(p, ast_child(p, fn_node, i)) == AST_PARAM) {
            n_params = n_params + 1;
        };
        i = i + 1;
    };

    // 扫函数体（位标志：bit0=函数契约，bit1=返回契约）
    ls_bit64 body = get_ast_child2(p, fn_node);
    or (body == 0) { return 0; };
    ls_bit64 hit = contract_scan_in_body(p, body);
    ls_bit64 has_call_c = hit & 1;
    ls_bit64 has_ret_c  = (hit >> 1) & 1;

    ls_bit64 line = get_ast_line(p, fn_node);
    ls_bit64 col  = get_ast_col(p, fn_node);

    // 规则 A：open 有参数 → 函数契约 OR 返回契约 有其一
    or (n_params > 0 && has_call_c == 0 && has_ret_c == 0) {
        sema_add_error(s, line, col,
            lit_ptr("open 函数有参数时必须写函数契约 @被调函数(传参)"), 66);
    };

    // 规则 B：open 非 ls_void → 必须有返回契约
    //   ★ 不能用 type_from_ast（会 make_type_str，且此处参数尚未入符号表）
    ls_bit64 ret_node = get_ast_child3(p, fn_node);
    ls_bit64 ret_is_void = 0;
    or (ret_node != 0 && get_ast_kind(p, ret_node) == AST_TYPE) {
        ls_bit64 rn_ptr = get_ast_name_ptr(p, ret_node);
        ls_bit64 rn_len = get_ast_name_len(p, ret_node);
        or (str_eq(rn_ptr, rn_len, lit_ptr("ls_void"), 7) == 1) { ret_is_void = 1; };
        or (str_eq(rn_ptr, rn_len, lit_ptr("void"), 4) == 1) { ret_is_void = 1; };
    };
    or (ret_is_void == 0 && has_ret_c == 0) {
        sema_add_error(s, line, col,
            lit_ptr("open 非 ls_void 函数必须写返回契约 return @(条件);"), 62);
    };
    return 0;
}

// ★ 2026-12-03（对齐 sema_ls get_ensure_cond）：FUNC_DECL child4 上挂的 ENSURE 伪节点
ls_bit64 get_ensure_cond(Parser *p, ls_bit64 fid){
    or (fid == 0) { return 0; };
    or (get_ast_kind(p, fid) != AST_FUNC_DECL) { return 0; };
    ls_bit64 en = get_ast_child4(p, fid);
    or (en == 0) { return 0; };
    or (get_ast_kind(p, en) != AST_ENSURE_COND) { return 0; };
    return get_ast_child1(p, en);
}

// ★ 2026-12-03（对齐 C 版 check_contract_cond_syms）：契约条件里调用的函数必须已声明
ls_bit64 check_contract_cond_syms(Sema *s, Parser *p, ls_bit64 n){
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, n);
        or (callee != 0 && get_ast_kind(p, callee) == AST_IDENT) {
            ls_bit64 cnp = get_ast_name_ptr(p, callee);
            ls_bit64 cnl = get_ast_name_len(p, callee);
            SymTab *stp = s.st;
            ls_bit64 hit = symtab_lookup(stp, cnp, cnl);
            ls_bit64 nsyms = stp.n_syms;
            or (hit >= nsyms) {
                sema_add_error(s, get_ast_line(p, callee), get_ast_col(p, callee),
                               lit_ptr("契约条件里调用了未声明的函数"), 45);
            };
        };
        ls_bit64 nc = ast_child_count(p, n);
        ls_bit64 ic = 1;
        loop (; ic < nc ; ; ;) {
            check_contract_cond_syms(s, p, ast_child(p, n, ic));
            ic = ic + 1;
        };

        return 0;
    };
    or (k == AST_BINARY) {
        check_contract_cond_syms(s, p, get_ast_child1(p, n));
        check_contract_cond_syms(s, p, get_ast_child2(p, n));
        return 0;
    };
    or (k == AST_UNARY || k == AST_DEREF || k == AST_ADDR || k == AST_CAST) {
        check_contract_cond_syms(s, p, get_ast_child1(p, n));
        return 0;
    };
    return 0;
}

// ★ 2026-12-03（对齐 C 版 check_return 的 ENSURE 分支）：
//   ENSURE:(cond) —— 未声明函数报错；编译期可折叠为假 → 报错。进函数体前查一次。
ls_bit64 check_ensure_cond(Sema *s, Parser *p, ls_bit64 fid){
    ls_bit64 cnd = get_ensure_cond(p, fid);
    or (cnd == 0) { return 0; };
    check_contract_cond_syms(s, p, cnd);
    EvalCtx *ectx = ls_alloc(40);
    ectx.param_names = 0;
    ectx.param_name_lens = 0;
    ectx.param_const_vals = 0;
    ectx.n_params = 0;
    ls_bit64 v = 0;
    or (eval_const_expr(s, p, cnd, ectx, &v) == 1) {
        or (v == 0) {
            sema_add_error(s, get_ast_line(p, cnd), get_ast_col(p, cnd),
                           lit_ptr("ENSURE 契约违反：返回条件编译期为假"), 50);
        };
    };
    return 0;
}

ls_bit64 check_func_body(Sema *s, Parser *p, ls_bit64 d){
    // 进函数 scope（depth=1）
    symtab_push_scope(s.st);

    // v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
    // 规则 A/B/C/E（open 函数必须/禁止写旧契约）一并作废，契约只走 '@' 三种形态。
    // v2.0：登记当前函数节点（规则 18 用）
    s.cur_func = d;

    // ★ v3.1 strict-contract 规则 A/B（对齐 C 侧 check_strict_contract）
    //   放在参数收集之前：先判「契约写没写」，再建符号表。
    //   默认关（g_contract_strict = 0），仅 --strict-contract 开。
    check_strict_contract(s, p, d);

    // 收集参数（PARAM，depth=1）
    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, d, i);
        or (get_ast_kind(p, c) == AST_PARAM) {
            ls_bit64 pname_ptr = get_ast_name_ptr(p, c);
            ls_bit64 pname_len = get_ast_name_len(p, c);
            ls_bit64 ptype = get_ast_child1(p, c);
            symtab_insert(s.st, (ls_bit64)SYM_PARAM, pname_ptr, pname_len, c, ptype, 0, 0);
        };
        i = i + 1;
    };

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
                    symtab_insert(s.st, (ls_bit64)SYM_VAR, cnp, cnl, cta, cta, 0, 0);
                };
            };
            cfi = cfi + 1;
        };
    };

    // S4: 拿返回类型
    ls_bit64 ret_node = get_ast_child3(p, d);
    TypeStr *fn_ret_ts = type_from_ast(p, s.st, ret_node);

    // 函数体
    ls_bit64 body = get_ast_child2(p, d);
    or (body != 0) {
        // ★ 新增（爸爸 2026-11-08 定）：返回类型与函数体必须成对
        //   - 返回 ls_void 的函数体内出现 return → 编译报错
        //   - 返回非 ls_void 的函数体内没有 return → 编译报错
        or (fn_ret_ts != 0) {
            ls_bit64 ret_is_void = 0;
            or (str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("ls_void"), 7) == 1) { ret_is_void = 1; };
            or (str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("void"), 4) == 1) { ret_is_void = 1; };
            ls_bit64 has_ret = body_has_return(p, body);
            or (ret_is_void == 1 && has_ret == 1) {
                sema_add_error(s, get_ast_line(p, d), get_ast_col(p, d),
                               lit_ptr("ls_void 函数内不能出现 return"), 36);
            };
            or (ret_is_void == 0 && has_ret == 0) {
                sema_add_error(s, get_ast_line(p, d), get_ast_col(p, d),
                               lit_ptr("非 ls_void 函数内必须有 return"), 37);
            };
        };
        // ★ 2026-12-03：ENSURE 契约检查（参数已登记，名字可见）
        check_ensure_cond(s, p, d);
        check_block(s, p, body, fn_ret_ts);   // ← 传 fn_ret_ts
    };

    // 弹出函数 scope
    symtab_pop_scope(s.st);
    // v2.0：离开函数体，清空当前函数登记（规则 18 不再误判）
    s.cur_func = 0;
    return 0;
}

ls_bit64 check_block(Sema *s, Parser *p, ls_bit64 blk,TypeStr *fn_ret_ts){
    // 进块 scope（depth=2+）
    symtab_push_scope(s.st);

    ls_bit64 n = ast_child_count(p, blk);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 stmt = ast_child(p, blk, i);
        ls_bit64 ks = get_ast_kind(p, stmt);
        or (ks == AST_VAR_DECL) {
            check_var_decl_local(s, p, stmt);
        };
        or (ks == AST_IF) {
            check_if_body(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_FOR) {
            check_for_body(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_BLOCK) {
            check_block(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_CALL_CONTRACT) {
            check_expr(s, p, stmt);
        };
        or (ks == AST_RETURN_CONTRACT) {
            check_return_contract(s, p, stmt, fn_ret_ts);
        };
        or (ks == AST_EXPR_STMT) {
            ls_bit64 e = get_ast_child1(p, stmt);
            or (get_ast_kind(p, e) == AST_ASSIGN) {
                check_assign_s32(s, p, e);
            } or (1) {
                check_expr(s, p, e);
            };
        };
        or (ks == AST_RETURN) {
            check_return_s32(s, p, stmt,fn_ret_ts);
        };
        or (ks == AST_ASSIGN) {
            check_assign_s32(s, p, stmt);
        };
        or (ks == AST_OR_CHAIN) {
            s.in_or_chain = s.in_or_chain + 1;
            ls_bit64 n_or = ast_child_count(p, stmt);
            ls_bit64 jo = 0;
            loop (; jo < n_or ; ; ;) {
                ls_bit64 branch = ast_child(p, stmt, jo);
                ls_bit64 body2 = get_ast_child2(p, branch);

                // ===== 检查：同一个 or 块内不能同时有 orNext + loopStop / return =====
                or (body2 != 0) {
                    ls_bit64 nb = ast_child_count(p, body2);
                    ls_bit64 has_stop_or = 0;
                    ls_bit64 has_break   = 0;
                    ls_bit64 has_return  = 0;
                    ls_bit64 jb = 0;
                    loop (; jb < nb ; ; ;) {
                        ls_bit64 st2 = ast_child(p, body2, jb);
                        ls_bit64 k2 = get_ast_kind(p, st2);
                        or (k2 == AST_STOP_OR) { has_stop_or = 1; };
                        or (k2 == AST_BREAK)   { has_break   = 1; };
                        or (k2 == AST_RETURN)  { has_return  = 1; };
                        jb = jb + 1;
                    };
                    or (has_stop_or == 1 && has_break == 1) {
                        ls_bit64 msg_len = ls_strlen(lit_ptr("orNext 和 loopStop 不能同时出现在同一个 or 块中"));
                        sema_add_error(s, get_ast_line(p, branch), get_ast_col(p, branch),
                                    lit_ptr("orNext 和 loopStop 不能同时出现在同一个 or 块中"), msg_len);
                    };
                    or (has_stop_or == 1 && has_return == 1) {
                        ls_bit64 msg_len_x3819 = ls_strlen(lit_ptr("orNext 和 return 不能同时出现在同一个 or 块中"));
                        sema_add_error(s, get_ast_line(p, branch), get_ast_col(p, branch),
                                    lit_ptr("orNext 和 return 不能同时出现在同一个 or 块中"), msg_len_x3819);
                    };
                };

                or (body2 != 0) { check_block(s, p, body2,fn_ret_ts); };
                jo = jo + 1;
            };
            s.in_or_chain = s.in_or_chain - 1;
        };
        or (ks == AST_STOP_OR) {
            or (s.in_or_chain == 0) {
                sema_add_error(s, get_ast_line(p, stmt), get_ast_col(p, stmt),
                               lit_ptr("orNext outside or chain"), 23);
            };
        };

        i = i + 1;
    };

    symtab_pop_scope(s.st);
    return 0;
}


// ============================================================
// S3.2: check_return（只递归 check_expr，不做返回类型匹配）
// ============================================================
ls_bit64 check_return_s32(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts){
    ls_bit64 expr_id = get_ast_child1(p, id);


    // S4: 返回类型匹配
    or (fn_ret_ts != 0) {
        ls_bit64 is_void = (str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("void"), 4) == 1 ||
                            str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("ls_void"), 7) == 1);
        or (is_void == 1) {
            or (expr_id != 0) {
                sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                               lit_ptr("void 函数不能 return 值"), 28);
            };
            return 0;
        };
        or (expr_id == 0) {
            sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                           lit_ptr("非 void 函数必须 return 值"), 32);
            return 0;
        };
        TypeStr *et = check_expr(s, p, expr_id);



        ls_bit64 etv = et;
    or (etv != 0) { or (type_compat(et, fn_ret_ts) != 1) {
            // return 类型不匹配
            sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                           lit_ptr("return type mismatch"), 20);
        }; };
    };

    or (expr_id != 0) {
        check_expr(s, p, expr_id);
    };
    return 0;
}


ls_bit64 check_var_decl_local(Sema *s, Parser *p, ls_bit64 stmt){
    ls_bit64 name_ptr = get_ast_name_ptr(p, stmt);
    ls_bit64 name_len = get_ast_name_len(p, stmt);
    ls_bit64 vtype = get_ast_child1(p, stmt);
    ls_bit64 init = get_ast_child2(p, stmt);
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or (get_ast_kind(p, init) == AST_INT_LIT) {
            const_val = get_ast_int(p, init);
            has_const = 1;
        };
    };

    // S4: 初始化类型匹配
    //   ⚠️ 2026-11-11：与 C 版对齐 —— C 侧 sema.c 对变量初始化**不做**类型检查，
    //   生产层原来有这条，比 C 版严格，导致大量历史写法（ls_bit64 x = bool_expr、
    //   ls_bit64 *arr[] = struct.ptr_field）误报。函数实参检查仍保留（见 check_call_t）。
    //   仍然调用 check_expr，保证 init 表达式本身被检查、副作用类型不被跳过。
    or (init != 0) {
        check_expr(s, p, init);
    };

    ls_bit64 flags = get_ast_flags(p, stmt);
    ls_bit64 is_const = flags & AST_FLAG_VAR_IS_CONST;    /* bit 0 = is_const（VAR_DECL 的 flags） */
    ls_bit64 kind = (ls_bit64)SYM_VAR;
    or (is_const == 1) { kind = (ls_bit64)SYM_CONST; };

    symtab_insert(s.st, kind, name_ptr, name_len, stmt, vtype, const_val, has_const);

    /* 变量契约 T x = @(P)(E);
       ★ 必须登记完 x 再检查谓词（谓词会引用 x 自己） */
    or (init != 0) {
        or (get_ast_kind(p, init) == AST_VAR_CONTRACT) {
            check_var_contract(s, p, init, name_ptr, name_len);
        };
    };
    return 0;
}


ls_bit64 check_if_body(Sema *s, Parser *p, ls_bit64 stmt,TypeStr *fn_ret_ts){
    ls_bit64 then_blk = get_ast_child2(p, stmt);
    or (then_blk != 0) { check_block(s, p, then_blk,fn_ret_ts); };
    ls_bit64 else_blk = get_ast_child3(p, stmt);
    or (else_blk != 0) { check_block(s, p, else_blk,fn_ret_ts); };
    return 0;
}

ls_bit64 check_for_body(Sema *s, Parser *p, ls_bit64 stmt,TypeStr *fn_ret_ts){
    symtab_push_scope(s.st);

    ls_bit64 init = get_ast_child1(p, stmt);
    or (init != 0) {
        or (get_ast_kind(p, init) == AST_VAR_DECL) {
            check_var_decl_local(s, p, init);
        };
    };

    ls_bit64 body = get_ast_child4(p, stmt);
    or (body != 0) { check_block(s, p, body,fn_ret_ts); };

    symtab_pop_scope(s.st);
    return 0;
}


ls_bit64 check_var_decl_s1(Parser *p, SymTab *st, ls_bit64 d){
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64 name_len = get_ast_name_len(p, d);
    ls_bit64 init = get_ast_child2(p, d);
    ls_bit64 const_val = 0;
    ls_bit64 has_const = 0;
    or (init != 0) {
        or (get_ast_kind(p, init) == AST_INT_LIT) {
            const_val = get_ast_int(p, init);
            has_const = 1;
        };
    };
    /* v2.0 修：原来一律插 SYM_CONST（S1 临时实现），导致普通变量也被判
     *   「不可赋值」。按 flags 的 bit0（AST_FLAG_VAR_IS_CONST）区分。 */
    ls_bit64 flags = get_ast_flags(p, d);
    ls_bit64 kind = (ls_bit64)SYM_VAR;
    or ((flags & AST_FLAG_VAR_IS_CONST) != 0) { kind = (ls_bit64)SYM_CONST; };
    /* v2.0 修：type_node 必须传 child1（AST_TYPE 节点），
     *   否则 check_member_t 拿不到变量类型 → 全部误报
     *   "member access on non-struct"。 */
    ls_bit64 vtype = get_ast_child1(p, d);
    symtab_insert(st, kind, name_ptr, name_len, d, vtype, const_val, has_const);
    return 0;
}

// ============================================================
// S3.1: 表达式检查（只做 AST_IDENT）
// 返回 0 表示类型未知（S3.1 不推类型）
// ============================================================
ls_bit64 check_expr_s31(Sema *s, Parser *p, ls_bit64 id){
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, id);

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64 name_len = get_ast_name_len(p, id);
        ls_bit64 line = get_ast_line(p, id);
        ls_bit64 col = get_ast_col(p, id);

        // 内置常量
        or (str_eq(name_ptr, name_len, lit_ptr("LS_TRUE"), 7) == 1 ||
            str_eq(name_ptr, name_len, lit_ptr("LS_FALSE"), 8) == 1 ||
            str_eq(name_ptr, name_len, lit_ptr("LS_UNKNOWN"), 10) == 1) {
            return 0;
        };

        // 查符号
       SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        or (j >= tab.n_syms)  {
            // 报错：check_ident 未定义 'x'
            ls_bit64 line_x4005 = get_ast_line(p, id);
            ls_bit64 col_x4006 = get_ast_col(p, id);
            ErrMsg *msg = make_err_msg(p, lit_ptr("check_ident 未定义 '"), 23, name_ptr, name_len, lit_ptr("'"), 1);
            sema_add_error(s, line_x4005, col_x4006, msg.ptr, msg.len);
            return 0;
        };
        return 0;
    };

    // S3.1 其他表达式全跳过
    return 0;
}

// ============================================================
// S3.2: check_expr（递归推类型）
// ============================================================
TypeStr *check_binary_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 lhs_id = get_ast_child1(p, id);
    ls_bit64 rhs_id = get_ast_child2(p, id);
    ls_bit64 op = get_ast_op(p, id);

    TypeStr *lhs = check_expr(s, p, lhs_id);
    TypeStr *rhs = check_expr(s, p, rhs_id);

    or (op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT || op == AST_OP_GT ||
        op == AST_OP_LE || op == AST_OP_GE || op == AST_OP_LAND || op == AST_OP_LOR) {
        return make_type_str(lit_ptr("ls_bool"), 7, 0, 0, 0);
    };

    ls_bit64 lb = type_bits(lhs);
    ls_bit64 rb = type_bits(rhs);
    or (lb >= rb) { return lhs; };
    return rhs;
}

TypeStr *check_unary_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = get_ast_child1(p, id);
    ls_bit64 op = get_ast_op(p, id);
    TypeStr *operand = check_expr(s, p, operand_id);
    or (op == AST_OP_LNOT) {
        return make_type_str(lit_ptr("ls_bool"), 7, 0, 0, 0);
    };
    return operand;
}

// ============================================================
// S3.4: check_member / check_subscript / check_addr / check_deref
// ============================================================

TypeStr *check_deref_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = get_ast_child1(p, id);
    TypeStr *t = check_expr(s, p, operand_id);
    or (t == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };
    or (t.depth == 0) {
        // cannot dereference non-pointer
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("cannot dereference non-pointer"), 30);
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    return make_type_str(t.ptr, t.len, t.depth - 1, t.is_float, t.is_struct);
}


ls_bit64 check_addr_stars(Sema *s, Parser *p, ls_bit64 id, ls_bit64 operand_id){
    // 数 operand 外层连续 AST_DEREF 的个数（即 & 后写了几个 *）
    ls_bit64 nstars = 0;
    ls_bit64 base = operand_id;
    ls_bit64 walking = 1;
    loop (; walking == 1 ; ; ;) {
        or (base == 0) { walking = 0; } or (get_ast_kind(p, base) != AST_DEREF) { walking = 0; } or (1) {
            nstars = nstars + 1;
            base = get_ast_child1(p, base);
        };
    };
    or (base == 0) { return 0; };
    or (get_ast_kind(p, base) != AST_IDENT) { return 0; };
    ls_bit64 bn_ptr = get_ast_name_ptr(p, base);
    ls_bit64 bn_len = get_ast_name_len(p, base);
    SymTab *btab = s.st;
    ls_bit64 bj = symtab_lookup(btab, bn_ptr, bn_len);
    or (bj >= btab.n_syms) { return 0; };
    ls_bit64 btn[] = btab.sym_type_node;
    ls_bit64 btnode = btn[bj];
    or (btnode == 0) { return 0; };
    or (get_ast_kind(p, btnode) != AST_TYPE) { return 0; };
    ls_bit64 bflags = get_ast_flags(p, btnode);
    ls_bit64 pd = (bflags & AST_FLAG_TYPE_PTR_DEPTH_MASK);
    ls_bit64 gnp = get_ast_name_ptr(p, btnode);
    ls_bit64 gnl = get_ast_name_len(p, btnode);
    ls_bit64 is_generic = 0;
    or (gnp != 0 && gnl == 6 && (str_eq(gnp, 6, lit_ptr("ls_mem"), 6)) == 1) { is_generic = 1; };
    ls_bit64 eff = pd;
    or (is_generic == 1 && pd > 0) { eff = 1; };
    or (eff == 0) { return 0; };
    or (nstars == eff) { return 0; };
    ErrMsg *hm = make_err_msg(p, lit_ptr("取指针地址时 `*` 数必须写满：'"), 42,
                              bn_ptr, bn_len,
                              lit_ptr("' 的 `*` 数量与指针级数不符（禁止缺省刻扣）"), 61);
    sema_add_error_ex(s, get_ast_line(p, id), get_ast_col(p, id),
                      lit_ptr("解引用的 `*` 数量与指针级数不符（禁止缺省刻扣）"), 68,
                      hm.ptr, hm.len);
    return 0;
}

TypeStr *check_addr_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 operand_id = get_ast_child1(p, id);
    // 连山铁律：const 出现即全冻结，不许取 const 的地址绕保护
    or (operand_id != 0 && get_ast_kind(p, operand_id) == AST_IDENT) {
        ls_bit64 an_ptr = get_ast_name_ptr(p, operand_id);
        ls_bit64 an_len = get_ast_name_len(p, operand_id);
        SymTab *atab = s.st;
        ls_bit64 aj = symtab_lookup(atab, an_ptr, an_len);
        or (aj < atab.n_syms) {
            ls_bit64 ak[] = atab.sym_kind;
            or (ak[aj] == SYM_CONST) {
                ErrMsg *m = make_err_msg(p, lit_ptr("不能对 const '"), 17,
                                         an_ptr, an_len,
                                         lit_ptr("' 取地址（const 声明一律不可改）"), 44);
                sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                               m.ptr, m.len);
                return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
            };
        };
    };
    TypeStr *t = check_expr(s, p, operand_id);
    or (t == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };
    // ★ 2026-12-02（对齐 C 严格模式 · 禁止缺省刻扣）：& 后 * 数必须等于变量指针级数
    check_addr_stars(s, p, id, operand_id);
    return make_type_str(t.ptr, t.len, t.depth + 1, t.is_float, t.is_struct);
}

TypeStr *check_subscript_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 arr_id = get_ast_child1(p, id);
    ls_bit64 idx_id = get_ast_child2(p, id);
    // 检查下标表达式（递归）
    check_expr(s, p, idx_id);

    TypeStr *arr_ts = check_expr(s, p, arr_id);
    or (arr_ts == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };
    // S3.4b 简化：数组（depth=0，非指针）返回元素类型（arr_ts 本身）
    or (arr_ts.depth == 0) {
        return make_type_str(arr_ts.ptr, arr_ts.len, 0, arr_ts.is_float, arr_ts.is_struct);
    };
    return make_type_str(arr_ts.ptr, arr_ts.len, arr_ts.depth - 1,
                         arr_ts.is_float, arr_ts.is_struct);
}

// 结构体字段查找（从 check_member_t 抽出来，供跨模块场景复用）
//   给定已在 global 作用域查到的 struct 类型符号 tsym，遍历字段找 fname。
//   找不到 → 报 "no such field in struct"。
TypeStr *check_member_fields(Sema *s, Parser *p, ls_bit64 id, SymTab *tab,
                             ls_bit64 tname_ptr, ls_bit64 tname_len,
                             ls_bit64 tsym){
    ls_bit64 *sn[] = tab.sym_node;
    ls_bit64 struct_node = sn[tsym];
    or (struct_node == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    // ★ 跨模块：struct 节点可能属于另一个 Parser，必须用声明方的 Parser
    //   去读它的子节点，否则 AST 读取全乱（MEMORY 跨模块三 bug 同源）。
    ls_bit64 *spr2[] = tab.sym_parser;
    Parser *dp = spr2[tsym];
    or (dp == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    // 字段名（用当前 Parser，因为 member 节点属于当前模块）
    ls_bit64 fname_ptr = get_ast_name_ptr(p, id);
    ls_bit64 fname_len = get_ast_name_len(p, id);

    // 遍历 struct fields（用声明方 Parser dp）
    ls_bit64 nf = ast_child_count(dp, struct_node);
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 f = ast_child(dp, struct_node, fi);
        or (get_ast_kind(dp, f) == AST_VAR_DECL) {   // 字段
            ls_bit64 fn_ptr = get_ast_name_ptr(dp, f);
            ls_bit64 fn_len = get_ast_name_len(dp, f);
            or (fn_len == fname_len) {
                or (str_eq(fn_ptr, fn_len, fname_ptr, fname_len) == 1) {
                    // 字段类型（用声明方 Parser）
                    ls_bit64 ftype = get_ast_child1(dp, f);
                    return type_from_ast(dp, tab, ftype);
                };
            };
        };
        fi = fi + 1;
    };

    // 字段不存在
    sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                   lit_ptr("no such field in struct"), 23);
    return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
}

TypeStr *check_member_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 base_id = get_ast_child1(p, id);
    or (get_ast_kind(p, base_id) != AST_IDENT) {   // 必须 IDENT
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("member base must be identifier"), 31);
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    // 查 base 变量
    ls_bit64 bname_ptr = get_ast_name_ptr(p, base_id);
    ls_bit64 bname_len = get_ast_name_len(p, base_id);
    SymTab *tab = s.st;
    ls_bit64 j = symtab_lookup(tab, bname_ptr, bname_len);
    or (j >= tab.n_syms) {
        // 未定义 base（check_expr 也会报，这里简化 return 0）
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    // base 的类型
    ls_bit64 stn[] = tab.sym_type_node;
    ls_bit64 tnode = stn[j];
    TypeStr *base_ts = type_from_ast(p, tab, tnode);
    or (base_ts == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    // 查 struct 定义
    // 但 base 可能是指针（p 是 Point*，p.x 走 (*p).x）
    // 简化：只支持 Point p 实体（is_struct=1, depth=0）
    // 或 Point* p（is_struct=1, depth=1，S3.4 简化只支持实体）
    //
    // 2026-11-12（爸爸定）：与 C 侧 check_member 对齐。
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
                return check_member_fields(s, p, id, tab, base_ts.ptr, base_ts.len, tsym_ck);
            };
        };
        /* v2.0：跨模块时 sym_type_node 属于另一个 Parser，这里查不出
         *   真实类型。原实现直接报错 → 大量误报。改为宽容放行：
         *   只有当 base 类型能确认「非结构体且非未知」时才报。 */
        ls_bool unknown = (base_ts.len == 8 &&
                           str_eq(base_ts.ptr, 8, lit_ptr("ls_bit64"), 8) == 1);
        or (unknown == 0) {
            sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                           lit_ptr("member access on non-struct"), 27);
        };
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    // 查 struct 类型符号
    ls_bit64 tsym = symtab_lookup_global(tab, base_ts.ptr, base_ts.len);

    or (tsym >= tab.n_syms) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };
    ls_bit64 sk[] = tab.sym_kind;
    or (sk[tsym] != SYM_TYPE) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    return check_member_fields(s, p, id, tab, base_ts.ptr, base_ts.len, tsym);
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
ls_bit64 cond_operands_literal(Parser *p, ls_bit64 cond){
    ls_bit64 ck = get_ast_kind(p, cond);
    or (ck != AST_BINARY) { return 0; };
    ls_bit64 op = get_ast_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = get_ast_child1(p, cond);
    ls_bit64 r = get_ast_child2(p, cond);
    or (l == 0 || get_ast_kind(p, l) != AST_INT_LIT) { return 0; };
    or (r == 0 || get_ast_kind(p, r) != AST_INT_LIT) { return 0; };
    return 1;
}

// 判定一个谓词操作数能否编译期求值：
//   1 = 整数字面量，或 const 变量（符号表带常量值）
//   0 = 其他（变量/函数调用/复合表达式 → 必须运行期守卫）
ls_bit64 const_operand_ok(Sema *s, Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, node);
    or (k == AST_INT_LIT) { return 1; };
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr(p, node);
        ls_bit64 nl = get_ast_name_len(p, node);
        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, np, nl);
        or (j < tab.n_syms) {
            ls_bit64 *shc[] = tab.sym_has_const;
            or (shc[j] == 1) { return 1; };
        };
    };
    return 0;
}

// 谓词形态 A 判定：op 是否为比较运算符
ls_bit64 is_cmp_op(ls_bit64 op){
    or (op == AST_OP_EQ) { return 1; };
    or (op == AST_OP_NE) { return 1; };
    or (op == AST_OP_LT) { return 1; };
    or (op == AST_OP_GT) { return 1; };
    or (op == AST_OP_LE) { return 1; };
    or (op == AST_OP_GE) { return 1; };
    return 0;
}

// 谓词形态 B 判定：cond 是否为「返回 ls_bool 且恰一实参」的函数调用
ls_bit64 is_bool_pred_call(Sema *s, Parser *p, ls_bit64 cond){
    SymTab *tab = s.st;
    ls_bit64 pred_callee = get_ast_child1(p, cond);
    or (get_ast_kind(p, pred_callee) != AST_IDENT) { return 0; };
    ls_bit64 pn_ptr = get_ast_name_ptr(p, pred_callee);
    ls_bit64 pn_len = get_ast_name_len(p, pred_callee);
    ls_bit64 pj = symtab_lookup(tab, pn_ptr, pn_len);
    or (!(pj < tab.n_syms)) { return 0; };
    ls_bit64 *pk[] = tab.sym_kind;
    or (pk[pj] != SYM_FUNC) { return 0; };
    ls_bit64 *sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[pj];
    or (!(fn_node != 0 && get_ast_kind(p, fn_node) == AST_FUNC_DECL)) { return 0; };
    ls_bit64 rt = get_ast_child3(p, fn_node);
    or (!(rt != 0 && get_ast_kind(p, rt) == AST_TYPE)) { return 0; };
    ls_bit64 rtn_ptr = get_ast_name_ptr(p, rt);
    ls_bit64 rtn_len = get_ast_name_len(p, rt);
    or (str_eq(rtn_ptr, rtn_len, lit_ptr("ls_bool"), 7) != 1) { return 0; };
    ls_bit64 n_args = ast_child_count(p, cond);
    or (n_args != 1) {
        /* 多实参：返回 0 由调用方报形态错，这里不单独报 */
        return 0;
    };
    return 1;
}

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
ls_bit64 pred_has_at(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) == AST_CALL_CONTRACT) { return 1; };
    or (get_ast_kind(p, node) == AST_RETURN_CONTRACT) { return 1; };
    or (get_ast_kind(p, node) == AST_VAR_CONTRACT) { return 1; };
    // 表达式节点走 child1/2/3（不进 ast_children 数组）
    or (pred_has_at(p, get_ast_child1(p, node)) == 1) { return 1; };
    or (pred_has_at(p, get_ast_child2(p, node)) == 1) { return 1; };
    or (pred_has_at(p, get_ast_child3(p, node)) == 1) { return 1; };
    return 0;
}

// 谓词是否引用了 init 表达式里出现的任一变量
ls_bit64 ast_contains_ident(Parser *p, ls_bit64 node,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr(p, node);
        ls_bit64 nl = get_ast_name_len(p, node);
        or (nl != name_len) { return 0; };
        ls_bit64 eqi = 0;
        loop (; eqi < nl ; ; ;) {
            or (ls_char_at(np, eqi) != ls_char_at(name_ptr, eqi)) { return 0; };
            eqi = eqi + 1;
        };
        return 1;
    };
    // ⚠️ 表达式节点（BINARY/CALL 等）用 ast_set_child1/2 挂载，
    //    不进 ast_children_start 数组 → 不能走 ast_child_count/ast_child。
    //    这里统一按 child1/child2/child3 遍历。
    or (ast_contains_ident(p, get_ast_child1(p, node), name_ptr, name_len) == 1) { return 1; };
    or (ast_contains_ident(p, get_ast_child2(p, node), name_ptr, name_len) == 1) { return 1; };
    or (ast_contains_ident(p, get_ast_child3(p, node), name_ptr, name_len) == 1) { return 1; };
    return 0;
}

ls_bit64 pred_refs_any_of(Parser *p, ls_bit64 cond, ls_bit64 init){
    or (cond == 0) { return 0; };
    or (init == 0) { return 0; };
    or (pred_has_at(p, cond) == 1) { return 0; };
    or (get_ast_kind(p, init) == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr(p, init);
        ls_bit64 nl = get_ast_name_len(p, init);
        return ast_contains_ident(p, cond, np, nl);
    };
    or (ast_contains_ident(p, cond,
                           get_ast_name_ptr(p, init),
                           get_ast_name_len(p, init)) == 1) { return 1; };
    or (pred_refs_any_of(p, cond, get_ast_child1(p, init)) == 1) { return 1; };
    or (pred_refs_any_of(p, cond, get_ast_child2(p, init)) == 1) { return 1; };
    return 0;
}

ls_bit64 pred_consts_only(Sema *s, Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, node);
    or (k == AST_INT_LIT) { return 1; };
    or (k == AST_IDENT) {
        or (const_operand_ok(s, p, node) == 1) { return 1; };
        return 0;
    };
    or (k != AST_BINARY) { return 0; };
    ls_bit64 op = get_ast_op(p, node);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    or (pred_consts_only(s, p, get_ast_child1(p, node)) == 0) { return 0; };
    or (pred_consts_only(s, p, get_ast_child2(p, node)) == 0) { return 0; };
    return 1;
}

// 返回契约：return @(P);
ls_bit64 check_return_contract(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts){
    ls_bit64 cond = ast_child(p, id, 0);
    or (cond == 0) {
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("返回契约缺少谓词"), 24);
        return 0;
    };

    // 返回契约不能用于 void 函数
    or (fn_ret_ts != 0) {
        ls_bit64 is_void = (str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("void"), 4) == 1 ||
                            str_eq(fn_ret_ts.ptr, fn_ret_ts.len, lit_ptr("ls_void"), 7) == 1);
        or (is_void == 1) {
            sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                           lit_ptr("ls_void 函数不能用返回契约"), 35);
            return 0;
        };
    };

    or (pred_has_at(p, cond) == 1) {
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("谓词内不能出现 @"), 23);
        return 0;
    };

    // 形态校验：单一比较
    ls_bit64 ck = get_ast_kind(p, cond);
    ls_bit64 ok = 0;
    or (ck == AST_BINARY && is_cmp_op(get_ast_op(p, cond)) == 1) { ok = 1; };
    or (ck == AST_CALL && is_bool_pred_call(s, p, cond) == 1) { ok = 1; };
    or (ok == 0) {
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("返回契约的谓词形态不合法：只允许单一比较或布尔返回函数调用"), 87);
        return 0;
    };

    check_expr(s, p, cond);

    // 编译期可折叠 → 直接判真假
    ls_bit64 foldable = 0;
    ls_bit64 fold_val = 0;
    ls_bit64 fr = fold_pred_literal(s, p, cond, &foldable, &fold_val);
    or (foldable == 1 && fold_val == 0) {
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("返回契约违反：条件在编译期求值为假"), 51);
    };
    return 0;
}

// 编译期折叠谓词（两个字面量比较）
//   foldable=1 时 fold_val 为真值（0/1）
ls_bit64 fold_pred_literal(Sema *s, Parser *p, ls_bit64 cond,
                           ls_bit64 *out_foldable, ls_bit64 *out_val){
    out_foldable[0] = 0;
    out_val[0] = 0;
    or (cond == 0) { return 0; };
    or (get_ast_kind(p, cond) != AST_BINARY) { return 0; };
    ls_bit64 op = get_ast_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = get_ast_child1(p, cond);
    ls_bit64 r = get_ast_child2(p, cond);
    or (l == 0 || get_ast_kind(p, l) != AST_INT_LIT) { return 0; };
    or (r == 0 || get_ast_kind(p, r) != AST_INT_LIT) { return 0; };
    ls_bit64 lv = get_ast_int(p, l);
    ls_bit64 rv = get_ast_int(p, r);
    ls_bit64 res = 0;
    or (op == AST_OP_EQ && lv == rv) { res = 1; };
    or (op == AST_OP_NE && lv != rv) { res = 1; };
    or (op == AST_OP_LT && lv < rv)  { res = 1; };
    or (op == AST_OP_GT && lv > rv)  { res = 1; };
    or (op == AST_OP_LE && lv <= rv) { res = 1; };
    or (op == AST_OP_GE && lv >= rv) { res = 1; };
    out_foldable[0] = 1;
    out_val[0] = res;
    return 0;
}

// 变量契约：T x = @(P)(E);   （已在外部 symtab_insert 登记 x）
ls_bit64 check_var_contract(Sema *s, Parser *p, ls_bit64 cid,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 cond = ast_child(p, cid, 0);
    or (cond == 0) {
        sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                       lit_ptr("变量契约缺少谓词"), 24);
        return 0;
    };

    or (pred_has_at(p, cond) == 1) {
        sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                       lit_ptr("谓词内不能出现 @"), 23);
        return 0;
    };

    // 谓词引用校验：
    //   无初始值 T x = @(P);        → 谓词必须引用 x 自己
    //   有初始值 T x = @(P)(E);     → 谓词必须引用 E 里出现的某个变量
    ls_bit64 init_node = ast_child(p, cid, 1);
    or (init_node == 0) {
        or (ast_contains_ident(p, cond, name_ptr, name_len) == 0) {
            sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                           lit_ptr("变量契约的谓词必须引用被声明变量"), 48);
            return 0;
        };
    };
    or (init_node != 0) {
        // 纯字面量谓词（可折叠）不受引用约束，交给下面的折叠检查
        ls_bit64 foldable0 = 0;
        ls_bit64 fold_val0 = 0;
        fold_pred_literal(s, p, cond, &foldable0, &fold_val0);
        // v3.1（2026-11-15 与生产侧 contract_var_check L10308 对齐）：
        // 有初始值时，谓词引用 x 自身也合法（如 T v = @(v < 37)(a[id]);）。
        // 规则从「必须引用 E 里变量」放宽为「引用 x 自身 OR E 里变量」。
        ls_bit64 refs_self = ast_contains_ident(p, cond, name_ptr, name_len);
        ls_bit64 refs_init = pred_refs_any_of(p, cond, init_node);
        or (foldable0 == 0 && refs_self == 0 && refs_init == 0) {
            sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                           lit_ptr("变量契约的谓词必须引用初始值里的变量"), 54);
            return 0;
        };
        or (foldable0 == 1 && fold_val0 == 0) {
            sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                           lit_ptr("变量契约违反：初始值在编译期求值不满足条件"), 63);
            return 0;
        };
    };

    ls_bit64 ck = get_ast_kind(p, cond);
    ls_bit64 ok = 0;
    or (ck == AST_BINARY && is_cmp_op(get_ast_op(p, cond)) == 1) { ok = 1; };
    or (ck == AST_CALL && is_bool_pred_call(s, p, cond) == 1) { ok = 1; };
    or (ok == 0) {
        sema_add_error(s, get_ast_line(p, cid), get_ast_col(p, cid),
                       lit_ptr("变量契约的谓词形态不合法：只允许单一比较或布尔返回函数调用"), 87);
        return 0;
    };

    check_expr(s, p, cond);

    // 初始值也要检查
    ls_bit64 init = ast_child(p, cid, 1);
    or (init != 0) { check_expr(s, p, init); };
    return 0;
}

ls_bit64 check_return_contract(Sema *s, Parser *p, ls_bit64 id, TypeStr *fn_ret_ts);
ls_bit64 check_var_contract(Sema *s, Parser *p, ls_bit64 cid, ls_bit64 name_ptr, ls_bit64 name_len);
ls_bit64 fold_pred_literal(Sema *s, Parser *p, ls_bit64 cond, ls_bit64 *out_foldable, ls_bit64 *out_val);
ls_bit64 pred_has_at(Parser *p, ls_bit64 node);
ls_bit64 ast_contains_ident(Parser *p, ls_bit64 node, ls_bit64 name_ptr, ls_bit64 name_len);
ls_bit64 pred_refs_any_of(Parser *p, ls_bit64 cond, ls_bit64 init);
ls_bit64 check_call_contract(Sema *s, Parser *p, ls_bit64 id){
    SymTab *tab = s.st;
    ls_bit64 callee = get_ast_child1(p, id);
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee);
    ls_bit64 fname_len = get_ast_name_len(p, callee);

    // ---- 步骤 1：函数存在性 ----
    ls_bit64 j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        ErrMsg *msg = make_err_msg(p, lit_ptr("undefined function '"), 20,
                                   fname_ptr, fname_len, lit_ptr("'"), 1);
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       msg.ptr, msg.len);
        return 0;
    };
    ls_bit64 *sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        ErrMsg *msg_x4597 = make_err_msg(p, lit_ptr("'"), 1, fname_ptr, fname_len,
                                   lit_ptr("' 不是函数，不能用在 @ 后"), 35);
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       msg_x4597.ptr, msg_x4597.len);
        return 0;
    };

    // ---- 步骤 2/3/4：逐传参 ----
    ls_bit64 args_blk = get_ast_child2(p, id);
    or (args_blk == 0) { return 0; };
    ls_bit64 n_args = get_ast_int(p, id);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        or (arg != 0) {
            // 步骤 3：符号检查（所有传参都做）
            check_expr(s, p, arg);

            ls_bit64 has_expr = arg_has_expr(p, arg);
            // ★ 2026-11-11 爸爸定：@funA(getFive()) —— 传参是普通函数调用
            //   （返回非 ls_bool）时，它不是判断表达式，只是一个值
            //   → 按「无表达式」处理，向内穿透 + 打印。
            //   而 @funA(is_ok(x))（返回 ls_bool）仍是形态 B 谓词。
            or (has_expr == 1 && get_ast_kind(p, arg) == AST_CALL) {
                or (is_bool_pred_call(s, p, arg) == 0) { has_expr = 0; };
            };

            or (has_expr == 1) {
                // 步骤 2：形态校验（只对有表达式的传参）
                //   形态 A：最外层二元比较（传参 = 左操作数）
                //   形态 B：单实参 ls_bool 返回函数调用（传参 = 唯一实参）
                ls_bit64 ak = get_ast_kind(p, arg);
                ls_bit64 is_cmp = 0;
                or (ak == AST_BINARY) { is_cmp = is_cmp_op(get_ast_op(p, arg)); };
                ls_bit64 is_pred = 0;
                or (ak == AST_CALL) { is_pred = is_bool_pred_call(s, p, arg); };
                ls_bit64 form_ok = is_cmp + is_pred;
                or (form_ok == 0) {
                    sema_add_error_ex(s, get_ast_line(p, arg), get_ast_col(p, arg),
                                      lit_ptr("函数协议的传参表达式形态不合法：只允许单一比较或布尔返回函数调用"), 96,
                                      lit_ptr("正确写法 @funA(x != 0, b)；复合条件请拆成单一判断"), 65);
                    ai = ai + 1;
                };

                or (form_ok != 0) {
                    // 步骤 4：编译期常量裁决（仅形态 A 可折叠）
                    ls_bit64 is_pure = 0;
                    or (ak == AST_BINARY) {
                        is_pure = 1;
                        ls_bit64 l = get_ast_child1(p, arg);
                        ls_bit64 r = get_ast_child2(p, arg);
                        or (!(const_operand_ok(s, p, l) == 1)) { is_pure = 0; };
                        or (!(const_operand_ok(s, p, r) == 1)) { is_pure = 0; };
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
                        ls_bit64 ok = eval_const_expr(s, p, arg, ectx, rv_m);
                        or (ok == 1 && rv[0] == 0) {
                            ErrMsg *msg_x4663 = make_err_msg(p, lit_ptr("函数协议违反：调用 '"), 29,
                                                       fname_ptr, fname_len,
                                                       lit_ptr("' 时传参条件编译期求值为假"), 38);
                            sema_add_error(s, get_ast_line(p, arg), get_ast_col(p, arg),
                                           msg_x4663.ptr, msg_x4663.len);
                        };
                    };
                };
            };
        };
        ai = ai + 1;
    };

    return 0;
}

TypeStr *check_expr(Sema *s, Parser *p, ls_bit64 id){
    or (id == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };
    ls_bit64 k = get_ast_kind(p, id);

    or (k == AST_INT_LIT) { return make_type_str(lit_ptr("ls_int_lit"), 10, 0, 0, 0); };
    or (k == AST_FLOAT_LIT) { return make_type_str(lit_ptr("ls_bit1_bit11_bit52"), 19, 0, 1, 0); };
    or (k == AST_STRING_LIT) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64 name_len = get_ast_name_len(p, id);

        or (str_eq(name_ptr, name_len, lit_ptr("LS_TRUE"), 7) == 1 ||
            str_eq(name_ptr, name_len, lit_ptr("LS_FALSE"), 8) == 1 ||
            str_eq(name_ptr, name_len, lit_ptr("LS_UNKNOWN"), 10) == 1) {
            return make_type_str(lit_ptr("ls_bool"), 7, 0, 0, 0);
        };

        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        or (j >= tab.n_syms) {
            // 报错（对齐 C 版 check_ident）
            ls_bit64 line = get_ast_line(p, id);
            ls_bit64 col = get_ast_col(p, id);
            ErrMsg *msg = make_err_msg(p, lit_ptr("check_ident 未定义 '"), 23,
                                       name_ptr, name_len, lit_ptr("'"), 1);
            sema_add_error(s, line, col, msg.ptr, msg.len);
            return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
        };

        ls_bit64 stn[] = tab.sym_type_node;
        ls_bit64 type_node = stn[j];
        return type_from_ast(p, tab, type_node);
    };

    or (k == AST_BINARY) { return check_binary_t(s, p, id); };
    or (k == AST_UNARY) { return check_unary_t(s, p, id); };
    or (k == AST_CALL) {
        // ★ 把 check_call_t 的返回值（被调函数返回类型）透传出去
        //   原来固定返回 ls_bit64，导致 funC(bool_expr) 类型错误被吞
        return check_call_t(s, p, id);
    };
    or (k == AST_CALL_CONTRACT) {
        check_call_contract(s, p, id);
        // 返回值类型 = callee 的返回类型
        SymTab *cc_tab = s.st;
        ls_bit64 cc_callee = get_ast_child1(p, id);
        ls_bit64 cc_ptr = get_ast_name_ptr(p, cc_callee);
        ls_bit64 cc_len = get_ast_name_len(p, cc_callee);
        ls_bit64 cc_j = symtab_lookup(cc_tab, cc_ptr, cc_len);
        or (cc_j < cc_tab.n_syms) {
            ls_bit64 *cc_sn[] = cc_tab.sym_node;
            ls_bit64 cc_fn = cc_sn[cc_j];
            or (cc_fn != 0 && get_ast_kind(p, cc_fn) == AST_FUNC_DECL) {
                ls_bit64 cc_rt = get_ast_child3(p, cc_fn);
                or (cc_rt != 0) { return type_from_ast(p, cc_tab, cc_rt); };
            };
        };
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    or (k == AST_MEMBER_ACCESS) { return check_member_t(s, p, id); };
    or (k == AST_ADDR) { return check_addr_t(s, p, id); };
    or (k == AST_DEREF) { return check_deref_t(s, p, id); };
    or (k == AST_ARRAY_SUBSCRIPT) { return check_subscript_t(s, p, id); };
    return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
}

// ============================================================
// S3.2: check_assign
// ============================================================
ls_bit64 check_assign_s32(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 lhs_id = get_ast_child1(p, id);
    ls_bit64 rhs_id = get_ast_child2(p, id);
    ls_bit64 op = get_ast_op(p, id);

    // a[i] = ...：连山铁律，const 数组元素不可改
    or (get_ast_kind(p, lhs_id) == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 abase = get_ast_child1(p, lhs_id);
        or (abase != 0 && get_ast_kind(p, abase) == AST_IDENT) {
            ls_bit64 cn_ptr = get_ast_name_ptr(p, abase);
            ls_bit64 cn_len = get_ast_name_len(p, abase);
            SymTab *ctab = s.st;
            ls_bit64 cj = symtab_lookup(ctab, cn_ptr, cn_len);
            or (cj < ctab.n_syms) {
                ls_bit64 ck[] = ctab.sym_kind;
                or (ck[cj] == SYM_CONST) {
                    ErrMsg *m2 = make_err_msg(p, lit_ptr("不能修改 const '"), 20,
                                              cn_ptr, cn_len,
                                              lit_ptr("'（const 数组的元素不可改）"), 37);
                    sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                                   m2.ptr, m2.len);
                };
            };
        };
    };

    or (get_ast_kind(p, lhs_id) == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, lhs_id);
        ls_bit64 name_len = get_ast_name_len(p, lhs_id);
        SymTab *tab = s.st;
        ls_bit64 j = symtab_lookup(tab, name_ptr, name_len);
        or (j < tab.n_syms) {
            ls_bit64 sk[] = tab.sym_kind;

            // const
            or (sk[j] == SYM_CONST) {
                ErrMsg *msg = make_err_msg(p, lit_ptr("不能修改 const '"),
                                           ls_strlen(lit_ptr("不能修改 const '")),
                                           name_ptr, name_len,
                                           lit_ptr("'（const 声明的变量、数组、指针一律不可改）"),
                                           ls_strlen(lit_ptr("'（const 声明的变量、数组、指针一律不可改）")));
                sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                               msg.ptr, msg.len);
            };

            // 参数写保护
            or (sk[j] == SYM_PARAM) {
                ls_bit64 stn[] = tab.sym_type_node;
                ls_bit64 tnode = stn[j];
                ls_bit64 is_ptr = 0;
                ls_bit64 is_struct = 0;
                or (tnode != 0 && get_ast_kind(p, tnode) == AST_TYPE) {
                    ls_bit64 flags = get_ast_flags(p, tnode);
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
                    ls_memcpy(bp, lit_ptr("cannot assign to parameter '"), pre_len);
                    ls_memcpy(bp + pre_len, name_ptr, name_len);
                    ls_memcpy(bp + pre_len + name_len,
                              lit_ptr("' (only pointer or struct parameters are mutable)"), suf_len);
                    sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                                   bp, total);
                };
            };
        };
    };

    // 纯 = 赋值
    //   ⚠️ 2026-11-11：与 C 版对齐 —— C 侧 sema.c 对赋值**不做**类型检查。
    //   仍然调用 check_expr，保证左右两侧表达式本身被检查。
    or (op == AST_OP_ASSIGN) {
        check_expr(s, p, lhs_id);
        check_expr(s, p, rhs_id);
    };

    return 0;
}

/* 函数实参用：比 type_compat 严格 —— ls_bool 不能当数值实参传
 *   对齐 C 版 types_compatible 对 "ls_bool" vs "ls_bit64" 返回 false。 */
ls_bit64 type_compat_strict(TypeStr *a, TypeStr *b){
    or (a == 0) { return 1; };
    or (b == 0) { return 1; };
    or (type_compat(a, b) != 1) { return 0; };
    /* 只有一侧是 ls_bool、另一侧是普通 ls_bitN 时禁止 */
    ls_bit64 a_bool = (a.depth == 0 && a.is_float == 0 &&
                       str_eq(a.ptr, a.len, lit_ptr("ls_bool"), 7) == 1);
    ls_bit64 b_bool = (b.depth == 0 && b.is_float == 0 &&
                       str_eq(b.ptr, b.len, lit_ptr("ls_bool"), 7) == 1);
    or (a_bool == 1 && b_bool == 1) { return 1; };
    or (a_bool == 1) {
        or (b.depth > 0) { return 0; };
        or (str_eq(b.ptr, b.len, lit_ptr("ls_int_lit"), 10) == 1) { return 1; };
        return 0;
    };
    or (b_bool == 1) {
        or (a.depth > 0) { return 0; };
        or (str_eq(a.ptr, a.len, lit_ptr("ls_int_lit"), 10) == 1) { return 1; };
        return 0;
    };
    return 1;
}

// 前缀比较：sp[0..lit_len] == lit[0..lit_len]（不要求 len 相等）
ls_bit64 str_prefix(ls_bit64 sp, ls_bit64 len, ls_bit64 lit, ls_bit64 lit_len){
    or (len < lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < lit_len ; ; ;) {
        or (ls_char_at(sp, i) != ls_char_at(lit, i)) { return 0; };
        i = i + 1;
    };
    return 1;
}

// ============================================================
// S3.3: 常量折叠求值
// 返回 1 = 成功求值，*out_val 有值；0 = 无法求值（有变量）
// ============================================================
ls_bit64 eval_const_expr(Sema *s, Parser *p, ls_bit64 id, EvalCtx *ctx, ls_bit64 *out_val){
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, id);

    or (k == AST_INT_LIT) {
        out_val[0] = get_ast_int(p, id);
        return 1;
    };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64 name_len = get_ast_name_len(p, id);
        ls_bit64 *pnames = ctx.param_names;
        ls_bit64 *plens  = ctx.param_name_lens;
        ls_bit64 *pvals  = ctx.param_const_vals;
        ls_bit64 np = ctx.n_params;
        ls_bit64 i = 0;
        loop (; i < np ; ; ;) {
            or (plens[i] == name_len) {
                or (str_eq(pnames[i], name_len, name_ptr, name_len) == 1) {
                    out_val[0] = pvals[i];
                    return 1;
                };
            };
            i = i + 1;
        };
        return 0;
    };

    or (k == AST_UNARY) {
        ls_bit64 operand_id = get_ast_child1(p, id);
        ls_bit64 op = get_ast_op(p, id);
        ls_bit64 v = 0;
        or (eval_const_expr(s, p, operand_id, ctx, &v) != 1) {
            return 0;
        };
        or (op == AST_OP_NEG)  { out_val[0] = -v; return 1; };
        or (op == AST_OP_NOT) { out_val[0] = ~v; return 1; };
        or (op == AST_OP_LNOT) {
            or (v == 0) { out_val[0] = 1; };
            or (v != 0) { out_val[0] = 0; };
            return 1;
        };
        return 0;
    };

    or (k == AST_BINARY) {
        ls_bit64 lhs_id = get_ast_child1(p, id);
        ls_bit64 rhs_id = get_ast_child2(p, id);
        ls_bit64 op_x4924 = get_ast_op(p, id);
        ls_bit64 l = 0;
        ls_bit64 r = 0;
        or (eval_const_expr(s, p, lhs_id, ctx, &l) != 1) { return 0; };
        or (eval_const_expr(s, p, rhs_id, ctx, &r) != 1) { return 0; };
        or (op_x4924 == AST_OP_ADD)  { out_val[0] = l + r; return 1; };
        or (op_x4924 == AST_OP_SUB)  { out_val[0] = l - r; return 1; };
        or (op_x4924 == AST_OP_MUL)  { out_val[0] = l * r; return 1; };
        or (op_x4924 == AST_OP_DIV)  { or (r == 0) { return 0; }; out_val[0] = l / r; return 1; };
        or (op_x4924 == AST_OP_MOD)  { or (r == 0) { return 0; }; out_val[0] = l % r; return 1; };
        or (op_x4924 == AST_OP_AND)  { out_val[0] = l & r; return 1; };
        or (op_x4924 == AST_OP_OR)  { out_val[0] = l | r; return 1; };
        or (op_x4924 == AST_OP_XOR)  { out_val[0] = l ^ r; return 1; };
        or (op_x4924 == AST_OP_SHL) { out_val[0] = l << r; return 1; };
        or (op_x4924 == AST_OP_SHR) { out_val[0] = l >> r; return 1; };
        or (op_x4924 == AST_OP_LAND) { or (l != 0 && r != 0) { out_val[0] = 1; } or (l == 0 || r == 0) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_LOR) { or (l != 0 || r != 0) { out_val[0] = 1; } or (l == 0 && r == 0) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_EQ) { or (l == r) { out_val[0] = 1; } or (l != r) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_NE) { or (l != r) { out_val[0] = 1; } or (l == r) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_LT) { or (l < r)  { out_val[0] = 1; } or (l >= r) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_GT) { or (l > r)  { out_val[0] = 1; } or (l <= r) { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_LE) { or (l <= r) { out_val[0] = 1; } or (l > r)  { out_val[0] = 0; }; return 1; };
        or (op_x4924 == AST_OP_GE) { or (l >= r) { out_val[0] = 1; } or (l < r)  { out_val[0] = 0; }; return 1; };
        return 0;
    };

    return 0;
}

// ============================================================
// S3.3: check_call —— 函数调用检查 + 契约常量折叠
// ============================================================

// 实参 (ls_mem*)强转 → 放行(返回1)
ls_bit64 mem_arg_cast_ok(Parser *p, ls_bit64 arg_id){
    ls_bit64 ct = get_ast_child1(p, arg_id);
    or (ct == 0) { return 0; };
    or (get_ast_kind(p, ct) != AST_TYPE) { return 0; };
    ls_bit64 cnp = get_ast_name_ptr(p, ct);
    ls_bit64 cnl = get_ast_name_len(p, ct);
    or (cnp != 0 && cnl == 6 && (str_eq(cnp, 6, lit_ptr("ls_mem"), 6)) == 1) { return 1; };
    return 0;
}

// 实参是返回 ls_mem* 的调用 → 放行(返回1)
ls_bit64 mem_arg_call_ok(Sema *s, Parser *p, ls_bit64 arg_id){
    ls_bit64 ci = get_ast_child1(p, arg_id);
    or (ci == 0) { return 0; };
    or (get_ast_kind(p, ci) != AST_IDENT) { return 0; };
    ls_bit64 cnp2 = get_ast_name_ptr(p, ci);
    ls_bit64 cnl2 = get_ast_name_len(p, ci);
    SymTab *ctab = s.st;
    ls_bit64 cj = symtab_lookup(ctab, cnp2, cnl2);
    or (cj >= ctab.n_syms) { return 0; };
    ls_bit64 cn[] = ctab.sym_node;
    ls_bit64 cfnode = cn[cj];
    or (cfnode == 0) { return 0; };
    or (get_ast_kind(p, cfnode) != AST_FUNC_DECL) { return 0; };
    ls_bit64 crt = get_ast_child3(p, cfnode);
    or (crt == 0) { return 0; };
    or (get_ast_kind(p, crt) != AST_TYPE) { return 0; };
    ls_bit64 rnp = get_ast_name_ptr(p, crt);
    ls_bit64 rnl = get_ast_name_len(p, crt);
    ls_bit64 rflags = get_ast_flags(p, crt);
    ls_bit64 rdepth = (rflags & AST_FLAG_TYPE_PTR_DEPTH_MASK);
    or (rnp != 0 && rnl == 6 && (str_eq(rnp, 6, lit_ptr("ls_mem"), 6)) == 1 && rdepth > 0) { return 1; };
    return 0;
}

// ★ 2026-12-02（对齐 C check_mem_param_arg）：形参类型是 ls_mem*（具名、depth>0）时，
//   实参必须是 ls_mem* / 空指针 0 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用，
//   否则报错（不能靠实参反推形参类型）。返回 1 = 已报错。
ls_bit64 mem_param_arg_check(Sema *s, Parser *p, TypeStr *param_ts, ls_bit64 arg_id,
                             TypeStr *arg_ts, ls_bit64 idx,
                             ls_bit64 fname_ptr, ls_bit64 fname_len){
    // 形参必须是 ls_mem 且指针
    or (param_ts.len != 6) { return 0; };
    or ((str_eq(param_ts.ptr, 6, lit_ptr("ls_mem"), 6)) == 0) { return 0; };
    or (param_ts.depth == 0) { return 0; };
    // 实参已是 ls_mem* → 放行
    or (arg_ts.len == 6 && (str_eq(arg_ts.ptr, 6, lit_ptr("ls_mem"), 6)) == 1 && arg_ts.depth > 0) { return 0; };
    // 实参是 0 空指针 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用 → 放行
    ls_bit64 ak = get_ast_kind(p, arg_id);
    or (ak == AST_INT_LIT) { return 0; };
    or (ak == AST_STRING_LIT) { return 0; };
    or (ak == AST_CAST) {
        return mem_arg_cast_ok(p, arg_id);
    };
    or (ak == AST_CALL) {
        return mem_arg_call_ok(s, p, arg_id);
    };
    // 报错：argument %d of '%s' type mismatch: expected ls_mem*, got <arg>（形参是 ls_mem*...）
    ls_mem *fb = ls_alloc(1024);
    ls_bit64 fp = fb;
    ls_bit64 off = 0;
    put_str(fp + off, "argument ", 9); off = off + 9;
    ls_bit64 _wl = sw_int_to_dec(fp + off, 32, idx); off = off + _wl;
    put_str(fp + off, " of '", 5); off = off + 5;
    ls_memcpy(fp + off, fname_ptr, fname_len); off = off + fname_len;
    put_str(fp + off, "' type mismatch: expected ls_mem*, got ", 39); off = off + 39;
    ls_memcpy(fp + off, arg_ts.ptr, arg_ts.len); off = off + arg_ts.len;
    ls_bit64 _dp = 0;
    loop (; _dp < arg_ts.depth ; ; ;) {
        put_str(fp + off, "*", 1); off = off + 1;
        _dp = _dp + 1;
    };
    put_str(fp + off, " （形参是 ls_mem*，实参必须是 ls_mem*；要确定具体类型，请在函数体内写 `具体类型 *p = 实参;`，不能靠实参反推形参类型）", 162); off = off + 162;
    sema_add_error(s, get_ast_line(p, arg_id), get_ast_col(p, arg_id), fp, off);
    return 1;
}

TypeStr *check_call_t(Sema *s, Parser *p, ls_bit64 id){
    ls_bit64 callee_id = get_ast_child1(p, id);
    or (get_ast_kind(p, callee_id) != AST_IDENT) {   // 必须是 IDENT
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee_id);
    ls_bit64 fname_len = get_ast_name_len(p, callee_id);
    or (str_eq(fname_ptr, fname_len, lit_ptr("ls_printf"), 9) == 1) {
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };
    // 查 FUNC 符号
    SymTab *tab = s.st;
    ls_bit64 j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        // 未定义函数
        // 消息：undefined function 'xxx'
        ErrMsg *msg = make_err_msg(p, lit_ptr("undefined function '"), 20,
                                   fname_ptr, fname_len, lit_ptr("'"), 1);
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       msg.ptr, msg.len);
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        // 简化：不报错（C 版会报 undefined function 或类型错）
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    // 拿 FUNC AST 节点
    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (fn_node == 0) { return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0); };

    // ★ 2026-11-10 跨模块修复（核心）：
    //   fn_node 属于「声明该函数的那个模块」的 Parser，不一定是当前 p。
    //   原来一律用 p 去 ast_child_count / ast_child，
    //   等于拿 A 文件的 AST id 去 B 文件的池里查 → 个数是垃圾
    //   → 跨模块调用全部误报 "function argument count mismatch"。
    //   现在从符号表取 sym_parser[j]，用它查函数签名；实参仍用当前 p。
    ls_bit64 *spr[] = tab.sym_parser;
    // 自举版：指针不可同级复制（fparser = p 禁止）。老数据兜底时把当前 p 回填进
    // sym_parser[j]，再从表里取，语义等价（缺失的 parser 反向引用补上）。
    or (spr[j] == 0) { spr[j] = p; };
    Parser *fparser = spr[j];

    // 参数个数（实参用 p，形参用声明方 fparser）
    ls_bit64 n_args = ast_child_count(p, id);
    ls_bit64 n_fn_params = ast_child_count(fparser, fn_node);
    // 数 fn_params 里是 PARAM 的
    ls_bit64 cnt_params = 0;
    ls_bit64 ip = 0;
    loop (; ip < n_fn_params ; ; ;) {
        ls_bit64 c = ast_child(fparser, fn_node, ip);
        or (get_ast_kind(fparser, c) == AST_PARAM) { cnt_params = cnt_params + 1; };
        ip = ip + 1;
    };

    or (n_args != cnt_params) {
        // 参数个数不匹配
        sema_add_error(s, get_ast_line(p, id), get_ast_col(p, id),
                       lit_ptr("function argument count mismatch"), 34);
        return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
    };

    // S4: 参数类型检查
    ls_bit64 ipt = 0;
    ls_bit64 iat = 0;
    loop (; ipt < n_fn_params && iat < n_args ; ; ;) {
        // ★ 跨模块修复：形参节点属于 fparser，实参属于 p
        ls_bit64 c_x5105 = ast_child(fparser, fn_node, ipt);
        or (get_ast_kind(fparser, c_x5105) == AST_PARAM) {
            ls_bit64 ptype_node = get_ast_child1(fparser, c_x5105);
            TypeStr *param_ts = type_from_ast(fparser, tab, ptype_node);

            ls_bit64 arg_node = ast_child(p, id, iat);
            TypeStr *arg_ts = check_expr(s, p, arg_node);

            ls_bit64 psc = param_ts;
            ls_bit64 asc = arg_ts;
            or (psc != 0) { or (asc != 0) { or (type_compat_strict(param_ts, arg_ts) != 1) {
                sema_add_error(s, get_ast_line(p, arg_node), get_ast_col(p, arg_node),
                               lit_ptr("argument type mismatch in call"), 30);
            }; }; };
            ls_bit64 ptv = param_ts;
            ls_bit64 atv = arg_ts;
            or (ptv != 0 && atv != 0) {
                mem_param_arg_check(s, p, param_ts, arg_node, arg_ts, iat,
                                    fname_ptr, fname_len);
            };
            iat = iat + 1;
        };
        ipt = ipt + 1;
    };

    // 收集实参的常量化信息（改成指针）
    ls_bit64 *arg_vals        = ls_alloc(64 * 8);
    ls_bit64 *arg_consts      = ls_alloc(64 * 8);
    ls_bit64 *param_names     = ls_alloc(64 * 8);
    ls_bit64 *param_name_lens = ls_alloc(64 * 8);
    ls_bit64 *param_vals      = ls_alloc(64 * 8);

    ls_bit64 ipa = 0;
    ls_bit64 ia = 0;
    loop (; ipa < n_fn_params && ia < 64 ; ; ;) {
        // ★ 跨模块修复：形参名取自声明方 fparser
        ls_bit64 c_x5141 = ast_child(fparser, fn_node, ipa);
        or (get_ast_kind(fparser, c_x5141) == AST_PARAM) {
            ls_bit64 pn_ptr = get_ast_name_ptr(fparser, c_x5141);
            ls_bit64 pn_len = get_ast_name_len(fparser, c_x5141);
            param_names[ia]  = pn_ptr;
            param_name_lens[ia] = pn_len;

            ls_bit64 arg_node_x5148 = ast_child(p, id, ia);
            ls_bit64 arg_kind = get_ast_kind(p, arg_node_x5148);
            or (arg_kind == AST_INT_LIT) {
                arg_vals[ia] = 1;
                arg_consts[ia] = get_ast_int(p, arg_node_x5148);
                param_vals[ia] = arg_consts[ia];
            };
            or (arg_kind != AST_INT_LIT) {
                arg_vals[ia] = 0;
                arg_consts[ia] = 0;
                param_vals[ia] = 0;
            };
            ia = ia + 1;
        };
        ipa = ipa + 1;
    };
    ls_bit64 n_params_collected = ia;

    // 对每个入口契约（is_pre=1）做常量折叠
    // ★ C2：契约索引属于声明方 Parser（fn_node 是 fparser 的 AST id），
    //   全部改用 fparser 取，否则跨模块调用会拿 fparser 的 id 查 p 的池 → 越界。
    ls_bit64 frs[] = fparser.func_req_start;
    ls_bit64 frc[] = fparser.func_req_count;
    ls_bit64 start = frs[fn_node];
    ls_bit64 cnt = frc[fn_node];
    // ★ C2 防护：fn_node 可能 ≥ fparser.ast_cap；cnt 未清零时可能是垃圾
    or (fn_node >= fparser.ast_cap) { cnt = 0; };
    or (cnt > 32) { cnt = 0; };
    ls_bit64 rcp[] = fparser.req_cond;
    ls_bit64 rip[] = fparser.req_is_pre;
    ls_bit64 rmp[] = fparser.req_msg_ptr;
    ls_bit64 rml[] = fparser.req_msg_len;
    ls_bit64 rit[] = fparser.req_is_type_form;

    ls_bit64 gi = 0;
    loop (; gi < cnt ; ; ;) {
        ls_bit64 ri = start + gi;
        /* v2.0：类型声明形态 cond 为 0，跳过常量折叠 */
        or (rit[ri] == 0 && rip[ri] == 1) {
            ls_bit64 all_const = 1;
            ls_bit64 ai2 = 0;
            loop (; ai2 < n_params_collected ; ; ;) {
                or (arg_vals[ai2] == 0) { all_const = 0; };
                ai2 = ai2 + 1;
            };
            or (all_const == 1) {
                // 构造 EvalCtx
                EvalCtx *ectx = ls_alloc(40);
                ectx.param_names = param_names;
                ectx.param_name_lens = param_name_lens;
                ectx.param_const_vals = param_vals;
                ectx.n_params = n_params_collected;

                ls_bit64 *result = ls_alloc(8);
                ls_bit64 ok = eval_const_expr(s, p, rcp[ri], ectx, result);

                or (ok == 1 && result[0] == 0) {
                    // guard 违反，拼消息（v2.0：中文 + 正确写法 hint）
                    ls_bit64 mp = rmp[ri];
                    ls_bit64 ml = rml[ri];
                    // 消息 = "函数契约违反：调用 '" + fname + "' 时条件不满足"
                    ls_bit64 p1 = 29;   // "函数契约违反：调用 '"
                    ls_bit64 p2 = 20;   // "' 时条件不满足"
                    ls_bit64 total = p1 + fname_len + p2;
                    ls_mem *buf = ls_alloc(total + 1);
                    ls_bit64 bp = buf;
                    ls_memcpy(bp, lit_ptr("函数契约违反：调用 '"), p1);
                    ls_memcpy(bp + p1, fname_ptr, fname_len);
                    ls_memcpy(bp + p1 + fname_len, lit_ptr("' 时条件不满足"), p2);
                    // hint = 两段拼：固定前段 + fname + 固定后段
                    ls_bit64 h1 = 79;   // "被调函数声明了契约，调用点的实参违反了契约。\n调用点："
                    ls_bit64 h2 = 22;   // "(...)\n正确写法：\n"
                    ls_bit64 h3 = 22;   // "  or (条件满足) { "
                    ls_bit64 h4 = 41;   // "(...); }\n  or (1) { 处理非法实参 };"
                    ls_bit64 hlen = h1 + fname_len + h2 + h3 + fname_len + h4;
                    ls_mem *hb = ls_alloc(hlen + 1);
                    ls_bit64 hp = hb;
                    ls_memcpy(hp, lit_ptr("被调函数声明了契约，调用点的实参违反了契约。\n调用点："), h1);
                    ls_memcpy(hp + h1, fname_ptr, fname_len);
                    ls_memcpy(hp + h1 + fname_len, lit_ptr("(...)\n正确写法：\n"), h2);
                    ls_memcpy(hp + h1 + fname_len + h2, lit_ptr("  or (条件满足) { "), h3);
                    ls_memcpy(hp + h1 + fname_len + h2 + h3, fname_ptr, fname_len);
                    ls_memcpy(hp + h1 + fname_len + h2 + h3 + fname_len,
                              lit_ptr("(...); }\n  or (1) { 处理非法实参 };"), h4);
                    sema_add_error_ex(s, get_ast_line(p, id), get_ast_col(p, id),
                                      bp, total, hp, hlen);
                };
            };
        };
        gi = gi + 1;
    };

    // ★ 与 C 版 check_call 对齐：返回被调函数的返回类型
    //   原来一律 return 0（空类型），导致 type_compat(0, x) 直接判兼容，
    //   funC(bool_expr) 这类「返回类型不匹配」的调用静默通过。
    ls_bit64 rt_node = get_ast_child3(fparser, fn_node);
    or (rt_node != 0) {
        return type_from_ast(fparser, tab, rt_node);
    };
    return make_type_str(lit_ptr("ls_bit64"), 8, 0, 0, 0);
}


/* v2.0 方案 A：单模块全量检查（声明 + 函数体）
 *   注意：多模块编译时必须先对所有依赖模块调 check_module_decls，
 *   再统一调 check_module_bodies —— 否则主模块引用依赖的函数会报未定义。 */
ls_bit64 check_module(Sema *s, Parser *p, ls_bit64 ast_id){
    check_module_decls(s, p, ast_id);
    check_module_bodies(s, p, ast_id);
    return 0;
}

/* 只收集顶层声明（不查函数体）：依赖模块先跑这个，符号进同一张表
 *   ⚠️ 不 push/pop scope —— 调用方负责先 push_scope 一次（scope 0 = 全局），
 *      所有模块的顶层声明都落在 scope 0，主模块才能看到依赖的符号。 */
ls_bit64 check_module_decls(Sema *s, Parser *p, ls_bit64 ast_id){
    // ★ 2026-11-10 跨模块修复：本模块所有顶层符号都归这个 Parser 所有。
    //   后面的 check_call_t 会按符号的 sym_parser 去查参数，不再拿当前 p。
    SymTab *cst = s.st;
    cst.cur_parser = p;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = get_ast_kind(p, d);
        or (kd == AST_STRUCT_DECL) { check_struct_decl(p, s.st, d); };
        or (kd == AST_ENUM_DECL) { check_enum_decl(p, s.st, d); };
        or (kd == AST_TYPEDEF_DECL) { check_typedef_decl(p, s.st, d); };
        or (kd == AST_FUNC_DECL) { check_func_decl_s1(p, s.st, d); };
        or (kd == AST_VAR_DECL)  { check_var_decl_s1(p, s.st, d); };
        i = i + 1;
    };
    return 0;
}

/* 只查函数体（符号表已由 check_module_decls 建好，不再 push/pop） */
ls_bit64 check_module_bodies(Sema *s, Parser *p, ls_bit64 ast_id){
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = get_ast_kind(p, d);
        or (kd == AST_FUNC_DECL) { check_func_body(s, p, d); };
        i = i + 1;
    };
    return 0;
}

// ============================================================
// S1: dump_sema —— 对齐 C 版 ls_symtab_dump
//   === Symbol Table ===
//   scope depth=N n_symbols=M
//     [i] KIND       name  depth=N
// ============================================================
ls_bit64 dump_sema(Parser *p, SymTab *st){
    ls_emit_print_str(lit_ptr("=== Symbol Table ===\n"));

    // 数 scope 0 的符号
    ls_bit64 n_in_scope0 = 0;
    ls_bit64 j = 0;
    ls_bit64 ss[] = st.sym_scope;
    loop (; j < st.n_syms ; ; ;) {
        or (ss[j] == 0) { n_in_scope0 = n_in_scope0 + 1; };
        j = j + 1;
    };

    ls_emit_print_str(lit_ptr("scope depth="));
    ls_print_int(0);
    ls_emit_print_str(lit_ptr(" n_symbols="));
    ls_print_int(n_in_scope0);
    ls_print_ln();

    // 打印 scope 0 的符号
    j = 0;
    ls_bit64 local_i = 0;
    loop (; j < st.n_syms ; ; ;) {
        or (ss[j] == 0) {
            ls_emit_print_str(lit_ptr("  ["));
            ls_print_int(local_i);
            ls_emit_print_str(lit_ptr("] "));

            ls_bit64 sk[] = st.sym_kind;
            ls_bit64 k = sk[j];
            ls_bit64 kn = kind_name(k);
            ls_bit64 knl = kind_name_len(k);
            ls_print_str(kn, knl);
            // ⚠️ 必须 ls_bit64_symbol：ls_bit64 无符号，-1 会变成 2^64-1 → 死循环
            ls_bit64_symbol pad = 10 - knl;
            or (pad < 0) { pad = 0; };
            ls_bit64 pi = 0;
            loop (; pi < pad ; ;) { ls_emit_print_str(lit_ptr(" ")); pi = pi + 1; };
            ls_emit_print_str(lit_ptr(" "));

            ls_bit64 snp[] = st.sym_name_ptr;
            ls_bit64 snl[] = st.sym_name_len;
            ls_bit64 nlen = snl[j];
            ls_print_str(snp[j], nlen);
            // ⚠️ 必须 ls_bit64_symbol（同上）
            ls_bit64_symbol n_pad = 6 - nlen;
            or (n_pad < 0) { n_pad = 0; };
            ls_bit64 np_i = 0;
            loop (; np_i < n_pad ; ;) { ls_emit_print_str(lit_ptr(" ")); np_i = np_i + 1; };
            ls_emit_print_str(lit_ptr(" depth="));
            ls_print_int(0);
            ls_print_ln();

            local_i = local_i + 1;
        };
        j = j + 1;
    };
    return 0;
}

// ============================================================
// S5.2: SymTab 操作（从 sema.ls 复制）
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
    st.sym_type_str_ptr = 0;
    st.sym_type_str_len = 0;
    st.sym_type_depth = 0;
    st.sym_type_is_float = 0;
    st.sym_type_is_struct = 0;
    return st;
}

ls_bit64 symtab_ensure_sym_cap(SymTab *st){
    or (st.n_syms < st.cap_syms) { return 0; };
    ls_bit64 new_cap = st.cap_syms * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = st.cap_syms * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.sym_kind       = grow_arr_p(st.sym_kind,       old_bytes, new_bytes);
    st.sym_name_ptr   = grow_arr_p(st.sym_name_ptr,   old_bytes, new_bytes);
    st.sym_name_len   = grow_arr_p(st.sym_name_len,   old_bytes, new_bytes);
    st.sym_node       = grow_arr_p(st.sym_node,       old_bytes, new_bytes);
    st.sym_type_node  = grow_arr_p(st.sym_type_node,  old_bytes, new_bytes);
    st.sym_scope      = grow_arr_p(st.sym_scope,      old_bytes, new_bytes);
    st.sym_const_val  = grow_arr_p(st.sym_const_val,  old_bytes, new_bytes);
    st.sym_has_const  = grow_arr_p(st.sym_has_const,  old_bytes, new_bytes);
    st.sym_type_str_ptr   = grow_arr_p(st.sym_type_str_ptr,   old_bytes, new_bytes);
    st.sym_type_str_len   = grow_arr_p(st.sym_type_str_len,   old_bytes, new_bytes);
    st.sym_type_depth     = grow_arr_p(st.sym_type_depth,     old_bytes, new_bytes);
    st.sym_type_is_float  = grow_arr_p(st.sym_type_is_float,  old_bytes, new_bytes);
    st.sym_type_is_struct = grow_arr_p(st.sym_type_is_struct, old_bytes, new_bytes);
    ls_bit64 dim_old_bytes = st.cap_syms * 64;
    ls_bit64 dim_new_bytes = new_cap * 64;
    st.sym_dims_n = grow_arr_p(st.sym_dims_n, dim_old_bytes, dim_new_bytes);
    st.sym_dims   = grow_arr_p(st.sym_dims,   dim_old_bytes, dim_new_bytes);
    st.sym_parser = grow_arr_p(st.sym_parser, old_bytes, new_bytes);
    st.cap_syms = new_cap;
    return 0;
}

ls_bit64 symtab_ensure_scope_cap(SymTab *st){
    or (st.n_scopes < st.cap_scopes) { return 0; };
    ls_bit64 new_cap = st.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = st.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.scope_start = grow_arr_p(st.scope_start, old_bytes, new_bytes);
    st.scope_end   = grow_arr_p(st.scope_end,   old_bytes, new_bytes);
    st.cap_scopes = new_cap;
    return 0;
}

ls_bit64 symtab_push_scope(SymTab *st){
    symtab_ensure_scope_cap(st);
    ls_bit64 idx = st.n_scopes;
    ls_bit64 *ss[] = st.scope_start;
    ls_bit64 *se[] = st.scope_end;
    ss[idx] = st.n_syms;
    se[idx] = st.n_syms;
    st.n_scopes = idx + 1;
    st.cur_depth = st.cur_depth + 1;
    return 0;
}

ls_bit64 symtab_pop_scope(SymTab *st){
    or (st.n_scopes == 0) { return 0; };
    ls_bit64 idx = st.n_scopes - 1;
    ls_bit64 *se[] = st.scope_end;
    se[idx] = st.n_syms;
    st.cur_depth = st.cur_depth - 1;
    return 0;
}


// ============================================================
// symtab_insert5：5 参数版本（绕自举编译器 IR_PARAM 6+ 栈传 bug）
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

// 补 type_node（3 参数，全寄存器传）
ls_bit64 symtab_set_type(SymTab *st, ls_bit64 idx, ls_bit64 type_node){
    ls_bit64 *stn[] = st.sym_type_node;
    stn[idx] = type_node;
    return 0;
}

// 补 scope（3 参数）
ls_bit64 symtab_set_scope(SymTab *st, ls_bit64 idx, ls_bit64 scope){
    ls_bit64 *ss[] = st.sym_scope;
    ss[idx] = scope;
    return 0;
}

// Bug C：补模块级数组维度数（3 参数；0 = 非数组）
ls_bit64 symtab_set_dims_n(SymTab *st, ls_bit64 idx, ls_bit64 ndn){
    ls_bit64 *sdn[] = st.sym_dims_n;
    sdn[idx] = ndn;
    return 0;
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
                    or (str_eq(snp[j], name_len, name_ptr, name_len) == 1) {
                        return j;
                    };
                };
            };
        };
    };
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
                or (str_eq(snp[j], name_len, name_ptr, name_len) == 1) {
                    return j;
                };
            };
        };
        j = j + 1;
    };

    return st.n_syms;
}


// ============================================================
// S5.2: var_map（局部变量 → vreg 映射，SoA + 作用域链）
// ============================================================

ls_bit64 var_ensure_cap(IrBuilder *ib){
    or (ib.n_vars < ib.cap_vars) { return 0; };
    ls_bit64 new_cap = ib.cap_vars * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = ib.cap_vars * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.var_name_ptr   = grow_arr_p(ib.var_name_ptr,   old_bytes, new_bytes);
    ib.var_name_len   = grow_arr_p(ib.var_name_len,   old_bytes, new_bytes);
    ib.var_vreg       = grow_arr_p(ib.var_vreg,       old_bytes, new_bytes);
    ib.var_struct_sym = grow_arr_p(ib.var_struct_sym, old_bytes, new_bytes);
    ib.var_is_pointer = grow_arr_p(ib.var_is_pointer, old_bytes, new_bytes);
    ib.var_n_dims     = grow_arr_p(ib.var_n_dims,     old_bytes, new_bytes);
    ib.var_dims_start = grow_arr_p(ib.var_dims_start, old_bytes, new_bytes);
    ib.var_elem_size  = grow_arr_p(ib.var_elem_size,  old_bytes, new_bytes);
    ib.cap_vars = new_cap;
    return 0;
}

ls_bit64 scope_ensure_cap_ib(IrBuilder *ib){
    or (ib.n_scopes < ib.cap_scopes) { return 0; };
    ls_bit64 new_cap = ib.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = ib.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.scope_var_start = grow_arr_p(ib.scope_var_start, old_bytes, new_bytes);
    ib.scope_var_end   = grow_arr_p(ib.scope_var_end,   old_bytes, new_bytes);
    ib.cap_scopes = new_cap;
    return 0;
}

ls_bit64 scope_push(IrBuilder *ib){
    scope_ensure_cap_ib(ib);
    ls_bit64 idx = ib.n_scopes;
    ls_bit64 *ss[] = ib.scope_var_start;
    ls_bit64 *se[] = ib.scope_var_end;
    ss[idx] = ib.n_vars;
    se[idx] = ib.n_vars;
    ib.n_scopes = idx + 1;
    return 0;
}

ls_bit64 scope_pop(IrBuilder *ib){
    or (ib.n_scopes == 0) { return 0; };
    ls_bit64 idx = ib.n_scopes - 1;
    ls_bit64 *se[] = ib.scope_var_end;
    se[idx] = ib.n_vars;
    ib.n_scopes = ib.n_scopes - 1;
    return 0;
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
ls_bit64 var_insert6(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len,
                     ls_bit64 vreg, ls_bit64 is_pointer, ls_bit64 struct_sym){
    return var_insert8(ib, name_ptr, name_len, vreg, is_pointer, struct_sym, 8, 0);
}





// 补充结构体信息（S5.3：build_var_decl 结构体分支用）
ls_bit64 var_set_struct(IrBuilder *ib, ls_bit64 var_idx, ls_bit64 struct_sym){
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    vss[var_idx] = struct_sym + 1;
    return 0;
}
// 补充数组信息（S5.3：build_var_decl 数组分支用）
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


// 查局部变量（从内层到外层），返回 vreg；未找到返回 -1
ls_bit64 var_lookup(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 *ss[] = ib.scope_var_start;
        ls_bit64 *se[] = ib.scope_var_end;
        ls_bit64 start = ss[d];
        ls_bit64 end = ib.n_vars;
        // or (d < ib.n_scopes - 1) {
        //     end = se[d];
        // };
        ls_bit64 j = end;
        loop (; j > start ; ; ;) {
            j = j - 1;
            ls_bit64 *vnl[] = ib.var_name_len;
            or (vnl[j] == name_len) {
                ls_bit64 *vnp[] = ib.var_name_ptr;
                or (str_eq(vnp[j], name_len, name_ptr, name_len) == 1) {
                    ls_bit64 *vvr[] = ib.var_vreg;
                    return vvr[j];
                };
            };
        };
        // 检查 scope 起点 start
        or (start < end) {
            ls_bit64 *vnl_x5755[] = ib.var_name_len;
            or (vnl_x5755[start] == name_len) {
                ls_bit64 *vnp_x5757[] = ib.var_name_ptr;
                or (str_eq(vnp_x5757[start], name_len, name_ptr, name_len) == 1) {
                    ls_bit64 *vvr_x5759[] = ib.var_vreg;
                    return vvr_x5759[start];
                };
            };
        };
    };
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

        //调试发现问题，自举时，所以屏蔽
        // or (d < ib.n_scopes - 1) {
        //     end = se[d];
        // };

        ls_bit64 j = end;
        loop (; j > start ; ; ;) {
            j = j - 1;
            ls_bit64 *vnl[] = ib.var_name_len;
            or (vnl[j] == name_len) {
                ls_bit64 *vnp[] = ib.var_name_ptr;
                or (str_eq(vnp[j], name_len, name_ptr, name_len) == 1) {
                    return j;
                };
            };
        };
        // 检查 scope 起点 start
        or (start < end) {
            ls_bit64 *vnl_x5796[] = ib.var_name_len;
            or (vnl_x5796[start] == name_len) {
                ls_bit64 *vnp_x5798[] = ib.var_name_ptr;
                or (str_eq(vnp_x5798[start], name_len, name_ptr, name_len) == 1) {
                    return start;
                };
            };
        };
    };
    return 0 - 1;
}


ls_bit64 is_builtin_type_name(ls_bit64 sp, ls_bit64 len){
    or (str_eq(sp, len, lit_ptr("ls_bit8"), 7)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bool"), 7)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit16"), 8)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit32"), 8)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64"), 8)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit8_symbol"), 14)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit16_symbol"), 15)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit32_symbol"), 15)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_symbol"), 15)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit1_bit8_bit23"), 18)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit1_bit11_bit52"), 19)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_size"), 13)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_symbol_size"), 20)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_symbol_ptrdiff"), 23)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_uintptr"), 16)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_uint"), 13)) { return 1; };   // S8.10：无符号 64 位
    or (str_eq(sp, len, lit_ptr("ls_bit64_symbol_intptr"), 22)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit128"), 9)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit128_symbol"), 16)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit256"), 9)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit256_symbol"), 16)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit512"), 9)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit512_symbol"), 16)) { return 1; };
    or (str_eq(sp, len, lit_ptr("ls_bit64_bit64"), 14)) { return 1; };
    return 0;
}

// classify_word：根据标识符长度和内容分类
// 参数 n 是标识符长度（字符数），不是 TokenKind
ls_bit64 classify_word(ls_bit64 src, ls_bit64 s, ls_bit64 n){
    or (n == 2) {                                  /* 2 字符：if / or */
        or (match_kw(src, s, lit_ptr("if"), 2)) { return TOK_KW_IF; };
        or (match_kw(src, s, lit_ptr("or"), 2)) { return TOK_KW_OR; };
    };
    or (n == 4) {                                  /* 4 字符：open / else / void  / loop */
        or (match_kw(src, s, lit_ptr("open"), 4)) { return TOK_KW_OPEN; };
        or (match_kw(src, s, lit_ptr("else"), 4)) { return TOK_KW_ELSE; };
        or (match_kw(src, s, lit_ptr("loop"), 4)) { return TOK_KW_FOR; };
    };
    or (n == 5) {                                  /* 5 字符：const */
        or (match_kw(src, s, lit_ptr("const"), 5)) { return TOK_KW_CONST; };
    };
    or (n == 6) {                                  /* 6 字符：ls_mem / module / return / extern / sizeof / import */
        or (match_kw(src, s, lit_ptr("ls_mem"), 6)) { return TOK_KW_LS_MEM; };
        or (match_kw(src, s, lit_ptr("orNext"), 6)) { return TOK_KW_OR_NEXT; };
        or (match_kw(src, s, lit_ptr("module"), 6)) { return TOK_KW_MODULE; };
        or (match_kw(src, s, lit_ptr("return"), 6)) { return TOK_KW_RETURN; };
        or (match_kw(src, s, lit_ptr("extern"), 6)) { return TOK_KW_EXTERN; };
        or (match_kw(src, s, lit_ptr("sizeof"), 6)) { return TOK_KW_SIZEOF; };
        or (match_kw(src, s, lit_ptr("import"), 6)) { return TOK_KW_IMPORT; };
    };
    or (n == 7) {                                  /* 7 字符：bitSort / ls_void */
        or (match_kw(src, s, lit_ptr("bitSort"), 7)) { return TOK_KW_ENUM; };
        or (match_kw(src, s, lit_ptr("ls_void"), 7)) { return TOK_KW_LS_VOID; };
    };
    or (n == 8) {                                  /* 8 字符：bitGroup / loopStop */
        or (match_kw(src, s, lit_ptr("bitGroup"), 8)) { return TOK_KW_STRUCT; };
        or (match_kw(src, s, lit_ptr("loopStop"), 8)) { return TOK_KW_BREAK; };
    };
    or (n == 11) {                                 /* 11 字符：bitNickName */
        or (match_kw(src, s, lit_ptr("bitNickName"), 11)) { return TOK_KW_TYPEDEF; };
    };
    return TOK_IDENT;
}
// ============================================================
// 扩容
// ============================================================
ls_mem *grow_arr(ls_bit64 *old, ls_bit64 old_bytes, ls_bit64 new_bytes){
    ls_bit64 ov = old;
    ls_mem *np = ls_alloc(new_bytes);
    ls_bit64 npv = np;
    or (ov != 0 && old_bytes > 0) {
        ls_memcpy(npv, ov, old_bytes);
    };
    or (new_bytes > old_bytes) {
        ls_memset(npv + old_bytes, 0, new_bytes - old_bytes);
    };
    return np;
}
ls_mem *grow_arr_s(ls_bit64 old, ls_bit64 old_bytes, ls_bit64 new_bytes){
    ls_mem *np = ls_alloc(new_bytes);
    ls_bit64 npv = np;
    or (old != 0 && old_bytes > 0) {
        ls_memcpy(npv, old, old_bytes);
    };
    or (new_bytes > old_bytes) {
        ls_memset(npv + old_bytes, 0, new_bytes - old_bytes);
    };
    return np;
}


// ------------------------------------------------------------
// ------------------------------------------------------------
// 每函数 vreg 上限（main.ls 自身单个函数远小于此，留足余量的同时避开 1MB 大块分配）
// 超过即编译期报错，绝不静默生成错误代码（旧实现 `v < 1024` 会把超限 vreg
// 的栈槽分配整段跳过，codegen 侧 ra_slot 越界读 0 → 静默算错，实测 300 个变量返回 43）
// ------------------------------------------------------------
open const ls_bit64 VREG_CAP = 8192;
open const ls_bit64 VREG_BLOCK_BYTES = 65536;   // VREG_CAP * 8

// 把一块每函数 vreg 附属表从 old_cap 扩到 new_cap（按 8 字节/项）。
// 返回新块地址（数值，与 ls_alloc_p 返回值同为指针值）；分配失败返回 0（调用方保留旧块）。
ls_bit64 vreg_block_grow(ls_bit64 old, ls_bit64 old_cap, ls_bit64 new_cap){
    ls_bit64 new_bytes = new_cap * 8;
    ls_bit64 np = ls_alloc_p(new_bytes);
    or (np == 0) { return 0; };
    or (old != 0) {
        or (old_cap > 0) { ls_memcpy(np, old, old_cap * 8); };
    };
    ls_bit64 *r[] = np;
    return r[0];
}

// grow_arr_p —— PERSISTENT 层版本的 grow_arr（P2 逐层切换）
//   grow_arr 内部用 ls_alloc（TRANSIENT），PERSISTENT 层的数组扩容
//   若走它就会悄悄掉到 TRANSIENT 层，生命周期立刻错乱
//   （实测：type_name_ptrs 扩容后成 0，tns_add 写 0x1 段错误）
// ------------------------------------------------------------
ls_mem *grow_arr_p(ls_bit64 *old, ls_bit64 old_bytes, ls_bit64 new_bytes){
    ls_bit64 ov = old;
    ls_mem *np = ls_alloc_p(new_bytes);
    ls_bit64 npv = np;
    or (ov != 0 && old_bytes > 0) {
        ls_memcpy(npv, ov, old_bytes);
    };
    or (new_bytes > old_bytes) {
        ls_memset(npv + old_bytes, 0, new_bytes - old_bytes);
    };
    return np;
}

ls_bit64 ensure_cap(Parser *p){
    or (p.tok_count < p.tok_cap) { return 0; };
    ls_bit64 old_cap = p.tok_cap;
    ls_bit64 new_cap = old_cap * 2;
    ls_bit64 old_bytes = old_cap * 8;
    ls_bit64 new_bytes = new_cap * 8;

    // 自举坑：p.f = grow_arr(p.f,..) 在 h1→h2 会算错源地址（取到成员槽位地址）。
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
    newp[0] = grow_arr_s(oldp[0], old_bytes, new_bytes);
    newp[1] = grow_arr_s(oldp[1], old_bytes, new_bytes);
    newp[2] = grow_arr_s(oldp[2], old_bytes, new_bytes);
    newp[3] = grow_arr_s(oldp[3], old_bytes, new_bytes);
    newp[4] = grow_arr_s(oldp[4], old_bytes, new_bytes);
    newp[5] = grow_arr_s(oldp[5], old_bytes, new_bytes);
    newp[6] = grow_arr_s(oldp[6], old_bytes, new_bytes);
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

// ===========================================================
// 追加 Token（8 参数）
// ============================================================
ls_bit64 push_token(Parser *p, ls_bit64 kind, ls_bit64 offset,
                    ls_bit64 line, ls_bit64 col, ls_bit64 int_val){
    ensure_cap(p);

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

ls_bit64 set_token_str(Parser *p, ls_bit64 idx, ls_bit64 str_ptr, ls_bit64 str_len){
    // 同上：走指针自增，避开 h1 下标折叠
    tok_store_at(p.tok_str_ptr, idx, str_ptr);
    tok_store_at(p.tok_str_len, idx, str_len);
    return 0;
}

// ============================================================
// 错误
// ============================================================
ls_bit64 set_error(Parser *p, ls_bit64 line, ls_bit64 col,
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
// v2.0：带「正确写法示例」的报错（C 版 set_error_ex 的 .ls 实现）
//   msg / hint 都是 (ptr, len)；len 传 0 表示「没有 hint」
//   ⚠️ 只在 status == 0 时生效（与 set_error 一致：只记第一个错误）
ls_bit64 set_error_ex(Parser *p, ls_bit64 line, ls_bit64 col,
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

// ============================================================
// 跳过空白和注释（字符码判断，不是 TokenKind）
// ============================================================
ls_bit64 skip_ws_and_comments(Parser *p){
    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (is_space(c)) {
            or (c == 10) {                     /* '\n' */
                p.line = p.line + 1;
                p.col = 1;
            };
            or (c != 10) {
                p.col = p.col + 1;
            };
            p.pos = p.pos + 1;
        };

        or (!is_space(c)) {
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
                    };
                };
                or (c2 == 42) {                /* '*' ：块注释 */
                    p.pos = p.pos + 2;
                    p.col = p.col + 2;
                    loop (; p.pos < p.src_len ; ; ;) {
                        ls_bit64 cc_x6079 = ls_char_at(p.src, p.pos);
                        or (cc_x6079 == 10) {        /* '\n' */
                            p.pos = p.pos + 1;
                            p.line = p.line + 1;
                            p.col = 1;
                        };
                        or (cc_x6079 != 10) {
                            or (cc_x6079 == 42) {    /* '*' */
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
                    };
                };
                or (c2 != 47 && c2 != 42) {
                    loopStop;
                };
            };
            or (c != 47) {
                loopStop;
            };
        };
    };
    return 0;
}


// ============================================================
// 扫描标识符
// ============================================================
ls_bit64 scan_ident(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;

    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (!is_alnum(c)) { loopStop; };
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    };
    ls_bit64 n = p.pos - start;

    ls_bit64 buf = ls_alloc(n + 1);
    ls_memcpy(buf, p.src + start, n);

    ls_bit64 k = classify_word(p.src, start, n);
    push_token(p, k, start, sline, scol, 0);
    set_token_str(p, p.tok_count - 1, buf, n);
    return 0;
}

// ============================================================
// 扫描数字（字符码判断）
// ============================================================
ls_bit64 scan_number(Parser *p){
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
                or (!is_hex_digit(cc)) { loopStop; };
                ls_bit64 d = 0;
                or (cc >= 48 && cc <= 57) { d = cc - 48; };      /* '0'-'9' */
                or (cc >= 97 && cc <= 102) { d = cc - 97 + 10; }; /* 'a'-'f' */
                or (cc >= 65 && cc <= 70) { d = cc - 65 + 10; };  /* 'A'-'F' */
                val = val * 16 + d;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
            push_token(p, (ls_bit64)TOK_INT_LIT, start, sline, scol, val);
            return 0;
        };
        or (c1 == 88) {                /* 'X' */
            p.pos = p.pos + 2;
            p.col = p.col + 2;
            loop (; p.pos < p.src_len ; ; ;) {
                ls_bit64 cc_x6170 = ls_char_at(p.src, p.pos);
                or (!is_hex_digit(cc_x6170)) { loopStop; };
                ls_bit64 d_x6172 = 0;
                or (cc_x6170 >= 48 && cc_x6170 <= 57) { d_x6172 = cc_x6170 - 48; };
                or (cc_x6170 >= 97 && cc_x6170 <= 102) { d_x6172 = cc_x6170 - 97 + 10; };
                or (cc_x6170 >= 65 && cc_x6170 <= 70) { d_x6172 = cc_x6170 - 65 + 10; };
                val = val * 16 + d_x6172;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
            push_token(p, (ls_bit64)TOK_INT_LIT, start, sline, scol, val);
            return 0;
        };
    };

    loop (; p.pos < p.src_len ; ; ;) {
        ls_bit64 cc_x6186 = ls_char_at(p.src, p.pos);
        or (!is_digit(cc_x6186)) { loopStop; };
        val = val * 10 + (cc_x6186 - 48);    /* '0' */
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    };

    ls_bit64 is_float = 0;
    ls_bit64 cn = ls_char_at(p.src, p.pos);
    or (cn == 46) {                    /* '.' */
        ls_bit64 cn2 = ls_char_at(p.src, p.pos + 1);
        or (is_digit(cn2)) {
            is_float = 1;
            p.pos = p.pos + 1;
            p.col = p.col + 1;
            loop (; p.pos < p.src_len ; ; ;) {
                ls_bit64 cf = ls_char_at(p.src, p.pos);
                or (!is_digit(cf)) { loopStop; };
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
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
            or (!is_digit(cd)) { loopStop; };
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
    };

    or (is_float == 1) {
        ls_bit64 n = p.pos - start;
        ls_bit64 buf = ls_alloc(n + 1);
        ls_memcpy(buf, p.src + start, n);
        push_token(p, (ls_bit64)TOK_FLOAT_LIT, start, sline, scol, 0);
        set_token_str(p, p.tok_count - 1, buf, n);
    };
    or (is_float == 0) {
        push_token(p, (ls_bit64)TOK_INT_LIT, start, sline, scol, val);
    };
    return 0;
}




// ============================================================
// 扫描字符串（字符码判断）
// ============================================================
ls_bit64 scan_string(Parser *p){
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
    };
    ls_bit64 content_len = p.pos - content_start;

    p.pos = p.pos + 1;
    p.col = p.col + 1;

    // 逐字节写 buffer（转义展开，对齐 C 版 lexer）
    ls_bit64 buf = ls_alloc(content_len + 1);
    ls_bit64 si = 0;
    ls_bit64 di = 0;
    loop (; si < content_len ; ; ;) {
        ls_bit64 c_x6278 = ls_char_at(p.src, content_start + si);
        ls_bit64 known = 0;
        or (c_x6278 == 92) {
            or (si + 1 < content_len) {
                ls_bit64 nc = ls_char_at(p.src, content_start + si + 1);
                or (nc == 110) {
                    // \n → 0x0A
                    ls_bit64 tmp = ls_alloc(8);
                    ls_bit64 *tp[] = tmp;
                    tp[0] = 10;
                    ls_memcpy(buf + di, tmp, 1);


                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 116) {
                    // \t → 0x09
                    ls_bit64 tmp_x6295 = ls_alloc(8);
                    ls_bit64 *tp_x6296[] = tmp_x6295;
                    tp_x6296[0] = 9;
                    ls_memcpy(buf + di, tmp_x6295, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 114) {
                    // \r → 0x0D
                    ls_bit64 tmp_x6303 = ls_alloc(8);
                    ls_bit64 *tp_x6304[] = tmp_x6303;
                    tp_x6304[0] = 13;
                    ls_memcpy(buf + di, tmp_x6303, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 34) {
                    // \" → 0x22
                    ls_bit64 tmp_x6311 = ls_alloc(8);
                    ls_bit64 *tp_x6312[] = tmp_x6311;
                    tp_x6312[0] = 34;
                    ls_memcpy(buf + di, tmp_x6311, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 92) {
                    // \\ → 0x5C
                    ls_bit64 tmp_x6319 = ls_alloc(8);
                    ls_bit64 *tp_x6320[] = tmp_x6319;
                    tp_x6320[0] = 92;
                    ls_memcpy(buf + di, tmp_x6319, 1);
                    di = di + 1; si = si + 2; known = 1;
                };
            };
            or (known == 0) {
                ls_memcpy(buf + di, p.src + content_start + si, 1);
                di = di + 1;
                si = si + 1;
            };
        };
        or (c_x6278 != 92) {
            ls_memcpy(buf + di, p.src + content_start + si, 1);
            di = di + 1;
            si = si + 1;
        };
    };

    push_token(p, (ls_bit64)TOK_STRING_LIT, start, sline, scol, 0);
    set_token_str(p, p.tok_count - 1, buf, di);
    return 0;
}





// ============================================================
// 契约守门员：只放行三种契约写法，其余一律报错
//
// 前字符（@ 前一字节）：
//   ' '        空格  → 契约开始，合法
//   '\'       '\'   → 转义，跳过，不是契约
//   '/'         '/'   → 注释，跳过，不是契约
//   字母/下划线/数字 → 非法（连山没有用 @ 命名变量的习惯）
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
ls_bit64 scan_at_guard(Parser *p, ls_bit64 start, ls_bit64 sline, ls_bit64 scol){
    ls_bit64 src = p.src;
    ls_bit64 pos = p.pos;

    // ------------------------------------------------------------
    // 契约守门员（爸爸 2026-11-11 18:36 定稿）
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
        push_token(p, (ls_bit64)TOK_AT, start, sline, scol, 0);
        p.pos = pos + 1; p.col = p.col + 1;
        return 0;
    };

    // 2、@(字母|下划线) → 继续判 return / 函数契约
    or (is_alpha(n1)) {
        // 取名字（字母/数字/下划线）
        ls_bit64 j = pos + 1;
        loop (; is_alnum(ls_char_at(src, j)) ; ; ;) { j = j + 1; };
        ls_bit64 nlen = j - (pos + 1);
        ls_bit64 after = ls_char_at(src, j);

        // 2a、@return + 空白/结束 → 返回契约
        or (str_eq(src + pos + 1, nlen, lit_ptr("return"), 6) == 1 && nlen == 6) {
            or (is_space(after) || after == 0) {
                push_token(p, (ls_bit64)TOK_AT, start, sline, scol, 0);
                p.pos = pos + 1; p.col = p.col + 1;
                return 0;
            };
        };

        // 2b、@名字( → 函数契约
        or (after == 40) {
            push_token(p, (ls_bit64)TOK_AT, start, sline, scol, 0);
            p.pos = pos + 1; p.col = p.col + 1;
            return 0;
        };
    };

    // 3、其余形态（@后是数字/符号/空白等）→ 不是契约，跳过当普通语法
    p.pos = pos + 1; p.col = p.col + 1;
    return 0;
}

ls_bit64 scan_at_guard(Parser *p, ls_bit64 start, ls_bit64 sline, ls_bit64 scol);
ls_bit64 scan_operator(Parser *p){
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;


    ls_bit64 c = ls_char_at(p.src, p.pos);
    ls_bit64 c2 = ls_char_at(p.src, p.pos + 1);

    or (c == 40)  { push_token(p, (ls_bit64)TOK_LPAREN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '(' */
    or (c == 41)  { push_token(p, (ls_bit64)TOK_RPAREN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* ')' */
    or (c == 123) { push_token(p, (ls_bit64)TOK_LBRACE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '{' */
    or (c == 125) { push_token(p, (ls_bit64)TOK_RBRACE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '}' */
    or (c == 91)  { push_token(p, (ls_bit64)TOK_LBRACKET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* '[' */
    or (c == 93)  { push_token(p, (ls_bit64)TOK_RBRACKET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* ']' */
    or (c == 59)  { push_token(p, (ls_bit64)TOK_SEMI, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* ';' */
    or (c == 44)  { push_token(p, (ls_bit64)TOK_COMMA, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ',' */
    or (c == 46)  { push_token(p, (ls_bit64)TOK_DOT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };      /* '.' */
    or (c == 58)  { push_token(p, (ls_bit64)TOK_COLON, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ':' */
    or (c == 64)  { return scan_at_guard(p, start, sline, scol); };                                                        /* '@' */
    or (c == 43)  {                                                                                                        /* '+' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_PLUS_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        push_token(p, (ls_bit64)TOK_PLUS, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 42)  {                                                                                                        /* '*' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_STAR_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        push_token(p, (ls_bit64)TOK_STAR, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 47)  {                                                                                                        /* '/' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_SLASH_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        push_token(p, (ls_bit64)TOK_SLASH, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 37)  {                                                                                                        /* '%' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_PERCENT_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        push_token(p, (ls_bit64)TOK_PERCENT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 94)  { push_token(p, (ls_bit64)TOK_CARET, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '^' */
    or (c == 126) { push_token(p, (ls_bit64)TOK_TILDE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '~' */

    or (c == 45) {                                                                                                         /* '-' */
        or (c2 == 62) { push_token(p, (ls_bit64)TOK_ARROW, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };         /* '>' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_MINUS_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        push_token(p, (ls_bit64)TOK_MINUS, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 61) {                                                                                                         /* '=' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_EQ, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        push_token(p, (ls_bit64)TOK_ASSIGN, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 33) {                                                                                                         /* '!' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_NE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        push_token(p, (ls_bit64)TOK_NOT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 60) {                                                                                                         /* '<' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_LE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 60) { push_token(p, (ls_bit64)TOK_SHL, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '<' */
        push_token(p, (ls_bit64)TOK_LT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 62) {                                                                                                         /* '>' */
        or (c2 == 61) { push_token(p, (ls_bit64)TOK_GE, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 62) { push_token(p, (ls_bit64)TOK_SHR, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '>' */
        push_token(p, (ls_bit64)TOK_GT, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 38) {                                                                                                         /* '&' */
        or (c2 == 38) { push_token(p, (ls_bit64)TOK_AND, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '&' */
        push_token(p, (ls_bit64)TOK_AMP, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 124) {                                                                                                        /* '|' */
        or (c2 == 124) { push_token(p, (ls_bit64)TOK_OR, start, sline, scol, 0); p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '|' */
        push_token(p, (ls_bit64)TOK_PIPE, start, sline, scol, 0); p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };

    set_error(p, sline, scol, lit_ptr("unexpected character"), 20);
    p.pos = p.pos + 1;
    p.col = p.col + 1;
    return 0;
}




// ============================================================
// tokenize 主循环
// ============================================================
ls_bit64 tokenize(Parser *p){
    loop (; p.pos < p.src_len ; ; ;) {
        skip_ws_and_comments(p);
        or (p.pos >= p.src_len) { loopStop; };
        or (p.status != 0) { loopStop; };

        ls_bit64 c = ls_char_at(p.src, p.pos);
        or (is_alpha(c)) { scan_ident(p); };
        or (is_digit(c)) { scan_number(p); };
        or (c == 34)     { scan_string(p); };            /* '"' */
        or (!is_alpha(c) && !is_digit(c) && c != 34) { scan_operator(p); };
    };
    return 0;
}

// ============================================================
// AST 扩容
// ============================================================
ls_bit64 ast_ensure_cap(Parser *p){
    or (p.ast_count < p.ast_cap) { return 0; };
    ls_bit64 ncap = p.ast_cap * 2;
    ls_bit64 old_bytes = p.ast_cap * 8;
    ls_bit64 nbytes = ncap * 8;

    p.ast_kind       = grow_arr_p(p.ast_kind,       old_bytes, nbytes);
    p.ast_line       = grow_arr_p(p.ast_line,       old_bytes, nbytes);
    p.ast_col        = grow_arr_p(p.ast_col,        old_bytes, nbytes);
    p.ast_name_ptr   = grow_arr_p(p.ast_name_ptr,   old_bytes, nbytes);
    p.ast_name_len   = grow_arr_p(p.ast_name_len,   old_bytes, nbytes);
    p.ast_child1     = grow_arr_p(p.ast_child1,     old_bytes, nbytes);
    p.ast_child2     = grow_arr_p(p.ast_child2,     old_bytes, nbytes);
    p.ast_child3     = grow_arr_p(p.ast_child3,     old_bytes, nbytes);
    p.ast_child4     = grow_arr_p(p.ast_child4,     old_bytes, nbytes);
    p.ast_child5     = grow_arr_p(p.ast_child5,     old_bytes, nbytes);
    p.ast_int        = grow_arr_p(p.ast_int,        old_bytes, nbytes);
    p.ast_op         = grow_arr_p(p.ast_op,         old_bytes, nbytes);
    p.ast_flags      = grow_arr_p(p.ast_flags,      old_bytes, nbytes);

    p.ast_children_start = grow_arr_p(p.ast_children_start, old_bytes, nbytes);
    p.ast_children_count = grow_arr_p(p.ast_children_count, old_bytes, nbytes);
    p.ast_children_cap_per = grow_arr_p(p.ast_children_cap_per, old_bytes, nbytes);

    p.ast_array_dims_start = grow_arr_p(p.ast_array_dims_start, old_bytes, nbytes);
    p.ast_n_dims = grow_arr_p(p.ast_n_dims, old_bytes, nbytes);
    p.ast_array_size = grow_arr_p(p.ast_array_size, old_bytes, nbytes);

    p.func_req_start = grow_arr_p(p.func_req_start, old_bytes, nbytes);
    p.func_req_count = grow_arr_p(p.func_req_count, old_bytes, nbytes);
    p.ast_cap = ncap;
    return 0;
}

// ============================================================
// AST 节点创建 / 填充
// ============================================================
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

ls_bit64 ast_set_name(Parser *p, ls_bit64 id, ls_bit64 ptr, ls_bit64 len){
    ls_bit64 *anp[] = p.ast_name_ptr;
    ls_bit64 *anl[] = p.ast_name_len;
    anp[id] = ptr;
    anl[id] = len;
    return 0;
}
ls_bit64 ast_set_int(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *ai[] = p.ast_int;
    ai[id] = v;
    return 0;
}
ls_bit64 ast_set_op(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *ao[] = p.ast_op;
    ao[id] = v;
    return 0;
}
ls_bit64 ast_set_flags(Parser *p, ls_bit64 id, ls_bit64 v){
    ls_bit64 *af[] = p.ast_flags;
    af[id] = v;
    return 0;
}
// ============================================================
// AST 数组维度读写
// ============================================================

// 设置节点第 k 维大小（k = 0..7）
// 如果块未分配，分配 64 字节并清零
// 自举坑：这里必须用真实的指针形参接收基址再下标记。
//   写 `ls_bit64 aads[] = p.ast_array_dims_start;` 在 h1 里编译出的地址算式是
//   imul(0, id) + base，永远落在 ast_array_dims_start[0]；
//   写 `ast_set_array_dim(p, id, k, 0)` 这种字面量下标时同样会被常量折叠成 0，
//   于是数组名指针下标记一路退化成「永远第 0 项」。
ls_bit64 ast_store_at(ls_bit64 base, ls_bit64 k, ls_bit64 v){
    ls_bit64 *b[] = base;
    b[k] = v;
    return 0;
}
ls_bit64 ast_load_at(ls_bit64 base, ls_bit64 k){
    ls_bit64 *b[] = base;
    return b[k];
}
ls_bit64 ast_set_array_dim(Parser *p, ls_bit64 id, ls_bit64 k, ls_bit64 v){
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
        };
    };
    ast_store_at(base, k, v);
    return 0;
}

// 设置维度数
ls_bit64 ast_set_n_dims(Parser *p, ls_bit64 id, ls_bit64 n){
    ls_bit64 *ands[] = p.ast_n_dims;
    ands[id] = n;
    return 0;
}

// 设置 array_size（各维乘积）
ls_bit64 ast_set_array_size(Parser *p, ls_bit64 id, ls_bit64 sz){
    ls_bit64 *asz[] = p.ast_array_size;
    asz[id] = sz;
    return 0;
}

// 读维度数
ls_bit64 ast_get_n_dims(Parser *p, ls_bit64 id){
    ls_bit64 *ands[] = p.ast_n_dims;
    return ands[id];
}

// 读第 k 维大小
ls_bit64 ast_get_array_dim(Parser *p, ls_bit64 id, ls_bit64 k){
    or (k < 0 || k >= 8) { return 0; };
    ls_bit64 *adims[] = p.ast_array_dims_start;
    ls_bit64 block = adims[id];
    or (block == 0) { return 0; };
    return ast_load_at(block, k);
}

// 读变量声明的 is_const（flags bit0）
ls_bit64 ast_get_is_const(Parser *p, ls_bit64 id){
    return get_ast_flags(p, id) & AST_FLAG_VAR_IS_CONST;
}

// 读 array_size
ls_bit64 ast_get_array_size(Parser *p, ls_bit64 id){
    ls_bit64 *asz[] = p.ast_array_size;
    return asz[id];
}

// ============================================================
// AST 数组维度读写
// ============================================================

// 设置节点的数组维度：
//   n_dims：维度数（0 = 非数组，1-8）
//   dims[]：各维大小
//   array_size：各维乘积
ls_bit64 ast_set_array_dims(Parser *p, ls_bit64 id,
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
    };

    ls_bit64 *adims_x6757[] = p.ast_array_dims_start;
    ls_bit64 *andims_x6758[] = p.ast_n_dims;
    ls_bit64 *asz_x6759[] = p.ast_array_size;
    adims_x6757[id] = block;
    andims_x6758[id] = n_dims;
    asz_x6759[id] = array_size;
    return 0;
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
ls_bit64 get_ast_child3(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child3;
    return a[id];
}
ls_bit64 get_ast_child4(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child4;
    return a[id];
}
ls_bit64 ast_set_child5(Parser *p, ls_bit64 id, ls_bit64 c){
    ls_bit64 *a5[] = p.ast_child5;
    a5[id] = c;
    return 0;
}
ls_bit64 get_ast_child5(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child5;
    return a[id];
}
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
        ls_bit64 np2 = ls_alloc(new_cap * 8);
        ls_memcpy(np2, acs[id], acc[id] * 8);
        acs[id] = np2;
        acp[id] = new_cap;
    };

    ls_bit64 *ptr[] = acs[id];
    ptr[acc[id]] = child;
    acc[id] = acc[id] + 1;
    return 0;
}

ls_bit64 ast_child(Parser *p, ls_bit64 id, ls_bit64 i){
    ls_bit64 *acs[] = p.ast_children_start;
    ls_bit64 *acc[] = p.ast_children_count;
    or (i >= acc[id]) { return 0; };
    ls_bit64 *ptr[] = acs[id];
    return ptr[i];
}
ls_bit64 ast_child_count(Parser *p, ls_bit64 id){
    ls_bit64 *acc[] = p.ast_children_count;
    return acc[id];
}

// ============================================================
// AST getter
// ============================================================
ls_bit64 get_ast_line(Parser *p, ls_bit64 id){
    ls_bit64 a[] = p.ast_line;
    return a[id];
}
ls_bit64 get_ast_col(Parser *p, ls_bit64 id){
    ls_bit64 a[] = p.ast_col;
    return a[id];
}
ls_bit64 get_ast_kind(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_kind;
    return a[id];
}
ls_bit64 get_ast_name_ptr(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_name_ptr;
    return a[id];
}
ls_bit64 get_ast_name_len(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_name_len;
    return a[id];
}
ls_bit64 get_ast_child1(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child1;
    return a[id];
}
ls_bit64 get_ast_child2(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_child2;
    return a[id];
}
ls_bit64 get_ast_int(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_int;
    return a[id];
}
ls_bit64 get_ast_op(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_op;
    return a[id];
}
ls_bit64 get_ast_flags(Parser *p, ls_bit64 id);

ls_bit64 get_ast_flags(Parser *p, ls_bit64 id){
    ls_bit64 *a[] = p.ast_flags;
    return a[id];
}

// ============================================================
// Token 当前 / 前进
// ============================================================
ls_bit64 cur_kind(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return get_tok_kind(p, p.tok_pos);
}
ls_bit64 cur_line(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return get_tok_line(p, p.tok_pos);
}
ls_bit64 cur_col(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return get_tok_col(p, p.tok_pos);
}
ls_bit64 cur_int(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return get_tok_int(p, p.tok_pos);
}
ls_bit64 cur_str_ptr(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };

    return get_tok_str_ptr(p, p.tok_pos);
}
ls_bit64 cur_str_len(Parser *p){
    or (p.tok_pos >= p.tok_count) { return 0; };
    return get_tok_str_len(p, p.tok_pos);
}
ls_bit64 peek_kind(Parser *p, ls_bit64 off){
    ls_bit64 idx = p.tok_pos + off;
    or (idx >= p.tok_count) { return 0; };
    return get_tok_kind(p, idx);
}
ls_bit64 advance(Parser *p){
    or (p.tok_pos < p.tok_count) { p.tok_pos = p.tok_pos + 1; };
    return 0;
}
ls_bit64 expect(Parser *p, ls_bit64 kind, ls_bit64 msg, ls_bit64 msglen){
    or (cur_kind(p) != kind) {
        set_error(p, cur_line(p), cur_col(p), msg, msglen);
        return 0;
    };
    advance(p);
    return 1;
}

// ============================================================
// 表达式解析（前置声明）
// ============================================================
ls_bit64 parse_assignment(Parser *p);
ls_bit64 parse_logic_or(Parser *p);
ls_bit64 parse_logic_and(Parser *p);
ls_bit64 parse_bit_or(Parser *p);
ls_bit64 parse_bit_xor(Parser *p);
ls_bit64 parse_bit_and(Parser *p);
ls_bit64 parse_equality(Parser *p);
ls_bit64 parse_comparison(Parser *p);
ls_bit64 parse_shift(Parser *p);
ls_bit64 parse_additive(Parser *p);
ls_bit64 parse_multiplicative(Parser *p);
ls_bit64 parse_unary(Parser *p);
ls_bit64 parse_postfix(Parser *p);
ls_bit64 parse_primary(Parser *p);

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
ls_bit64 arg_has_expr(Parser *p, ls_bit64 arg_id){
    or (arg_id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, arg_id);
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

// 函数协议 @名(传参列表)
//   用户写： @funA(x)      @funB(a, b)      @Cc(a != 0, b)
//   AST 槽位：child1 = callee(IDENT)，child2 = AST_BLOCK（传参列表）
//             ast_int = 传参个数
//             bit10 = 有传参折叠不了需运行期守卫
//             bit11 = 传参中有表达式（全无 → 打印 + 穿透）
ls_bit64 parse_call_contract(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);   // 消费 '@'

    or (cur_kind(p) != TOK_IDENT) {
        set_error_ex(p, line, col,
                     lit_ptr("语句级的 @ 后必须是函数名"), 36,
                     lit_ptr("正确写法：@funA(x)；return 后用 return @(条件);"), 57);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    or (cur_kind(p) != TOK_LPAREN) {
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("@函数名 后必须紧跟 '('"), 30,
                     lit_ptr("正确写法：@funA(x) 或 @funA(a, b)"), 39);
        return 0;
    };
    advance(p);   // '('

    // 传参列表
    ls_bit64 args_blk = ast_new(p, (ls_bit64)AST_BLOCK, line, col);
    ls_bit64 has_expr = 0;
    ls_bit64 n_args = 0;

    or (cur_kind(p) == TOK_RPAREN) {
        set_error_ex(p, line, col,
                     lit_ptr("函数协议必须至少有一个传参"), 39,
                     lit_ptr("协议的目的是检查输入传参，零传参无意义"), 57);
        return 0;
    };

    loop (; cur_kind(p) != TOK_RPAREN && cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 arg = parse_expr(p);
        or (arg == 0) { return 0; };
        ast_add_child(p, args_blk, arg);
        n_args = n_args + 1;
        or (arg_has_expr(p, arg) == 1) { has_expr = 1; };
        // 分隔：逗号 → 吃掉落；右括号 → 结束；其它 → 报错
        ls_bit64 ck = cur_kind(p);
        or (ck == TOK_COMMA) { advance(p); };
        ls_bit64 bad = 0;
        or (ck != TOK_COMMA) { bad = 1; };
        or (ck == TOK_RPAREN) { bad = 0; };
        or (bad == 1) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("expected ')'"), 10);
            return 0;
        };
    };
    or (cur_kind(p) != TOK_RPAREN) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected ')'"), 10);
        return 0;
    };
    advance(p);   // ')'

    /* callee 节点（独立 IDENT，供 IR 取函数名） */
    ls_bit64 callee = ast_new(p, (ls_bit64)AST_IDENT, line, col);
    ast_set_name(p, callee, name_ptr, name_len);

    ls_bit64 nid = ast_new(p, (ls_bit64)AST_CALL_CONTRACT, line, col);
    ast_set_name(p, nid, name_ptr, name_len);
    ast_set_child1(p, nid, callee);
    ast_set_child2(p, nid, args_blk);
    ast_set_int(p, nid, n_args);
    ast_set_flags(p, nid, (ls_bit64)AST_FLAG_CONTRACT_RUNTIME);
    or (has_expr == 1) { ast_set_flags(p, nid, (ls_bit64)AST_FLAG_CONTRACT_HAS_EXPR); };
    return nid;
}

// ------------------------------------------------------------
// 契约独立解析区（横向分解：契约的事在契约区做完，做完就回调用点）
//
//   @funA(a, b)    语句开头 → AST_CALL_CONTRACT   child1=callee, child2=args
//   return @(P);   return 后 → AST_RETURN_CONTRACT child1=P
//   T x = @(P)E;   '=' 后    → AST_VAR_CONTRACT    child1=P, child2=E
// 三者共用 @(P) 解析器；节点都带 AST_FLAG_CONTRACT_RUNTIME
// ------------------------------------------------------------

// @(P)：前提 cur_kind == TOK_AT，只消费 '@' '(' P ')'
ls_bit64 parse_at_cond(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);   // '@'

    or (cur_kind(p) != TOK_LPAREN) {
        set_error_ex(p, line, col,
                     lit_ptr("契约的 @ 后必须紧跟 '('"), 31,
                     lit_ptr("正确写法：@(条件)"), 24);
        return 0;
    };
    advance(p);   // '('
    // 谓词内部禁止再出现 @（嵌套契约无意义）
    or (cur_kind(p) == TOK_AT) {
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("谓词内不能出现 @"), 23,
                     lit_ptr("谓词只能是单一比较或布尔返回函数调用"), 54);
        return 0;
    };
    ls_bit64 cond = parse_expr(p);
    or (cond == 0) { return 0; };
    or (cur_kind(p) != TOK_RPAREN) {
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("契约谓词缺少 ')'"), 22,
                     lit_ptr("正确写法：@(条件)"), 24);
        return 0;
    };
    advance(p);   // ')'
    return cond;
}

// 变量契约：'=' 已消费，cur_kind == TOK_AT
//   T x = @(P)(E);   初始值必须用括号包住
//   T x = @(P);      无初始值（依赖形参）
ls_bit64 parse_contract_var(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col  = cur_col(p);
    ls_bit64 cond = parse_at_cond(p);
    or (cond == 0) { return 0; };

    ls_bit64 init = 0;
    or (cur_kind(p) == TOK_LPAREN) {
        advance(p);
        init = parse_expr(p);
        or (init == 0) { return 0; };
        or (cur_kind(p) != TOK_RPAREN) {
            set_error_ex(p, cur_line(p), cur_col(p),
                         lit_ptr("变量契约的初始值缺少 ')'"), 34,
                         lit_ptr("正确写法：T x = @(条件)(初始值);"), 42);
            return 0;
        };
        advance(p);
    };

    ls_bit64 nid = ast_new(p, (ls_bit64)AST_VAR_CONTRACT, line, col);
    ast_add_child(p, nid, cond);
    or (init != 0) { ast_add_child(p, nid, init); };
    ast_set_flags(p, nid, (ls_bit64)AST_FLAG_CONTRACT_RUNTIME);
    return nid;
}

// ------------------------------------------------------------
// return 之后的 @ 分派（爸爸 2026-11-11 18:22 定）
//
//   return @(        → 返回契约 AST_RETURN_CONTRACT
//   return @字母...  → 函数契约 AST_CALL_CONTRACT（当 return 的表达式用）
//   其它             → 报错
//
// 守门员已在 lexer 层保证：@ 后只可能是 '(' 或字母/下划线开头的名字。
// 所以这里只需要两种分支。
// ------------------------------------------------------------
// 返回契约：已消费 return，cur_kind == TOK_AT
ls_bit64 parse_contract_return(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col  = cur_col(p);

    or (peek_kind(p, 1) == TOK_IDENT) {
        // return @funA(...) —— 函数契约当返回值
        ls_bit64 cc = parse_call_contract(p);
        or (cc == 0) { return 0; };
        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
        ls_bit64 rn = ast_new(p, (ls_bit64)AST_RETURN, line, col);
        ast_set_child1(p, rn, cc);
        return rn;
    };

    ls_bit64 cond = parse_at_cond(p);
    or (cond == 0) { return 0; };
    or (cur_kind(p) != TOK_SEMI) {
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("返回契约后必须紧跟 ';'"), 31,
                     lit_ptr("正确写法：return @(条件);"), 32);
        return 0;
    };
    advance(p);   // ';'
    ls_bit64 nid = ast_new(p, (ls_bit64)AST_RETURN_CONTRACT, line, col);
    ast_add_child(p, nid, cond);
    ast_set_flags(p, nid, (ls_bit64)AST_FLAG_CONTRACT_RUNTIME);
    return nid;
}

ls_bit64 parse_call(Parser *p, ls_bit64 callee);
ls_bit64 parse_type(Parser *p);

ls_bit64 parse_int_lit(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 v = cur_int(p);
    advance(p);
    ls_bit64 id = ast_new(p, (ls_bit64)AST_INT_LIT, line, col);
    ast_set_int(p, id, v);
    return id;
}

ls_bit64 parse_ident_node(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 ptr = cur_str_ptr(p);
    ls_bit64 len = cur_str_len(p);
    advance(p);
    ls_bit64 id = ast_new(p, (ls_bit64)AST_IDENT, line, col);
    ast_set_name(p, id, ptr, len);
    return id;
}

ls_bit64 parse_expr(Parser *p){
    return parse_assignment(p);
}

ls_bit64 parse_assignment(Parser *p){
    ls_bit64 lhs = parse_logic_or(p);
    or (lhs == 0) { return 0; };
    ls_bit64 k = cur_kind(p);
    ls_bit64 op = 0;
    or (k == TOK_ASSIGN) { op = (ls_bit64)AST_OP_ASSIGN; };
    or (k == TOK_PLUS_ASSIGN) { op = (ls_bit64)AST_OP_ADD_ASSIGN; };
    or (k == TOK_MINUS_ASSIGN) { op = (ls_bit64)AST_OP_SUB_ASSIGN; };
    or (k == TOK_STAR_ASSIGN) { op = (ls_bit64)AST_OP_MUL_ASSIGN; };
    or (k == TOK_SLASH_ASSIGN) { op = (ls_bit64)AST_OP_DIV_ASSIGN; };
    or (k == TOK_PERCENT_ASSIGN) { op = (ls_bit64)AST_OP_MOD_ASSIGN; };
    or (k == TOK_AMP_ASSIGN) { op = (ls_bit64)AST_OP_AND_ASSIGN; };
    or (k == TOK_PIPE_ASSIGN) { op = (ls_bit64)AST_OP_OR_ASSIGN; };
    or (k == TOK_CARET_ASSIGN) { op = (ls_bit64)AST_OP_XOR_ASSIGN; };
    or (k == TOK_SHL_ASSIGN) { op = (ls_bit64)AST_OP_SHL_ASSIGN; };
    or (k == TOK_SHR_ASSIGN) { op = (ls_bit64)AST_OP_SHR_ASSIGN; };
    or (op == 0) { return lhs; };
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);
    ls_bit64 rhs = parse_assignment(p);
    or (rhs == 0) { return 0; };

    // ★ 禁止自赋值：x = x;  （对齐 C 侧 parser.c parse_assignment）
    //   连山代码生成对「源和目标是同一个变量」会破坏值，
    //   所以在语法层直接拒绝，要求拆成两步。
    //   ★ 复合赋值合法（爸爸 2026-11-12 定）：
    //     x += x / x -= x / x *= x / x /= x 都允许 —— 走另一条代码生成路径，
    //     先读旧值算再写回，不破坏值。
    or (op == AST_OP_ASSIGN) {
        or (get_ast_kind(p, lhs) == AST_IDENT) {
            or (get_ast_kind(p, rhs) == AST_IDENT) {
                ls_bit64 ln_ptr = get_ast_name_ptr(p, lhs);
                ls_bit64 ln_len = get_ast_name_len(p, lhs);
                ls_bit64 rn_ptr = get_ast_name_ptr(p, rhs);
                ls_bit64 rn_len = get_ast_name_len(p, rhs);
                or (ln_len == rn_len) {
                    or (str_eq(ln_ptr, ln_len, rn_ptr, rn_len) == 1) {
                        set_error(p, line, col,
                            lit_ptr("自赋值非法：左右两侧是同一个变量，连山会破坏其值。请拆成两步（先算到临时变量再赋值）"), 126);
                        return 0;
                    };
                };
            };
        };
    };

    ls_bit64 nid = ast_new(p, (ls_bit64)AST_ASSIGN, line, col);
    ast_set_op(p, nid, op);
    ast_set_child1(p, nid, lhs);
    ast_set_child2(p, nid, rhs);
    return nid;
}

ls_bit64 parse_logic_or(Parser *p){
    ls_bit64 lhs = parse_logic_and(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (cur_kind(p) != TOK_OR) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_logic_and(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_LOR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_logic_and(Parser *p){
    ls_bit64 lhs = parse_bit_or(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (cur_kind(p) != TOK_AND) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_bit_or(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_LAND);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_or(Parser *p){
    ls_bit64 lhs = parse_bit_xor(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (cur_kind(p) != TOK_PIPE) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_bit_xor(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_OR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_xor(Parser *p){
    ls_bit64 lhs = parse_bit_and(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (cur_kind(p) != TOK_CARET) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_bit_and(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_XOR);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_and(Parser *p){
    ls_bit64 lhs = parse_equality(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        or (cur_kind(p) != TOK_AMP) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_equality(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_AND);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_equality(Parser *p){
    ls_bit64 lhs = parse_comparison(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_EQ) { op = (ls_bit64)AST_OP_EQ; };
        or (k == TOK_NE) { op = (ls_bit64)AST_OP_NE; };
        or (op == 0) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_comparison(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_comparison(Parser *p){
    ls_bit64 lhs = parse_shift(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_LT) { op = (ls_bit64)AST_OP_LT; };
        or (k == TOK_GT) { op = (ls_bit64)AST_OP_GT; };
        or (k == TOK_LE) { op = (ls_bit64)AST_OP_LE; };
        or (k == TOK_GE) { op = (ls_bit64)AST_OP_GE; };
        or (op == 0) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_shift(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_shift(Parser *p){
    ls_bit64 lhs = parse_additive(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_SHL) { op = (ls_bit64)AST_OP_SHL; };
        or (k == TOK_SHR) { op = (ls_bit64)AST_OP_SHR; };
        or (op == 0) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_additive(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_additive(Parser *p){
    ls_bit64 lhs = parse_multiplicative(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_PLUS) { op = (ls_bit64)AST_OP_ADD; };
        or (k == TOK_MINUS) { op = (ls_bit64)AST_OP_SUB; };
        or (op == 0) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_multiplicative(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_multiplicative(Parser *p){
    ls_bit64 lhs = parse_unary(p);
    or (lhs == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        ls_bit64 op = 0;
        or (k == TOK_STAR) {op = (ls_bit64)AST_OP_MUL;};
        or (k == TOK_SLASH) { op = (ls_bit64)AST_OP_DIV; };
        or (k == TOK_PERCENT) { op = (ls_bit64)AST_OP_MOD; };
        or (op == 0) { loopStop; };
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 rhs = parse_unary(p);
        or (rhs == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BINARY, line, col);
        ast_set_op(p, nid, op);
        ast_set_child1(p, nid, lhs);
        ast_set_child2(p, nid, rhs);
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_unary(Parser *p){
    ls_bit64 k = cur_kind(p);

    /* 一元负号 -x */
    or (k == TOK_MINUS) {
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        ls_bit64 operand = parse_unary(p);
        or (operand == 0) { return 0; };
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_UNARY, line, col);
        ast_set_op(p, nid, (ls_bit64)AST_OP_NEG);
        ast_set_child1(p, nid, operand);
        return nid;
    };

    /* 逻辑非 !x */
    or (k == TOK_NOT) {
        ls_bit64 line_x7482 = cur_line(p);
        ls_bit64 col_x7483 = cur_col(p);
        advance(p);
        ls_bit64 operand_x7485 = parse_unary(p);
        or (operand_x7485 == 0) { return 0; };
        ls_bit64 nid_x7487 = ast_new(p, (ls_bit64)AST_UNARY, line_x7482, col_x7483);
        ast_set_op(p, nid_x7487, (ls_bit64)AST_OP_LNOT);
        ast_set_child1(p, nid_x7487, operand_x7485);
        return nid_x7487;
    };

    /* 按位取反 ~x */
    or (k == TOK_TILDE) {
        ls_bit64 line_x7495 = cur_line(p);
        ls_bit64 col_x7496 = cur_col(p);
        advance(p);
        ls_bit64 operand_x7498 = parse_unary(p);
        or (operand_x7498 == 0) { return 0; };
        ls_bit64 nid_x7500 = ast_new(p, (ls_bit64)AST_UNARY, line_x7495, col_x7496);
        ast_set_op(p, nid_x7500, (ls_bit64)AST_OP_NOT);
        ast_set_child1(p, nid_x7500, operand_x7498);
        return nid_x7500;
    };

    /* 解引用 *p：* 后必须紧贴变量名 */
    or (k == TOK_STAR) {
        ls_bit64 line_x7508 = cur_line(p);
        ls_bit64 col_x7509 = cur_col(p);
        advance(p);
        ls_bit64 operand_x7511 = parse_unary(p);
        or (operand_x7511 == 0) { return 0; };
        ls_bit64 nid_x7513 = ast_new(p, (ls_bit64)AST_DEREF, line_x7508, col_x7509);
        ast_set_child1(p, nid_x7513, operand_x7511);
        return nid_x7513;
    };

    /* 取地址 &x */
    or (k == TOK_AMP) {
        ls_bit64 line_x7520 = cur_line(p);
        ls_bit64 col_x7521 = cur_col(p);
        advance(p);
        ls_bit64 operand_x7523 = parse_unary(p);
        or (operand_x7523 == 0) { return 0; };
        ls_bit64 nid_x7525 = ast_new(p, (ls_bit64)AST_ADDR, line_x7520, col_x7521);
        ast_set_child1(p, nid_x7525, operand_x7523);
        return nid_x7525;
    };

    /* sizeof(T) —— 2026-11-17 新增，与 C 侧 / 生产侧一致 */
    or (k == TOK_KW_SIZEOF) {
        ls_bit64 line_x7532 = cur_line(p);
        ls_bit64 col_x7533 = cur_col(p);
        advance(p);
        or (cur_kind(p) != TOK_LPAREN) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("sizeof 后必须跟 '(' ，形如 sizeof(ls_bit64)"), 44);
            return 0;
        };
        advance(p);
        ls_bit64 ttype = parse_type(p);
        or (ttype == 0) { return 0; };
        or (cur_kind(p) != TOK_RPAREN) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("sizeof(...) 缺右括号 ')'"), 26);
            return 0;
        };
        advance(p);
        ls_bit64 nid_x7548 = ast_new(p, (ls_bit64)AST_SIZE_OF, line_x7532, col_x7533);
        ast_set_child1(p, nid_x7548, ttype);
        return nid_x7548;
    };

    return parse_postfix(p);
}

ls_bit64 parse_postfix(Parser *p){
    ls_bit64 e = parse_primary(p);
    or (e == 0) { return 0; };
    loop (; ; ; ;) {
        ls_bit64 k = cur_kind(p);
        or (k == TOK_DOT) {   /* . */
            ls_bit64 line = cur_line(p);
            ls_bit64 col = cur_col(p);
            advance(p);
            or (cur_kind(p) != TOK_IDENT) {
                set_error(p, cur_line(p), cur_col(p), lit_ptr("expected field name"), 19);
                return 0;
            };
            ls_bit64 field_ptr = cur_str_ptr(p);
            ls_bit64 field_len = cur_str_len(p);
            advance(p);
            ls_bit64 mid = ast_new(p, (ls_bit64)AST_MEMBER_ACCESS, line, col);
            ast_set_child1(p, mid, e);
            ast_set_name(p, mid, field_ptr, field_len);
            e = mid;
        };
        or (k == TOK_LBRACKET) {   /* [ */
            ls_bit64 line_x7578 = cur_line(p);
            ls_bit64 col_x7579 = cur_col(p);
            advance(p);
            ls_bit64 idx = parse_expr(p);
            or (idx == 0) { return 0; };
            expect(p, (ls_bit64)TOK_RBRACKET, lit_ptr("expected ']'"), 10);
            ls_bit64 sid = ast_new(p, (ls_bit64)AST_ARRAY_SUBSCRIPT, line_x7578, col_x7579);
            ast_set_child1(p, sid, e);
            ast_set_child2(p, sid, idx);
            e = sid;
        };
        or (k != TOK_DOT && k != TOK_LBRACKET) { loopStop; };
    };
    return e;
}

ls_bit64 parse_call(Parser *p, ls_bit64 callee){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);
    ls_bit64 cid = ast_new(p, (ls_bit64)AST_CALL, line, col);
    ast_set_child1(p, cid, callee);
    loop (; ; ; ;) {
        or (cur_kind(p) == TOK_RPAREN || cur_kind(p) == TOK_EOF) { loopStop; };
        ls_bit64 a = parse_expr(p);
        or (a == 0) { return 0; };
        ast_add_child(p, cid, a);
        or (cur_kind(p) == TOK_COMMA) { advance(p); };
    };
    expect(p, (ls_bit64)TOK_RPAREN, lit_ptr("expected ')'"), 11);
    return cid;
}

ls_bit64 parse_primary(Parser *p){
    ls_bit64 k = cur_kind(p);
    or (k == TOK_INT_LIT) { return parse_int_lit(p); };

    /* 表达式位置的 @（守门员已放行三种形态之一）
       @(          → 谓词 P
       @名字(      → 函数契约
       @return空格 → 返回契约（表达式里不合法） */
    or (k == TOK_AT) {
        or (peek_kind(p, 1) == TOK_LPAREN) { return parse_at_cond(p); };
        ls_bit64 c2k = peek_kind(p, 2);
        or (c2k == TOK_LPAREN) { return parse_call_contract(p); };
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("返回契约只能在 return 之后出现"), 41,
                     lit_ptr("正确写法：return @(条件);"), 32);
        return 0;
    };

    or (k == TOK_STRING_LIT) {
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        ls_bit64 sptr = cur_str_ptr(p);
        ls_bit64 slen = cur_str_len(p);
        advance(p);
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_STRING_LIT, line, col);
        ast_set_name(p, nid, sptr, slen);
        return nid;
    };

    or (k == TOK_FLOAT_LIT) {
        ls_bit64 line_x7641 = cur_line(p);
        ls_bit64 col_x7642 = cur_col(p);
        ls_bit64 sptr_x7643 = cur_str_ptr(p);
        ls_bit64 slen_x7644 = cur_str_len(p);
        advance(p);
        ls_bit64 nid_x7646 = ast_new(p, (ls_bit64)AST_FLOAT_LIT, line_x7641, col_x7642);
        ast_set_name(p, nid_x7646, sptr_x7643, slen_x7644);
        return nid_x7646;
    };

    or (k == TOK_IDENT) {
        ls_bit64 id = parse_ident_node(p);
        or (cur_kind(p) == TOK_LPAREN) { return parse_call(p, id); };
        return id;
    };
    or (k == TOK_LPAREN) {
        // ===== 显式强转 (T)expr —— 对齐 C 的 (int64_t)x =====
        ls_bit64 is_cast = 0;
        ls_bit64 cast_is_ptr = 0;
        or (peek_kind(p, 1) == TOK_IDENT) {
            ls_bit64 ti = p.tok_pos + 1;
            ls_bit64 tptr = get_tok_str_ptr(p, ti);
            ls_bit64 tlen = get_tok_str_len(p, ti);
            or (is_builtin_type_name(tptr, tlen) == 1) {
                is_cast = 1;
                or (peek_kind(p, 2) == TOK_STAR) { cast_is_ptr = 1; };
            };
        };

        or (is_cast == 1) {
            ls_bit64 cline = cur_line(p);
            ls_bit64 ccol  = cur_col(p);
            advance(p);                     // (
            ls_bit64 ti2 = p.tok_pos;
            ls_bit64 tptr2 = get_tok_str_ptr(p, ti2);
            ls_bit64 tlen2 = get_tok_str_len(p, ti2);
            advance(p);                     // IDENT
            or (cast_is_ptr == 1) { advance(p); };   // *
            or (cur_kind(p) != TOK_RPAREN) {
                set_error(p, cur_line(p), cur_col(p), lit_ptr("强转缺少 ')'"), 16);
                return 0;
            };
            advance(p);                     // )

            ls_bit64 nk = cur_kind(p);
            ls_bit64 starts = 0;
            or (nk == TOK_IDENT || nk == TOK_INT_LIT || nk == TOK_FLOAT_LIT ||
                nk == TOK_STRING_LIT || nk == TOK_LPAREN || nk == TOK_MINUS ||
                nk == TOK_NOT || nk == TOK_TILDE || nk == TOK_PLUS) { starts = 1; };
            or (starts == 0) {
                set_error(p, cur_line(p), cur_col(p), lit_ptr("强转后缺少表达式"), 24);
                return 0;
            };

            ls_bit64 operand = parse_unary(p);
            or (operand == 0) { return 0; };
            ls_bit64 nid_x7697 = ast_new(p, (ls_bit64)AST_CAST, cline, ccol);
            ls_bit64 np[] = p.ast_name_ptr;
            ls_bit64 nl[] = p.ast_name_len;
            np[nid_x7697] = tptr2;
            nl[nid_x7697] = tlen2;
            ast_set_int(p, nid_x7697, cast_is_ptr);
            ast_set_child1(p, nid_x7697, operand);
            return nid_x7697;
        };

        advance(p);
        ls_bit64 e = parse_expr(p);
        expect(p, (ls_bit64)TOK_RPAREN, lit_ptr("expected ')'"), 11);
        return e;
    };
    set_error(p, cur_line(p), cur_col(p), lit_ptr("expected expression语法错误"), 31);
    return 0;
}

// ============================================================
// 类型解析
// ============================================================
ls_bit64 parse_type(Parser *p){

    ls_bit64 t = cur_kind(p);

    /* const 前缀（唯一合法位置） */
    ls_bit64 is_const = 0;
    or (t == TOK_KW_CONST) {
        advance(p);
        is_const = 1;
        t = cur_kind(p);
    };

    /* void / ls_void：不能有 * 和 const */
    or (t == TOK_KW_LS_VOID) {
        or (is_const == 1) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("void/ls_void 不能有 const"), 28);
            return 0;
        };
        advance(p);
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        ls_bit64 tid = ast_new(p, (ls_bit64)AST_TYPE, line, col);
        ast_set_name(p, tid, lit_ptr("ls_void"), 7);
        or (cur_kind(p) == TOK_STAR) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("void/ls_void 不能有指针"), 28);
            return 0;
        };
        or (cur_kind(p) == TOK_LBRACKET) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("void/ls_void 不能是数组"), 28);
            return 0;
        };
        return tid;
    };

    /* ls_mem：至少一个 * */
    or (t == TOK_KW_LS_MEM) {
        ls_bit64 line_x7757 = cur_line(p);
        ls_bit64 col_x7758 = cur_col(p);
        advance(p);
        ls_bit64 tid_x7760 = ast_new(p, (ls_bit64)AST_TYPE, line_x7757, col_x7758);
        ast_set_name(p, tid_x7760, lit_ptr("ls_mem"), 6);
        ls_bit64 flags = 0;
        or (is_const == 1) { flags = flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
        ls_bit64 depth = 0;

        loop (; cur_kind(p) == TOK_STAR ; ; ;) {
            advance(p);
            depth = depth + 1;
        };
        or (depth == 0) {
            set_error(p, line_x7757, col_x7758,
                      lit_ptr("ls_mem 后必须跟至少一个 '*'"), 35);
            return 0;
        };
        ast_set_flags(p, tid_x7760, flags + depth);   // ← ptr_depth 在 bit 0-3
        return tid_x7760;
    };

    or (t != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected type name"), 17);
        return 0;
    };
    ls_bit64 line_x7783 = cur_line(p);
    ls_bit64 col_x7784 = cur_col(p);
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);
    ls_bit64 tid_x7788 = ast_new(p, (ls_bit64)AST_TYPE, line_x7783, col_x7784);
    ast_set_name(p, tid_x7788, name_ptr, name_len);
    ls_bit64 base_flags = 0;
    or (is_const == 1) { base_flags = base_flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
    ast_set_flags(p, tid_x7788, base_flags);

    /* 禁止 const 出现在类型名后 */
    or (cur_kind(p) == TOK_KW_CONST) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("const 必须出现在声明第一位（'const T ...'），不能出现在类型名后"), 85);
        return 0;
    };

    /* 指针：* / ** / ... */
    loop (; cur_kind(p) == TOK_STAR ; ; ;) {
        advance(p);
        ls_bit64 f0 = get_ast_flags(p, tid_x7788);
        ast_set_flags(p, tid_x7788, f0 + 1);   // ← ptr_depth++，bit 0-3
    };

    /* 数组 */
    ls_bit64 dims[8];
    ls_bit64 di = 0;
    loop (; di < 8 ; di = di + 1; ;) {
        dims[di] = 0;
        di = di + 1;
    };
    ls_bit64 n_dims = 0;
    ls_bit64 array_size = 0;

    loop (; cur_kind(p) == TOK_LBRACKET ; ; ;) {
        advance(p);
        or (cur_kind(p) == TOK_RBRACKET) {
            advance(p);
            // 动态数组 []：n_dims = 0，array_size = -1（哨兵）
            array_size = 0 - 1;
            loopStop;
        };
        or (cur_kind(p) == TOK_INT_LIT) {
            ls_bit64 sz = cur_int(p);
            advance(p);
            expect(p, (ls_bit64)TOK_RBRACKET, lit_ptr("expected ']'"), 10);
            or (n_dims < 8) {
                dims[n_dims] = sz;
                n_dims = n_dims + 1;
            };
        };
    };

    // 计算 array_size（各维乘积）
    or (n_dims > 0 && array_size != 0 - 1) {
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < n_dims ; ; ;) {
            total = total * dims[k];
            k = k + 1;
        };
        array_size = total;
    };

    ast_set_n_dims(p, tid_x7788, 0);
    ast_set_array_size(p, tid_x7788, 0);
    or (n_dims > 0) {
        ls_bit64 k_x7851 = 0;
        loop (; k_x7851 < n_dims ;; ;) {
            ast_set_array_dim(p, tid_x7788, k_x7851, dims[k_x7851]);
            k_x7851 = k_x7851 + 1;
        };
        ast_set_n_dims(p, tid_x7788, n_dims);
        ast_set_array_size(p, tid_x7788, array_size);
    };
    return tid_x7788;
}


// ============================================================
// 语句解析
// ============================================================
ls_bit64 parse_block(Parser *p);
ls_bit64 parse_stmt(Parser *p);
ls_bit64 parse_if(Parser *p);
ls_bit64 parse_for(Parser *p);
ls_bit64 parse_or_chain(Parser *p);
ls_bit64 mark_or_chain_dispatch(Parser *p, ls_bit64 chain);
ls_bit64 or_body_has_stop_or(Parser *p, ls_bit64 body);
ls_bit64 or_cond_is_eq_ident_int(Parser *p, ls_bit64 cond);
ls_bit64 or_body_is_terminal(Parser *p, ls_bit64 body);
ls_bit64 parse_expr_stmt(Parser *p);
ls_bit64 parse_return(Parser *p);
ls_bit64 parse_call_contract(Parser *p);
ls_bit64 parse_at_cond(Parser *p);
ls_bit64 parse_contract_var(Parser *p);
ls_bit64 parse_contract_return(Parser *p);
ls_bit64 ident_eq(Parser *p, ls_bit64 node, ls_bit64 name_ptr, ls_bit64 name_len);
ls_bit64 arg_has_expr(Parser *p, ls_bit64 arg_id);
ls_bit64 parse_var_decl_c_style(Parser *p ,ls_bit64 is_const);
ls_bit64 parse_var_decl_c_style_no_semi(Parser *p,ls_bit64 is_const);
ls_bit64 parse_contract_pred(Parser *p);
ls_bit64 parse_func(Parser *p, ls_bit64 is_static, ls_bit64 is_extern, ls_bit64 is_open);
ls_bit64 parse_struct(Parser *p);
ls_bit64 parse_enum(Parser *p);
ls_bit64 parse_typedef(Parser *p);
ls_bit64 tns_has_ls(Parser *p, ls_bit64 name_ptr, ls_bit64 len);
ls_bit64 parse_module(Parser *p);
ls_bit64 dump_ast(Parser *p, ls_bit64 id, ls_bit64 indent);
ls_bit64 dump_indent(ls_bit64 n);
ls_bit64 print_name(Parser *p, ls_bit64 id);

// ============================================================
// 语句
// ============================================================
ls_bit64 parse_block(Parser *p){

    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    or (cur_kind(p) != TOK_LBRACE) {
        set_error(p, line, col, lit_ptr("expected '{'"), 10);
        return 0;
    };
    advance(p);
    ls_bit64 blk = ast_new(p, (ls_bit64)AST_BLOCK, line, col);
    // ★ 爸爸 2026-11-12 定：连山不支持空块 {}（空函数体同罪）。
    // 需要「无条件执行」语义 → 用 or (1) { ... };
    // 报错文案直接静态写死在这里（走 set_error_ex，字段直接吃字面量地址）。
    ls_bit64 blk_empty = 0;
    or (cur_kind(p) == TOK_RBRACE) { blk_empty = 1; };
    or (blk_empty == 1) {
        set_error_ex(p, line, col,
                     lit_ptr("连山不支持空块 '{}'（空函数体同理）。"), 53,
                     lit_ptr("原因：空块里一条语句都没有，等于什么也不做。\n需要无条件执行时，用 or (1) { ... };\n"), 114);
        return 0;
    };
    loop (; cur_kind(p) != TOK_RBRACE && cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 s = parse_stmt(p);
        or (s == 0) { return 0; };
        ast_add_child(p, blk, s);
    };
    expect(p, (ls_bit64)TOK_RBRACE, lit_ptr("expected '}'"), 10);
    return blk;
}

ls_bit64 parse_return(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);
    /* 返回契约 return @(P); —— 契约的事交给契约区 */
    or (cur_kind(p) == TOK_AT) { return parse_contract_return(p); };
    ls_bit64 expr = 0;
    or (cur_kind(p) != TOK_SEMI) {
        expr = parse_expr(p);
        or (expr == 0) { return 0; };
    };
    expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
    ls_bit64 rid = ast_new(p, (ls_bit64)AST_RETURN, line, col);
    or (expr != 0) { ast_set_child1(p, rid, expr); };
    return rid;
}

ls_bit64 parse_if(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
    ls_bit64 hi_len = 203;
    ls_mem *hi_mb = ls_ar_alloc_t(hi_len + 1);
    ls_bit64 hi_p = hi_mb;
    ls_memcpy(hi_p + 0, lit_ptr("正确写法：
"), 16);
    ls_memcpy(hi_p + 16, lit_ptr("  if (C) { A } else { B }
"), 26);
    ls_memcpy(hi_p + 42, lit_ptr("  → or (C) { A }
"), 19);
    ls_memcpy(hi_p + 61, lit_ptr("    or (1) { B };
"), 18);
    ls_memcpy(hi_p + 79, lit_ptr("
"), 1);
    ls_memcpy(hi_p + 80, lit_ptr("else if 链：
"), 15);
    ls_memcpy(hi_p + 95, lit_ptr("  if (C1) { A1 } else if (C2) { A2 } else { A3 }
"), 49);
    ls_memcpy(hi_p + 144, lit_ptr("  → or (C1) { A1 }
"), 21);
    ls_memcpy(hi_p + 165, lit_ptr("    or (C2) { A2 }
"), 19);
    ls_memcpy(hi_p + 184, lit_ptr("    or (1)  { A3 };"), 19);
    ls_memcpy(hi_p + 203, lit_ptr(""), 1);
    set_error_ex(p, line, col,
                  lit_ptr("if 已废弃，请用 or 链（if(C){A}else{B} → or(C){A}or(1){B};）"), 71,
                  hi_p, hi_len);
    return 0;
//     ls_bit64 then_blk = parse_block(p);
//     or (then_blk == 0) { return 0; };

//     or (cur_kind(p) != TOK_KW_ELSE) {
//         set_error(p, cur_line(p), cur_col(p),
//                   "如果只有一个分支判断，请使用 'or'", 47);
//         return 0;
//     };
//     advance(p);

//     or (cur_kind(p) == TOK_KW_IF) {
//         set_error(p, cur_line(p), cur_col(p),
//                   "禁止使用'else if',请使用'if'嵌套或'or'链实现。", 60);
//         return 0;
//     };

//     ls_bit64 els_blk = parse_block(p);
//     or (els_blk == 0) { return 0; };

//     ls_bit64 n_els = ast_child_count(p, els_blk);
//     or (n_els == 0) {
//         set_error(p, cur_line(p), cur_col(p),
//                   "禁止使用空'else'块。", 27);
//         return 0;
//     };

//     ls_bit64 nid = ast_new(p, (ls_bit64)AST_IF, line, col);
//     ast_set_child1(p, nid, cond);
//     ast_set_child2(p, nid, then_blk);
//     ast_set_child3(p, nid, els_blk);
//     return nid;
}
 
ls_bit64 parse_for(Parser *p)
{
// ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
    // 4 段报错共用的 hint 缓冲（连山没有块作用域，声明一次即可）
    ls_bit64 hs_len = 0;
    ls_bit64 hs_p = 0;

    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);
    expect(p, (ls_bit64)TOK_LPAREN, lit_ptr("expected '('"), 10);
    /* init */
    ls_bit64 init = 0;
    or (cur_kind(p) != TOK_SEMI) {
        or (cur_kind(p) == TOK_KW_CONST) {   /* const */
            advance(p);
            init = parse_var_decl_c_style_no_semi(p,1);
        };
        or (init == 0 && cur_kind(p) == TOK_IDENT) {
            ls_bit64 pk = peek_kind(p, 1);
            or (pk == TOK_IDENT) {
                init = parse_var_decl_c_style_no_semi(p,0);
            };
            or (pk == TOK_STAR) {
                init = parse_var_decl_c_style_no_semi(p,0);
            };
        };
        or (cur_kind(p) == TOK_KW_LS_MEM) {   /* ls_mem */
            init = parse_var_decl_c_style_no_semi(p,0);
        };
        or (init == 0) {
            ls_bit64 e0 = parse_expr(p);
            or (e0 == 0) { return 0; };
            ls_bit64 stmt = ast_new(p, (ls_bit64)AST_EXPR_STMT, line, col);
            ast_set_child1(p, stmt, e0);
            init = stmt;
        };
    };
        or (cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_x8050 = 277;
        ls_mem *hs_mb = ls_ar_alloc_t(hs_len_x8050 + 1);
        ls_bit64 hs_p_x8052 = hs_mb;
        ls_memcpy(hs_p_x8052 + 0, lit_ptr("loop 是四段式，固定 3 或 4 个分号：
"), 48);
        ls_memcpy(hs_p_x8052 + 48, lit_ptr("  loop (init; cond; step;)         ← 3 个，省略 extra
"), 60);
        ls_memcpy(hs_p_x8052 + 108, lit_ptr("  loop (init; cond; step; extra;)  ← 4 个，含 extra
"), 57);
        ls_memcpy(hs_p_x8052 + 165, lit_ptr("示例：
"), 10);
        ls_memcpy(hs_p_x8052 + 175, lit_ptr("  loop (i = 0; i < 10; i = i + 1;) { ... }
"), 43);
        ls_memcpy(hs_p_x8052 + 218, lit_ptr("  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while"), 59);
        ls_memcpy(hs_p_x8052 + 277, lit_ptr(""), 1);
        set_error_ex(p, cur_line(p), cur_col(p),
                      lit_ptr("loop 括号内分号数不对"), 29,
                      hs_p_x8052, hs_len_x8050);
        return 0;
    };
    advance(p);


    /* cond */
    ls_bit64 cond = 0;
    or (cur_kind(p) != TOK_SEMI) {
        cond = parse_expr(p);
        or (cond == 0) { return 0; };
    };
        or (cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_x8081 = 277;
        ls_mem *hs_mb_x8082 = ls_ar_alloc_t(hs_len_x8081 + 1);
        ls_bit64 hs_p_x8083 = hs_mb_x8082;
        ls_memcpy(hs_p_x8083 + 0, lit_ptr("loop 是四段式，固定 3 或 4 个分号：
"), 48);
        ls_memcpy(hs_p_x8083 + 48, lit_ptr("  loop (init; cond; step;)         ← 3 个，省略 extra
"), 60);
        ls_memcpy(hs_p_x8083 + 108, lit_ptr("  loop (init; cond; step; extra;)  ← 4 个，含 extra
"), 57);
        ls_memcpy(hs_p_x8083 + 165, lit_ptr("示例：
"), 10);
        ls_memcpy(hs_p_x8083 + 175, lit_ptr("  loop (i = 0; i < 10; i = i + 1;) { ... }
"), 43);
        ls_memcpy(hs_p_x8083 + 218, lit_ptr("  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while"), 59);
        ls_memcpy(hs_p_x8083 + 277, lit_ptr(""), 1);
        set_error_ex(p, cur_line(p), cur_col(p),
                      lit_ptr("loop 括号内分号数不对"), 29,
                      hs_p_x8083, hs_len_x8081);
        return 0;
    };
    advance(p);


    /* step */
    ls_bit64 step = 0;
    or (cur_kind(p) != TOK_SEMI) {
        step = parse_expr(p);
        or (step == 0) { return 0; };
        ls_bit64 stmt2 = ast_new(p, (ls_bit64)AST_EXPR_STMT, line, col);
        ast_set_child1(p, stmt2, step);
        step = stmt2;
    };
        or (cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_x8115 = 277;
        ls_mem *hs_mb_x8116 = ls_ar_alloc_t(hs_len_x8115 + 1);
        ls_bit64 hs_p_x8117 = hs_mb_x8116;
        ls_memcpy(hs_p_x8117 + 0, lit_ptr("loop 是四段式，固定 3 或 4 个分号：
"), 48);
        ls_memcpy(hs_p_x8117 + 48, lit_ptr("  loop (init; cond; step;)         ← 3 个，省略 extra
"), 60);
        ls_memcpy(hs_p_x8117 + 108, lit_ptr("  loop (init; cond; step; extra;)  ← 4 个，含 extra
"), 57);
        ls_memcpy(hs_p_x8117 + 165, lit_ptr("示例：
"), 10);
        ls_memcpy(hs_p_x8117 + 175, lit_ptr("  loop (i = 0; i < 10; i = i + 1;) { ... }
"), 43);
        ls_memcpy(hs_p_x8117 + 218, lit_ptr("  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while"), 59);
        ls_memcpy(hs_p_x8117 + 277, lit_ptr(""), 1);
        set_error_ex(p, cur_line(p), cur_col(p),
                      lit_ptr("loop 括号内分号数不对"), 29,
                      hs_p_x8117, hs_len_x8115);
        return 0;
    };
    advance(p);


    /* extra：第 4 段，与 init/cond/step 同在括号内
     *   0 / 省略 → 先判断后执行（loop / while）
     *   1 / LS_TRUE / LS_UNKNOWN → 先执行后判断（do-while）
     *   其它常量 → 先判断后执行；变量 → 报错 */
    ls_bit64 extra = 0;
    or (cur_kind(p) == TOK_SEMI) {
        advance(p);                 /* 空 extra：loop (a; b; c; ;) */
    };
    or (cur_kind(p) != TOK_SEMI && cur_kind(p) != TOK_RPAREN) {
        extra = parse_expr(p);
        or (extra == 0) { return 0; };
            or (cur_kind(p) != TOK_SEMI) {
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_x8151 = 277;
        ls_mem *hs_mb_x8152 = ls_ar_alloc_t(hs_len_x8151 + 1);
        ls_bit64 hs_p_x8153 = hs_mb_x8152;
        ls_memcpy(hs_p_x8153 + 0, lit_ptr("loop 是四段式，固定 3 或 4 个分号：
"), 48);
        ls_memcpy(hs_p_x8153 + 48, lit_ptr("  loop (init; cond; step;)         ← 3 个，省略 extra
"), 60);
        ls_memcpy(hs_p_x8153 + 108, lit_ptr("  loop (init; cond; step; extra;)  ← 4 个，含 extra
"), 57);
        ls_memcpy(hs_p_x8153 + 165, lit_ptr("示例：
"), 10);
        ls_memcpy(hs_p_x8153 + 175, lit_ptr("  loop (i = 0; i < 10; i = i + 1;) { ... }
"), 43);
        ls_memcpy(hs_p_x8153 + 218, lit_ptr("  loop (i = 0; i < 10; i = i + 1; 1;) { ... }  ← do-while"), 59);
        ls_memcpy(hs_p_x8153 + 277, lit_ptr(""), 1);
        set_error_ex(p, cur_line(p), cur_col(p),
                      lit_ptr("loop 括号内分号数不对"), 29,
                      hs_p_x8153, hs_len_x8151);
        return 0;
    };
    advance(p);

    };

    expect(p, (ls_bit64)TOK_RPAREN, lit_ptr("expected ')'"), 10);

    ls_bit64 body = parse_block(p);
    or (body == 0) { return 0; };

    ls_bit64 nid = ast_new(p, (ls_bit64)AST_FOR, line, col);
    or (init != 0)  { ast_set_child1(p, nid, init); };
    or (cond != 0)  { ast_set_child2(p, nid, cond); };
    or (step != 0)  { ast_set_child3(p, nid, step); };
    ast_set_child4(p, nid, body);
    or (extra != 0) { ast_set_child5(p, nid, extra); };
    or (extra != 0) { ast_set_int(p, nid, extra); };
    return nid;
}

ls_bit64 parse_or_chain(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 chain = ast_new(p, (ls_bit64)AST_OR_CHAIN, line, col);
    loop (; cur_kind(p) == TOK_KW_OR ; ; ;) {
        advance(p);
        expect(p, (ls_bit64)TOK_LPAREN, lit_ptr("expected '('"), 10);
        ls_bit64 cond = parse_expr(p);
        or (cond == 0) { return 0; };
        expect(p, (ls_bit64)TOK_RPAREN, lit_ptr("expected ')'"), 10);
        ls_bit64 body = parse_block(p);
        or (body == 0) { return 0; };
        ls_bit64 branch = ast_new(p, (ls_bit64)AST_OR_BRANCH, line, col);
        ast_set_child1(p, branch, cond);
        ast_set_child2(p, branch, body);
        ast_add_child(p, chain, branch);
        or (cur_kind(p) == TOK_SEMI) {
            advance(p);
            loopStop;
        };
        or (cur_kind(p) != TOK_KW_OR) {
            // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
            ls_bit64 ho_len = 285;
            ls_mem *ho_mb = ls_ar_alloc_t(ho_len + 1);
            ls_bit64 ho_p = ho_mb;
            ls_memcpy(ho_p + 0, lit_ptr("原因：or 链中间不能插入其它语句。
"), 49);
            ls_memcpy(ho_p + 49, lit_ptr("正确写法 A（整条链结束）：
"), 39);
            ls_memcpy(ho_p + 88, lit_ptr("  or (C1) { A1 }
"), 17);
            ls_memcpy(ho_p + 105, lit_ptr("  or (C2) { A2 };   ← 加 ; 结束整链
"), 43);
            ls_memcpy(ho_p + 148, lit_ptr("
"), 1);
            ls_memcpy(ho_p + 149, lit_ptr("正确写法 B（两条独立链）：
"), 39);
            ls_memcpy(ho_p + 188, lit_ptr("  or (C1) { A1 };   ← 链 1 结束
"), 37);
            ls_memcpy(ho_p + 225, lit_ptr("  其它语句;
"), 16);
            ls_memcpy(ho_p + 241, lit_ptr("  or (C2) { A2 };   ← 链 2 开始/结束"), 43);
            ls_memcpy(ho_p + 284, lit_ptr(""), 1);
            set_error_ex(p, cur_line(p), cur_col(p),
                          lit_ptr("or chain must end with ';'"), 26,
                          ho_p, ho_len);
            return 0;
        };
    };

    // S8.11：整条链收集完成后，判定能否按比较值分派（switch 态）
    mark_or_chain_dispatch(p, chain);

    return chain;
}

// ============================================================
// S8.11：or 链 → switch 分派标记（与 C 版 parser.c 逐项对齐）
// ============================================================
ls_bit64 or_cond_is_eq_ident_int(Parser *p, ls_bit64 cond){
    or (get_ast_kind(p, cond) != AST_BINARY) { return 0; };
    or (get_ast_op(p, cond) != AST_OP_EQ) { return 0; };
    ls_bit64 lhs = get_ast_child1(p, cond);
    ls_bit64 rhs = get_ast_child2(p, cond);
    or (lhs == 0 || rhs == 0) { return 0; };
    or (get_ast_kind(p, lhs) != AST_IDENT) { return 0; };
    or (get_ast_kind(p, rhs) != AST_INT_LIT) { return 0; };
    return 1;
}

ls_bit64 or_body_is_terminal(Parser *p, ls_bit64 body){
    or (body == 0) { return 0; };
    or (get_ast_kind(p, body) != AST_BLOCK) { return 0; };
    ls_bit64 n = ast_child_count(p, body);
    or (n == 0) { return 0; };
    ls_bit64 last = ast_child(p, body, n - 1);
    or (last == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, last);
    or (k == AST_RETURN) { return 1; };
    or (k == AST_BREAK) { return 1; };
    return 0;
}

ls_bit64 or_body_has_stop_or(Parser *p, ls_bit64 body){
    or (body == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, body);
    or (k == AST_STOP_OR) { return 1; };
    or (k == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, body);
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            or (or_body_has_stop_or(p, ast_child(p, body, i)) == 1) { return 1; };
            i = i + 1;
        };
        return 0;
    };
    or (k == AST_IF) {
        or (or_body_has_stop_or(p, get_ast_child2(p, body)) == 1) { return 1; };
        or (or_body_has_stop_or(p, get_ast_child3(p, body)) == 1) { return 1; };
        return 0;
    };
    or (k == AST_FOR) {
        return or_body_has_stop_or(p, get_ast_child3(p, body));
    };
    or (k == AST_OR_CHAIN) {
        ls_bit64 n_x8295 = ast_child_count(p, body);
        ls_bit64 i_x8296 = 0;
        ls_bit64 b = 0;
        loop (; i_x8296 < n_x8295 ; ; ;) {
            b = ast_child(p, body, i_x8296);
            or (b != 0) {
                or (or_body_has_stop_or(p, get_ast_child2(p, b)) == 1) { return 1; };
            };
            i_x8296 = i_x8296 + 1;
        };
        return 0;
    };
    return 0;
}

ls_bit64 mark_or_chain_dispatch(Parser *p, ls_bit64 chain){
    ls_bit64 n = ast_child_count(p, chain);
    or (n < 3) { return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b = ast_child(p, chain, i);
        or (b == 0) { return 0; };
        or (or_cond_is_eq_ident_int(p, get_ast_child1(p, b)) == 0) { return 0; };
        or (or_body_has_stop_or(p, get_ast_child2(p, b)) == 1) { return 0; };
        i = i + 1;
    };
    ast_set_flags(p, chain, get_ast_flags(p, chain) + AST_FLAG_OR_SWITCH);

    ls_bit64 unreachable = 0;
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b_x8326 = ast_child(p, chain, i);
        or (b_x8326 != 0) {
            or (unreachable == 1) {
                ast_set_flags(p, b_x8326, get_ast_flags(p, b_x8326) + AST_FLAG_OR_DEAD);
            };
            or (or_body_is_terminal(p, get_ast_child2(p, b_x8326)) == 1) {
                unreachable = 1;
            };
        };
        i = i + 1;
    };
    return 0;
}

ls_bit64 parse_expr_stmt(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 e = parse_expr(p);
    or (e == 0) { return 0; };
    expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
    // v3.0：@fun(...) 作语句时直接返回契约节点，不包 EXPR_STMT
    or (e != 0 && get_ast_kind(p, e) == AST_CALL_CONTRACT) { return e; };
    ls_bit64 sid = ast_new(p, (ls_bit64)AST_EXPR_STMT, line, col);
    ast_set_child1(p, sid, e);
    return sid;
}



ls_bit64 parse_stmt(Parser *p){

    ls_bit64 k = cur_kind(p);

    /* const */
    or (k == TOK_KW_CONST) {
        advance(p);
        return parse_var_decl_c_style(p,1);
    };

    /* { */
    or (k == TOK_LBRACE) { return parse_block(p); };

    /* loopStop */
    or (k == TOK_KW_BREAK) {
        ls_bit64 line = cur_line(p);
        ls_bit64 col = cur_col(p);
        advance(p);
        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
        ls_bit64 nid = ast_new(p, (ls_bit64)AST_BREAK, line, col);
        return nid;
    };

    /* stop_or */
    or (k == TOK_KW_OR_NEXT) {
        ls_bit64 line_x8380 = cur_line(p);
        ls_bit64 col_x8381 = cur_col(p);
        advance(p);
        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
        ls_bit64 nid_x8384 = ast_new(p, (ls_bit64)AST_STOP_OR, line_x8380, col_x8381);
        return nid_x8384;
    };

    /* 守门员已放行，交给契约解析区
       @(          → 语句级不合法（变量契约必须写在变量声明里）
       @名字(      → 函数契约
       @return空格 → 返回契约（应写在 return 后，语句级按函数契约链处理） */
    or (k == TOK_AT) {
        or (peek_kind(p, 1) == TOK_LPAREN) {
            set_error_ex(p, cur_line(p), cur_col(p),
                         lit_ptr("语句级的 @(条件) 不成立：变量契约必须写在变量声明里"), 74,
                         lit_ptr("正确写法：T x = @(条件)(初值);"), 39);
            return 0;
        };
        or (peek_kind(p, 2) == TOK_LPAREN) {
            /* ★ 修（对齐生产侧 contract_parse_stmt_at L9234）：
             *   语句级函数契约 @funA(x); 的 ';' 必须在这里消费。
             *   否则 parse_stmt 返回后，parse_block 的循环看到 ';'，
             *   走 parse_expr_stmt → parse_expr → parse_primary 兜底，
             *   报 "expected expression" 在 ';' 位置。
             *   （自举侧实测：k=37 进本分支 → 返回 → k=32 再进 parse_stmt → 报错 line 3:10） */
            ls_bit64 cc = parse_call_contract(p);
            expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
            return cc;
        };
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("非法的 '@'：函数契约必须写成 @函数名(传参)"), 59,
                     lit_ptr("正确写法：@funA(x) / return @(条件); / T x = @(条件)(初值);"), 70);
        return 0;
    };

    /* if */
    or (k == TOK_KW_IF) { return parse_if(p); };

    /* for */
    or (k == TOK_KW_FOR) { return parse_for(p); };

    /* or 链 */
    or (k == TOK_KW_OR) { return parse_or_chain(p); };

    /* return */
    or (k == TOK_KW_RETURN) { return parse_return(p); };

    /* ls_void 不能声明变量 */
    or (k == TOK_KW_LS_VOID) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("void/ls_void 不能声明变量"), 31);
        return 0;
    };

    /* ls_mem *mem = ...; */
    or (k == TOK_KW_LS_MEM) { return parse_var_decl_c_style(p,0); };

    /* IDENT 开头：C 风格变量声明 或 表达式 */
    or (k == TOK_IDENT) {
        ls_bit64 pk = peek_kind(p, 1);

        /* a b; → 一定是声明 */
        or (pk == TOK_IDENT) {
            return parse_var_decl_c_style(p,0);
        };

        /* a * ...; → 一律当声明（连山语法里 a*b 语句开头无意义） */
        or (pk == TOK_STAR) {
            return parse_var_decl_c_style(p,0);
        };

        /* 其他 → 表达式 */
        return parse_expr_stmt(p);
    };

    return parse_expr_stmt(p);
}

/* C 风格变量声明：type name [= init]; */
ls_bit64 parse_var_decl_c_style(Parser *p ,ls_bit64 is_const){

    ls_bit64 type = parse_type(p);
    or (type == 0) { return 0; };

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected variable name"), 22);
        return 0;
    };
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    /* 数组维度 name[N][M] 或 name[]（S5.3：存到 AST_TYPE） */
    ls_bit64 d_dims[8];
    ls_bit64 d_di = 0;
    loop (; d_di < 8 ; ;) { d_dims[d_di] = 0; d_di = d_di + 1; };
    ls_bit64 d_n_dims = 0;
    ls_bit64 d_is_dynamic = 0;

    loop (; cur_kind(p) == TOK_LBRACKET ; ; ;) {
        advance(p);
        or (cur_kind(p) == TOK_RBRACKET) {
            advance(p);
            d_is_dynamic = 1;
            loopStop;
        };
        or (cur_kind(p) == TOK_INT_LIT) {
            ls_bit64 sz = cur_int(p);
            advance(p);
            expect(p, (ls_bit64)TOK_RBRACKET, lit_ptr("expected ']'"), 10);
            or (d_n_dims < 8) {
                d_dims[d_n_dims] = sz;
                d_n_dims = d_n_dims + 1;
            };
        };
    };

    // 写 type：array_size / n_dims / array_dims（照 C 版）
    ast_set_n_dims(p, type, 0);
    ast_set_array_size(p, type, 0);
    or (d_is_dynamic == 1) {
        ast_set_array_size(p, type, 0 - 1);
    };
    or (d_n_dims > 0 && d_is_dynamic == 0) {
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < d_n_dims ; ;) { total = total * d_dims[k]; k = k + 1; };
        k = 0;
        loop (; k < d_n_dims ; ; ;) {
            ast_set_array_dim(p, type, k, d_dims[k]);
            k = k + 1;
        };
        ast_set_n_dims(p, type, d_n_dims);
        ast_set_array_size(p, type, total);
    };

    ls_bit64 init = 0;
    or (cur_kind(p) == TOK_ASSIGN) {
        advance(p);
        /* '=' 后遇 @：按守门员分类分派
           @(       → 变量契约 T x = @(P)(E);
           @名字(   → 函数契约当表达式用 T x = @funA(...);
           @return  → 非法 */
        or (cur_kind(p) == TOK_AT) {
            ls_bit64 nk = peek_kind(p, 1);
            or (nk == TOK_LPAREN) { init = parse_contract_var(p); };
            or (nk == TOK_IDENT && peek_kind(p, 2) == TOK_LPAREN) {
                init = parse_call_contract(p);
            };
            or (init == 0) {
                set_error_ex(p, cur_line(p), cur_col(p),
                             lit_ptr("非法的 '@'：返回契约不能出现在变量初始值里"), 61,
                             lit_ptr("正确写法：T x = @(条件)(初值); 或 T x = @funA(传参);"), 64);
                return 0;
            };
        };
        or (cur_kind(p) != TOK_AT && init == 0) {
            init = parse_expr(p);
        };
        or (init == 0) { return 0; };
    };

    expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);

    ls_bit64 vid = ast_new(p, (ls_bit64)AST_VAR_DECL, line, col);
    ast_set_name(p, vid, name_ptr, name_len);
    ast_set_child1(p, vid, type);
    or (init != 0) { ast_set_child2(p, vid, init); };
    or (is_const == 1) {
        ls_bit64 f0 = get_ast_flags(p, vid);
        ast_set_flags(p, vid, f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

/* C 风格变量声明（不消费 ;）—— for init 用 */
ls_bit64 parse_var_decl_c_style_no_semi(Parser *p,ls_bit64 is_const){
    ls_bit64 type = parse_type(p);
    or (type == 0) { return 0; };

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected variable name"), 22);
        return 0;
    };
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    loop (; cur_kind(p) == TOK_LBRACKET ; ; ;) {
        advance(p);
        or (cur_kind(p) == TOK_SEMI) {
            advance(p);
        };
        or (cur_kind(p) == TOK_INT_LIT) {
            advance(p);
            expect(p, (ls_bit64)TOK_RBRACKET, lit_ptr("expected ']'"), 10);
        };
    };

    ls_bit64 init = 0;
    or (cur_kind(p) == TOK_ASSIGN) {
        advance(p);
        /* '=' 后遇 @：按守门员分类分派
           @(       → 变量契约 T x = @(P)(E);
           @名字(   → 函数契约当表达式用 T x = @funA(...);
           @return  → 非法 */
        or (cur_kind(p) == TOK_AT) {
            ls_bit64 nk = peek_kind(p, 1);
            or (nk == TOK_LPAREN) { init = parse_contract_var(p); };
            or (nk == TOK_IDENT && peek_kind(p, 2) == TOK_LPAREN) {
                init = parse_call_contract(p);
            };
            or (init == 0) {
                set_error_ex(p, cur_line(p), cur_col(p),
                             lit_ptr("非法的 '@'：返回契约不能出现在变量初始值里"), 61,
                             lit_ptr("正确写法：T x = @(条件)(初值); 或 T x = @funA(传参);"), 64);
                return 0;
            };
        };
        or (cur_kind(p) != TOK_AT && init == 0) {
            init = parse_expr(p);
        };
        or (init == 0) { return 0; };
    };

    ls_bit64 vid = ast_new(p, (ls_bit64)AST_VAR_DECL, line, col);
    ast_set_name(p, vid, name_ptr, name_len);
    ast_set_child1(p, vid, type);
    or (init != 0) { ast_set_child2(p, vid, init); };
    or (is_const == 1) {
        ls_bit64 f0 = get_ast_flags(p, vid);
        ast_set_flags(p, vid, f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

// ============================================================
// 函数解析
// ============================================================
// ★ 2026-12-03（对齐 sema_ls / C 版 parse_contract_pred）：
//   ENSURE:(cond) / REQUIRE:(cond) —— 返回契约 / 传参契约的谓词前缀。
//   ⚠️ 连山坑：advance 后立刻缓存 cur_kind，否则再求值拿到旧 token（MEMORY 传参铁律）。
ls_bit64 parse_contract_pred(Parser *p){
    or (cur_kind(p) != TOK_IDENT) { return 0; };
    or (peek_kind(p, 1) != TOK_COLON) { return 0; };
    ls_bit64 sp = cur_str_ptr(p);
    ls_bit64 sl = cur_str_len(p);
    ls_bit64 is_ensure = 0;
    or ((str_eq(sp, sl, lit_ptr("ENSURE"), 6)) == 1) { is_ensure = 1; };
    ls_bit64 is_require = 0;
    or ((str_eq(sp, sl, lit_ptr("REQUIRE"), 7)) == 1) { is_require = 1; };
    or (is_ensure == 0 && is_require == 0) { return 0; };
    advance(p);   // 名字
    advance(p);   // ':'
    ls_bit64 lp_cur = cur_kind(p);
    or (lp_cur == TOK_LPAREN) { advance(p); };
    ls_bit64 no_lp = 0;
    or (lp_cur != TOK_LPAREN) { no_lp = 1; };
    or (no_lp == 1 && is_ensure == 1) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("ENSURE: 后面必须跟 (条件)，例如 ENSURE:(b != 0)"), 59);
        return 0;
    };
    or (no_lp == 1 && is_require == 1) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("REQUIRE: 后面必须跟 (条件)，例如 REQUIRE:(b != 0)"), 60);
        return 0;
    };
    ls_bit64 c = parse_expr(p);
    or (c == 0) { return 0; };
    ls_bit64 rp_cur = cur_kind(p);
    ls_bit64 no_rp = 0;
    or (rp_cur != TOK_RPAREN) { no_rp = 1; };
    or (rp_cur == TOK_RPAREN) { advance(p); };
    or (no_rp == 1 && is_ensure == 1) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("ENSURE: 的条件缺少 ')'"), 26);
        return 0;
    };
    or (no_rp == 1 && is_require == 1) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("REQUIRE: 的条件缺少 ')'"), 27);
        return 0;
    };
    return c;
}

ls_bit64 parse_func(Parser *p, ls_bit64 is_static, ls_bit64 is_extern, ls_bit64 is_open){

    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    /* ★ 2026-12-03（对齐 C 版 parse_func）：ENSURE:(条件) T f(...) —— 返回契约 */
    ls_bit64 ensure_id = parse_contract_pred(p);
    or (p.status != 0) { return 0; };
    /* 返回类型 */
    ls_bit64 ret_type = parse_type(p);
    or (ret_type == 0) { return 0; };

    /* 返回类型不能 const */
    ls_bit64 rf = get_ast_flags(p, ret_type);
    or ((rf & AST_FLAG_TYPE_IS_CONST) != 0) {
        set_error(p, line, col, lit_ptr("函数返回类型不能用 const"), 33);
        return 0;
    };

    /* 函数名 */
    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected function name"), 21);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    expect(p, (ls_bit64)TOK_LPAREN, lit_ptr("expected '('"), 10);

    /* 禁止 (void) / (ls_void) 空参数 */
    or (cur_kind(p) == TOK_KW_LS_VOID && peek_kind(p, 1) == TOK_RPAREN) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("空参数请用 '()'，不要用 '(void)' 或 '(ls_void)'"), 57);
        return 0;
    };

    ls_bit64 fid = ast_new(p, (ls_bit64)AST_FUNC_DECL, line, col);
    ast_set_name(p, fid, name_ptr, name_len);
    ls_bit64 f0 = 0;
    or (is_extern != 0) { f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0)   { f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags(p, fid, f0);
    ast_set_child3(p, fid, ret_type);   // S4: 存 ret_type
    // ★ 2026-12-03（对齐 sema get_ensure_cond）：ENSURE: 条件挂 child4
    or (ensure_id != 0) {
        ls_bit64 en = ast_new(p, (ls_bit64)AST_ENSURE_COND, line, col);
        ast_set_child1(p, en, ensure_id);
        ast_set_child4(p, fid, en);
    };

    /* 参数循环 */
    loop (; ; ; ;) {
        or (cur_kind(p) == TOK_RPAREN || cur_kind(p) == TOK_EOF) { loopStop; };

        /* 参数开头 const 报错 */
        or (cur_kind(p) == TOK_KW_CONST) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("函数参数不能用 const（用 '*' 决定是否可修改）"), 62);
            return 0;
        };

        ls_bit64 ptype = parse_type(p);
        or (ptype == 0) { return 0; };

        /* 参数类型里 is_const 报错 */
        ls_bit64 pf = get_ast_flags(p, ptype);
        or ((pf & AST_FLAG_TYPE_IS_CONST) != 0) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("函数参数不能用 const"), 27);
            return 0;
        };

        /* void / ls_void 不能作参数类型 */
        ls_bit64 tn_ptr = get_ast_name_ptr(p, ptype);
        ls_bit64 tn_len = get_ast_name_len(p, ptype);
        or (str_eq(tn_ptr, tn_len, lit_ptr("void"), 4)) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("void/ls_void 不能作参数类型"), 34);
            return 0;
        };
        or (str_eq(tn_ptr, tn_len, lit_ptr("ls_void"), 7)) {
            set_error(p, cur_line(p), cur_col(p),
                      lit_ptr("void/ls_void 不能作参数类型"), 34);
            return 0;
        };

        /* 参数名 */
        or (cur_kind(p) != TOK_IDENT) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("expected parameter name"), 23);
            return 0;
        };
        ls_bit64 pline = cur_line(p);
        ls_bit64 pcol = cur_col(p);
        ls_bit64 pp = cur_str_ptr(p);
        ls_bit64 pl = cur_str_len(p);
        advance(p);

        ls_bit64 pid = ast_new(p, (ls_bit64)AST_PARAM, pline, pcol);
        ast_set_name(p, pid, pp, pl);
        ast_set_child1(p, pid, ptype);
        ast_add_child(p, fid, pid);

        or (cur_kind(p) == TOK_COMMA) { advance(p); };
    };
    expect(p, (ls_bit64)TOK_RPAREN, lit_ptr("expected ')'"), 10);

    /* 禁止 -> 返回类型 */
    or (cur_kind(p) == TOK_ARROW) {
        set_error(p, cur_line(p), cur_col(p),
                  lit_ptr("返回类型应写在函数名之前，不要用 '->'"), 53);
        return 0;
    };

    /* v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
     * 契约只认 '@' 三种形态：函数契约 @f(args)、返回契约 return @(P)、变量契约 T x=@(P)(E)。
     * 函数头后不再接受任何 @ 声明。 */
    or (cur_kind(p) == TOK_AT) {
        set_error_ex(p, cur_line(p), cur_col(p),
                     lit_ptr("函数头后不能再写 @ 契约声明（@EnterMust/@OutputEnsures 已删除）"), 80,
                     lit_ptr("契约写法：函数契约 @f(参数)、返回契约 return @(条件)、变量契约 T x = @(条件)(初值);"), 110);
        return 0;
    };

    /* extern 函数无体 */
    or (is_extern != 0) {
        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);
        return fid;
    };

    /* 前向声明 */
    or (cur_kind(p) == TOK_SEMI) {
        advance(p);
        ls_bit64 ff = get_ast_flags(p, fid);
        ast_set_flags(p, fid, ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };

    /* 函数体 */
    ls_bit64 body = parse_block(p);
    or (body == 0) { return 0; };
    ast_set_child2(p, fid, body);
    return fid;
}

// ============================================================
// struct / enum / typedef
// ============================================================
ls_bit64 parse_struct(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected bitGroup name"), 22);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    /* 前向声明 struct Name; */
    or (cur_kind(p) == TOK_SEMI) {
        advance(p);
        ls_bit64 sid = ast_new(p, (ls_bit64)AST_STRUCT_DECL, line, col);
        ast_set_name(p, sid, name_ptr, name_len);
        tns_add_ls(p, name_ptr, name_len);
        ast_set_flags(p, sid, (ls_bit64)AST_FLAG_STRUCT_IS_FORWARD);   /* is_forward = 2 */
        return sid;
    };

    expect(p, (ls_bit64)TOK_LBRACE, lit_ptr("expected '{'"), 10);

    ls_bit64 sid_x8844 = ast_new(p, (ls_bit64)AST_STRUCT_DECL, line, col);
    ast_set_name(p, sid_x8844, name_ptr, name_len);
    tns_add_ls(p, name_ptr, name_len);





    loop (; cur_kind(p) != TOK_RBRACE && cur_kind(p) != TOK_EOF ; ; ;) {
        /* C 风格：type name [N] [M] ...; */
        ls_bit64 ftype = parse_type(p);
        or (ftype == 0) { return 0; };

        or (cur_kind(p) != TOK_IDENT) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("expected field name"), 19);
            return 0;
        };
        ls_bit64 fline = cur_line(p);
        ls_bit64 fcol = cur_col(p);
        ls_bit64 fptr = cur_str_ptr(p);
        ls_bit64 flen = cur_str_len(p);
        advance(p);

        /* 新增：字段数组维度 type name[N][M]... 或 type name[] */
        ls_bit64 fdims[8];
        ls_bit64 fdi = 0;
        loop (; fdi < 8 ;; ;) {
            fdims[fdi] = 0;
            fdi = fdi + 1;
        };
        ls_bit64 fn_dims = 0;
        ls_bit64 farray_size = 0;
        ls_bit64 is_dynamic = 0;

        loop (; cur_kind(p) == TOK_LBRACKET ; ; ;) {
            advance(p);
            or (cur_kind(p) == TOK_RBRACKET) {
                advance(p);
                // 动态数组 []：struct 字段不支持
                set_error(p, cur_line(p), cur_col(p),
                          lit_ptr("struct 字段不支持动态数组 '[]'，请用定长 '[N]'"), 60);
                return 0;
            };
            or (cur_kind(p) == TOK_INT_LIT) {
                ls_bit64 sz = cur_int(p);
                advance(p);
                expect(p, (ls_bit64)TOK_RBRACKET, lit_ptr("expected ']'"), 10);
                or (fn_dims < 8) {
                    fdims[fn_dims] = sz;
                    fn_dims = fn_dims + 1;
                };
            };
        };

        // 计算 array_size
        or (fn_dims > 0) {
            ls_bit64 total = 1;
            ls_bit64 k = 0;
            loop (; k < fn_dims ; ; ;) {
                total = total * fdims[k];
                k = k + 1;
            };
            farray_size = total;
        };

        // 写 ftype 的数组维度（如果 ftype 不是数组，fn_dims=0，ast_set_array_dims 清零）
        ast_set_n_dims(p, ftype, 0);
        ast_set_array_size(p, ftype, 0);
        or (fn_dims > 0) {
            ls_bit64 fk = 0;
            loop (; fk < fn_dims ;; ;) {
                ast_set_array_dim(p, ftype, fk, fdims[fk]);
                fk = fk + 1;
            };
            ast_set_n_dims(p, ftype, fn_dims);
            ast_set_array_size(p, ftype, farray_size);
        };

        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);

        ls_bit64 fid = ast_new(p, (ls_bit64)AST_VAR_DECL, fline, fcol);
        ast_set_name(p, fid, fptr, flen);
        ast_set_child1(p, fid, ftype);
        ast_add_child(p, sid_x8844, fid);
    };




    expect(p, (ls_bit64)TOK_RBRACE, lit_ptr("expected '}'"), 10);
    or (cur_kind(p) == TOK_SEMI) { advance(p); };
    return sid_x8844;
}

ls_bit64 parse_enum(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected bitSort name"), 21);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    expect(p, (ls_bit64)TOK_LBRACE, lit_ptr("expected '{'"), 10);

    ls_bit64 eid = ast_new(p, (ls_bit64)AST_ENUM_DECL, line, col);
    ast_set_name(p, eid, name_ptr, name_len);
    tns_add_ls(p, name_ptr, name_len);

    // enum 隐式自动递增（对齐 C 版 parse_enum 的 next_val）
    ls_bit64 next_val = 0;

    loop (; cur_kind(p) != TOK_RBRACE && cur_kind(p) != TOK_EOF ; ; ;) {
        or (cur_kind(p) != TOK_IDENT) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("expected bitSort value name"), 27);
            return 0;
        };
        ls_bit64 vline = cur_line(p);
        ls_bit64 vcol = cur_col(p);
        ls_bit64 vptr = cur_str_ptr(p);
        ls_bit64 vlen = cur_str_len(p);
        advance(p);

        ls_bit64 vval = next_val;
        or (cur_kind(p) == TOK_ASSIGN) {
            advance(p);
            ls_bit64 expr_id = parse_expr(p);
            or (expr_id == 0) { return 0; };
            or (get_ast_kind(p, expr_id) == AST_INT_LIT) {
                vval = get_ast_int(p, expr_id);
            };
            // 非常量表达式（如 1 << 4）暂不支持，vval 保持 next_val
        };
        next_val = vval + 1;
        ls_bit64 vid = ast_new(p, (ls_bit64)AST_IDENT, vline, vcol);
        ast_set_name(p, vid, vptr, vlen);
        ast_set_int(p, vid, vval);

        ast_add_child(p, eid, vid);
        or (cur_kind(p) == TOK_COMMA) { advance(p); };
        or (cur_kind(p) == TOK_RBRACE || cur_kind(p) == 0) { loopStop; };
    };
    expect(p, (ls_bit64)TOK_RBRACE, lit_ptr("expected '}'"), 10);
    or (cur_kind(p) == TOK_SEMI) { advance(p); };
    return eid;
}

ls_bit64 parse_typedef(Parser *p){
    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    advance(p);

    ls_bit64 base = parse_type(p);
    or (base == 0) { return 0; };

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected bitNickName alias name"), 31);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);

    ls_bit64 tid = ast_new(p, (ls_bit64)AST_TYPEDEF_DECL, line, col);
    ast_set_name(p, tid, name_ptr, name_len);
    tns_add_ls(p, name_ptr, name_len);

    ast_set_child1(p, tid, base);
    return tid;
}

// ============================================================
// module 解析
// ============================================================
ls_bit64 parse_module(Parser *p){

    ls_bit64 line = cur_line(p);
    ls_bit64 col = cur_col(p);
    or (cur_kind(p) != TOK_KW_MODULE) {
        set_error(p, line, col, lit_ptr("expected 'module'"), 16);
        return 0;
    };
    advance(p);

    or (cur_kind(p) != TOK_IDENT) {
        set_error(p, cur_line(p), cur_col(p), lit_ptr("expected module name"), 20);
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr(p);
    ls_bit64 name_len = cur_str_len(p);
    advance(p);

    expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);

    ls_bit64 mid = ast_new(p, (ls_bit64)AST_MODULE, line, col);
    ast_set_name(p, mid, name_ptr, name_len);

    /* import */
    loop (; cur_kind(p) == TOK_KW_IMPORT ; ; ;) {
        ls_bit64 iline = cur_line(p);
        ls_bit64 icol = cur_col(p);
        advance(p);

        or (cur_kind(p) != TOK_IDENT) {
            set_error(p, cur_line(p), cur_col(p), lit_ptr("expected module name"), 20);
            return 0;
        };
        ls_bit64 mptr = cur_str_ptr(p);
        ls_bit64 mlen = cur_str_len(p);
        advance(p);

        expect(p, (ls_bit64)TOK_SEMI, lit_ptr("expected ';'"), 10);

        ls_bit64 imp = ast_new(p, (ls_bit64)AST_IMPORT, iline, icol);
        ast_set_name(p, imp, mptr, mlen);
        ast_add_child(p, mid, imp);
    };

    //or(){}后没有";"的命中跳出整个or链。
    loop (; cur_kind(p) != TOK_EOF ; ; ;) {
        ls_bit64 start_pos = p.tok_pos;
        ls_bit64 k = cur_kind(p);
        ls_bit64 is_extern = 0;

        //第一个or链开始
        /* extern */
        or (k == TOK_KW_EXTERN) {
            is_extern = 1;
            advance(p);
            k = cur_kind(p);
        };

        //第二个or链开始
        /* open */
        or (k == TOK_KW_OPEN) {
            advance(p);
            ls_bit64 pk = cur_kind(p);
            ls_bit64 open_done = 0;

            /* open const T x = ...; */
            or (pk == TOK_KW_CONST && open_done == 0) {
                advance(p);
                ls_bit64 v = parse_var_decl_c_style(p,1);
                or (v == 0) { return 0; };
                ls_bit64 f0 = get_ast_flags(p, v);
                ast_set_flags(p, v, f0 + AST_FLAG_VAR_IS_OPEN);    // ← bit 3 = is_open
                ast_add_child(p, mid, v);
                open_done = 1;
            };
            /* open bitGroup */
            or (pk == TOK_KW_STRUCT && open_done == 0) {
                ls_bit64 s = parse_struct(p);
                or (s == 0) { return 0; };
                ls_bit64 f = get_ast_flags(p, s);
                ast_set_flags(p, s, f + AST_FLAG_OPEN_IS_OPEN);   /* is_open = 1 */
                ast_add_child(p, mid, s);
                open_done = 1;
            };
            /* open enum */
            or (pk == TOK_KW_ENUM && open_done == 0) {
                ls_bit64 e = parse_enum(p);
                or (e == 0) { return 0; };
                ls_bit64 f_x9112 = get_ast_flags(p, e);
                ast_set_flags(p, e, f_x9112 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child(p, mid, e);
                open_done = 1;
            };
            /* open typedef */
            or (pk == TOK_KW_TYPEDEF && open_done == 0) {
                ls_bit64 td = parse_typedef(p);
                or (td == 0) { return 0; };
                ls_bit64 f_x9121 = get_ast_flags(p, td);
                ast_set_flags(p, td, f_x9121 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child(p, mid, td);
                open_done = 1;
            };
            /* open 变量 / 数组（内置类型）：open ls_bit64 g = 0; / open ls_bit64 g[8]; */
            or ((pk == TOK_KW_LS_VOID || pk == TOK_KW_LS_MEM || pk == TOK_IDENT) && open_done == 0) {
                ls_bit64 pk1 = peek_kind(p, 1);
                ls_bit64 pk2 = peek_kind(p, 2);
                // 变量 / 数组的判定：名字后面跟 [ = ; 之一
                ls_bit64 is_var = 0;
                or (pk1 == TOK_IDENT && (pk2 == TOK_LBRACKET || pk2 == TOK_ASSIGN || pk2 == TOK_SEMI)) {
                    is_var = 1;
                };
                or (is_var == 1) {
                    ls_bit64 v_x9136 = parse_var_decl_c_style(p, 0);
                    or (v_x9136 == 0) { return 0; };
                    ls_bit64 f0_x9138 = get_ast_flags(p, v_x9136);
                    ast_set_flags(p, v_x9136, f0_x9138 + AST_FLAG_VAR_IS_OPEN);
                    ast_add_child(p, mid, v_x9136);
                    open_done = 1;
                };
                or (is_var == 0) {
                    ls_bit64 fn = parse_func(p, 0, is_extern, 1);
                    or (fn == 0) { return 0; };
                    ast_add_child(p, mid, fn);
                    open_done = 1;
                };
            };
            /* open 后无合法声明 */
            or (open_done == 0) {
                set_error(p, cur_line(p), cur_col(p),
                          lit_ptr("open 只能用于 const / struct / enum / typedef / 函数"), 58);
                return 0;
            };
        };

        /* ★ 2026-12-03（对齐 C 版顶层分发）：ENSURE:(条件) T f(...) 返回契约函数
           ⚠️ 连山坑：or 块里 return 之后，下面通用分支的 or 可能仍执行
              （见 MEMORY：or 块错误分支穿透），所以命中后必须 loopStop 跳出本轮循环。 */
        or (k == TOK_IDENT) {
            ls_bit64 esp = cur_str_ptr(p);
            ls_bit64 esl = cur_str_len(p);
            or ((str_eq(esp, esl, lit_ptr("ENSURE"), 6)) == 1 && peek_kind(p, 1) == TOK_COLON) {
                ls_bit64 fn_e = parse_func(p, 0, is_extern, 0);
                or (fn_e == 0) { return 0; };
                ast_add_child(p, mid, fn_e);
                loopStop;
            };
        };

        //第三个or链开始
        /* static / inline 报错（C 侧匹配入口已删，两边对称）*/
        or (k == TOK_IDENT) {
            ls_bit64 sp = cur_str_ptr(p);
            ls_bit64 sl = cur_str_len(p);
            or (str_eq(sp, sl, lit_ptr("static"), 6)) {
                set_error(p, cur_line(p), cur_col(p), lit_ptr("static 不支持，所有声明默认私有，公有请用 open"), 63);
                return 0;
            };
            or (str_eq(sp, sl, lit_ptr("inline"), 6)) {
                set_error(p, cur_line(p), cur_col(p), lit_ptr("inline 不支持，所有函数默认内联，请删除 inline"), 62);
                return 0;
            };
        };

        //第四个or链开始
        /* 函数声明：k==TOK_IDENT（IDENT 类型名）或 k==TOK_KW_LS_VOID/7/8（内置关键字类型）——二选一用 if */
        ls_bit64 is_func_decl = 0;
        or (k == TOK_IDENT) { is_func_decl = 1; };
        or (k == TOK_KW_LS_VOID || k == TOK_KW_LS_MEM) { is_func_decl = 1; };
        /* ENSURE: 已单独消费，这里必须排除（否则会把 ENSURE 当类型名） */
        or (k == TOK_IDENT) {
            ls_bit64 esp2 = cur_str_ptr(p);
            ls_bit64 esl2 = cur_str_len(p);
            or ((str_eq(esp2, esl2, lit_ptr("ENSURE"), 6)) == 1 && peek_kind(p, 1) == TOK_COLON) {
                is_func_decl = 0;
            };
        };
        // S8.10：类型名（含 typedef 别名 / struct / enum）当返回类型
        //   → 顶层 `Alias name(...)` / `Alias arr[4];` 不能再一律当变量
        or (k == TOK_IDENT) {
            ls_bit64 tn_ptr = cur_str_ptr(p);
            ls_bit64 tn_len = cur_str_len(p);
            or (tns_has_ls(p, tn_ptr, tn_len) == 1) { is_func_decl = 1; };
        };
        or (is_func_decl == 1) {
            /* "类型 名字 (" → 函数；"类型 名字 [ = ;" → 变量/数组 */
            ls_bit64 pk1_x9209 = peek_kind(p, 1);
            ls_bit64 pk2_x9210 = peek_kind(p, 2);
            // 变量 / 数组的判定：名字后面跟 [ = ; 之一（且不是 extern）
            ls_bit64 is_var_x9212 = 0;
            or (is_extern == 0 && pk1_x9209 == TOK_IDENT && (pk2_x9210 == TOK_LBRACKET || pk2_x9210 == TOK_ASSIGN || pk2_x9210 == TOK_SEMI)) {
                is_var_x9212 = 1;
            };
            or (is_var_x9212 == 1) {
                ls_bit64 v_x9217 = parse_var_decl_c_style(p, 0);
                or (v_x9217 == 0) { return 0; };
                ast_add_child(p, mid, v_x9217);
            };
            or (is_var_x9212 == 0) {
                ls_bit64 fn_x9222 = parse_func(p, 0, is_extern, 0);
                or (fn_x9222 == 0) { return 0; };
                ast_add_child(p, mid, fn_x9222);
            };
        };

        //第五个or链开始
        /* struct / enum / typedef */
        or (k == TOK_KW_STRUCT) {
            ls_bit64 s_x9231 = parse_struct(p);
            or (s_x9231 == 0) { return 0; };
            ast_add_child(p, mid, s_x9231);
        }
        or (k == TOK_KW_ENUM) {
            ls_bit64 e_x9236 = parse_enum(p);
            or (e_x9236 == 0) { return 0; };
            ast_add_child(p, mid, e_x9236);
        }
        or (k == TOK_KW_TYPEDEF) {
            ls_bit64 td_x9250 = parse_typedef(p);
            or (td_x9250 == 0) { return 0; };
            ast_add_child(p, mid, td_x9250);
        }
        /* 模块级 const */
        or (k == TOK_KW_CONST) {
            advance(p);
            ls_bit64 v_x9257 = parse_var_decl_c_style(p,1);
            or (v_x9257 == 0) { return 0; };
            ast_add_child(p, mid, v_x9257);
        }

        //第六个or链开始
        /* 哨兵 */
        or(p.tok_pos == start_pos){
            set_error(p, cur_line(p), cur_col(p), lit_ptr("函数返回类型的声明缺失"), 33);
            return 0;
        };
    };
    return mid;
}

// ============================================================
// ============================================================
// token dump（对齐 C 版 src/main.c 的 --dump-tokens）
//   C 版： "行:列: 名字" + IDENT 附 '原文' + INT_LIT 附数值
// ============================================================
ls_bit64 tok_kind_str(ls_bit64 k){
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
ls_bit64 dump_tokens_all(Parser *p){
    ls_bit64 j = 0;
    loop (; j < p.tok_count ; ; ;) {
        ls_bit64 k = get_tok_kind(p, j);
        or (k == TOK_EOF) { loopStop; };
        ls_print_int(get_tok_line(p, j));
        ls_emit_print_str(lit_ptr(":"));
        ls_print_int(get_tok_col(p, j));
        ls_emit_print_str(lit_ptr(": "));
        ls_emit_print_str(tok_kind_str(k));
        or (k == TOK_IDENT) {
            ls_bit64 sp = get_tok_str_ptr(p, j);
            ls_bit64 sl = get_tok_str_len(p, j);
            or (sp != 0 && sl > 0) {
                ls_emit_print_str(lit_ptr(" '"));
                ls_print_str_fd(1, sp, sl);
                ls_emit_print_str(lit_ptr("'"));
            };
        };
        or (k == TOK_INT_LIT) {
            ls_emit_print_str(lit_ptr(" "));
            ls_print_int(get_tok_int(p, j));
        };
        ls_print_ln();
        j = j + 1;
    };
    return 0;
}

// dump_ast（对齐 C 版 ls_ast_dump）
// ============================================================
ls_bit64 dump_indent(ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_emit_print_str(lit_ptr("  "));
        i = i + 1;
    };
    return 0;
}

ls_bit64 print_name(Parser *p, ls_bit64 id){
    ls_bit64 ptr = get_ast_name_ptr(p, id);
    ls_bit64 len = get_ast_name_len(p, id);
    ls_bit64 i = 0;
    loop (; i < len ; ; ;) {
        ls_print_str(ptr + i, 1);
        i = i + 1;
    };
    return 0;
}

ls_bit64 dump_ast(Parser *p, ls_bit64 id, ls_bit64 indent){
    or (id == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, id);

    or (kind == 1) {
        ls_emit_print_str(lit_ptr("MODULE "));
        print_name(p, id);
        ls_print_ln();
        ls_bit64 n = ast_child_count(p, id);
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            dump_indent(1);
            dump_ast(p, ast_child(p, id, i), indent + 1);
            i = i + 1;
        };
        return 0;
    };

    or (kind == AST_IMPORT) {  /* 原误写 TOK_IDENT */
        ls_emit_print_str(lit_ptr("IMPORT "));
        print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_INT_LIT) {
        ls_bit64 flags = get_ast_flags(p, id);
        ls_bit64 is_forward = (flags & AST_FLAG_FUNC_IS_FORWARD) / AST_FLAG_FUNC_IS_FORWARD;
        ls_bit64 is_open = (flags & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
        or (is_open != 0) { ls_emit_print_str(lit_ptr("FUNC open ")); };
        or (is_open == 0) { ls_emit_print_str(lit_ptr("FUNC ")); };
        print_name(p, id);
        or (is_forward != 0) { ls_emit_print_str(lit_ptr(" (forward)")); };
        ls_emit_print_str(lit_ptr(" ("));
        ls_bit64 n_x9437 = ast_child_count(p, id);
        ls_bit64 cnt = 0;
        ls_bit64 i_x9439 = 0;
        loop (; i_x9439 < n_x9437 ; ; ;) {
            ls_bit64 cid = ast_child(p, id, i_x9439);
            or (get_ast_kind(p, cid) == AST_PARAM) { cnt = cnt + 1; };
            i_x9439 = i_x9439 + 1;
        };
        ls_print_int(cnt);
        ls_emit_print_str(lit_ptr(" params)"));
        ls_print_ln();
        i_x9439 = 0;
        loop (; i_x9439 < n_x9437 ; ; ;) {
            dump_indent(1);
            dump_ast(p, ast_child(p, id, i_x9439), indent + 1);
            i_x9439 = i_x9439 + 1;
        };
        ls_bit64 body = get_ast_child2(p, id);
        or (body != 0) {
            dump_indent(1);
            dump_ast(p, body, indent + 1);
        };
        return 0;
    };

    or (kind == AST_VAR_DECL) {  /* 原误写 TOK_STRING_LIT */
        ls_emit_print_str(lit_ptr("VAR "));
        print_name(p, id);
        ls_print_ln();
        ls_bit64 c2 = get_ast_child2(p, id);
        or (c2 != 0) {
            dump_indent(1);
            dump_ast(p, c2, indent + 1);
        };
        return 0;
    };

    or (kind == AST_PARAM) {  /* 原误写 TOK_FLOAT_LIT */
        ls_emit_print_str(lit_ptr("PARAM "));
        print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_LS_VOID) {
        ls_bit64 n_x9482 = ast_child_count(p, id);
        ls_emit_print_str(lit_ptr("BLOCK ("));
        ls_print_int(n_x9482);
        ls_emit_print_str(lit_ptr(" stmts)"));
        ls_print_ln();
        ls_bit64 i_x9487 = 0;
        loop (; i_x9487 < n_x9482 ; ; ;) {
            dump_indent(1);
            dump_ast(p, ast_child(p, id, i_x9487), indent + 1);
            i_x9487 = i_x9487 + 1;
        };
        return 0;
    };

    // ⚠️ 这里必须用 AST_RETURN(=7)，不能用 TOK_KW_LS_MEM(=8)——
    //    ast_new 存的是 AST_* 枚举，不是 TOK_* 枚举。（2026-11-18 修）
    or (kind == AST_RETURN) {
        ls_emit_print_str(lit_ptr("RETURN"));
        ls_print_ln();
        ls_bit64 c1 = get_ast_child1(p, id);
        or (c1 != 0) {
            dump_indent(1);
            dump_ast(p, c1, indent + 1);
        };
        return 0;
    };

    or (kind == AST_IF) {  /* 原误写 TOK_KW_STRUCT */
        ls_emit_print_str(lit_ptr("IF"));
        ls_print_ln();
        dump_indent(1);
        ls_emit_print_str(lit_ptr("cond:"));
        ls_print_ln();
        dump_indent(2);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        dump_indent(1);
        ls_emit_print_str(lit_ptr("then:"));
        ls_print_ln();
        dump_indent(2);
        dump_ast(p, get_ast_child2(p, id), indent + 1);
        ls_bit64 c3 = get_ast_child3(p, id);
        or (c3 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("else:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c3, indent + 1);
        };
        return 0;
    };

    or (kind == AST_FOR) {  /* 原误写 TOK_KW_ENUM */
        ls_emit_print_str(lit_ptr("FOR"));
        ls_print_ln();
        ls_bit64 c1_x9536 = get_ast_child1(p, id);
        or (c1_x9536 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("init:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c1_x9536, indent + 1);
        };
        ls_bit64 c2_x9544 = get_ast_child2(p, id);
        or (c2_x9544 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("cond:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c2_x9544, indent + 1);
        };
        ls_bit64 c3_x9552 = get_ast_child3(p, id);
        or (c3_x9552 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("step:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c3_x9552, indent + 1);
        };
        ls_bit64 c5 = get_ast_child5(p, id);
        or (c5 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("extra:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c5, indent + 1);
        };
        ls_bit64 c4 = get_ast_child4(p, id);
        or (c4 != 0) {
            dump_indent(1);
            ls_emit_print_str(lit_ptr("body:"));
            ls_print_ln();
            dump_indent(2);
            dump_ast(p, c4, indent + 1);
        };
        return 0;
    };

    or (kind == AST_OR_CHAIN) {  /* 原误写 TOK_KW_RESERVED */
        ls_emit_print_str(lit_ptr("(OR_CHAIN)"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_OR_BRANCH) {  /* 原误写 TOK_KW_TYPEDEF */
        ls_emit_print_str(lit_ptr("(OR_BRANCH)"));
        ls_print_ln();
        return 0;
    };

    or (kind == TOK_KW_CONST) {
        ls_bit64 op = get_ast_op(p, id);
        ls_emit_print_str(lit_ptr("ASSIGN "));
        or (op == 22) { ls_emit_print_str(lit_ptr("=")); };
        or (op == 23) { ls_emit_print_str(lit_ptr("+=")); };
        or (op == 24) { ls_emit_print_str(lit_ptr("-=")); };
        or (op == 25) { ls_emit_print_str(lit_ptr("*=")); };
        or (op == 26) { ls_emit_print_str(lit_ptr("/=")); };
        or (op == 27) { ls_emit_print_str(lit_ptr("%=")); };
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        dump_indent(1);
        dump_ast(p, get_ast_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_EXPR_STMT) {  /* 原误写 TOK_KW_BREAK */
        ls_emit_print_str(lit_ptr("EXPR_STMT"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_BREAK) {  /* 原误写 TOK_KW_RETURN */
        ls_emit_print_str(lit_ptr("(BREAK)"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STOP_OR) {  /* 原误写 TOK_KW_SIZEOF */
        ls_emit_print_str(lit_ptr("STOP_OR_CHAIN"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STRUCT_DECL) {  /* 原误写 TOK_KW_EXTERN */
        ls_emit_print_str(lit_ptr("STRUCT "));
        print_name(p, id);
        ls_emit_print_str(lit_ptr(" ("));
        ls_bit64 n_x9632 = ast_child_count(p, id);
        ls_print_int(n_x9632);
        ls_emit_print_str(lit_ptr(" fields)"));
        ls_print_ln();
        ls_bit64 i_x9636 = 0;
        loop (; i_x9636 < n_x9632 ; ; ;) {
            dump_indent(1);
            dump_ast(p, ast_child(p, id, i_x9636), indent + 1);
            i_x9636 = i_x9636 + 1;
        };
        return 0;
    };

    or (kind == AST_ENUM_DECL) {  /* 原误写 TOK_KW_INLINE */
        ls_emit_print_str(lit_ptr("(ENUM_DECL)"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_TYPEDEF_DECL) {  /* 原误写 TOK_KW_IF */
        ls_emit_print_str(lit_ptr("(TYPEDEF_DECL)"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_MEMBER_ACCESS) {  /* 原误写 TOK_KW_ELSE */
        ls_emit_print_str(lit_ptr("MEMBER"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        ls_emit_print_str(lit_ptr("  ."));
        print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == AST_ADDR) {  /* 原误写 TOK_KW_FOR */
        ls_emit_print_str(lit_ptr("ADDR"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_DEREF) {  /* 原误写 TOK_KW_OR */
        ls_emit_print_str(lit_ptr("DEREF"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_ARRAY_SUBSCRIPT) {  /* 原误写 TOK_KW_OR_NEXT */
        ls_emit_print_str(lit_ptr("SUBSCRIPT"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        dump_indent(1);
        dump_ast(p, get_ast_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == TOK_KW_MODULE) {
        ls_bit64 op_x9695 = get_ast_op(p, id);
        ls_emit_print_str(lit_ptr("BINARY "));
        or (op_x9695 == 1)  { ls_emit_print_str(lit_ptr("+")); };
        or (op_x9695 == 2)  { ls_emit_print_str(lit_ptr("-")); };
        or (op_x9695 == 3)  { ls_emit_print_str(lit_ptr("*")); };
        or (op_x9695 == 4)  { ls_emit_print_str(lit_ptr("/")); };
        or (op_x9695 == 5)  { ls_emit_print_str(lit_ptr("%")); };
        or (op_x9695 == 7)  { ls_emit_print_str(lit_ptr("&")); };
        or (op_x9695 == 8)  { ls_emit_print_str(lit_ptr("|")); };
        or (op_x9695 == 9)  { ls_emit_print_str(lit_ptr("^")); };
        or (op_x9695 == 11) { ls_emit_print_str(lit_ptr("<<")); };
        or (op_x9695 == 12) { ls_emit_print_str(lit_ptr(">>")); };
        or (op_x9695 == 13) { ls_emit_print_str(lit_ptr("&&")); };
        or (op_x9695 == 14) { ls_emit_print_str(lit_ptr("||")); };
        or (op_x9695 == 16) { ls_emit_print_str(lit_ptr("==")); };
        or (op_x9695 == 17) { ls_emit_print_str(lit_ptr("!=")); };
        or (op_x9695 == 18) { ls_emit_print_str(lit_ptr("<")); };
        or (op_x9695 == 19) { ls_emit_print_str(lit_ptr(">")); };
        or (op_x9695 == 20) { ls_emit_print_str(lit_ptr("<=")); };
        or (op_x9695 == 21) { ls_emit_print_str(lit_ptr(">=")); };
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        dump_indent(1);
        dump_ast(p, get_ast_child2(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_UNARY) {  /* 原误写 TOK_KW_IMPORT */
        ls_emit_print_str(lit_ptr("UNARY -"));
        ls_print_ln();
        dump_indent(1);
        dump_ast(p, get_ast_child1(p, id), indent + 1);
        return 0;
    };

    or (kind == AST_CALL) {  /* 原误写 TOK_KW_OPEN */
        ls_emit_print_str(lit_ptr("CALL ("));
        ls_bit64 n_x9733 = ast_child_count(p, id);
        ls_print_int(n_x9733);
        ls_emit_print_str(lit_ptr(" args)"));
        ls_print_ln();
        ls_bit64 c1_x9737 = get_ast_child1(p, id);
        or (c1_x9737 != 0) {
            dump_indent(1);
            dump_ast(p, c1_x9737, indent + 1);
        };
        ls_bit64 i_x9742 = 0;
        loop (; i_x9742 < n_x9733 ; ; ;) {
            dump_indent(1);
            dump_ast(p, ast_child(p, id, i_x9742), indent + 1);
            i_x9742 = i_x9742 + 1;
        };
        return 0;
    };

    or (kind == AST_IDENT) {  /* 原误写 TOK_LPAREN */
        ls_emit_print_str(lit_ptr("IDENT "));
        print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == AST_INT_LIT) {  /* 原误写 TOK_RPAREN */
        ls_emit_print_str(lit_ptr("INT "));
        ls_print_int(get_ast_int(p, id));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_FLOAT_LIT) {  /* 原误写 TOK_LBRACE */
        ls_emit_print_str(lit_ptr("(FLOAT_LIT)"));
        ls_print_ln();
        return 0;
    };

    or (kind == AST_TYPE) {  /* 原误写 TOK_RBRACE */
        ls_emit_print_str(lit_ptr("TYPE "));
        print_name(p, id);
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STRING_LIT) {  /* 原误写 TOK_LBRACKET */
        ls_emit_print_str(lit_ptr("STRING \""));
        ls_bit64 sptr = get_ast_name_ptr(p, id);
        ls_bit64 slen = get_ast_name_len(p, id);
        ls_bit64 i_x9782 = 0;
        loop (; i_x9782 < slen ; ; ;) {
            ls_bit64 c = ls_char_at(sptr, i_x9782);
            ls_bit64 handled = 0;
            or (c == 92 && i_x9782 + 1 < slen) {
                ls_bit64 nc = ls_char_at(sptr, i_x9782 + 1);
                or (nc == 110) { ls_print_ln(); i_x9782 = i_x9782 + 2; handled = 1; };
                or (nc == 116) { ls_emit_print_str(lit_ptr("\t")); i_x9782 = i_x9782 + 2; handled = 1; };
                or (nc == 34)  { ls_emit_print_str(lit_ptr("\"")); i_x9782 = i_x9782 + 2; handled = 1; };
                or (nc == 92)  { ls_emit_print_str(lit_ptr("\\")); i_x9782 = i_x9782 + 2; handled = 1; };
            };
            or (handled == 0) {
                ls_print_str(sptr + i_x9782, 1);
                i_x9782 = i_x9782 + 1;
            };
        };
        ls_emit_print_str(lit_ptr("\""));
        ls_print_ln();
        return 0;
    };

    ls_emit_print_str(lit_ptr("("));
    ls_print_int(kind);
    ls_emit_print_str(lit_ptr(")"));
    ls_print_ln();
    return 0;
}

ls_bit64 tns_has_ls(Parser *p, ls_bit64 name_ptr, ls_bit64 len){

    ls_bit64 i = 0;
    loop (; i < p.n_type_names ; ; ;) {
        ls_bit64 *ptrs[] = p.type_name_ptrs;
        ls_bit64 *lens[] = p.type_name_lens;

//        or (ptrs[i] == 0) { i = i + 1; };   // ← 跳过空槽
//        or (lens[i] == len && str_eq(ptrs[i], lens, name_ptr, len) == 1) {
//ls_emit_print_str(lit_ptr("HIT i="));
//ls_print_int(i);
//ls_print_ln();
//            return 1;
//        };




        ls_bit64 pi = ptrs[i];
        ls_bit64 li = lens[i];
        or (li == len) {
            or (str_eq(pi, li, name_ptr, len) == 1) {
                return 1;
            };
        };



        i = i + 1;
    };
    return 0;
}

ls_bit64 tns_add_ls(Parser *p, ls_bit64 name_ptr, ls_bit64 len){
    or (tns_has_ls(p, name_ptr, len) == 1) { return 0; };
    or (p.n_type_names >= p.cap_type_names) {
        ls_bit64 new_cap = p.cap_type_names * 2;
        ls_bit64 old_bytes = p.cap_type_names * 8;
        ls_bit64 new_bytes = new_cap * 8;
        p.type_name_ptrs = grow_arr(p.type_name_ptrs, old_bytes, new_bytes);
        p.type_name_lens = grow_arr(p.type_name_lens, old_bytes, new_bytes);
        p.cap_type_names = new_cap;
    };
    ls_bit64 copy = ls_alloc(len + 1);
    ls_memcpy(copy, name_ptr, len);
    ls_bit64 *ptrs[] = p.type_name_ptrs;
    ls_bit64 *lens[] = p.type_name_lens;
    ptrs[p.n_type_names] = copy;
    lens[p.n_type_names] = len;
    p.n_type_names = p.n_type_names + 1;
    return 0;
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

// ============================================================
// S5.1.1: IrBuilder 生命周期 / 扩容
//
// 语义严格照 C 版 src/ir/ir.c：
//   ls_ir_module_create  → ir_module_create
//   ls_ir_func_create    → ir_func_create
//   ls_ir_emit 的 append → inst_ensure_cap（append 前调）
//   扩容逻辑             → func_ensure_cap / inst_ensure_cap
//
// 连山 SoA 写法：
//   - "ib.field[i]" 非法 → "ls_bit64 *f[] = ib.field; f[i] = ..."
//   - 不用 {0,0,...} 初始化列表 → 循环清零
// ============================================================

// 扩容：IrInst 池（append 前调用）
ls_bit64 inst_ensure_cap(IrBuilder *ib){
    IrInstSoA *is = ib.insts;
    or (is.n_insts + 1 < is.cap_insts) { return 0; };
    ls_bit64 new_cap = is.cap_insts * 2;
    ls_bit64 old_bytes = is.cap_insts * 8;
    ls_bit64 new_bytes = new_cap * 8;

    is.op        = grow_arr_p(is.op,        old_bytes, new_bytes);
    is.dst       = grow_arr_p(is.dst,       old_bytes, new_bytes);
    is.src1      = grow_arr_p(is.src1,      old_bytes, new_bytes);
    is.src2      = grow_arr_p(is.src2,      old_bytes, new_bytes);
    is.imm       = grow_arr_p(is.imm,       old_bytes, new_bytes);
    is.label_ptr = grow_arr_p(is.label_ptr, old_bytes, new_bytes);
    is.label_len = grow_arr_p(is.label_len, old_bytes, new_bytes);
    is.next      = grow_arr_p(is.next,      old_bytes, new_bytes);
    is.cap_insts = new_cap;
    return 0;
}

// 扩容：IrFunc SoA（ir_func_create 内部调用）
ls_bit64 func_ensure_cap(IrBuilder *ib){
    IrFuncSoA *fs = ib.funcs;
    or (fs.n_funcs < fs.cap_funcs) { return 0; };
    ls_bit64 new_cap = fs.cap_funcs * 2;
    ls_bit64 old_bytes = fs.cap_funcs * 8;
    ls_bit64 new_bytes = new_cap * 8;

    fs.name_ptr             = grow_arr_p(fs.name_ptr,             old_bytes, new_bytes);
    fs.name_len             = grow_arr_p(fs.name_len,             old_bytes, new_bytes);
    fs.n_params             = grow_arr_p(fs.n_params,             old_bytes, new_bytes);
    fs.n_locals             = grow_arr_p(fs.n_locals,             old_bytes, new_bytes);
    fs.next_vreg            = grow_arr_p(fs.next_vreg,            old_bytes, new_bytes);
    fs.next_label           = grow_arr_p(fs.next_label,           old_bytes, new_bytes);
    fs.head                 = grow_arr_p(fs.head,                 old_bytes, new_bytes);
    fs.tail                 = grow_arr_p(fs.tail,                 old_bytes, new_bytes);
    fs.n_contracts          = grow_arr_p(fs.n_contracts,          old_bytes, new_bytes);
    fs.func_sig_hash        = grow_arr_p(fs.func_sig_hash,        old_bytes, new_bytes);
    fs.vreg_sizes_start     = grow_arr_p(fs.vreg_sizes_start,     old_bytes, new_bytes);
    fs.vreg_is_float_start  = grow_arr_p(fs.vreg_is_float_start,  old_bytes, new_bytes);
    fs.vreg_is_unsigned_start = grow_arr_p(fs.vreg_is_unsigned_start, old_bytes, new_bytes);
    fs.vreg_width_start     = grow_arr_p(fs.vreg_width_start,     old_bytes, new_bytes);
    fs.contracts_start      = grow_arr_p(fs.contracts_start,      old_bytes, new_bytes);
    fs.cap_funcs = new_cap;
    return 0;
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

    // S5.2: var_map / scope 初始化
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

    // ⚠️ 连山不支持 ib.funcs.n_funcs（p.x.y），先取到局部
    IrFuncSoA *fs2 = ib.funcs;
    ls_bit64 cur_n_funcs = fs2.n_funcs;

    mp[mid]  = name_ptr;
    ml[mid]  = name_len;
    mfs[mid] = cur_n_funcs;      // func 起点 = 当前 func 数
    mfc[mid] = 0;
    ms.n_modules = mid + 1;
    return mid;
}


// 创建 IrFunc（返回 func 索引）
// 语义照 C 版 ls_ir_func_create：
//   next_vreg=0, next_label=0, head=0, tail=0, n_contracts=0, func_sig_hash=0
//   vreg_sizes 块 8192 字节全 0
//   vreg_is_float 块 8192 字节全 0
//   contracts 块 2048 字节全 0
ls_bit64 ir_func_create(IrBuilder *ib, ls_bit64 name_ptr, ls_bit64 name_len, ls_bit64 n_params){
    func_ensure_cap(ib);

    IrFuncSoA *fs = ib.funcs;
    ls_bit64 fid = fs.n_funcs;

    // 先取所有字段到局部变量（连山规则：不能 ib.fs[i]）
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
    fnuu[fid] = 0;   // vreg_is_unsigned（S8.10）
    fnc[fid]  = 0;   // contracts

    fs.n_funcs = fid + 1;
    return fid;
}

// ============================================================
// S5.1.4: 把 func 加入模块（照 C 版 ls_ir_module_add_func）
// 语义：mfc[mid]++；func 索引隐式连续（funcs_start[mid] 起）
// ============================================================
ls_bit64 ls_ir_module_add_func(IrBuilder *ib, ls_bit64 mid, ls_bit64 fid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfc[] = ms.funcs_count;
    mfc[mid] = mfc[mid] + 1;
    return 0;
}

// ============================================================
// 初始化
// ============================================================
Parser *parser_new(ls_bit64 src, ls_bit64 src_len, ls_bit64 init_cap){
    ls_mem *pm = ls_alloc(512);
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

    /* S3.3: FUNC 契约存储 */
    p.func_req_start = ls_alloc(abytes);
    p.func_req_count = ls_alloc(abytes);
    // ★ C2：ls_alloc 不清零，契约数组无写入点，必须先清零
    ls_memset((ls_bit64)p.func_req_start, 0, abytes);
    ls_memset((ls_bit64)p.func_req_count, 0, abytes);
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
    ls_memset((ls_bit64)p.req_cond,         0, 128);
    ls_memset((ls_bit64)p.req_msg_ptr,      0, 128);
    ls_memset((ls_bit64)p.req_msg_len,      0, 128);
    ls_memset((ls_bit64)p.req_is_pre,       0, 128);
    ls_memset((ls_bit64)p.req_is_type_form, 0, 128);
    ls_memset((ls_bit64)p.req_type_ast,     0, 128);
    ls_memset((ls_bit64)p.req_init_ast,     0, 128);
    ls_memset((ls_bit64)p.req_name_ptr,     0, 128);
    ls_memset((ls_bit64)p.req_name_len,     0, 128);
    p.n_reqs = 0;
    p.cap_reqs = 16;

    /* 预置内置类型 */
    tns_add_ls(p, lit_ptr("ls_bit8"), 7);
    tns_add_ls(p, lit_ptr("ls_bit8_symbol"), 14);
    tns_add_ls(p, lit_ptr("ls_bit16"), 8);
    tns_add_ls(p, lit_ptr("ls_bit16_symbol"), 15);
    tns_add_ls(p, lit_ptr("ls_bit32"), 8);
    tns_add_ls(p, lit_ptr("ls_bit32_symbol"), 15);
    tns_add_ls(p, lit_ptr("ls_bit64"), 8);
    tns_add_ls(p, lit_ptr("ls_bit64_symbol"), 15);
    tns_add_ls(p, lit_ptr("ls_bit1_bit8_bit23"), 18);
    tns_add_ls(p, lit_ptr("ls_bit1_bit11_bit52"), 19);
    tns_add_ls(p, lit_ptr("ls_bool"), 7);
    tns_add_ls(p, lit_ptr("ls_mem"), 6);
    tns_add_ls(p, lit_ptr("ls_bit64_size"), 13);
    tns_add_ls(p, lit_ptr("ls_bit64_symbol_size"), 20);
    tns_add_ls(p, lit_ptr("ls_bit64_symbol_ptrdiff"), 23);
    tns_add_ls(p, lit_ptr("ls_bit64_uintptr"), 16);
    tns_add_ls(p, lit_ptr("ls_bit64_uint"), 13);
    tns_add_ls(p, lit_ptr("ls_bit64_symbol_intptr"), 22);
    tns_add_ls(p, lit_ptr("ls_bit128"), 9);
    tns_add_ls(p, lit_ptr("ls_bit128_symbol"), 16);
    tns_add_ls(p, lit_ptr("ls_bit256"), 9);
    tns_add_ls(p, lit_ptr("ls_bit256_symbol"), 16);
    tns_add_ls(p, lit_ptr("ls_bit512"), 9);
    tns_add_ls(p, lit_ptr("ls_bit512_symbol"), 16);
    tns_add_ls(p, lit_ptr("ls_bit64_bit64"), 14);



    return p;
}



// 从 path 取目录部分（到最后一个 '/'），拼 X.ls
// 返回新分配的字符串（Arena），存到 *out_ptr/*out_len
ls_bit64 make_import_path(ls_bit64 dir_ptr, ls_bit64 dir_len,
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
    ls_memcpy(bp + dir_len + name_len, lit_ptr(".ls"), 3);

    // *out_ptr = bp;
    // *out_len = total;
    return bp;
}


// 找 path 最后一个 '/'，返回目录长度（不含 '/'）
ls_bit64 dir_len_of(ls_bit64 path, ls_bit64 len){
    ls_bit64 i = 0;
    ls_bit64 last = 0;
    loop (; i < len ; ; ;) {
        or (ls_char_at(path, i) == 47) { last = i + 1; };   // '/' = 47
        i = i + 1;
    };
    return last;
}

// 第一遍：收集模块名 + 重名检测 + 循环 import
ls_bit64 collect_modules(Loader *l, ls_bit64 path, ls_bit64 path_len){

    // 1. 读文件
    ls_bit64 fd = ls_open(path, 0, 0);
    or (fd < 0) {
        ls_emit_print_str(lit_ptr("error: cannot open file: "));
        ls_bit64 i = 0;
        loop (; i < path_len ; ;) { ls_print_str(path + i, 1); i = i + 1; };
        ls_print_ln();
        return 0;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    // 2. tokenize
    Parser *p = parser_new(buf, n, 256);
    tokenize(p);

    // 3. 扫 module 名
    or (cur_kind(p) != TOK_KW_MODULE) {   // module
        ls_emit_print_str(lit_ptr("error: expected 'module' in: "));
        ls_bit64 i_x10340 = 0;
        loop (; i_x10340 < path_len ; ;) { ls_print_str(path + i_x10340, 1); i_x10340 = i_x10340 + 1; };
        ls_print_ln();
        return 0;
    };
    advance(p);
    or (cur_kind(p) != TOK_IDENT) {   // IDENT
        ls_emit_print_str(lit_ptr("error: expected module name\n"));
        return 0;
    };
    ls_bit64 mod_name_ptr = cur_str_ptr(p);
    ls_bit64 mod_name_len = cur_str_len(p);
    advance(p);
    // 跳过 ';'
    or (cur_kind(p) == TOK_SEMI) { advance(p); };
    // 4. 查 visited（重名 / 循环 import）
    ls_bit64 i_x10356 = 0;
    loop (; i_x10356 < l.n_visited ; ; ;) {
        ls_bit64 *vn_ptr[] = l.visited_names;
        ls_bit64 *vn_len[] = l.visited_name_lens;
        or (vn_len[i_x10356] == mod_name_len) {
            or (str_eq(vn_ptr[i_x10356], vn_len[i_x10356], mod_name_ptr, mod_name_len) == 1) {
                ls_bit64 *vp_ptr[] = l.visited_paths;
                ls_bit64 *vp_len[] = l.visited_path_lens;
                // 同一文件 → 循环 import，跳过
                or (vp_len[i_x10356] == path_len) {
                    or (str_eq(vp_ptr[i_x10356], vp_len[i_x10356], path, path_len) == 1) {
                        return 0;
                    };
                };
                // 不同文件 → 重名报错
                ls_emit_print_str(lit_ptr("error: module name '"));
                ls_bit64 k = 0;
                loop (; k < mod_name_len ; ;) { ls_print_str(mod_name_ptr + k, 1); k = k + 1; };
                ls_emit_print_str(lit_ptr("' defined in two files\n"));
                return 0;
            };
        };
        i_x10356 = i_x10356 + 1;
    };

    // 5. 存 visited
    ls_bit64 vi = l.n_visited;
    ls_bit64 *vn_ptr_x10383[] = l.visited_names;
    ls_bit64 *vn_len_x10384[] = l.visited_name_lens;
    ls_bit64 *vp_ptr_x10385[] = l.visited_paths;
    ls_bit64 *vp_len_x10386[] = l.visited_path_lens;
    vn_ptr_x10383[vi] = mod_name_ptr;
    vn_len_x10384[vi] = mod_name_len;
    vp_ptr_x10385[vi] = path;
    vp_len_x10386[vi] = path_len;
    l.n_visited = l.n_visited + 1;

    // 6. 扫 import，递归
    ls_bit64 dir_len = dir_len_of(path, path_len);
    loop (; cur_kind(p) == TOK_KW_IMPORT ; ; ;) {   // import
        advance(p);
        or (cur_kind(p) != TOK_IDENT) {
            ls_emit_print_str(lit_ptr("error: expected import name\n"));
            return 0;
        };
        ls_bit64 imp_ptr = cur_str_ptr(p);
        ls_bit64 imp_len = cur_str_len(p);
        advance(p);
        // 跳过 ';'
        or (cur_kind(p) == TOK_SEMI) { advance(p); };

        // 拼路径
        ls_bit64 full_ptr = make_import_path(path, dir_len, imp_ptr, imp_len);
        ls_bit64 full_len = dir_len + imp_len + 3;   // dir + name + ".ls"


        // 递归
        collect_modules(l, full_ptr, full_len);
    };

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


// 第二遍：按 loaded 顺序 parse + dump
ls_bit64 parse_and_dump(Loader *l){
    // 1. parse 每个模块
    ls_bit64 i = 0;
    loop (; i < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 path = mp[i];
        ls_bit64 path_len = ml[i];

        ls_bit64 fd = ls_open(path, 0, 0);
        or (fd < 0) {
            ls_emit_print_str(lit_ptr("error: cannot open file\n"));
            return 0;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        tokenize(p);
        ls_bit64 ast_id = parse_module(p);

        or (p.status != 0) {
            ls_emit_print_str(lit_ptr("error in: "));
            ls_bit64 k = 0;
            loop (; k < path_len ; ;) { ls_print_str(path + k, 1); k = k + 1; };
            ls_print_ln();
            return 0;
        };

        // 存 Parser* 和 AST
        ls_bit64 *ps[] = l.parsers;
        ls_bit64 *ma[] = l.mod_asts;
        ps[i] = p;
        ma[i] = ast_id;
        i = i + 1;
    };

    // 2. dump 每个模块（按 mod_asts 顺序）
    i = 0;
    loop (; i < l.n_mods ; ; ;) {
        ls_bit64 *ps_x10478[] = l.parsers;
        ls_bit64 *ma_x10479[] = l.mod_asts;
        ls_bit64 *mt[] = l.mod_paths;
        ls_bit64 *mtl[] = l.mod_path_lens;

        Parser *p_x10483 = ps_x10478[i];
        ls_bit64 ast_id_x10484 = ma_x10479[i];

        ls_emit_print_str(lit_ptr("=== AST: "));
        ls_bit64 k_x10487 = 0;
        loop (; k_x10487 < mtl[i] ; ;) { ls_print_str(mt[i] + k_x10487, 1); k_x10487 = k_x10487 + 1; };
        ls_emit_print_str(lit_ptr(" ===\n"));

        dump_ast(p_x10483, ast_id_x10484, 0);
        i = i + 1;
    };

    return 0;
}




// ============================================================
// S5.1.2: IR 指令发射器（28 个函数）
//
// 语义严格照 C 版 src/ir/ir.c：
//   ls_ir_emit       → ls_ir_emit
//   ls_ir_emit_simple → ls_ir_emit_simple
//   ...
//
// 连山 SoA 写法：
//   - inst 索引从 1 起（0 = NULL）
//   - "ib.x[i]" 非法 → "ls_bit64 *f[] = ib.x; f[i] = ..."
//   - "p.x.y" 非法 → 先取字段到局部
//   - 不用 {0,0,...} 初始化列表 → 循环清零
// ============================================================

// 内部：分配一个空 inst，返回 inst 索引
// 语义：n_insts++ 后返回新索引；所有字段设默认值
ls_bit64 ls_ir_inst_new(IrBuilder *ib){
    IrInstSoA *is = ib.insts;
    inst_ensure_cap(ib);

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

    // 默认值（照 C 版 ls_ir_emit 的 calloc 语义）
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

// 发射一条指令（照 C 版 ls_ir_emit）
ls_bit64 ls_ir_emit(IrBuilder *ib, ls_bit64 fid, ls_bit64 op){
    ls_bit64 idx = ls_ir_inst_new(ib);
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[] = is.op;
    op_arr[idx] = op;
    return ir_append_inst(ib, fid, idx);
}

// 发射无操作数指令（照 C 版 ls_ir_emit_simple）
ls_bit64 ls_ir_emit_simple(IrBuilder *ib, ls_bit64 fid, ls_bit64 op){
    return ls_ir_emit(ib, fid, op);
}

// 发射一元指令（照 C 版 ls_ir_emit_unary）
ls_bit64 ls_ir_emit_unary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                          ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, op);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射二元指令（照 C 版 ls_ir_emit_binary）
ls_bit64 ls_ir_emit_binary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                           ls_bit64 dst, ls_bit64 src1, ls_bit64 src2){
    ls_bit64 idx = ls_ir_emit(ib, fid, op);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = src2;
    return idx;
}

// 发射浮点二元指令（照 C 版 ls_ir_emit_float_binary）
ls_bit64 ls_ir_emit_float_binary(IrBuilder *ib, ls_bit64 fid, ls_bit64 op,
                                 ls_bit64 dst, ls_bit64 src1, ls_bit64 src2){
    return ls_ir_emit_binary(ib, fid, op, dst, src1, src2);
}

// 发射浮点复制（照 C 版 ls_ir_emit_float_mov）
ls_bit64 ls_ir_emit_float_mov(IrBuilder *ib, ls_bit64 fid,
                              ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_MOV_F);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射浮点常量（照 C 版 ls_ir_emit_float_const）
// 文本存 label_ptr/len，codegen 用 strtod 转 double
ls_bit64 ls_ir_emit_float_const(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 dst, ls_bit64 text_ptr, ls_bit64 text_len){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_MOV_F);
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

// 发射浮点转整数（照 C 版 ls_ir_emit_float_to_int）
ls_bit64 ls_ir_emit_float_to_int(IrBuilder *ib, ls_bit64 fid,
                                 ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_F2I);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射整数转浮点（I2F）
ls_bit64 ls_ir_emit_int_to_float(IrBuilder *ib, ls_bit64 fid,
                                 ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_I2F);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射立即数加法（照 C 版 ls_ir_emit_add_imm）
ls_bit64 ls_ir_emit_add_imm(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 dst, ls_bit64 src1, ls_bit64 imm_val){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_ADD);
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

ls_bit64 ls_ir_emit_load_width(IrBuilder *ib, ls_bit64 fid,
                               ls_bit64 dst, ls_bit64 addr, ls_bit64 width){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_LOAD);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = addr;
    imm_arr[idx] = width;
    return idx;
}

ls_bit64 ls_ir_emit_load(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 addr){
    return ls_ir_emit_load_width(ib, fid, dst, addr, 8);
}

ls_bit64 ls_ir_emit_store_width(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 addr, ls_bit64 val, ls_bit64 width){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_STORE);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = addr;
    src1_arr[idx] = val;
    imm_arr[idx] = width;
    return idx;
}

ls_bit64 ls_ir_emit_store(IrBuilder *ib, ls_bit64 fid,
                          ls_bit64 addr, ls_bit64 val){
    return ls_ir_emit_store_width(ib, fid, addr, val, 8);
}

// 发射取地址（照 C 版 ls_ir_emit_addr）
ls_bit64 ls_ir_emit_addr(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_ADDR);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射立即数移动（照 C 版 ls_ir_emit_mov_imm）
ls_bit64 ls_ir_emit_mov_imm(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 dst, ls_bit64 imm_val){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_MOV);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = BUILD_ERR;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射寄存器移动（照 C 版 ls_ir_emit_mov）
// TRUNC：按宽度截断/扩展。imm=宽度字节, src2=有符号(1)/零扩展(0)
ls_bit64 ls_ir_emit_trunc(IrBuilder *ib, ls_bit64 fid, ls_bit64 dst,
                          ls_bit64 src1, ls_bit64 width, ls_bit64 is_signed){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_TRUNC);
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
    return idx;
}

ls_bit64 ls_ir_emit_mov(IrBuilder *ib, ls_bit64 fid,
                        ls_bit64 dst, ls_bit64 src1){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_MOV);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    imm_arr[idx] = 0;
    return idx;
}

// 发射标签（照 C 版 ls_ir_emit_label）
ls_bit64 ls_ir_emit_label(IrBuilder *ib, ls_bit64 fid, ls_bit64 label){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_LABEL);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射跳转（照 C 版 ls_ir_emit_jump）
ls_bit64 ls_ir_emit_jump(IrBuilder *ib, ls_bit64 fid, ls_bit64 label){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_JUMP);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(cond)（照 C 版 ls_ir_emit_jump_if）
ls_bit64 ls_ir_emit_jump_if(IrBuilder *ib, ls_bit64 fid,
                            ls_bit64 cond, ls_bit64 label){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_JUMP_IF);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(!cond)（照 C 版 ls_ir_emit_jump_if_not）
ls_bit64 ls_ir_emit_jump_if_not(IrBuilder *ib, ls_bit64 fid,
                                ls_bit64 cond, ls_bit64 label){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_JUMP_IF_NOT);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射参数（照 C 版 ls_ir_emit_param）
ls_bit64 ls_ir_emit_param(IrBuilder *ib, ls_bit64 fid,
                          ls_bit64 idx_param, ls_bit64 src){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_PARAM);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = src;
    imm_arr[idx] = idx_param;
    return idx;
}

// 把十进制数写进缓冲（返回字节数），用于编译期生成静态文本
ls_bit64 emit_dec_digits(ls_bit64 dst, ls_bit64 v){
    or (v == 0) { emit_byte(dst, 48); return 1; };
    ls_bit64 n = 0;
    ls_bit64 tmp_arr[24];
    ls_bit64 t = v;
    loop (; t > 0 ; ; ;) {
        tmp_arr[n] = 48 + (t - (t / 10) * 10);
        t = t / 10;
        n = n + 1;
    };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        emit_byte(dst + i, tmp_arr[n - 1 - i]);
        i = i + 1;
    };
    return n;
}

// 发射协议打印（src1 = 传参值 vreg，label = 被调函数名，imm = 传参序号）
ls_bit64 ls_ir_emit_protocol_print(IrBuilder *ib, ls_bit64 fid,
                                   ls_bit64 src, ls_bit64 fname_ptr,
                                   ls_bit64 fname_len, ls_bit64 arg_idx){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_PROTOCOL_PRINT);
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

// 发射调用（照 C 版 ls_ir_emit_call）
ls_bit64 ls_ir_emit_call(IrBuilder *ib, ls_bit64 fid,
                         ls_bit64 dst, ls_bit64 fname_ptr, ls_bit64 fname_len){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_CALL);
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

// 发射返回（照 C 版 ls_ir_emit_ret）
// src = -1 表示 void
ls_bit64 ls_ir_emit_ret(IrBuilder *ib, ls_bit64 fid, ls_bit64 src){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_RET);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[idx] = src;
    return idx;
}

// 发射字符串常量（照 C 版 ls_ir_emit_str）
// 文本存 label_ptr/len，转义由调用方处理
ls_bit64 ls_ir_emit_str(IrBuilder *ib, ls_bit64 fid,
                        ls_bit64 dst, ls_bit64 str_ptr, ls_bit64 str_len){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_STR);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = str_ptr;
    label_len_arr[idx] = str_len;
    return idx;
}

// v3.0：调用点契约守卫
//   src1 = 条件 vreg，src2 = 传参 vreg
//   label_ptr/len = 函数名（报错消息用），imm = 谓词文本 hash
ls_bit64 ls_ir_emit_contract_check(IrBuilder *ib, ls_bit64 fid,
                                   ls_bit64 cond_v, ls_bit64 arg_v,
                                   ls_bit64 fname_ptr, ls_bit64 fname_len,
                                   ls_bit64 cond_hash){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_CONTRACT_CHECK);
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

// 模块级变量地址：dst = &label（照 C 版 ls_ir_emit_global）
ls_bit64 ls_ir_emit_global(IrBuilder *ib, ls_bit64 fid,
                           ls_bit64 dst, ls_bit64 name_ptr, ls_bit64 name_len){
    ls_bit64 idx = ls_ir_emit(ib, fid, (ls_bit64)IR_GLOBAL);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = name_ptr;
    label_len_arr[idx] = name_len;
    return idx;
}

// 分配 vreg（照 C 版 ls_ir_new_vreg）
//
// ★ 越界必须报错，不能静默返回：旧实现 `or (v < 1024) { vs[v] = 8; }` 在 v >= 1024 时
//   只递增 next_vreg 而不分配栈槽，codegen 侧 ra_slot[v] 读到越界的 0 →
//   整条指令退化成 movq $0 → 生成的二进制静默算错（实测 300 个变量返回 43）。
ls_bit64 ls_ir_new_vreg(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;

    ls_bit64 v = fnv[fid];
    or (v >= VREG_CAP) {
        or (!(ib.status && IB_ERR_BUILD_FUNC)){ib.status = ib.status | IB_ERR_BUILD_FUNC;};
        return 0;
    };
    fnv[fid] = v + 1;

    or (fnvs[fid] == 0) { func_alloc_block(ib, fid, 0); };
    ls_bit64 *vs[] = fnvs[fid];
    vs[v] = 8;
    return v;
}

// 分配 label（照 C 版 ls_ir_new_label）
ls_bit64 ls_ir_new_label(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 v = fnlb[fid];
    fnlb[fid] = v + 1;
    return v;
}

// 设置 vreg 大小（照 C 版 ls_ir_set_vreg_size）
ls_bit64 ls_ir_set_vreg_size(IrBuilder *ib, ls_bit64 fid,
                             ls_bit64 vreg, ls_bit64 size){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    or (fnvs[fid] == 0) { func_alloc_block(ib, fid, 0); };
    ls_bit64 *vs[] = fnvs[fid];
    vs[vreg] = size;
    return 0;
}

// ============================================================
// S5.2: build_expr 系列
// ============================================================

ls_bit64 build_expr(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_binary(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_unary(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_call(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_call_contract(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_return_contract(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_var_contract(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 name_ptr, ls_bit64 name_len);
ls_bit64 record_simple_contract(IrBuilder *ib, ls_bit64 cond_ast, ls_bit64 target_ptr, ls_bit64 target_len, ls_bit64 ctype);
ls_bit64 pred_is_foldable(IrBuilder *ib, ls_bit64 cond);
ls_bit64 const_node_is_literal(Parser *p, ls_bit64 node);


// 整数常量：MOV v, imm
ls_bit64 build_int_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_bit64 imm = get_ast_int(p, ast_id);
    ls_ir_emit_mov_imm(ib, ib.current_func, v, imm);
    return v;
}

// 标识符
ls_bit64 build_ident(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 name_len = get_ast_name_len(p, ast_id);

    // 内置常量
    or (str_eq(name_ptr, name_len, lit_ptr("LS_TRUE"), 7) == 1) {
        ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, v, 1);
        return v;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("LS_FALSE"), 8) == 1) {
       ls_bit64 v_x11030 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, v_x11030, 0);
        return v_x11030;
    };
    or (str_eq(name_ptr, name_len, lit_ptr("LS_UNKNOWN"), 10) == 1) {
       ls_bit64 v_x11035 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, v_x11035, 0 - 1);
        return v_x11035;
    };
    // 先查局部变量（var_map）
    ls_bit64_symbol v_x11040 = var_lookup(ib, name_ptr, name_len);
    or (v_x11040 >= 0) { return (ls_bit64)v_x11040; };

    // 再查 SymTab（模块级 const / enum 值 / 变量）
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64 j = symtab_lookup_global(st, name_ptr, name_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[]  = st.sym_kind;
            ls_bit64 *scv[] = st.sym_const_val;
            ls_bit64 *shc[] = st.sym_has_const;
            or (sk[j] == SYM_CONST && shc[j] == 1) {
                ls_bit64 dv = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, dv, scv[j]);
                return dv;
            };
            // 模块级变量：GLOBAL 取地址 + LOAD
            or (sk[j] == SYM_VAR) {
                ls_bit64 ga = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_global(ib, ib.current_func, ga, name_ptr, name_len);
                // Bug C 修复：模块级数组裸名 = 数组首地址（不 LOAD）
                // 判据用 sym_dims_n（对齐 C 版 sym->array_dims_n > 0）
                // 注意：st 是结构体指针，st.xxx 会被编成 st[0].xxx，必须先转指针再解引用
                // ★ 2026-11-10 修：原来是写死的 120，但 120 实际是 sym_type_str_len，
                //   sym_dims_n 的真实偏移是 168。老代码一直是错的，只是
                //   sym_type_str_len 恰好常为 0/非 0 才没炸。加了 cur_parser 后彻底崩。
                //   偏移按 SymTab 字段声明顺序：scope_start(0) ... cur_parser(160)
                //   sym_dims_n(168) sym_dims(176) sym_parser(184)
                ls_bit64 sdn_base = (ls_bit64)st + 168;
                ls_bit64 *sdnp[] = sdn_base;
                ls_bit64 sdn_blk = sdnp[0];
                ls_bit64 *sdv[] = sdn_blk;
                or (sdv[j] > 0) { return ga; };
                ls_bit64 lv = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_load(ib, ib.current_func, lv, ga);
                return lv;
            };
        };
    };

    or (!(ib.status && IB_ERR_BUILD_IDENT )){ib.status = ib.status | IB_ERR_BUILD_IDENT;};


    return 0 - 1;
}

// 浮点常量：MOV_F v, "text"
ls_bit64 build_float_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 slen = get_ast_name_len(p, ast_id);
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_float_const(ib, ib.current_func, v, sptr, slen);
    vreg_set_float(ib, ib.current_func, v);
    return v;
}

// 字符串常量：STR v, "text"
ls_bit64 build_string_lit(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 slen = get_ast_name_len(p, ast_id);
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_str(ib, ib.current_func, v, sptr, slen);
    return v;
}

// 二元表达式
ls_bit64 build_binary(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1(p, ast_id);
    ls_bit64 rhs_id = get_ast_child2(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);

    // ============================================================
    // 逻辑与 / 逻辑或：短路求值
    // 必须在 lhs/rhs 全求值之前，保证 rhs 只在需要时求值
    // ============================================================
    or (op == AST_OP_LAND) {
        ls_bit64 lhs = build_expr(ib, lhs_id);
        or (lhs < 0) { return 0 - 1; };
        ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
        ls_bit64 l_short = ls_ir_new_label(ib, ib.current_func);
        ls_bit64 l_end   = ls_ir_new_label(ib, ib.current_func);

        // lhs 假 → dst=0，跳过 rhs
        ls_ir_emit_jump_if_not(ib, ib.current_func, lhs, l_short);

        ls_bit64 rhs = build_expr(ib, rhs_id);
        or (rhs < 0) { return 0 - 1; };
        // 对齐 C 版 build_logical：rhs 为假也短路，少一条 cmp
        ls_ir_emit_jump_if_not(ib, ib.current_func, rhs, l_short);
        ls_ir_emit_mov_imm(ib, ib.current_func, dst, 1);
        ls_ir_emit_jump(ib, ib.current_func, l_end);

        ls_ir_emit_label(ib, ib.current_func, l_short);
        ls_ir_emit_mov_imm(ib, ib.current_func, dst, 0);
        ls_ir_emit_label(ib, ib.current_func, l_end);
        return dst;
    };
    or (op == AST_OP_LOR) {
        ls_bit64 lhs_x11141 = build_expr(ib, lhs_id);
        or (lhs_x11141 < 0) { return 0 - 1; };
        ls_bit64 dst_x11143 = ls_ir_new_vreg(ib, ib.current_func);
        ls_bit64 l_short_x11144 = ls_ir_new_label(ib, ib.current_func);
        ls_bit64 l_end_x11145   = ls_ir_new_label(ib, ib.current_func);

        // lhs_x11141 真 → dst_x11143=1，跳过 rhs
        ls_ir_emit_jump_if(ib, ib.current_func, lhs_x11141, l_short_x11144);

        ls_bit64 rhs_x11150 = build_expr(ib, rhs_id);
        or (rhs_x11150 < 0) { return 0 - 1; };
        // 对齐 C 版 build_logical：rhs_x11150 为真也短路，少一条 cmp
        ls_ir_emit_jump_if(ib, ib.current_func, rhs_x11150, l_short_x11144);
        ls_ir_emit_mov_imm(ib, ib.current_func, dst_x11143, 0);
        ls_ir_emit_jump(ib, ib.current_func, l_end_x11145);

        ls_ir_emit_label(ib, ib.current_func, l_short_x11144);
        ls_ir_emit_mov_imm(ib, ib.current_func, dst_x11143, 1);
        ls_ir_emit_label(ib, ib.current_func, l_end_x11145);
        return dst_x11143;
    };
    // 其它二元：先全求值
    ls_bit64 lhs_x11163 = build_expr(ib, lhs_id);
    or (lhs_x11163 < 0) { return 0 - 1; };
    ls_bit64 rhs_x11165 = build_expr(ib, rhs_id);
    or (rhs_x11165 < 0) { return 0 - 1; };

    // ★ 判断是否浮点
    ls_bit64 lhs_f = vreg_get_float(ib, ib.current_func, lhs_x11163);
    ls_bit64 rhs_f = vreg_get_float(ib, ib.current_func, rhs_x11165);
    ls_bit64 is_float = 0;
    or (lhs_f == 1 || rhs_f == 1) { is_float = 1; };
    ls_bit64 is_cmp = 0;

    // S9.5 防呆：无符号变量与负数字面量比大小（几乎一定是 bug）
    // 只打 stderr 警告，不改变任何 IR 生成。
    or (is_float == 0) {
        diag_check_cmp_neg(p, ast_id, lhs_id, rhs_id, op);
    };

    ls_bit64 irop = 0;
    or (is_float == 1) {
        or (op == AST_OP_ADD) { irop = (ls_bit64)IR_ADD_F; }
        or (op == AST_OP_SUB) { irop = (ls_bit64)IR_SUB_F; }
        or (op == AST_OP_MUL) { irop = (ls_bit64)IR_MUL_F; }
        or (op == AST_OP_DIV) { irop = (ls_bit64)IR_DIV_F; }
        or (op == AST_OP_EQ)  { irop = (ls_bit64)IR_CMP_EQ_F; is_cmp = 1; }
        or (op == AST_OP_NE)  { irop = (ls_bit64)IR_CMP_NE_F; is_cmp = 1; }
        or (op == AST_OP_LT)  { irop = (ls_bit64)IR_CMP_LT_F; is_cmp = 1; }
        or (op == AST_OP_GT)  { irop = (ls_bit64)IR_CMP_GT_F; is_cmp = 1; }
        or (op == AST_OP_LE)  { irop = (ls_bit64)IR_CMP_LE_F; is_cmp = 1; }
        or (op == AST_OP_GE)  { irop = (ls_bit64)IR_CMP_GE_F; is_cmp = 1; };
    };
    or (is_float == 0) {
        or (op == AST_OP_ADD) { irop = (ls_bit64)IR_ADD; }
        or (op == AST_OP_SUB) { irop = (ls_bit64)IR_SUB; }
        or (op == AST_OP_MUL) { irop = (ls_bit64)IR_MUL; }
        or (op == AST_OP_DIV) { irop = (ls_bit64)IR_DIV; }
        or (op == AST_OP_MOD) { irop = (ls_bit64)IR_MOD; }
        or (op == AST_OP_AND) { irop = (ls_bit64)IR_AND; }
        or (op == AST_OP_OR)  { irop = (ls_bit64)IR_OR; }
        or (op == AST_OP_XOR) { irop = (ls_bit64)IR_XOR; }
        or (op == AST_OP_SHL) { irop = (ls_bit64)IR_SHL; }
        or (op == AST_OP_SHR) { irop = (ls_bit64)IR_SHR; }
        or (op == AST_OP_EQ)  { irop = (ls_bit64)IR_CMP_EQ; }
        or (op == AST_OP_NE)  { irop = (ls_bit64)IR_CMP_NE; }
        or (op == AST_OP_LT)  { irop = (ls_bit64)IR_CMP_LT; }
        or (op == AST_OP_GT)  { irop = (ls_bit64)IR_CMP_GT; }
        or (op == AST_OP_LE)  { irop = (ls_bit64)IR_CMP_LE; }
        or (op == AST_OP_GE)  { irop = (ls_bit64)IR_CMP_GE; };
    };


    or (irop == 0) {
        or (!(ib.status && IB_ERR_BUILD_BINARY )){ib.status = ib.status | IB_ERR_BUILD_BINARY;};
        return 0 - 1;
    };

    // ★ 浮点运算里若有整数操作数，先 I2F 提升成浮点
    //   （否则 codegen 会把整数位模式直接塞进 xmm，算出垃圾）
    ls_bit64 lhs_x = lhs_x11163;
    ls_bit64 rhs_x = rhs_x11165;
    or (is_float == 1) {
        or (lhs_f == 0) {
            ls_bit64 tmp_a = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_int_to_float(ib, ib.current_func, tmp_a, lhs_x11163);
            vreg_set_float(ib, ib.current_func, tmp_a);
            lhs_x = tmp_a;
        };
        or (rhs_f == 0) {
            ls_bit64 tmp_b = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_int_to_float(ib, ib.current_func, tmp_b, rhs_x11165);
            vreg_set_float(ib, ib.current_func, tmp_b);
            rhs_x = tmp_b;
        };
    };

    ls_bit64 dst_x11238 = ls_ir_new_vreg(ib, ib.current_func);
    or (is_float == 1 && is_cmp == 0) {
        vreg_set_float(ib, ib.current_func, dst_x11238);   // 浮点结果
    };
    // S8.10：整数结果无符号标记 = 左操作数无符号则无符号
    //   / % < > <= >= 按左操作数符号性选 div/setg/shr
    or (is_float == 0) {
        ls_bit64 lu = vreg_get_unsigned(ib, ib.current_func, lhs_x11163);
        or (lu == 1) {
            vreg_set_unsigned(ib, ib.current_func, dst_x11238, 1);
        };
    };
    ls_ir_emit_binary(ib, ib.current_func, irop, dst_x11238, lhs_x, rhs_x);
    return dst_x11238;
}


// 一元表达式
ls_bit64 build_unary(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);

    ls_bit64_symbol src = build_expr(ib, operand_id);
    or (src < 0) { return 0 - 1; };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    or (op == AST_OP_NEG) {
        ls_ir_emit_unary(ib, ib.current_func, (ls_bit64)IR_NEG, dst, src);
        vreg_set_unsigned(ib, ib.current_func, dst, 0);   // -x 结果按有符号处理
        return dst;
    };
    or (op == AST_OP_NOT) {
        ls_ir_emit_unary(ib, ib.current_func, (ls_bit64)IR_NOT, dst, src);
        return dst;
    };
    or (op == AST_OP_LNOT) {
        ls_bit64 zero = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, zero, 0);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_CMP_EQ, dst, src, zero);
        return dst;
    };
    or (!(ib.status && IB_ERR_BUILD_UNARY )){ib.status = ib.status | IB_ERR_BUILD_UNARY;};
    return 0 - 1;
}

// 取地址：ADDR v, v_src
ls_bit64 build_addr(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    // 对齐 C 版 build_expr AST_ADDR：只支持 &x（x 是 IDENT）
    or (get_ast_kind(p, operand_id) != AST_IDENT) {
        or (!(ib.status && IB_ERR_BUILD_ADDR )){ib.status = ib.status | IB_ERR_BUILD_ADDR;};
        return 0 - 1;
    };
    ls_bit64 name_ptr = get_ast_name_ptr(p, operand_id);
    ls_bit64 name_len = get_ast_name_len(p, operand_id);
    // ★ vidx 可能为 -1，ls_bit64 无符号比较 `< 0` 恒假 → 必须用符号类型
    ls_bit64_symbol vidx = var_lookup_idx(ib, name_ptr, name_len);

    // ★★ Bug 修复（2026-11-18，同步生产侧）：&全局变量 原来根本没实现。
    //   var_lookup_idx 只查局部表，查不到返回 -1 却没被拦住（vidx 是无符号），
    //   -1 被当成 vreg 号传下去，codegen 的 IR_ADDR 只会发 `lea <slot>(%rbp)`，
    //   结果 &ga / &gb / &gc 全落到同一个参数栈槽（lea -8(%rbp)），
    //   解引用就把参数值当指针 → SIGBUS(139)。
    //   修法：局部查不到时查 SymTab 的 SYM_VAR，发 IR_GLOBAL（dst = &label）。
    or (vidx < 0) {
        SymTab *gst = ib.st;
        or (gst != 0) {
            ls_bit64 gj = symtab_lookup_global(gst, name_ptr, name_len);
            or (gj < gst.n_syms) {
                ls_bit64 *gk[] = gst.sym_kind;
                or (gk[gj] == SYM_VAR) {
                    ls_bit64 gv = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_global(ib, ib.current_func, gv, name_ptr, name_len);
                    return gv;
                };
            };
        };
        or (!(ib.status && IB_ERR_BUILD_ADDR )){ib.status = ib.status | IB_ERR_BUILD_ADDR;};
        return 0 - 1;
    };
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64_symbol src = vvr[vidx];

    // ★ 指针变量（T *p / T p[]）：&p = 指针变量本身的地址（T**）
    or (vip[vidx] != 0) {
        ls_bit64 dstp = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_addr(ib, ib.current_func, dstp, src);
        return dstp;
    };

    // 结构体实体（T p，T 是结构体）：&p = p 的数据块地址（T*，即 p 的值）
    or (vss[vidx] != 0) {
        ls_bit64 dsts = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov(ib, ib.current_func, dsts, src);
        return dsts;
    };

    // 普通变量（T p，非结构体）：&p = 变量栈槽地址（T*）
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_addr(ib, ib.current_func, dst, src);
    return dst;
}

// 解引用：LOAD v, v_src
ls_bit64 build_deref(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    ls_bit64_symbol src = build_expr(ib, operand_id);
    or (src < 0) { return 0 - 1; };
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, src);
    return dst;
}

// 计算结构体字段的地址（不 LOAD）：p.field → addr
ls_bit64 build_member_addr(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 base_id = get_ast_child1(p, ast_id);
    or (base_id == 0 || get_ast_kind(p, base_id) != AST_IDENT) { return 0 - 1; };
    ls_bit64 base_name_ptr = get_ast_name_ptr(p, base_id);
    ls_bit64 base_name_len = get_ast_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx < 0) { return 0 - 1; };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 struct_sym_raw = vss[vidx];
    or (struct_sym_raw == 0) { return 0 - 1; };
    ls_bit64 struct_sym = struct_sym_raw - 1;

    SymTab *st = ib.st;
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    // 结构体的声明方 Parser 从 sym_parser 取（sema 插入符号时写入，
    // 跨模块也正确）。原实现错误地把 Parser 指针写进 sym_type_node
    // （那是 ast-id 数组！），且 sema 已把 type_node 设为 ast id，
    // 读回后被当成 Parser* → get_ast_kind 收到 ast id 当 Parser → 崩溃。
    ls_bit64 *spr_ma[] = st.sym_parser;
    Parser *sp = spr_ma[struct_sym];
    or (sp == 0) { return 0 - 1; };
    or (s_ast == 0 || get_ast_kind(sp, s_ast) != AST_STRUCT_DECL) { return 0 - 1; };

    ls_bit64 fname_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 fname_len = get_ast_name_len(p, ast_id);
    ls_bit64 n_fields = ast_child_count(sp, s_ast);
    ls_bit64 offset = 0;
    ls_bit64 found = 0;
    ls_bit64 fi = 0;
    // 字段间跨度：C 语义下结构体字段按 8 字节累加
    ls_bit64 fld_step = 8;
    loop (; fi < n_fields ; ; ;) {
        ls_bit64 fld = ast_child(sp, s_ast, fi);
        or (get_ast_kind(sp, fld) == AST_VAR_DECL) {
            ls_bit64 fl_ptr = get_ast_name_ptr(sp, fld);
            ls_bit64 fl_len = get_ast_name_len(sp, fld);
            or (fl_len == fname_len && str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) { found = 1; };
            or (found == 0) { offset = offset + fld_step; };
        };
        fi = fi + 1;
        or (found == 1) { fi = n_fields; };
    };
    or (found == 0) { return 0 - 1; };

    ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_add_imm(ib, ib.current_func, addr_v, base_vreg, offset);
    return addr_v;
}

// 计算「数组元素地址」：处理任意层数的 [i][j]...
// 支持基址：AST_IDENT（数组变量）、AST_MEMBER_ACCESS（p.field）
// 返回元素地址 vreg（不 LOAD）；失败返回 -1
ls_bit64 build_elem_addr(IrBuilder *ib, ls_bit64 sub_id){
    Parser *p = ib.p;

    // 1) 收集下标链：m.cells[0][1] => base=m.cells, idxs={0,1}
    ls_bit64 idxs[8];
    ls_bit64 n_idx = 0;
    ls_bit64 cur = sub_id;
    ls_bit64 going = 1;
    loop (; going == 1 ; ; ;) {
        or (get_ast_kind(p, cur) != AST_ARRAY_SUBSCRIPT) {
            going = 0;
        };
        or (going == 1) {
            or (n_idx < 8) {
                idxs[n_idx] = get_ast_child2(p, cur);
                n_idx = n_idx + 1;
            };
            cur = get_ast_child1(p, cur);
        };
    };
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

    or (get_ast_kind(p, cur) == AST_IDENT) {
        ls_bit64 nm_ptr = get_ast_name_ptr(p, cur);
        ls_bit64 nm_len = get_ast_name_len(p, cur);
        ls_bit64 vidx = var_lookup_idx(ib, nm_ptr, nm_len);
        or (vidx < 0) { return 0 - 1; };
        ls_bit64 *vvr[] = ib.var_vreg;
        ls_bit64 *ves[] = ib.var_elem_size;
        base_vreg = vvr[vidx];
        n_dims = n_idx;
        // 自举坑：指针变量的 stride[0] = elem_size（默认 8）。
        // 这里不写 strides[]，改成把 elem_size 记到 dims_recompute 的「乘积」语义上：
        // 令 dim_count_recompute = 1、dims_recompute[1..] 全 1，
        // 现场重算 stride(pos) = elem_size * 1 * ... 即可。
        // 数组变量：dr0 = elem_size，dr1.. = 各维大小（同字段分支的约定）
        // 自举死锁破环（2026-11-06）：
        //   原本 `es = ves[vidx]` 依赖 arr[idx] 读表，而 arr[idx] 的 elem_size
        //   又来自 build_elem_addr 自己 —— 一旦 h1 的 arr[idx] 退化读 [0]，
        //   es 就被覆盖成 0，于是 elem_size 恒 0、所有下标乘法归零，
        //   整个编译器的 SoA 访问全线崩塌（表现为「所有字面量变 0」）。
        //   这里不再查表，直接取 C 版的默认值 8（指针元素宽度）。
        //   窄指针（ls_bit8/16/32*）由 build_elem_addr 的另一处按类型判定，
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
    or (get_ast_kind(p, cur) == AST_MEMBER_ACCESS) {
        is_member = 1;
        base_vreg = -2;
        // 字段维度：逐个标量取（自举坑：dims[8] 局部数组下标读恒 0）
        ls_bit64 dim_count = member_field_n_dims(ib, cur);
        n_dims = dim_count;
        dr0 = 8;
        dr1 = 0; dr2 = 0; dr3 = 0; dr4 = 0; dr5 = 0; dr6 = 0; dr7 = 0;
        or (dim_count > 0) { dr1 = member_field_dim_k(ib, cur, 0); };
        or (dim_count > 1) { dr2 = member_field_dim_k(ib, cur, 1); };
        or (dim_count > 2) { dr3 = member_field_dim_k(ib, cur, 2); };
        or (dim_count > 3) { dr4 = member_field_dim_k(ib, cur, 3); };
        or (dim_count > 4) { dr5 = member_field_dim_k(ib, cur, 4); };
        or (dim_count > 5) { dr6 = member_field_dim_k(ib, cur, 5); };
        or (dim_count > 6) { dr7 = member_field_dim_k(ib, cur, 6); };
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
        ls_bit64 idx_v = build_expr(ib, idx_ast);
        or (idx_v < 0) { return 0 - 1; };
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
        ls_bit64 st_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, st_v, st);
        ls_bit64 part = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, part, idx_v, st_v);
        or (has_total == 0) {
            total = part;
            has_total = 1;
        };
        or (has_total == 1 && total != part) {
            ls_bit64 nt = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, nt, total, part);
            total = nt;
        };
        pos = pos + 1;
    };
    or (has_total == 0) {
        total = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, total, 0);
    };

    // 字段分支：现在才求基址（对齐 C 版的求值顺序）
    or (is_member == 1) {
        base_vreg = build_member_addr(ib, cur);
        or (base_vreg < 0) { return 0 - 1; };
        // C 版用 ADD_IMM(base, offset) 再 ADD(total)：
        // 这里 base 已是 &p.field，再用总偏移
    };

    ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, addr_v, base_vreg, total);
    return addr_v;
}

// 取成员字段的数组维度列表，返回维度个数
// 找结构体字段的 VAR_DECL AST；找不到返回 0
ls_bit64 member_field_decl(IrBuilder *ib, ls_bit64 member_id){
    Parser *p = ib.p;
    ls_bit64 base_id = get_ast_child1(p, member_id);
    or (base_id == 0 || get_ast_kind(p, base_id) != AST_IDENT) { return 0; };
    ls_bit64 bnp = get_ast_name_ptr(p, base_id);
    ls_bit64 bnl = get_ast_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, bnp, bnl);
    or (vidx < 0) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    or (vss[vidx] == 0) { return 0; };

    SymTab *st = ib.st;
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[vss[vidx] - 1];
    or (s_ast == 0) { return 0; };

    ls_bit64 fname_ptr = get_ast_name_ptr(p, member_id);
    ls_bit64 fname_len = get_ast_name_len(p, member_id);
    ls_bit64 nf = ast_child_count(p, s_ast);
    ls_bit64 fi = 0;
    loop (fi = 0; fi < nf ; ; ;) {
        ls_bit64 fld = ast_child(p, s_ast, fi);
        or (get_ast_kind(p, fld) == AST_VAR_DECL) {
            ls_bit64 fl_ptr = get_ast_name_ptr(p, fld);
            ls_bit64 fl_len = get_ast_name_len(p, fld);
            or (str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) {
                return fld;
            };
        };
        fi = fi + 1;
    };
    return 0;
}

// 结构体字段数组的维度数
ls_bit64 member_field_n_dims(IrBuilder *ib, ls_bit64 member_id){
    ls_bit64 fld = member_field_decl(ib, member_id);
    or (fld == 0) { return 0; };
    ls_bit64 ft = get_ast_child1(ib.p, fld);
    or (ft == 0) { return 0; };
    return ast_get_n_dims(ib.p, ft);
}

// 结构体字段数组第 k 维大小
ls_bit64 member_field_dim_k(IrBuilder *ib, ls_bit64 member_id, ls_bit64 k){
    ls_bit64 fld = member_field_decl(ib, member_id);
    or (fld == 0) { return 0; };
    ls_bit64 ft = get_ast_child1(ib.p, fld);
    or (ft == 0) { return 0; };
    return ast_get_array_dim(ib.p, ft, k);
}

ls_bit64 member_field_dims(IrBuilder *ib, ls_bit64 member_id, ls_bit64 *dims){
    ls_bit64 nd = member_field_n_dims(ib, member_id);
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
    or (nd > 0) { d0 = member_field_dim_k(ib, member_id, 0); };
    or (nd > 1) { d1 = member_field_dim_k(ib, member_id, 1); };
    or (nd > 2) { d2 = member_field_dim_k(ib, member_id, 2); };
    or (nd > 3) { d3 = member_field_dim_k(ib, member_id, 3); };
    or (nd > 4) { d4 = member_field_dim_k(ib, member_id, 4); };
    or (nd > 5) { d5 = member_field_dim_k(ib, member_id, 5); };
    or (nd > 6) { d6 = member_field_dim_k(ib, member_id, 6); };
    or (nd > 7) { d7 = member_field_dim_k(ib, member_id, 7); };
    dd[0] = d0; dd[1] = d1; dd[2] = d2; dd[3] = d3;
    dd[4] = d4; dd[5] = d5; dd[6] = d6; dd[7] = d7;
    return nd;
}

// 结构体字段的 struct_sym（1-based；0 = 非结构体）
ls_bit64 build_member_struct_sym(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 base_id = get_ast_child1(p, ast_id);
    or (base_id == 0 || get_ast_kind(p, base_id) != AST_IDENT) { return 0; };
    ls_bit64 base_name_ptr = get_ast_name_ptr(p, base_id);
    ls_bit64 base_name_len = get_ast_name_len(p, base_id);
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx < 0) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    or (vss[vidx] == 0) { return 0; };
    return 0;
}

// 前置声明（build_expr 里会调）
ls_bit64 build_member_addr(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_elem_addr(IrBuilder *ib, ls_bit64 sub_id);
ls_bit64 build_assign_value(IrBuilder *ib, ls_bit64 addr_v, ls_bit64 rhs, ls_bit64 op);
ls_bit64 member_field_dims(IrBuilder *ib, ls_bit64 member_id, ls_bit64 *dims);
ls_bit64 member_field_decl(IrBuilder *ib, ls_bit64 member_id);
ls_bit64 member_field_n_dims(IrBuilder *ib, ls_bit64 member_id);
ls_bit64 member_field_dim_k(IrBuilder *ib, ls_bit64 member_id, ls_bit64 k);
ls_bit64 build_member(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_subscript(IrBuilder *ib, ls_bit64 ast_id);


ls_bit64 build_member(IrBuilder *ib, ls_bit64 ast_id){
    ls_bit64 addr_v = build_member_addr(ib, ast_id);
    or (addr_v < 0) {
        or (!(ib.status && IB_ERR_BUILD_MEMBER )){ib.status = ib.status | IB_ERR_BUILD_MEMBER;};
        return 0 - 1;
    };
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, addr_v);
    return dst;
}


// 数组下标：arr[i]（arr 是数组，base 是 AST_IDENT）
// 生成：addr = base + i*8; dst = LOAD(addr)
ls_bit64 build_subscript(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 arr_id = get_ast_child1(p, ast_id);
    ls_bit64 idx_id = get_ast_child2(p, ast_id);

    // ===== 情况 D：p.field[i]、p.field[i][j]、arr[i][j]（通用元素地址）=====
    or (arr_id != 0 && (get_ast_kind(p, arr_id) == AST_MEMBER_ACCESS
                        || get_ast_kind(p, arr_id) == AST_ARRAY_SUBSCRIPT)) {
        ls_bit64 ea = build_elem_addr(ib, ast_id);
        or (ea < 0) {
            or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
            return 0 - 1;
        };
        ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_load(ib, ib.current_func, dst, ea);
        return dst;
    };

    or (arr_id == 0 || get_ast_kind(p, arr_id) != AST_IDENT) {
        // S5.3 第二批只支持 arr[i]（arr 是 IDENT）
        or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
        return 0 - 1;
    };
    ls_bit64 arr_name_ptr = get_ast_name_ptr(p, arr_id);
    ls_bit64 arr_name_len = get_ast_name_len(p, arr_id);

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
                    ls_bit64 gb = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_global(ib, ib.current_func, gb, arr_name_ptr, arr_name_len);
                    ls_bit64_symbol iv = build_expr(ib, idx_id);
                    ls_bit64 sv = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_mov_imm(ib, ib.current_func, sv, 8);
                    ls_bit64 ov = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, ov, iv, sv);
                    ls_bit64 av = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, av, gb, ov);
                    ls_bit64 dst_x11741 = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_load(ib, ib.current_func, dst_x11741, av);
                    return dst_x11741;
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
        ls_bit64 idx_v = build_expr(ib, idx_id);
        ls_bit64 es_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, es_v, elem_size);
        ls_bit64 off_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, off_v, idx_v, es_v);
        ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, addr_v, base_vreg, off_v);
        ls_bit64 dst_x11771 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_load_width(ib, ib.current_func, dst_x11771, addr_v, elem_size);
        return dst_x11771;
    };

    // ===== 情况 A/B：数组下标（n_dims > 0）=====
    or (n_dims == 0) {
        or (!(ib.status && IB_ERR_BUILD_SUBSCRIPT )){ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;};
        return 0 - 1;
    };



    // 下标求值
    ls_bit64 idx_v_x11785 = build_expr(ib, idx_id);
    or (idx_v_x11785 < 0) { return 0 - 1; };

    // addr = base + i*8（S5.3 第二批先按 1 维）
    ls_bit64 eight = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, eight, 8);
    ls_bit64 off_v_x11791 = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, off_v_x11791, idx_v_x11785, eight);
    ls_bit64 addr_v_x11793 = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, addr_v_x11793, base_vreg, off_v_x11791);

    // dst = LOAD(addr)
    ls_bit64 dst_x11797 = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst_x11797, addr_v_x11793);
    return dst_x11797;
}

// ============================================================
// sizeof(T) —— 2026-11-17 新增，与 C 侧 / 生产侧一致
// 只支持 sizeof(类型)；解析期产 AST_SIZE_OF，这里算成常量立即数。
// ============================================================

ls_bit64 type_sizeof_ls(IrBuilder *ib, ls_bit64 type_node, ls_bit64 depth_guard);

// 结构体大小：字段求和（与 struct 偏移算法一致：每字段 8 字节对齐）
ls_bit64 sizeof_struct(IrBuilder *ib, ls_bit64 struct_sym, ls_bit64 depth_guard){
    or (depth_guard > 16) { return 0; };
    SymTab *st = ib.st;
    or (st == 0) { return 0; };
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    or (s_ast == 0) { return 0; };
    Parser *p = ib.p;
    or (get_ast_kind(p, s_ast) != AST_STRUCT_DECL) { return 0; };
    ls_bit64 n_fields = ast_child_count(p, s_ast);
    ls_bit64 total = 0;
    ls_bit64 fi = 0;
    loop (; fi < n_fields ; ; ;) {
        ls_bit64 fld = ast_child(p, s_ast, fi);
        or (get_ast_kind(p, fld) == AST_VAR_DECL) {
            total = total + 8;
        };
        fi = fi + 1;
    };
    or (total == 0) { total = 8; };
    return total;
}

ls_bit64 type_sizeof_ls(IrBuilder *ib, ls_bit64 type_node, ls_bit64 depth_guard){
    or (depth_guard > 16) { return 0; };
    or (type_node == 0) { return 0; };
    Parser *p = ib.p;
    or (get_ast_kind(p, type_node) != AST_TYPE) { return 0; };

    // 1. 指针：一律 8
    ls_bit64 flags = get_ast_flags(p, type_node);
    ls_bit64 ptr_depth = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;
    or (ptr_depth > 0) { return 8; };

    // 2. 动态数组：编译期不知道
    ls_bit64 array_size = ast_get_array_size(p, type_node);
    or (array_size == 0 - 1) { return 0; };

    // 3. 元素大小
    ls_bit64 nm = get_ast_name_ptr(p, type_node);
    ls_bit64 nl = get_ast_name_len(p, type_node);
    ls_bit64 elem = type_name_width(nm, nl);

    // 3a. void
    or (elem == 0 && str_eq(nm, nl, lit_ptr("ls_void"), 7) == 1) { return 0; };
    or (elem == 0 && str_eq(nm, nl, lit_ptr("void"), 4) == 1) { return 0; };

    // 3b. 浮点
    or (elem == 0 && str_eq(nm, nl, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1){ elem = 2; };
    or (elem == 0 && str_eq(nm, nl, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1){ elem = 4; };
    or (elem == 0 && str_eq(nm, nl, lit_ptr("ls_bit64_bit64"), 14) == 1)    { elem = 8; };

    // 3c. 结构体 / 类型别名
    ls_bit64 elem_v = elem;
    ls_bit64 st_v = ib.st;
    or (elem_v == 0) { or (st_v != 0) {
        SymTab *st = ib.st;
        ls_bit64 sj = symtab_lookup_global(st, nm, nl);
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == SYM_TYPE) {
                ls_bit64 *sn2[] = st.sym_node;
                ls_bit64 snode = sn2[sj];
                or (snode != 0) {
                    ls_bit64 snk = get_ast_kind(p, snode);
                    or (snk == AST_STRUCT_DECL) {
                        elem = sizeof_struct(ib, sj, depth_guard + 1);
                    };
                    or (snk == AST_TYPEDEF_DECL) {
                        ls_bit64 base = get_ast_child1(p, snode);
                        elem = type_sizeof_ls(ib, base, depth_guard + 1);
                    };
                };
            };
        };
    }; };

    or (elem == 0) { return 0; };

    // 4. 数组乘上去
    or (array_size > 0) { return elem * array_size; };
    return elem;
}

ls_bit64 build_sizeof(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 ttype = get_ast_child1(p, ast_id);
    ls_bit64 sz = type_sizeof_ls(ib, ttype, 0);
    or (sz == 0) {
        ib.status = 1;
        return 0 - 1;
    };
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, v, sz);
    return v;
}


// 表达式分发
// 显式强转 (T)expr —— 对齐 C：同位宽按位重解释，宽→窄截断，窄→宽零/符号扩展
ls_bit64 build_cast(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 operand = get_ast_child1(p, ast_id);
    ls_bit64_symbol src = build_expr(ib, operand);
    or (src < 0) { return 0 - 1; };

    ls_bit64 tptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 tlen = get_ast_name_len(p, ast_id);
    ls_bit64 is_ptr = get_ast_int(p, ast_id);

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov(ib, ib.current_func, dst, src);

    ls_bit64 width = 8;
    or (is_ptr == 0) { width = type_name_width(tptr, tlen); };
    ls_bit64 tgt_un = type_name_is_unsigned(tptr, tlen);

    or (width > 0 && width < 8) {
        ls_bit64 is_signed = 1;
        or (tgt_un == 1) { is_signed = 0; };
        ls_ir_emit_trunc(ib, ib.current_func, dst, dst, width, is_signed);
    };
    return dst;
}

ls_bit64 build_expr(IrBuilder *ib, ls_bit64 ast_id){
    or (ast_id == 0) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 kind = get_ast_kind(p, ast_id);
    or (kind == AST_INT_LIT)   { return build_int_lit(ib, ast_id); }
    or (kind == AST_IDENT)     { return build_ident(ib, ast_id); }
    or (kind == AST_FLOAT_LIT) { return build_float_lit(ib, ast_id); }
    or (kind == AST_STRING_LIT){ return build_string_lit(ib, ast_id); }
    or (kind == AST_BINARY)    { return build_binary(ib, ast_id); }
    or (kind == AST_UNARY)     { return build_unary(ib, ast_id); }
    or (kind == AST_CAST)      { return build_cast(ib, ast_id); }
    or (kind == AST_SIZE_OF)   { return build_sizeof(ib, ast_id); }
    or (kind == AST_ADDR)      { return build_addr(ib, ast_id); }
    or (kind == AST_DEREF)     { return build_deref(ib, ast_id); }
    or (kind == AST_MEMBER_ACCESS)  { return build_member(ib, ast_id); }
    or (kind == AST_ARRAY_SUBSCRIPT){ return build_subscript(ib, ast_id); }
    or (kind == AST_CALL) { return build_call(ib, ast_id); }
    or (kind == AST_CALL_CONTRACT) { return build_call_contract(ib, ast_id); }


    or (!(ib.status && IB_ERR_BUILD_STMT )){ib.status = ib.status | IB_ERR_BUILD_STMT;};
    return 0 - 1;
}

// ============================================================
// S5.3 第三批 3.1: build_ls_printf（编译期格式化）
// 照 C 版 ir_builder.c 逐行翻译
// ============================================================

ls_bit64 build_ls_printf(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    // 参数个数
    ls_bit64 n_args = ast_child_count(p, ast_id);
    or (n_args < 1) {
        ib.status = 1;
        return 0 - 1;
    };

    // 第 1 个参数必须是字符串字面量
    ls_bit64 fmt_id = ast_child(p, ast_id, 0);
    or (get_ast_kind(p, fmt_id) != AST_STRING_LIT) {
        ib.status = 1;
        return 0 - 1;
    };

    ls_bit64 fmt_ptr = get_ast_name_ptr(p, fmt_id);
    ls_bit64 fmt_len = get_ast_name_len(p, fmt_id);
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
                ls_bit64 str_v = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_str(ib, ib.current_func, str_v, fmt_ptr + seg_start, seg_len);

                ls_ir_emit_param(ib, ib.current_func, 0, str_v);
                ls_bit64 len_v = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, len_v, seg_len);
                ls_ir_emit_param(ib, ib.current_func, 1, len_v);

                ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_call(ib, ib.current_func, dst, lit_ptr("ls_print_str"), 12);
            };

            // 解析描述符
            i = i + 1;
            or (i >= fmt_len) { i = fmt_len; loopStop; };
            ls_bit64 c2 = ls_char_at(fmt_ptr, i);
            or (c2 == 37) {   // '%%'
                ls_bit64 str_v_x12015 = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_str(ib, ib.current_func, str_v_x12015, lit_ptr("%"), 1);
                ls_ir_emit_param(ib, ib.current_func, 0, str_v_x12015);
                ls_bit64 len_v_x12018 = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, len_v_x12018, 1);
                ls_ir_emit_param(ib, ib.current_func, 1, len_v_x12018);
                ls_bit64 dst_x12021 = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_call(ib, ib.current_func, dst_x12021, lit_ptr("ls_print_str"), 12);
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
                    ls_bit64 arg_v = build_expr(ib, arg_id);
                    or (arg_v < 0) { return 0 - 1; };
                    ls_ir_emit_param(ib, ib.current_func, 0, arg_v);
                    ls_bit64 dst_x12037 = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_call(ib, ib.current_func, dst_x12037, lit_ptr("ls_print_int"), 12);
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
                    ls_bit64 arg_id_x12049 = ast_child(p, ast_id, arg_idx);
                    ls_bit64 arg_v_x12050 = build_expr(ib, arg_id_x12049);
                    or (arg_v_x12050 < 0) { return 0 - 1; };
                    ls_ir_emit_param(ib, ib.current_func, 0, arg_v_x12050);
                    ls_bit64 dst_x12053 = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_call(ib, ib.current_func, dst_x12053, lit_ptr("ls_print_hex"), 12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 != 100 && c2 != 120) {
                    // 不支持的描述符（%s 暂不支持）
                    ib.status = 1;
                    return 0 - 1;
                };
            };
        };
        or (c != 37) {
            i = i + 1;
        };
    };

    // 输出尾部片段
    or (i > seg_start) {
        ls_bit64 seg_len_x12073 = i - seg_start;
        ls_bit64 str_v_x12074 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_str(ib, ib.current_func, str_v_x12074, fmt_ptr + seg_start, seg_len_x12073);
        ls_ir_emit_param(ib, ib.current_func, 0, str_v_x12074);
        ls_bit64 len_v_x12077 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, len_v_x12077, seg_len_x12073);
        ls_ir_emit_param(ib, ib.current_func, 1, len_v_x12077);
        ls_bit64 dst_x12080 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_call(ib, ib.current_func, dst_x12080, lit_ptr("ls_print_str"), 12);
    };

    return 0;
}



// ============================================================
// S5.3 第一批：build_call（最简版，无 ls_printf）
// 顺序照 C 版 ir_builder.c：先全部求值，再统一 emit PARAM
// ============================================================
ls_bit64 build_call(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee_id = get_ast_child1(p, ast_id);
    or (callee_id == 0 || get_ast_kind(p, callee_id) != AST_IDENT) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee_id);
    ls_bit64 fname_len = get_ast_name_len(p, callee_id);

    // S5.3 第三批 3.1: ls_printf 走 build_ls_printf
    or (fname_len == 9 && str_eq(fname_ptr, fname_len, lit_ptr("ls_printf"), 9) == 1) {
        return build_ls_printf(ib, ast_id);
    };

    ls_bit64 n_args = ast_child_count(p, ast_id);
    or (n_args > 64) { n_args = 64; };

    // 1. 先全部求值到 args_m
    ls_mem *args_m = ls_alloc(64 * 8);
    ls_mem *flt_m = ls_alloc(64 * 8);
    or (args_m == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    or (flt_m == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 *args[] = args_m;
    ls_bit64 *flt[] = flt_m;
    ls_bit64 i = 0;
    loop (; i < n_args ; ; ;) {
        ls_bit64 arg_id = ast_child(p, ast_id, i);
        ls_bit64 arg_v = build_expr(ib, arg_id);
        or (arg_v < 0) { return 0 - 1; };
        args[i] = arg_v;
        flt[i] = vreg_get_float(ib, ib.current_func, arg_v);
        i = i + 1;
    };


    // 2. 再统一 emit PARAM
    ls_bit64 int_count = 0;
    ls_bit64 float_count = 0;
    i = 0;
    loop (; i < n_args ; ; ;) {
        or (flt[i] == 1) {
            ls_ir_emit_param(ib, ib.current_func, float_count, args[i]);
            float_count = float_count + 1;
        };
        or (flt[i] == 0) {
            ls_ir_emit_param(ib, ib.current_func, int_count, args[i]);
            int_count = int_count + 1;
        };
        i = i + 1;
    };

    // ★ S6.8: 判断被调函数返回类型是否浮点（对齐 C 版 build_call）
    ls_bit64 ret_is_float = 0;
    SymTab *st_call = ib.st;
    or (st_call != 0) {
        ls_bit64 j = symtab_lookup_global(st_call, fname_ptr, fname_len);
        or (j < st_call.n_syms) {
            ls_bit64 *sk[] = st_call.sym_kind;
            or (sk[j] == SYM_FUNC) {
                ls_bit64 *sn[] = st_call.sym_node;
                ls_bit64 fn_node = sn[j];
                or (fn_node != 0 && get_ast_kind(p, fn_node) == AST_FUNC_DECL) {
                    ls_bit64 rt = get_ast_child3(p, fn_node);
                    or (rt != 0 && get_ast_kind(p, rt) == AST_TYPE) {
                        ls_bit64 tn_ptr = get_ast_name_ptr(p, rt);
                        ls_bit64 tn_len = get_ast_name_len(p, rt);
                        or (str_eq(tn_ptr, tn_len, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1 ||
                            str_eq(tn_ptr, tn_len, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1 ||
                            str_eq(tn_ptr, tn_len, lit_ptr("ls_bit64_bit64"), 14) == 1) {
                            ret_is_float = 1;
                        };
                    };
                };
            };
        };
    };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    or (ret_is_float == 1) {
        vreg_set_float(ib, ib.current_func, dst);
    };
    ls_ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}



// ============================================================
// v3.0 调用点契约 @fun(cond) 的 IR 构造
//   传参从谓词里提取：形态 A 取比较左侧，形态 B 取谓词函数唯一实参
//   带 AST_FLAG_CONTRACT_RUNTIME 时先发 IR_CONTRACT_CHECK 守卫
// ============================================================
// v3.0：把 @fun(cond) 调用点契约记进当前函数的 .proof 通道（type=2）
//   cond_text = 谓词原文；msg = 传参表达式原文
//   契约块按需分配（原逻辑只在 cq_cnt > 0 时分配，@fun 不进 cq 队列）
ls_bit64 record_call_contract(IrBuilder *ib, ls_bit64 cond_ast,
                              ls_bit64 fname_ptr, ls_bit64 fname_len,
                              ls_bit64 arg_ast, ls_bit64 ctype){
    Parser *p = ib.p;
    // --no-contract-bin：契约不编进二进制，@fun 记录也整块跳过
    or (contract_emit_enabled() == 0) { return 0; };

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
    ls_bit64 sb = sb_new();
    ast_to_str_buf(p, cond_ast, sb);
    ls_bit64 *sbp[] = sb;
    ls_bit64 cond_ptr = sbp[0];
    ls_bit64 cond_len = sbp[1];

    // msg = 传参表达式原文
    ls_bit64 mb = sb_new();
    ast_to_str_buf(p, arg_ast, mb);
    ls_bit64 *mbp[] = mb;
    ls_bit64 mptr = mbp[0];
    ls_bit64 mlen = mbp[1];

    ls_bit64 cond_hash = 0;
    or (cond_len > 0) { cond_hash = fnv1a_64(cond_ptr, cond_len); };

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
                or (fn_node != 0 && get_ast_kind(p, fn_node) == AST_FUNC_DECL) {
                    fsh_val = compute_func_sig_hash(ib, fn_node,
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
    };
    ch = ch ^ ctype;
    ch = ch * 1099511628211;
    k = 0;
    loop (; k < cond_len ; ; ;) {
        ch = ch ^ ls_char_at(cond_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    };
    k = 0;
    loop (; k < mlen ; ; ;) {
        ch = ch ^ ls_char_at(mptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    };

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

// ------------------------------------------------------------
// 契约 IR 区（横向分解）：返回契约 / 变量契约
//   ctype = 7 函数契约 @funA(传参)
//   ctype = 8 返回契约 return @(P);
//   ctype = 9 变量契约 T x = @(P)(E);
// 守卫统一走 IR_CONTRACT_CHECK；登记统一走 record_simple_contract → .proof
// ------------------------------------------------------------

// 返回契约 / 变量契约共用的登记（不带 msg 字段）
ls_bit64 record_simple_contract(IrBuilder *ib, ls_bit64 cond_ast,
                                ls_bit64 target_ptr, ls_bit64 target_len,
                                ls_bit64 ctype){
    Parser *p = ib.p;
    or (contract_emit_enabled() == 0) { return 0; };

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

    ls_bit64 sb = sb_new();
    ast_to_str_buf(p, cond_ast, sb);
    ls_bit64 *sbp[] = sb;
    ls_bit64 cond_ptr = sbp[0];
    ls_bit64 cond_len = sbp[1];

    ls_bit64 cond_hash = 0;
    or (cond_len > 0) { cond_hash = fnv1a_64(cond_ptr, cond_len); };

    // contract_hash = target + type + cond_text
    ls_bit64 ch = 14695981039346656037;
    ls_bit64 k = 0;
    loop (; k < target_len ; ; ;) {
        ch = ch ^ ls_char_at(target_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    };
    ch = ch ^ ctype;
    ch = ch * 1099511628211;
    k = 0;
    loop (; k < cond_len ; ; ;) {
        ch = ch ^ ls_char_at(cond_ptr, k);
        ch = ch * 1099511628211;
        k = k + 1;
    };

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

// 谓词能否编译期折叠（三个契约共用）
//   1 = 能折叠（不生成运行期守卫）
//   0 = 不能折叠（必须生成 IR_CONTRACT_CHECK）
// 判定：整数字面量比较，或两边都是 const
ls_bit64 pred_is_foldable(IrBuilder *ib, ls_bit64 cond){
    Parser *p = ib.p;
    or (cond == 0) { return 0; };
    ls_bit64 ck = get_ast_kind(p, cond);
    or (ck == AST_INT_LIT) { return 1; };
    or (ck != AST_BINARY) { return 0; };
    ls_bit64 op = get_ast_op(p, cond);
    or (!(op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT ||
          op == AST_OP_GT || op == AST_OP_LE || op == AST_OP_GE)) { return 0; };
    ls_bit64 l = get_ast_child1(p, cond);
    ls_bit64 r = get_ast_child2(p, cond);
    or (const_node_is_literal(p, l) == 0) { return 0; };
    or (const_node_is_literal(p, r) == 0) { return 0; };
    return 1;
}
ls_bit64 const_node_is_literal(Parser *p, ls_bit64 node){
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) == AST_INT_LIT) { return 1; };
    return 0;
}

// 返回契约 return @(P);
//   求值 P → 可折叠则查真假（sema 已裁决，这里不重复）→ 不可折叠发守卫 → 登记
ls_bit64 build_return_contract(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 cond = ast_child(p, ast_id, 0);
    or (cond == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };

    ls_bit64 src = build_expr(ib, cond);
    or (src < 0) { return 0 - 1; };

    // 爸爸 2026-11-11 19:26 定：
    //   or (R != a/b) { return 0; } else { return R; }
    // 失败返回的 vreg：0
    ls_bit64 zero_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, zero_v, 0);

    or (pred_is_foldable(ib, cond) == 0) {
        // 不可折叠 → 运行期守卫（imm = 失败返回的 vreg）
        ls_bit64 sb = sb_new();
        ast_to_str_buf(p, cond, sb);
        ls_bit64 *sbp[] = sb;
        ls_ir_emit_contract_check(ib, ib.current_func, src, 0,
                                  sbp[0], sbp[1], zero_v);
    };

    record_simple_contract(ib, cond, 0, 0, 8);

    // 成功：返回被检查的值（谓词 lhs）；非比较谓词返回 1
    ls_bit64 ret_v = 0 - 1;
    or (get_ast_kind(p, cond) == AST_BINARY) {
        ret_v = build_expr(ib, get_ast_child1(p, cond));
    };
    or (ret_v < 0) {
        ret_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, ret_v, 1);
    };
    ls_ir_emit_ret(ib, ib.current_func, ret_v);
    return 0;
}

// 变量契约 T x = @(P)(E);
//   调用前 build_var_decl 已：登记 vreg → 求初始值写回
//   这里：求谓词（可引用 x）→ 不可折叠发守卫 → 登记
ls_bit64 build_var_contract(IrBuilder *ib, ls_bit64 ast_id,
                            ls_bit64 name_ptr, ls_bit64 name_len){
    Parser *p = ib.p;
    ls_bit64 cond = ast_child(p, ast_id, 0);
    or (cond == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };

    ls_bit64 src = build_expr(ib, cond);
    or (src < 0) { return 0 - 1; };

    or (pred_is_foldable(ib, cond) == 0) {
        ls_bit64 sb = sb_new();
        ast_to_str_buf(p, cond, sb);
        ls_bit64 *sbp[] = sb;
        // 变量契约失败：没有返回值可退 → ls_exit(1)（imm = -1）
        ls_ir_emit_contract_check(ib, ib.current_func, src, 0,
                                  sbp[0], sbp[1], 0 - 1);
    };

    record_simple_contract(ib, cond, name_ptr, name_len, 9);
    return 0;
}

// 函数协议 @名(传参列表) 的 IR 构造（v3.0 协议版）
//   路径 A（全无表达式）：求值全部传参 → PARAM/CALL（打印 + 穿透，穿透在 build_func）
//   路径 B（有表达式）：逐个传参，有表达式的按契约走（可折叠→折叠；不可→CONTRACT_CHECK）
ls_bit64 build_call_contract(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 callee = get_ast_child1(p, ast_id);
    ls_bit64 args_blk = get_ast_child2(p, ast_id);
    or (callee == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee);
    ls_bit64 fname_len = get_ast_name_len(p, callee);
    ls_bit64 n_args = get_ast_int(p, ast_id);
    or (args_blk == 0 || n_args <= 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };

    // 逐个传参处理（先求值，PARAM 稍后统一发射）
    ls_bit64 *av_arr = ls_alloc(8 * n_args);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        or (arg != 0) {
            ls_bit64 has_expr = arg_has_expr(p, arg);
            ls_bit64 arg_ast = arg;
            or (has_expr == 1) {
                // 传参 = 谓词（形态 A 取比较左侧 / 形态 B 取唯一实参）
                ls_bit64 ak = get_ast_kind(p, arg);
                ls_bit64 inner = 0;
                or (ak == AST_BINARY) { inner = get_ast_child1(p, arg); };
                or (ak == AST_CALL) { inner = ast_child(p, arg, 0); };
                or (inner != 0) { arg_ast = inner; };
            };

            // 求传参值（每个传参只求一次）
            ls_bit64_symbol arg_v = build_expr(ib, arg_ast);
            or (arg_v < 0) { return 0 - 1; };

            or (has_expr == 1) {
                // 运行期守卫（全字面量在 sema 已裁决，这里不再生成）
                ls_bit64 need_guard = 1;
                or (cond_operands_literal(p, arg) == 1) { need_guard = 0; };
                or (need_guard == 1) {
                    ls_bit64_symbol cond_v = build_expr(ib, arg);
                    or (cond_v < 0) { return 0 - 1; };

                    ls_bit64 sb = sb_new();
                    ast_to_str_buf(p, arg, sb);
                    ls_bit64 *sbp[] = sb;
                    ls_bit64 cond_hash = 0;
                    or (sbp[1] > 0) { cond_hash = fnv1a_64(sbp[0], sbp[1]); };

                    ls_ir_emit_contract_check(ib, ib.current_func,
                                              cond_v, arg_v,
                                              fname_ptr, fname_len, cond_hash);
                };

                // 该传参进 .proof（type=7）
                record_call_contract(ib, arg, fname_ptr, fname_len, arg_ast, 7);
            };

            // 只记录 vreg，PARAM / 打印都挪到循环外
            //   原因：PARAM 直接写 rdi/rsi/rdx，而 PROTOCOL_PRINT 内部
            //   call _ls_print_int_fd 会冲掉这些调用者保存寄存器
            av_arr[ai] = arg_v;
        };
        ai = ai + 1;
    };

    // 阶段 2：协议打印（所有传参求值完）
    or (protocol_print_enabled() == 1) {
        ls_bit64 pi = 0;
        loop (; pi < n_args ; ; ;) {
            ls_ir_emit_protocol_print(ib, ib.current_func, av_arr[pi],
                                      fname_ptr, fname_len, pi);
            pi = pi + 1;
        };
    };

    // 阶段 3：写实参寄存器（紧随 CALL，期间不得再插入任何 call）
    ls_bit64 qj = 0;
    loop (; qj < n_args ; ; ;) {
        ls_ir_emit_param(ib, ib.current_func, qj, av_arr[qj]);
        qj = qj + 1;
    };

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
                or (fn_node != 0 && get_ast_kind(p, fn_node) == AST_FUNC_DECL) {
                    ls_bit64 rt = get_ast_child3(p, fn_node);
                    or (rt != 0 && get_ast_kind(p, rt) == AST_TYPE) {
                        ls_bit64 tn_ptr = get_ast_name_ptr(p, rt);
                        ls_bit64 tn_len = get_ast_name_len(p, rt);
                        or (str_eq(tn_ptr, tn_len, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1 ||
                            str_eq(tn_ptr, tn_len, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1 ||
                            str_eq(tn_ptr, tn_len, lit_ptr("ls_bit64_bit64"), 14) == 1) {
                            ret_is_float = 1;
                        };
                    };
                };
            };
        };
    };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    or (ret_is_float == 1) {
        vreg_set_float(ib, ib.current_func, dst);
    };
    ls_ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}



// ============================================================
// S5.2: build_stmt 系列
// ============================================================

ls_bit64 build_stmt(IrBuilder *ib, ls_bit64 ast_id);

// ---- 穿透扫描（方案 B：先扫后编）----
// 模块级表：哪些函数需要「返回值穿透」
// ★ 大表改用堆分配：模块级数组若 >64 字节会超出代码生成器的定距 .org 槽，
//   故用 g_trav_base 指向一块堆内存（前 1024*8 是 ptrs，后 1024*8 是 lens）。
ls_bit64 g_trav_base = 0;
ls_bit64 g_trav_init = 0;
ls_bit64 g_trav_n = 0;
ls_bit64 g_trav_cap = 0;

ls_bit64 trav_has(ls_bit64 ptr, ls_bit64 len);
ls_bit64 trav_reset(){
    g_trav_n = 0;
    or (g_trav_init == 0) {
        g_trav_cap = 1024;
        g_trav_base = ls_alloc(1024 * 8 * 2);
        g_trav_init = 1;
    };
    return 0;
}

ls_bit64 trav_add(ls_bit64 ptr, ls_bit64 len){
    or (g_trav_init == 0) { trav_reset(); };
    or (g_trav_n >= g_trav_cap) { return 0; };
    or (trav_has(ptr, len) == 1) { return 0; };
    ls_bit64 *tp[] = g_trav_base;
    ls_bit64 *tl[] = g_trav_base + 1024 * 8;
    tp[g_trav_n] = ptr;
    tl[g_trav_n] = len;
    g_trav_n = g_trav_n + 1;
    return 1;
}

// ★ 按字符串内容比较，不能比指针
//   同一个函数名在 AST 各处是不同的字符串对象，指针不同
ls_bit64 trav_has(ls_bit64 ptr, ls_bit64 len){
    or (g_trav_init == 0) { return 0; };
    ls_bit64 *tp[] = g_trav_base;
    ls_bit64 *tl[] = g_trav_base + 1024 * 8;
    ls_bit64 i = 0;
    loop (; i < g_trav_n ; ; ;) {
        or (tl[i] == len) {
            or (str_eq(tp[i], len, ptr, len) == 1) { return 1; };
        };
        i = i + 1;
    };
    return 0;
}

// 判断一次普通函数调用（AST_CALL）的所有实参是否都「无表达式」
//   是 → 可以自动补齐成协议调用（打印 + 穿透）
ls_bit64 call_args_plain(Parser *p, ls_bit64 call_id){
    ls_bit64 n = ast_child_count(p, call_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 a = ast_child(p, call_id, i);
        or (a != 0) {
            or (arg_has_expr(p, a) == 1) { return 0; };
        };
        i = i + 1;
    };
    return 1;
}

// 递归扫描 AST，登记穿透目标：
//   ① 用户显式写的 @f(...)（全无表达式）      → 穿透
//   ② return 直接返回普通函数调用 f(...)        → 自动补齐成协议调用，穿透
//   ③ @f(a != 0) / return f(a != 0)（有表达式） → 不穿透
ls_bit64 scan_trav(Parser *p, ls_bit64 id){
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, id);
    or (k == AST_CALL_CONTRACT) {
        ls_bit64 callee = get_ast_child1(p, id);
        or (callee != 0) {
            ls_bit64 flags = get_ast_flags(p, id);
            or ((flags & AST_FLAG_CONTRACT_HAS_EXPR) == 0) {
                trav_add(get_ast_name_ptr(p, callee), get_ast_name_len(p, callee));
            };
        };
    };
    or (k == AST_RETURN) {
        ls_bit64 ex = get_ast_child1(p, id);
        or (ex != 0 && get_ast_kind(p, ex) == AST_CALL) {
            or (call_args_plain(p, ex) == 1) {
                ls_bit64 callee_x12666 = get_ast_child1(p, ex);
                or (callee_x12666 != 0 && get_ast_kind(p, callee_x12666) == AST_IDENT) {
                    trav_add(get_ast_name_ptr(p, callee_x12666), get_ast_name_len(p, callee_x12666));
                };
            };
        };
    };
    ls_bit64 n = ast_child_count(p, id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        scan_trav(p, ast_child(p, id, i));
        i = i + 1;
    };
    return 0;
}

ls_bit64 build_block(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_var_decl(IrBuilder *ib, ls_bit64 ast_id);
// S9.5 防呆（诊断表 + 无符号 vs 负数比较检查）
ls_bit64 diag_reset();
ls_bit64 diag_record(ls_bit64 name_ptr, ls_bit64 name_len, ls_bit64 type_ptr, ls_bit64 type_len);
ls_bit64 diag_check_cmp_neg(Parser *p, ls_bit64 ast_id, ls_bit64 lhs_id, ls_bit64 rhs_id, ls_bit64 op);
ls_bit64 build_assign(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_return(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_auto_protocol_call(IrBuilder *ib, ls_bit64 call_id);

// 把普通函数调用 AST_CALL 按「协议调用」方式发射：打印 + PARAM + CALL
//   用于 return f(a) 的自动补齐（无表达式传参），打印只在 --protocol-print 下发生
ls_bit64 build_auto_protocol_call(IrBuilder *ib, ls_bit64 call_id){
    Parser *p = ib.p;
    ls_bit64 callee = get_ast_child1(p, call_id);
    or (callee == 0) {
        or (!(ib.status && IB_ERR_BUILD_CALL )){ib.status = ib.status | IB_ERR_BUILD_CALL;};
        return 0 - 1;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee);
    ls_bit64 fname_len = get_ast_name_len(p, callee);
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
            av = build_expr(ib, a);
            or (av < 0) { return 0 - 1; };
        };
        avs[ai] = av;
        ai = ai + 1;
    };

    // 阶段 2：打印
    or (protocol_print_enabled() == 1) {
        ls_bit64 pi = 0;
        loop (; pi < n_args ; ; ;) {
            ls_ir_emit_protocol_print(ib, ib.current_func, avs[pi],
                                      fname_ptr, fname_len, pi);
            pi = pi + 1;
        };
    };

    // 阶段 3：写实参寄存器
    ls_bit64 qj = 0;
    loop (; qj < n_args ; ; ;) {
        ls_ir_emit_param(ib, ib.current_func, qj, avs[qj]);
        qj = qj + 1;
    };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}

ls_bit64 build_if(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_for(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_or_chain(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_or_chain_switch(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 sw_int_to_dec(ls_bit64 buf, ls_bit64 cap, ls_bit64 v);
ls_bit64 build_func(IrBuilder *ib, ls_bit64 ast_id);
ls_bit64 build_module(IrBuilder *ib, ls_bit64 ast_id);

// 块
ls_bit64 build_block(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    scope_push(ib);
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 st = ast_child(p, ast_id, i);
        build_stmt(ib, st);
        i = i + 1;
    };
    // ⚠️ 这里**故意不** scope_pop（S9.3 曾补过，导致 float 用例 112~118 死循环已回滚，
    // 根因未查明）。build_for / build_func 走自管理的作用域，已有各自 pop。
    // build_block 的 push 会随所在函数结束一起失效，属于自举版遗留的已知瑕疵。
    return 0;
}


ls_bit64 vreg_set_float(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { func_alloc_block(ib, fid, 1); };
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = 1;
    return 0;
}

// 显式设置浮点标记（0/1）
ls_bit64 vreg_set_float_v(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 v){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { func_alloc_block(ib, fid, 1); };
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = v;
    return 0;
}

// 懒分配每函数的附加块（which: 0=vreg_sizes 1=vreg_is_float 2=vreg_is_unsigned 3=vreg_width）
// 三张表统一按 VREG_CAP 长度分配（VREG_BLOCK_BYTES = 65536）。
// ★ 大工程（main.ls 自身近万函数）必须懒分配，否则 万 × 192KB 会耗尽分配器。
ls_bit64 func_alloc_block(IrBuilder *ib, ls_bit64 fid, ls_bit64 which){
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
    };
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

ls_bit64 vreg_get_float(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    or (fnvf[fid] == 0) { return 0; };
    ls_bit64 *vf[] = fnvf[fid];
    return vf[vreg];
}
// S8.10：无符号标记（本编译单元内局部变量 / 字面量）
ls_bit64 vreg_set_unsigned(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 v){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    or (fnuu[fid] == 0) { func_alloc_block(ib, fid, 2); };
    ls_bit64 *vu[] = fnuu[fid];
    vu[vreg] = v;
    return 0;
}

ls_bit64 vreg_get_unsigned(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    or (fnuu[fid] == 0) { return 0; };
    ls_bit64 *vu[] = fnuu[fid];
    return vu[vreg];
}

// 窄整数宽度登记（1/2/4 字节；0 表示没登记/8 宽）
ls_bit64 vreg_set_width(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg, ls_bit64 w){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnw[] = fs.vreg_width_start;
    or (fnw[fid] == 0) { func_alloc_block(ib, fid, 3); };
    ls_bit64 *vw[] = fnw[fid];
    vw[vreg] = w;
    return 0;
}

ls_bit64 vreg_get_width(IrBuilder *ib, ls_bit64 fid, ls_bit64 vreg){
    or (vreg < 0 || vreg >= VREG_CAP) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnw[] = fs.vreg_width_start;
    or (fnw[fid] == 0) { return 0; };
    ls_bit64 *vw[] = fnw[fid];
    return vw[vreg];
}

// S8.10：按类型名判断是否无符号整数（名字里带 uint）
// 类型名 → 位宽（字节）：1/2/4/8。非整数类型返回 0。
ls_bit64 type_name_width(ls_bit64 tp, ls_bit64 tl){
    or (tl <= 0) { return 0; };
    or (str_eq(tp, tl, lit_ptr("ls_bit8"), 7) == 1)          { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit8_symbol"), 14) == 1)  { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit16"), 8) == 1)         { return 2; };
    or (str_eq(tp, tl, lit_ptr("ls_bit16_symbol"), 15) == 1) { return 2; };
    or (str_eq(tp, tl, lit_ptr("ls_bit32"), 8) == 1)         { return 4; };
    or (str_eq(tp, tl, lit_ptr("ls_bit32_symbol"), 15) == 1) { return 4; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64"), 8) == 1)         { return 8; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_symbol"), 15) == 1) { return 8; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_uint"), 13) == 1)   { return 8; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_uintptr"), 16) == 1){ return 8; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_size"), 13) == 1)   { return 8; };
    or (str_eq(tp, tl, lit_ptr("ls_uint64"), 9) == 1)        { return 8; };
    return 0;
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
    };
    return 0;
}
// 变量声明
// ============================================================
// S9.5 防呆：临时类型表（诊断用，不参与代码生成）
//
// 目的：在 build_binary 里判断「左侧标识符是不是无符号类型」，
// 从而在 `x < 0` 这种几乎一定是 bug 的写法上报警。
//
// 为什么不用 vreg_get_unsigned：自举版 main.ls 的
// type_name_is_unsigned 只按名字里是否含 "uint" 判断，`ls_bit64` 没有 "uint"
// 前缀 → 被当成有符号（S9.6 归档的限制），所以 vreg_is_unsigned 在自举版里
// 对 ls_bit64 恒为 0，不能用来判类型。
//
// 为什么不加进 var_map：var_map 是 SoA，加列要改 var_insert 的 8 个参数
// 和所有调用点。独立的诊断表更安全，且只在诊断模式下有开销。
//
// 生命周期：build_func 开头 diag_reset()，函数内每遇到变量声明/参数就
// diag_record()。build_binary 查 diag_lookup_type()。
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
            or (str_eq(np[0], nl[0], name_ptr, name_len) == 1) {
                ls_bit64 *tp[] = g_diag_type_ptr + off;
                ls_bit64 *tl[] = g_diag_type_len + off;
                *out_tp = tp[0];
                *out_tl = tl[0];
                return 1;
            };
        };
    };
    return 0;
}

// 类型名是否「无符号整数」——语义与 C 版 type_name_is_unsigned 一致。
// 与 main.ls 里 type_name_is_unsigned（只认名字含 "uint"，S9.6 已知限制）刻意不同。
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
    };
    // 2. 浮点 / bool 不算无符号整数
    or (str_eq(tp, tl, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1)  { return 0; };
    or (str_eq(tp, tl, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1) { return 0; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_bit64"), 14) == 1)    { return 0; };
    or (str_eq(tp, tl, lit_ptr("ls_bool"), 7) == 1)            { return 0; };
    // 3. 无符号清单
    or (str_eq(tp, tl, lit_ptr("ls_bit8"), 7) == 1)            { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit16"), 8) == 1)           { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit32"), 8) == 1)           { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64"), 8) == 1)           { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_uint"), 13) == 1)     { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_uintptr"), 16) == 1)  { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_bit64_size"), 13) == 1)     { return 1; };
    or (str_eq(tp, tl, lit_ptr("ls_uint64"), 9) == 1)          { return 1; };
    return 0;
}

// 检查一次比较：`<ident> <op> <negative literal>`
// 只在「左侧是标识符 + 右侧是负数字面量 + 标识符是无符号类型」时报警。
// 不改任何生成结果，只写 stderr。
ls_bit64 diag_check_cmp_neg(Parser *p, ls_bit64 ast_id,
                            ls_bit64 lhs_id, ls_bit64 rhs_id, ls_bit64 op){
    ls_bit64 is_cmp = 0;
    or (op == AST_OP_LT) { is_cmp = 1; };
    or (op == AST_OP_GT) { is_cmp = 1; };
    or (op == AST_OP_LE) { is_cmp = 1; };
    or (op == AST_OP_GE) { is_cmp = 1; };
    or (is_cmp == 0) { return 0; };

    or (get_ast_kind(p, rhs_id) != AST_INT_LIT) { return 0; };
    ls_bit64_symbol rv = get_ast_int(p, rhs_id);
    // 只对「0 或负数」报警：
    //   v < 0   无符号下恒假（strtod_bits 死循环就是这个）
    //   v >= 0  无符号下恒真
    //   v < -1  同上
    // 与正数比较（v < 100）是合法的，不报。
    // 注意 == / != 不在此列（与 0 判等是常规写法）。
    or (rv > 0) { return 0; };
    ls_bit64 neg_zero_lit = 0;
    or (rv < 0) { neg_zero_lit = 1; };
    or (rv == 0) { neg_zero_lit = 1; };
    or (neg_zero_lit == 0) { return 0; };

    or (get_ast_kind(p, lhs_id) != AST_IDENT) { return 0; };
    ls_bit64 lnp = get_ast_name_ptr(p, lhs_id);
    ls_bit64 lnl = get_ast_name_len(p, lhs_id);
    or (lnl <= 0) { return 0; };

    ls_bit64 ttp = 0;
    ls_bit64 ttl = 0;
    or (diag_lookup_type(lnp, lnl, &ttp, &ttl) != 1) { return 0; };
    or (type_is_unsigned_strict(ttp, ttl) != 1) { return 0; };

    // 报警：文件:行:列: `变量` is `类型` (unsigned), compared with negative literal
    ls_bit64 *al[] = p.ast_line;
    ls_bit64 *ac[] = p.ast_col;
    ls_print_str_fd(2, lit_ptr("warn: line "), 11);
    ls_print_int_fd(2, al[ast_id]);
    ls_print_str_fd(2, lit_ptr(":"), 1);
    ls_print_int_fd(2, ac[ast_id]);
    ls_print_str_fd(2, lit_ptr(": `"), 3);
    ls_print_str_fd(2, lnp, lnl);
    ls_print_str_fd(2, lit_ptr("` is `"), 6);
    ls_print_str_fd(2, ttp, ttl);
    ls_print_str_fd(2, lit_ptr("` (unsigned); comparing with 0/negative is always true or always false\n"), 71);
    ls_print_str_fd(2, lit_ptr("  hint: declare it as `"), 23);
    ls_print_str_fd(2, ttp, ttl);
    ls_print_str_fd(2, lit_ptr("_symbol` instead\n"), 17);
    return 0;
}

// 变量声明
ls_bit64 build_var_decl(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    // ★ 先在最靠近 p 声明处算好 vtype 及其 kind（早期曾因大函数栈槽
    //   与 p 冲突，后续读取 p 被 vtype 覆盖 → get_ast_kind 收到 ast id）。
    ls_bit64 name_ptr = get_ast_name_ptr(ib.p, ast_id);
    ls_bit64 name_len = get_ast_name_len(ib.p, ast_id);
    ls_bit64 vtype = get_ast_child1(ib.p, ast_id);
    ls_bit64 init  = get_ast_child2(ib.p, ast_id);
    ls_bit64 vtype_saved = vtype;
    ls_bit64 vkind = 0;
    or (vtype != 0) { vkind = get_ast_kind(ib.p, vtype_saved); };

    ls_bit64 n_dims = 0;
    ls_bit64 is_ptr = 0;
    ls_bit64 array_size = 0;

    or (vtype != 0 && vkind == AST_TYPE) {
        n_dims = ast_get_n_dims(ib.p, vtype);
        array_size = ast_get_array_size(ib.p, vtype);
        ls_bit64 flags = get_ast_flags(ib.p, vtype);
        or ((flags & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0) { is_ptr = 1; };

    };

    // S9.5 防呆：登记「变量名 → 声明类型名」，供 build_binary 判断无符号
    or (vtype != 0 && vkind == AST_TYPE && is_ptr == 0) {
        ls_bit64 dtp = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 dtl = get_ast_name_len(ib.p, vtype);
        diag_record(name_ptr, name_len, dtp, dtl);
    };

    // 动态数组 T x[]（array_size == -1）：对齐 C 版，
    // 先 vreg = 0，有初值再 vreg = init，然后 push_pointer
    or (array_size == 0 - 1) {
        ls_bit64 dvreg = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, dvreg, 0);
        or (init != 0) {
            ls_bit64_symbol dinit = build_expr(ib, init);
            or (dinit >= 0) {
                ls_ir_emit_mov(ib, ib.current_func, dvreg, dinit);
            };
        };
        var_insert(ib, name_ptr, name_len, dvreg, 1, 8, 0, 0);
        return 0;
    };

    // S5.3: 数组支持（连续块 + 清零 + 存维度）
    or (array_size > 0) {
        // 分配连续块
        ls_bit64 vreg_block = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_set_vreg_size(ib, ib.current_func, vreg_block, array_size * 8);
        ls_bit64 vreg_ptr = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_addr(ib, ib.current_func, vreg_ptr, vreg_block);

        // 清零
        ls_bit64 ci = 0;
        loop (; ci < array_size ; ; ;) {
            ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_add_imm(ib, ib.current_func, addr_v, vreg_ptr, ci * 8);
            ls_bit64 zero = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_mov_imm(ib, ib.current_func, zero, 0);
            ls_ir_emit_store(ib, ib.current_func, addr_v, zero);
            ci = ci + 1;
        };

        // 维度块
        ls_bit64 dblk = ls_alloc(64);
        ls_bit64 *dblk_arr[] = dblk;
        ls_bit64 di = 0;
        loop (; di < 8 ; ; ;) {
            ls_bit64 val = 0;
            or (di < n_dims) { val = ast_get_array_dim(ib.p, vtype, di); };
            dblk_arr[di] = val;
            di = di + 1;
        };

        // var_insert 返回 var_idx，再 var_set_array 补充维度
        ls_bit64 vidx = var_insert(ib, name_ptr, name_len, vreg_ptr, 0, 8, 0, 0);
        var_set_array(ib, vidx, n_dims, dblk);

        return 0;
    };

    // 结构体变量：分配数据块 + ADDR
    ls_bit64 is_struct = 0;
    ls_bit64 struct_sym = 0;
    or (vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 tname_ptr = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 tname_len = get_ast_name_len(ib.p, vtype);
        SymTab *st = ib.st;
        or (st != 0) {
            ls_bit64 sj = symtab_lookup_global(st, tname_ptr, tname_len);
            or (sj < st.n_syms) {
                ls_bit64 *sk[] = st.sym_kind;
                or (sk[sj] == SYM_TYPE) {
                    ls_bit64 *sn[] = st.sym_node;
                    ls_bit64 snode = sn[sj];
                    // 同前：Parser 来自 sym_parser，不能塞进 sym_type_node（ast-id 数组）
                    ls_bit64 *spr4[] = st.sym_parser;
                    Parser *sp4 = spr4[sj];
                    or (sp4 == 0) {
                        or (snode != 0 && get_ast_kind(p, snode) == AST_STRUCT_DECL) {
                            is_struct = 1;
                            struct_sym = sj;
                        };
                    };
                    or (sp4 != 0) {
                        or (snode != 0 && get_ast_kind(sp4, snode) == AST_STRUCT_DECL) {
                            is_struct = 1;
                            struct_sym = sj;
                        };
                    };
                };
            };
        };
    };

    // 指针结构体：T *p；成员访问 p.x 时 base_vreg 就是地址本身
    or (is_struct == 1 && is_ptr == 1) {
        // 对齐 C 版：有 init 时不预先清零（少一条 MOV_imm，寄存器分配才一致）
        ls_bit64 pv = ls_ir_new_vreg(ib, ib.current_func);
        or (init == 0) {
            ls_ir_emit_mov_imm(ib, ib.current_func, pv, 0);
        };
        ls_bit64 vidx2 = var_insert(ib, name_ptr, name_len, pv, 1, 8, 0, 0);
        ls_bit64 *vip2[] = ib.var_is_pointer;
        ls_bit64 *vvr2[] = ib.var_vreg;
        vvr2[vidx2] = pv;
        vip2[vidx2] = 1;
        // init 表达式（如 ls_env_create(1)）在下面通用流程里赋值
        or (init != 0) {
            ls_bit64_symbol iv = build_expr(ib, init);
            or (iv >= 0) { ls_ir_emit_mov(ib, ib.current_func, pv, iv); };
        };
        var_set_struct(ib, vidx2, struct_sym);
        return 0;
    };

    or (is_struct == 1) {
            // 结构体：分配数据块，块大小 = struct_size
        SymTab *st2 = ib.st;
        ls_bit64 *sn2[] = st2.sym_node;
        ls_bit64 *stn5[] = st2.sym_type_node;
        ls_bit64 s_ast = 0;
        or (1) { s_ast = sn2[struct_sym]; };
        // 同 build_member_addr 的 bug：Parser 不能塞进 sym_type_node（ast-id 数组）。
        // 结构体声明方 Parser 从 sym_parser 取。
        ls_bit64 *spr5[] = st2.sym_parser;
        Parser *sp5 = spr5[struct_sym];
        or (sp5 == 0) { return 0; };
        ls_bit64 struct_size = 0;
        ls_bit64 nf = ast_child_count(sp5, s_ast);
        ls_bit64 fi = 0;
        loop (; fi < nf ; ; ;) {
            ls_bit64 fld = ast_child(sp5, s_ast, fi);
            or (get_ast_kind(sp5, fld) == AST_VAR_DECL) {
                // 字段是定长数组 a[N] 时，占 N*8 字节（维度存在 ftype 上）
                ls_bit64 fsz = 8;
                ls_bit64 ftype_id = get_ast_child1(sp5, fld);
                or (ftype_id != 0) {
                    ls_bit64 asz = ast_get_array_size(sp5, ftype_id);
                    or (asz > 0) { fsz = asz * 8; };
                };
                struct_size = struct_size + fsz;
            };
            fi = fi + 1;
        };
        or (struct_size == 0) { struct_size = 8; };

        ls_bit64 vreg_block_x13231 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_set_vreg_size(ib, ib.current_func, vreg_block_x13231, struct_size);
        ls_bit64 vreg_ptr_x13233 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_addr(ib, ib.current_func, vreg_ptr_x13233, vreg_block_x13231);

        ls_bit64 vidx_x13236 = var_insert(ib, name_ptr, name_len, vreg_ptr_x13233, 0, 8, 0, 0);
        var_set_struct(ib, vidx_x13236, struct_sym);
        return 0;

    };

    // 判断类型是否浮点
    ls_bool is_float = LS_FALSE;
    or (vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 tname_ptr_x13245 = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 tname_len_x13246 = get_ast_name_len(ib.p, vtype);
        or (str_eq(tname_ptr_x13245, tname_len_x13246, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1 ||
            str_eq(tname_ptr_x13245, tname_len_x13246, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1 ||
            str_eq(tname_ptr_x13245, tname_len_x13246, lit_ptr("ls_bit64_bit64"), 14) == 1) {
            is_float = LS_TRUE;
        };
    };


    // 变量契约初始化：init 是 AST_VAR_CONTRACT 节点，不能直接 build_expr
    ls_bit64 init_is_contract = 0;
    or (init != 0) {
        or (get_ast_kind(ib.p, init) == AST_VAR_CONTRACT) { init_is_contract = 1; };
    };

    // 普通变量（含指针变量）
    ls_bit64 vreg = ls_ir_new_vreg(ib, ib.current_func);
    or (init != 0 && init_is_contract == 0) {
        ls_bit64_symbol src = build_expr(ib, init);
        or (src >= 0) {
            or (is_float == 1) {
                ls_ir_emit_float_mov(ib, ib.current_func, vreg, src);
                vreg_set_float(ib, ib.current_func, vreg);
            };
            or (is_float == 0) {
                // ★ 浮点初值赋给整数变量必须 F2I，否则搬的是位模式
                or (vreg_get_float(ib, ib.current_func, src) == 1) {
                    ls_ir_emit_float_to_int(ib, ib.current_func, vreg, src);
                };
                or (vreg_get_float(ib, ib.current_func, src) == 0) {
                    ls_ir_emit_mov(ib, ib.current_func, vreg, src);
                    or (vreg_get_unsigned(ib, ib.current_func, src) == 1) {
                        vreg_set_unsigned(ib, ib.current_func, vreg, 1);
                    };
                };
            };
        };
    };
    or (init == 0 || init_is_contract == 1) {
        ls_ir_emit_mov_imm(ib, ib.current_func, vreg, 0);
    };
    // 无论有没有 init，都要写入浮点标记（否则读到未初始化块）
    or (is_float == 1) { vreg_set_float_v(ib, ib.current_func, vreg, 1); };
    or (is_float == 0) { vreg_set_float_v(ib, ib.current_func, vreg, 0); };

    // S8.10：无符号类型标记
    // ★ 必须用 type_is_unsigned_strict（与 C 版 type_name_is_unsigned 语义一致）：
    //   旧的 type_name_is_unsigned 只认名字里含 "uint"，而连山的无符号类型叫
    //   ls_bit8/16/32/64（没有 "uint"）→ 自举版里这些全被当成有符号，
    //   生成的比较变成 setg/setl、除法变成 idivq，与 C 版不一致，
    //   导致第 1 层自举产物和 C 版编出来的二进制行为不同（层 1 跑挂）。
    or (is_float == 0 && is_ptr == 0 &&
        vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 un_ptr = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 un_len = get_ast_name_len(ib.p, vtype);
        or (type_is_unsigned_strict(un_ptr, un_len) == 1) {
            vreg_set_unsigned(ib, ib.current_func, vreg, 1);
        };
    };

    // ★ 窄整数类型（ls_bit8/16/32）必须按声明宽度截断/扩展。
    //   否则 `ls_bit8 t = 300;` 会原样存 300，与 C 的 (uint8_t)300=44 不符。
    //   浮点和指针不做（指针宽度恒 8，浮点是另一套寄存器语义）。
    or (is_float == 0 && is_ptr == 0 &&
        vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 w_ptr = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 w_len = get_ast_name_len(ib.p, vtype);
        ls_bit64 dw = type_name_width(w_ptr, w_len);
        or (dw > 0 && dw < 8) {
            ls_bit64 is_uns = 1;
            or (type_is_unsigned_strict(w_ptr, w_len) == 1) { is_uns = 0; };
            ls_ir_emit_trunc(ib, ib.current_func, vreg, vreg, dw, is_uns);
            // 登记宽度：后续 `t = 300` 也要截断
            vreg_set_width(ib, ib.current_func, vreg, dw);
        };
    };

    // 查类型是不是 struct（指针或值类型）
    ls_bit64 var_struct_sym = 0;
    or (vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 tn_ptr = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 tn_len = get_ast_name_len(ib.p, vtype);
        SymTab *st_v = ib.st;
        or (st_v != 0) {
            ls_bit64 sj_x13330 = symtab_lookup_global(st_v, tn_ptr, tn_len);
            or (sj_x13330 < st_v.n_syms) {
                ls_bit64 *sk_v[] = st_v.sym_kind;
                or (sk_v[sj_x13330] == SYM_TYPE) {
                    ls_bit64 *sn_v[] = st_v.sym_node;
                    ls_bit64 snode_x13335 = sn_v[sj_x13330];
                    or (snode_x13335 != 0 && get_ast_kind(ib.p, snode_x13335) == AST_STRUCT_DECL) {
                        var_struct_sym = sj_x13330 + 1;
                    };
                };
            };
        };
    };
    ls_bit64 is_ptr_saved = is_ptr;
    ls_bit64 var_struct_sym_saved = var_struct_sym;

    /* 按类型算 elem_size */
    ls_bit64 elem_size = 8;
    or (is_ptr_saved == 1 && vtype != 0 && vkind == AST_TYPE) {
        ls_bit64 t_ptr = get_ast_name_ptr(ib.p, vtype);
        ls_bit64 t_len = get_ast_name_len(ib.p, vtype);
        or (str_eq(t_ptr, t_len, lit_ptr("ls_bit8"), 7) == 1 ||
            str_eq(t_ptr, t_len, lit_ptr("ls_bit8_symbol"), 14) == 1) { elem_size = 1; };
        or (str_eq(t_ptr, t_len, lit_ptr("ls_bit16"), 8) == 1 ||
            str_eq(t_ptr, t_len, lit_ptr("ls_bit16_symbol"), 15) == 1) { elem_size = 2; };
        or (str_eq(t_ptr, t_len, lit_ptr("ls_bit32"), 8) == 1 ||
            str_eq(t_ptr, t_len, lit_ptr("ls_bit32_symbol"), 15) == 1) { elem_size = 4; };
    };

    var_insert8(ib, name_ptr, name_len, vreg, is_ptr_saved, var_struct_sym_saved, elem_size, 0);

    /* 变量契约 T x = @(P)(E);
       ★ 顺序：先登记 vreg（上面已做）→ 再求初始值写回 → 最后求谓词（谓词可引用 x） */
    or (init_is_contract == 1) {
        ls_bit64 vc_init = ast_child(ib.p, init, 1);
        or (vc_init != 0) {
            ls_bit64_symbol iv_x13366 = build_expr(ib, vc_init);
            or (iv_x13366 >= 0) {
                or (is_ptr_saved == 1) {
                    ls_ir_emit_mov(ib, ib.current_func, vreg, iv_x13366);
                };
                or (is_ptr_saved == 0) {
                    ls_ir_emit_mov(ib, ib.current_func, vreg, iv_x13366);
                };
            };
        };
        build_var_contract(ib, init, name_ptr, name_len);
    };
    return 0;
}

// ============================================================
// Bug C 配套：下标赋值的两个小判定/构造（从 build_assign 抽出）
// 目的：build_assign 太大，局部变量栈槽复用会互相污染，
//       把这段逻辑拆成独立函数，各自栈帧独立。
// ============================================================

// 情况 D 判定：arr_id 是 member 或嵌套下标（需要通用元素地址）
ls_bit64 build_assign_sub_is_general(IrBuilder *ib, ls_bit64 arr_id){
    or (arr_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 k = get_ast_kind(p, arr_id);
    or (k == AST_MEMBER_ACCESS) { return 1; };
    or (k == AST_ARRAY_SUBSCRIPT) { return 1; };
    return 0;
}

// ★ 下标/成员/解引用复合赋值统一处理（2026-11-12 修）
//   问题：arr[i] += v 只做了 STORE，丢了原有值 → 变成覆盖。
//   修法：先把 addr 处的旧值 LOAD 出来，与 rhs 做 op 运算，再 store 结果。
//   返回：新值 vreg（op == AST_OP_ASSIGN 时直接返回 rhs）。
ls_bit64 build_assign_value(IrBuilder *ib, ls_bit64 addr_v,
                            ls_bit64 rhs, ls_bit64 op){
    or (op == AST_OP_ASSIGN) { return rhs; };
    ls_bit64 irop = 0;
    or (op == AST_OP_ADD_ASSIGN) { irop = (ls_bit64)IR_ADD; }
    or (op == AST_OP_SUB_ASSIGN) { irop = (ls_bit64)IR_SUB; }
    or (op == AST_OP_MUL_ASSIGN) { irop = (ls_bit64)IR_MUL; }
    or (op == AST_OP_DIV_ASSIGN) { irop = (ls_bit64)IR_DIV; }
    or (op == AST_OP_MOD_ASSIGN) { irop = (ls_bit64)IR_MOD; }
    or (op == AST_OP_AND_ASSIGN) { irop = (ls_bit64)IR_AND; }
    or (op == AST_OP_OR_ASSIGN)  { irop = (ls_bit64)IR_OR; }
    or (op == AST_OP_XOR_ASSIGN) { irop = (ls_bit64)IR_XOR; }
    or (op == AST_OP_SHL_ASSIGN) { irop = (ls_bit64)IR_SHL; }
    or (op == AST_OP_SHR_ASSIGN) { irop = (ls_bit64)IR_SHR; };
    or (irop == 0) { return rhs; };
    ls_bit64 cur = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, cur, addr_v);
    ls_bit64 nv = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, irop, nv, cur, rhs);
    return nv;
}

// 模块级数组下标赋值：g_arr[i] = rhs
// 返回 1 = 处理完成；0 = 不是模块级数组（交给调用方报错）
ls_bit64 build_assign_mod_array(IrBuilder *ib, ls_bit64 arr_id,
                                ls_bit64 idx_id, ls_bit64 rhs, ls_bit64 op){
    Parser *p = ib.p;
    or (arr_id == 0) { return 0; };
    or (get_ast_kind(p, arr_id) != AST_IDENT) { return 0; };

    ls_bit64 name_ptr = get_ast_name_ptr(p, arr_id);
    ls_bit64 name_len = get_ast_name_len(p, arr_id);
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

    ls_bit64 gb = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_global(ib, ib.current_func, gb, name_ptr, name_len);
    ls_bit64_symbol iv = build_expr(ib, idx_id);
    or (iv < 0) { return 1; };
    ls_bit64 sv = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, sv, 8);
    ls_bit64 ov = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, ov, iv, sv);
    ls_bit64 av = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, av, gb, ov);
    ls_bit64 sv2 = build_assign_value(ib, av, rhs, op);
    ls_ir_emit_store(ib, ib.current_func, av, sv2);
    return 1;
}

// 局部变量下标赋值：p[i] = rhs / arr[i] = rhs（局部数组或指针）
// 返回 1 = 处理完成；0 = 不是局部变量（交给调用方报错）
ls_bit64 build_assign_local_sub(IrBuilder *ib, ls_bit64 arr_id,
                                ls_bit64 idx_id, ls_bit64 rhs, ls_bit64 op){
    Parser *p = ib.p;
    or (arr_id == 0) { return 0; };
    or (get_ast_kind(p, arr_id) != AST_IDENT) { return 0; };

    ls_bit64 name_ptr = get_ast_name_ptr(p, arr_id);
    ls_bit64 name_len = get_ast_name_len(p, arr_id);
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
        ls_bit64_symbol idx_v = build_expr(ib, idx_id);
        or (idx_v < 0) { return 1; };
        ls_bit64 es_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, es_v, elem_size);
        ls_bit64 off_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, off_v, idx_v, es_v);
        ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, addr_v, base_vreg, off_v);
        ls_bit64 svp = build_assign_value(ib, addr_v, rhs, op);
        ls_ir_emit_store_width(ib, ib.current_func, addr_v, svp, elem_size);
        return 1;
    };

    // 情况 A/B：局部数组下标 T a[N]; a[i] = rhs
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 n_dims = vnd[vidx];
    or (n_dims > 0) {
        ls_bit64_symbol idx_v_x13501 = build_expr(ib, idx_id);
        or (idx_v_x13501 < 0) { return 1; };
        ls_bit64 eight = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, eight, 8);
        ls_bit64 off_v_x13505 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_MUL, off_v_x13505, idx_v_x13501, eight);
        ls_bit64 addr_v_x13507 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, (ls_bit64)IR_ADD, addr_v_x13507, base_vreg, off_v_x13505);
        ls_bit64 svl = build_assign_value(ib, addr_v_x13507, rhs, op);
        ls_ir_emit_store(ib, ib.current_func, addr_v_x13507, svl);
        return 1;
    };
    return 0;
}

// 赋值
ls_bit64 build_assign(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1(p, ast_id);
    ls_bit64 rhs_id = get_ast_child2(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);

    ls_bit64 rhs = build_expr(ib, rhs_id);
    or (rhs < 0) { return 0 - 1; };

    or (get_ast_kind(p, lhs_id) == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, lhs_id);
        ls_bit64 name_len = get_ast_name_len(p, lhs_id);
        ls_bit64_symbol target = var_lookup(ib, name_ptr, name_len);

        // 模块级变量：GLOBAL 取地址 + STORE（复合赋值先 LOAD）
        or (target < 0) {
            SymTab *gst = ib.st;
            or (gst != 0) {
                ls_bit64 gj = symtab_lookup_global(gst, name_ptr, name_len);
                or (gj < gst.n_syms) {
                    ls_bit64 *gk[] = gst.sym_kind;
                    or (gk[gj] == SYM_VAR) {
                        ls_bit64 ga = ls_ir_new_vreg(ib, ib.current_func);
                        ls_ir_emit_global(ib, ib.current_func, ga, name_ptr, name_len);
                        or (op != AST_OP_ASSIGN) {
                            ls_bit64 irop2 = 0;
                            or (op == AST_OP_ADD_ASSIGN) { irop2 = (ls_bit64)IR_ADD; }
                            or (op == AST_OP_SUB_ASSIGN) { irop2 = (ls_bit64)IR_SUB; }
                            or (op == AST_OP_MUL_ASSIGN) { irop2 = (ls_bit64)IR_MUL; }
                            or (op == AST_OP_DIV_ASSIGN) { irop2 = (ls_bit64)IR_DIV; }
                            or (op == AST_OP_MOD_ASSIGN) { irop2 = (ls_bit64)IR_MOD; }
                            or (op == AST_OP_AND_ASSIGN) { irop2 = (ls_bit64)IR_AND; }
                            or (op == AST_OP_OR_ASSIGN)  { irop2 = (ls_bit64)IR_OR; }
                            or (op == AST_OP_XOR_ASSIGN) { irop2 = (ls_bit64)IR_XOR; }
                            or (op == AST_OP_SHL_ASSIGN) { irop2 = (ls_bit64)IR_SHL; }
                            or (op == AST_OP_SHR_ASSIGN) { irop2 = (ls_bit64)IR_SHR; };
                            ls_bit64 cur2 = ls_ir_new_vreg(ib, ib.current_func);
                            ls_ir_emit_load(ib, ib.current_func, cur2, ga);
                            ls_bit64 nv2 = ls_ir_new_vreg(ib, ib.current_func);
                            ls_ir_emit_binary(ib, ib.current_func, irop2, nv2, cur2, rhs);
                            ls_ir_emit_store(ib, ib.current_func, ga, nv2);
                            return 0;
                        };
                        ls_ir_emit_store(ib, ib.current_func, ga, rhs);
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
            or (op == AST_OP_ADD_ASSIGN) { irop = (ls_bit64)IR_ADD; }
            or (op == AST_OP_SUB_ASSIGN) { irop = (ls_bit64)IR_SUB; }
            or (op == AST_OP_MUL_ASSIGN) { irop = (ls_bit64)IR_MUL; }
            or (op == AST_OP_DIV_ASSIGN) { irop = (ls_bit64)IR_DIV; }
            or (op == AST_OP_MOD_ASSIGN) { irop = (ls_bit64)IR_MOD; }
            or (op == AST_OP_AND_ASSIGN) { irop = (ls_bit64)IR_AND; }
            or (op == AST_OP_OR_ASSIGN)  { irop = (ls_bit64)IR_OR; }
            or (op == AST_OP_XOR_ASSIGN) { irop = (ls_bit64)IR_XOR; }
            or (op == AST_OP_SHL_ASSIGN) { irop = (ls_bit64)IR_SHL; }
            or (op == AST_OP_SHR_ASSIGN) { irop = (ls_bit64)IR_SHR; };
            ls_bit64 newv = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, irop, newv, target, rhs);
            ls_ir_emit_mov(ib, ib.current_func, target, newv);
            return 0;
        };

        ls_bit64 target_is_float2 = vreg_get_float(ib, ib.current_func, target);
        ls_bit64 rhs_is_float2 = vreg_get_float(ib, ib.current_func, rhs);
        or (target_is_float2 == 0 && rhs_is_float2 == 1) {
            ls_ir_emit_float_to_int(ib, ib.current_func, target, rhs);
            return 0;
        };
        ls_ir_emit_mov(ib, ib.current_func, target, rhs);
        // ★ 窄类型赋值截断：`ls_bit8 t; t = 300;` → 44（对齐 C）
        or (target_is_float2 == 0) {
            ls_bit64 tw = vreg_get_width(ib, ib.current_func, target);
            or (tw > 0 && tw < 8) {
                ls_bit64 tw_uns = 1;
                or (vreg_get_unsigned(ib, ib.current_func, target) == 1) { tw_uns = 0; };
                ls_ir_emit_trunc(ib, ib.current_func, target, target, tw, tw_uns);
            };
        };
        return 0;
    };

    // S5.3 第二批：lhs 是 member / subscript / deref（均已支持，见下）
    or (get_ast_kind(p, lhs_id) == AST_MEMBER_ACCESS) {
        // p.x = rhs：先算 addr，再 STORE
        // 复用 build_member 的"地址计算"逻辑，但这里要地址不是值
        ls_bit64 base_id = get_ast_child1(p, lhs_id);
        or (base_id == 0 || get_ast_kind(p, base_id) != AST_IDENT) {
            or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
            return 0 - 1;
        };
        ls_bit64 base_name_ptr = get_ast_name_ptr(p, base_id);
        ls_bit64 base_name_len = get_ast_name_len(p, base_id);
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
        // 复用 build_member_addr（统一字段地址计算 + 跨模块 Parser）
        ls_bit64 addr_v = build_member_addr(ib, lhs_id);
        or (addr_v < 0) {
            or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
            return 0 - 1;
        };
        ls_bit64 smv = build_assign_value(ib, addr_v, rhs, op);
        ls_ir_emit_store(ib, ib.current_func, addr_v, smv);
        return 0;
    };

    or (get_ast_kind(p, lhs_id) == AST_ARRAY_SUBSCRIPT) {
        // arr[i] = rhs：addr = base + i*8; STORE(addr, rhs)
        ls_bit64 arr_id = get_ast_child1(p, lhs_id);
        ls_bit64 idx_id = get_ast_child2(p, lhs_id);

        // 情况 D：p.field[i]/p.field[i][j]/arr[i][j] = rhs（通用元素地址）
        // Bug 规避：这段判定放在独立函数里算，避免与外层大函数的栈槽撞车
        or (build_assign_sub_is_general(ib, arr_id) == 1) {
            ls_bit64 ea = build_elem_addr(ib, lhs_id);
            or (ea < 0) {
                or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
                return 0 - 1;
            };
            ls_bit64 seg = build_assign_value(ib, ea, rhs, op);
            ls_ir_emit_store(ib, ib.current_func, ea, seg);
            return 0;
        };

        // 模块级数组：基址 = GLOBAL(name)，元素地址 = base + idx*stride
        // Bug 规避：整段抽到独立函数，避免栈槽复用冲突
        or (build_assign_mod_array(ib, arr_id, idx_id, rhs, op) == 1) {
            return 0;
        };
        or (build_assign_local_sub(ib, arr_id, idx_id, rhs, op) == 1) {
            return 0;
        };
        or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
        return 0 - 1;
    };

    or (get_ast_kind(p, lhs_id) == AST_DEREF) {
        // *p = rhs：ptr = build_expr(operand); STORE(ptr, rhs)
        ls_bit64 operand_id = get_ast_child1(p, lhs_id);
        ls_bit64 ptr_v = build_expr(ib, operand_id);
        or (ptr_v < 0) { return 0 - 1; };
        ls_bit64 sdv = build_assign_value(ib, ptr_v, rhs, op);
        ls_ir_emit_store(ib, ib.current_func, ptr_v, sdv);
        return 0;
    };
    // 其他 lvalue 形式（至此所有已支持的赋值形态都已在上方分支处理完）
    or (!(ib.status && IB_ERR_BUILD_ASSIGN )){ib.status = ib.status | IB_ERR_BUILD_ASSIGN;};
    return 0 - 1;
}

// 返回
ls_bit64 build_return(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 expr_id = get_ast_child1(p, ast_id);
    ls_bit64_symbol src = 0 - 1;

    // ★ 穿透：return @funA(x) 就直接「真调用 funA(x)」，返回值即 funA 的返回。
    //   build_call_contract 已发 PARAM + CALL 并返回 dst vreg，无需额外处理。
    //   防递归靠扫描器本身不递归（只登记名字），调用展开只发生一次。
    //
    // ★ 自动补齐：return f(a)（普通调用，全无表达式）→ 编译器自动当 @f(a) 处理
    //   条件：f 是穿透目标 && 所有实参无表达式 && 不是 @ 形式
    or (expr_id != 0) {
        ls_bit64 auto_ok = 0;
        or (get_ast_kind(p, expr_id) == AST_CALL) {
            or (call_args_plain(p, expr_id) == 1) {
                ls_bit64 ac = get_ast_child1(p, expr_id);
                or (ac != 0 && get_ast_kind(p, ac) == AST_IDENT) {
                    ls_bit64 anp = get_ast_name_ptr(p, ac);
                    ls_bit64 anl = get_ast_name_len(p, ac);
                    or (trav_has(anp, anl) == 1) {
                        auto_ok = 1;
                    };
                };
            };
        };

        or (auto_ok == 1) {
            // 自动补齐：把 return f(a,b) 当协议调用发射（打印 + PARAM + CALL）
            src = build_auto_protocol_call(ib, expr_id);
        };
        or (auto_ok == 0) {
            src = build_expr(ib, expr_id);
        };
    };
    ls_ir_emit_ret(ib, ib.current_func, src);
    return 0;
}

// if / else
ls_bit64 build_if(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 cond_id = get_ast_child1(p, ast_id);
    ls_bit64 then_id = get_ast_child2(p, ast_id);
    ls_bit64 else_id = get_ast_child3(p, ast_id);

    ls_bit64_symbol cond = build_expr(ib, cond_id);
    or (cond < 0) { return 0 - 1; };

    ls_bit64 l_else = ls_ir_new_label(ib, ib.current_func);
    ls_bit64 l_end  = ls_ir_new_label(ib, ib.current_func);

    ls_ir_emit_jump_if_not(ib, ib.current_func, cond, l_else);
    or (then_id != 0) { build_stmt(ib, then_id); };
    ls_ir_emit_jump(ib, ib.current_func, l_end);
    ls_ir_emit_label(ib, ib.current_func, l_else);
    or (else_id != 0) { build_stmt(ib, else_id); };
    ls_ir_emit_label(ib, ib.current_func, l_end);
    return 0;
}

// for
ls_bit64 build_for(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 init_id = get_ast_child1(p, ast_id);
    ls_bit64 cond_id = get_ast_child2(p, ast_id);
    ls_bit64 step_id = get_ast_child3(p, ast_id);
    ls_bit64 body_id = get_ast_child4(p, ast_id);

    scope_push(ib);
    or (init_id != 0) { build_stmt(ib, init_id); };

    ls_bit64 l_cond = ls_ir_new_label(ib, ib.current_func);
    ls_bit64 l_body = ls_ir_new_label(ib, ib.current_func);
    ls_bit64 l_end  = ls_ir_new_label(ib, ib.current_func);

    // ============================================================
    // classify_for_extra（照 C 版 ir_builder.c）
    //   返回值：
    //     0 = 常量假（先判断后执行）
    //     1 = 常量真（先执行后判断，do-while）
    //     2 = 变量（不支持）
    //     3 = 无 extra（先判断后执行）
    // ============================================================
    ls_bit64 extra_id = get_ast_int(p, ast_id);   // ← 从 ast_int 拿
    ls_bit64 extra_kind = 3;                       // 默认 = 无 extra
    or (extra_id != 0) {
        ls_bit64 ek = get_ast_kind(p, extra_id);
        or (ek == AST_INT_LIT) {
            ls_bit64 ev = get_ast_int(p, extra_id);
            or (ev != 0) { extra_kind = 1; };   // 常量真
            or (ev == 0) { extra_kind = 0; };   // 常量假
        };
        or (ek == AST_IDENT) {
            ls_bit64 en_ptr = get_ast_name_ptr(p, extra_id);
            ls_bit64 en_len = get_ast_name_len(p, extra_id);
            or (str_eq(en_ptr, en_len, lit_ptr("LS_TRUE"), 7) == 1)    { extra_kind = 1; };
            or (str_eq(en_ptr, en_len, lit_ptr("LS_FALSE"), 8) == 1)   { extra_kind = 0; };
            or (str_eq(en_ptr, en_len, lit_ptr("LS_UNKNOWN"), 10) == 1) { extra_kind = 1; };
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
        ls_ir_emit_jump(ib, ib.current_func, l_cond);
    };

    // body
    ls_ir_emit_label(ib, ib.current_func, l_body);
    or (body_id != 0) {
        scope_push(ib);
        build_stmt(ib, body_id);
        scope_pop(ib);
    };

    // step
    or (step_id != 0) { build_stmt(ib, step_id); };

    // cond
    ls_ir_emit_label(ib, ib.current_func, l_cond);
    or (cond_id != 0) {
        ls_bit64_symbol cond = build_expr(ib, cond_id);
        or (cond >= 0) {
            ls_ir_emit_jump_if(ib, ib.current_func, cond, l_body);
        };
    };
    or (cond_id == 0) {
        ls_ir_emit_jump(ib, ib.current_func, l_body);
    };

    ls_ir_emit_label(ib, ib.current_func, l_end);

    ib.loop_end_label = saved_loop_end;
    scope_pop(ib);
    return 0;
}

// or 链
ls_bit64 build_or_chain(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;

    // S8.11：可分派的链走 switch 态
    or (get_ast_flags(p, ast_id) >= AST_FLAG_OR_SWITCH) {
        return build_or_chain_switch(ib, ast_id);
    };

    ls_bit64 l_end = ls_ir_new_label(ib, ib.current_func);

    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 branch = ast_child(p, ast_id, i);
        ls_bit64 cond_id = get_ast_child1(p, branch);
        ls_bit64 body_id = get_ast_child2(p, branch);

        ls_bit64_symbol cond = build_expr(ib, cond_id);
        or (cond >= 0) {
            ls_bit64 l_next = ls_ir_new_label(ib, ib.current_func);
            ls_bit64 saved_this_next = ib.or_chain_next_label;
            ib.or_chain_next_label = l_next;

            ls_ir_emit_jump_if_not(ib, ib.current_func, cond, l_next);
            or (body_id != 0) { build_stmt(ib, body_id); };
            ls_ir_emit_jump(ib, ib.current_func, l_end);
            ls_ir_emit_label(ib, ib.current_func, l_next);

            ib.or_chain_next_label = saved_this_next;
        };
        i = i + 1;
    };
    ls_ir_emit_label(ib, ib.current_func, l_end);

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}

ls_bit64 sw_int_to_dec(ls_bit64 buf, ls_bit64 cap, ls_bit64 v){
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
    };

    ls_bit64_symbol pos = 0;
    or (neg == 1) { b[0] = 45; pos = 1; };
    ls_bit64_symbol j = nd - 1;
    loop (; j >= 0 ; ; ;) {
        b[pos] = tmp[j];
        pos = pos + 1;
        j = j - 1;
    };
    b[pos] = 0;
    // pos 恒 >= 0，按无符号返回（连山不做有符号↔无符号隐式转换）
    ls_bit64 rlen = 0;
    or (pos >= 0) { rlen = pos; };
    return rlen;
}

// ============================================================
// S8.11：or 链 → switch 态（与 C 版 build_or_chain_switch 逐项对齐）
//
//   SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
//   LABEL arm0 ; body0 ; JUMP end
//   LABEL arm1 ; body1 ; JUMP end
//   LABEL rest          ← 没命中任何臂
//   LABEL end
//
// 「所有臂常量都相同」时只发射第 0 臂（分派永远只选中它）。
// ============================================================
ls_bit64 build_or_chain_switch(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 l_end = ls_ir_new_label(ib, ib.current_func);

    ls_bit64 n = ast_child_count(p, ast_id);

    // 全部臂常量相同 → 分派只会选中第 0 臂
    ls_bit64 all_same = 1;
    ls_bit64 b0 = ast_child(p, ast_id, 0);
    ls_bit64 c0 = get_ast_child2(p, get_ast_child1(p, b0));
    ls_bit64 k0 = get_ast_int(p, c0);
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        ls_bit64 bi = ast_child(p, ast_id, i);
        ls_bit64 ki = get_ast_int(p, get_ast_child2(p, get_ast_child1(p, bi)));
        or (ki != k0) { all_same = 0; i = n; };
        or (ki == k0) { i = i + 1; };
    };
    or (all_same == 1) { n = 1; };

    // 1. 被分派的值
    ls_bit64 cond0 = get_ast_child1(p, b0);
    ls_bit64 sel_id = get_ast_child1(p, cond0);
    ls_bit64 sel = build_expr(ib, sel_id);
    or (sel < 0) { return 0; };

    // 2. 每个臂的 body 入口标签
    ls_bit64 body_labels[64];
    i = 0;
    loop (; i < n ; ; ;) {
        body_labels[i] = ls_ir_new_label(ib, ib.current_func);
        i = i + 1;
    };
    ls_bit64 l_rest = ls_ir_new_label(ib, ib.current_func);

    // 3. 分派头
    ls_bit64 sw_idx = ls_ir_emit(ib, ib.current_func, (ls_bit64)IR_SWITCH);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[sw_idx] = sel;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bi_x13968 = ast_child(p, ast_id, i);
        ls_bit64 ki_x13969 = get_ast_int(p, get_ast_child2(p, get_ast_child1(p, bi_x13968)));
        ls_bit64 case_idx = ls_ir_emit(ib, ib.current_func, (ls_bit64)IR_CASE);
        ls_bit64 *imm_arr[] = is.imm;
        ls_bit64 *lp_arr[] = is.label_ptr;
        ls_bit64 *ll_arr[] = is.label_len;
        imm_arr[case_idx] = body_labels[i];
        ls_bit64 buf = ls_alloc(32);
        ls_bit64 *bp[] = buf;
        ls_bit64 len = sw_int_to_dec(buf, 32, ki_x13969);
        lp_arr[case_idx] = buf;
        ll_arr[case_idx] = len;
        i = i + 1;
    };

    ls_bit64 def_idx = ls_ir_emit(ib, ib.current_func, (ls_bit64)IR_DEFAULT);
    ls_bit64 *imm_arr2[] = is.imm;
    imm_arr2[def_idx] = l_rest;
    ls_ir_emit(ib, ib.current_func, (ls_bit64)IR_END_SWITCH);

    // 4. 各臂 body
    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bi_x13995 = ast_child(p, ast_id, i);
        ls_bit64 body_id = get_ast_child2(p, bi_x13995);
        ls_ir_emit_label(ib, ib.current_func, body_labels[i]);
        or (body_id != 0) { build_stmt(ib, body_id); };
        ls_ir_emit_jump(ib, ib.current_func, l_end);
        i = i + 1;
    };

    // 5. 默认落点 + 结束
    ls_ir_emit_label(ib, ib.current_func, l_rest);
    ls_ir_emit_label(ib, ib.current_func, l_end);

    ib.or_chain_end_label = saved_or_end;
    ib.or_chain_next_label = saved_next;
    return 0;
}

ls_bit64 compute_func_sig_hash(IrBuilder *ib, ls_bit64 ast_id, ls_bit64 name_ptr, ls_bit64 name_len){
    Parser *p = ib.p;
    ls_bit64 h = 14695981039346656037;

    // 函数名
    ls_bit64 i = 0;
    loop (; i < name_len ; ; ;) {
        ls_bit64 c = ls_char_at(name_ptr, i);
        h = h ^ c;
        h = h * 1099511628211;
        i = i + 1;
    };

    // '('
    h = h ^ 40;   // '('
    h = h * 1099511628211;

    // 参数
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 pi = 0;
    ls_bit64 first = 1;
    loop (; pi < n ; ; ;) {
        ls_bit64 c_x14034 = ast_child(p, ast_id, pi);
        or (get_ast_kind(p, c_x14034) == AST_PARAM) {
            or (first == 0) {
                h = h ^ 44;   // ','
                h = h * 1099511628211;
            };
            first = 0;
            ls_bit64 ptype = get_ast_child1(p, c_x14034);
            or (ptype != 0 && get_ast_kind(p, ptype) == AST_TYPE) {
                ls_bit64 tn_ptr = get_ast_name_ptr(p, ptype);
                ls_bit64 tn_len = get_ast_name_len(p, ptype);
                ls_bit64 ti = 0;
                loop (; ti < tn_len ; ; ;) {
                    ls_bit64 tc = ls_char_at(tn_ptr, ti);
                    h = h ^ tc;
                    h = h * 1099511628211;
                    ti = ti + 1;
                };
                // 指针层数
                ls_bit64 pf = get_ast_flags(p, ptype);
                ls_bit64 depth = pf & AST_FLAG_TYPE_PTR_DEPTH_MASK;
                ls_bit64 di = 0;
                loop (; di < depth ; ; ;) {
                    h = h ^ 42;   // '*'
                    h = h * 1099511628211;
                    di = di + 1;
                };
            };
        };
        pi = pi + 1;
    };

    // ')'
    h = h ^ 41;   // ')'
    h = h * 1099511628211;

    // '->'
    h = h ^ 45; h = h * 1099511628211;   // '-'
    h = h ^ 62; h = h * 1099511628211;   // '>'

    // 返回类型
    ls_bit64 ret_type = get_ast_child3(p, ast_id);
    or (ret_type != 0 && get_ast_kind(p, ret_type) == AST_TYPE) {
        ls_bit64 tn_ptr_x14077 = get_ast_name_ptr(p, ret_type);
        ls_bit64 tn_len_x14078 = get_ast_name_len(p, ret_type);
        ls_bit64 ti_x14079 = 0;
        loop (; ti_x14079 < tn_len_x14078 ; ; ;) {
            ls_bit64 tc_x14081 = ls_char_at(tn_ptr_x14077, ti_x14079);
            h = h ^ tc_x14081;
            h = h * 1099511628211;
            ti_x14079 = ti_x14079 + 1;
        };
        ls_bit64 rf = get_ast_flags(p, ret_type);
        ls_bit64 depth_x14087 = rf & AST_FLAG_TYPE_PTR_DEPTH_MASK;
        ls_bit64 di_x14088 = 0;
        loop (; di_x14088 < depth_x14087 ; ; ;) {
            h = h ^ 42;
            h = h * 1099511628211;
            di_x14088 = di_x14088 + 1;
        };
    };

    return h;
}
// 语句分发
ls_bit64 build_stmt(IrBuilder *ib, ls_bit64 ast_id){
    or (ast_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 kind = get_ast_kind(p, ast_id);

    or (kind == AST_BLOCK)     { return build_block(ib, ast_id); }
    or (kind == AST_VAR_DECL)  { return build_var_decl(ib, ast_id); }
    or (kind == AST_ASSIGN)    { return build_assign(ib, ast_id); }
    or (kind == AST_RETURN)    {return build_return(ib, ast_id);}
    or (kind == AST_RETURN_CONTRACT) { return build_return_contract(ib, ast_id); }
    or (kind == AST_IF)        { return build_if(ib, ast_id); }
    or (kind == AST_FOR)       { return build_for(ib, ast_id); }
    or (kind == AST_OR_CHAIN)  { return build_or_chain(ib, ast_id); }
    or (kind == AST_EXPR_STMT) {
        ls_bit64 e = get_ast_child1(p, ast_id);
        or (e != 0 && get_ast_kind(p, e) == AST_ASSIGN) {
            return build_assign(ib, e);
        };
        or (e != 0 && get_ast_kind(p, e) == AST_CALL_CONTRACT) {
            return build_call_contract(ib, e);
        };
        build_expr(ib, e);
        return 0;
    }
    or (kind == AST_BREAK) {
        or (ib.loop_end_label >= 0 && ib.loop_end_label < 65535) {
            ls_ir_emit_jump(ib, ib.current_func, ib.loop_end_label);
        };
        return 0;
    }
    or (kind == AST_STOP_OR) {
        or (ib.or_chain_next_label >= 0 && ib.or_chain_next_label < 65535) {
            ls_ir_emit_jump(ib, ib.current_func, ib.or_chain_next_label);
        };
        return 0;
    };
    // 兜底：对齐 C 版 ir_builder.c / 生产侧 control_build_stmt
    // 语句级 @f(...) 直接返回 AST_CALL_CONTRACT（不包 EXPR_STMT），
    // kind=34 落到这里，必须 build_expr 才能生成 PARAM + CALL。
    // （2026-11-13 生产侧已修，自举侧漏同步 → 2026-11-15 补）
    build_expr(ib, ast_id);
    return 0;
}
ls_bit64 fnv1a_64(ls_bit64 s_ptr, ls_bit64 s_len){
    ls_bit64 h = 14695981039346656037;
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        h = h ^ c;
        h = h * 1099511628211;
        i = i + 1;
    };
    return h;
}
// 函数
ls_bit64 build_func(IrBuilder *ib, ls_bit64 ast_id){
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 name_len = get_ast_name_len(p, ast_id);
    ls_bit64 ret_type = get_ast_child3(p, ast_id);
    ls_bit64 body = get_ast_child2(p, ast_id);

    ls_bit64 flags = get_ast_flags(p, ast_id);
    or ((flags & AST_FLAG_FUNC_IS_FORWARD) != 0) { return 0; };
    or ((flags & AST_FLAG_FUNC_IS_EXTERN) != 0) { return 0; };

    ls_bit64 n_params = 0;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, ast_id, i);
        or (get_ast_kind(p, c) == AST_PARAM) { n_params = n_params + 1; };
        i = i + 1;
    };

    ls_bit64 fid = ir_func_create(ib, name_ptr, name_len, n_params);
    ib.current_func = fid;
    ib.current_func_node = ast_id;

    // S9.5 防呆：每个函数独立的「变量名 → 类型名」诊断表
    diag_reset();

    IrFuncSoA *fs = ib.funcs;

    // 函数签名哈希（对齐 C 版 fn->func_sig_hash）
    // 注意：连山不支持裸块 {}（含空函数），要无条件执行请写 or (1) { ... };
    or (1) {
        ls_bit64 *fsh_set[] = fs.func_sig_hash;
        fsh_set[fid] = compute_func_sig_hash(ib, ast_id, name_ptr, name_len);
    };

    // 提取契约（对齐 C 版 IrFunc.contracts：type/cond_text/msg/hash）
    // 每契约 8 个 ls_bit64 槽位：type, cond_ptr, cond_len, msg_ptr, msg_len,
    //                             cond_hash, contract_hash, 保留
    or (1) {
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
        or (contract_emit_enabled() == 0) { cq_cnt = 0; };

        or (cq_cnt > 0) {
            ls_bit64 *cs_arr[] = fs.contracts_start;
            ls_mem *cblk = ls_alloc(2048);   // 32 * 8 * 8
            or (cblk == 0) { return 0; };     // 分配失败：跳过契约块，不崩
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

                    // cond_text 走 ast_to_str_buf
                    ls_bit64 sb = sb_new();
                    ast_to_str_buf(p, cond_ast, sb);
                    ls_bit64 *sbp2[] = sb;
                    ls_bit64 cond_ptr = sbp2[0];
                    ls_bit64 cond_len = sbp2[1];

                    ls_bit64 mptr = cq_mp[rq];
                    ls_bit64 mlen = cq_ml[rq];

                    ls_bit64 cond_hash = 0;
                    or (cond_len > 0) { cond_hash = fnv1a_64(cond_ptr, cond_len); };

                    // contract_hash = fname + type + cond_text + msg 的 FNV-1a
                    ls_bit64 ch = 14695981039346656037;
                    ls_bit64 k = 0;
                    loop (; k < name_len ; ; ;) {
                        ch = ch ^ ls_char_at(name_ptr, k);
                        ch = ch * 1099511628211;
                        k = k + 1;
                    };
                    ch = ch ^ ctype;
                    ch = ch * 1099511628211;
                    k = 0;
                    loop (; k < cond_len ; ; ;) {
                        ch = ch ^ ls_char_at(cond_ptr, k);
                        ch = ch * 1099511628211;
                        k = k + 1;
                    };
                    k = 0;
                    loop (; k < mlen ; ; ;) {
                        ch = ch ^ ls_char_at(mptr, k);
                        ch = ch * 1099511628211;
                        k = k + 1;
                    };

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
            };
            nc_arr[fid] = cq_cnt;
        };
    };

    // 每个函数独立 var_map
    ib.n_vars = 0;
    ib.n_scopes = 0;

    scope_push(ib);

    // 参数插
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c_x14289 = ast_child(p, ast_id, i);
        or (get_ast_kind(p, c_x14289) == AST_PARAM) {
            ls_bit64 pname_ptr = get_ast_name_ptr(p, c_x14289);
            ls_bit64 pname_len = get_ast_name_len(p, c_x14289);
            ls_bit64 ptype = get_ast_child1(p, c_x14289);
            ls_bit64 pv = ls_ir_new_vreg(ib, fid);
            ls_bit64 p_is_ptr = 0;
            ls_bit64 p_struct_sym = 0;
            or (ptype != 0 && get_ast_kind(p, ptype) == AST_TYPE) {
                ls_bit64 pf = get_ast_flags(p, ptype);
                or ((pf & AST_FLAG_TYPE_PTR_DEPTH_MASK) > 0){p_is_ptr = 1;};
                ls_bit64 tn_ptr = get_ast_name_ptr(p, ptype);
                ls_bit64 tn_len = get_ast_name_len(p, ptype);
                ls_bit64 tn_ptr_saved = tn_ptr;
                ls_bit64 tn_len_saved = tn_len;
                or (str_eq(tn_ptr_saved, tn_len_saved, lit_ptr("ls_bit1_bit8_bit23"), 18) == 1 ||
                str_eq(tn_ptr_saved, tn_len_saved, lit_ptr("ls_bit1_bit11_bit52"), 19) == 1 ||
                str_eq(tn_ptr_saved, tn_len_saved, lit_ptr("ls_bit64_bit64"), 14) == 1) {
                    vreg_set_float(ib, fid, pv);
                };
                SymTab *st_p = ib.st;
                or (st_p != 0) {
                    ls_bit64 sj = symtab_lookup_global(st_p, tn_ptr_saved, tn_len_saved);
                    or (sj < st_p.n_syms) {
                        ls_bit64 *sk_p[] = st_p.sym_kind;
                        or (sk_p[sj] == SYM_TYPE) {
                            ls_bit64 *sn_p[] = st_p.sym_node;
                            ls_bit64 snode = sn_p[sj];
                            or (snode != 0 && get_ast_kind(p, snode) == AST_STRUCT_DECL) {
                                p_struct_sym = sj + 1;
                            };
                        };
                    };
                };
            };
            /* 按参数类型算 elem_size */
            ls_bit64 p_elem_size = 8;
            or (p_is_ptr == 1 && ptype != 0) {
                ls_bit64 pt_ptr = get_ast_name_ptr(p, ptype);
                ls_bit64 pt_len = get_ast_name_len(p, ptype);
                or (str_eq(pt_ptr, pt_len, lit_ptr("ls_bit8"), 7) == 1 ||
                    str_eq(pt_ptr, pt_len, lit_ptr("ls_bit8_symbol"), 14) == 1) { p_elem_size = 1; };
                or (str_eq(pt_ptr, pt_len, lit_ptr("ls_bit16"), 8) == 1 ||
                    str_eq(pt_ptr, pt_len, lit_ptr("ls_bit16_symbol"), 15) == 1) { p_elem_size = 2; };
                or (str_eq(pt_ptr, pt_len, lit_ptr("ls_bit32"), 8) == 1 ||
                    str_eq(pt_ptr, pt_len, lit_ptr("ls_bit32_symbol"), 15) == 1) { p_elem_size = 4; };
            };
            var_insert8(ib, pname_ptr, pname_len, pv, p_is_ptr, p_struct_sym, p_elem_size, 0);
            // S9.5 防呆：参数也登记类型（指针不算无符号整数比较场景）
            or (ptype != 0 && get_ast_kind(p, ptype) == AST_TYPE && p_is_ptr == 0) {
                ls_bit64 dtp = get_ast_name_ptr(p, ptype);
                ls_bit64 dtl = get_ast_name_len(p, ptype);
                diag_record(pname_ptr, pname_len, dtp, dtl);
            };
        };
        i = i + 1;
    };

    or (body != 0) { build_block(ib, body); };

    // 兜底：函数体最后一条不是 RET 时补默认 return（对齐 C 版 build_func）
    ls_bit64 bf_fid = ib.current_func;
    IrFuncSoA *bf_fs = ib.funcs;
    ls_bit64 *bf_tl[] = bf_fs.tail;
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
        // void / ls_void 函数不设 rax，只 emit IR_RET(-1)
        ls_bit64 bf_void = 0;
        ls_bit64 bf_rt = get_ast_child3(p, ast_id);
        or (bf_rt != 0 && get_ast_kind(p, bf_rt) == AST_TYPE) {
            ls_bit64 bf_rp = get_ast_name_ptr(p, bf_rt);
            ls_bit64 bf_rl = get_ast_name_len(p, bf_rt);
            or (str_eq(bf_rp, bf_rl, lit_ptr("void"), 4) == 1) { bf_void = 1; };
            or (str_eq(bf_rp, bf_rl, lit_ptr("ls_void"), 7) == 1) { bf_void = 1; };
        };
        or (bf_void == 0) {
            ls_bit64 bf_z = ls_ir_new_vreg(ib, bf_fid);
            ls_ir_emit_mov_imm(ib, bf_fid, bf_z, 0);
        };
        ls_ir_emit_ret(ib, bf_fid, 0 - 1);
    };

    scope_pop(ib);
    ib.current_func = 65535;
    ib.current_func_node = 0;
    return 0;
}






// 模块
ls_bit64 build_module(IrBuilder *ib, ls_bit64 ast_id){

    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 name_len = get_ast_name_len(p, ast_id);

    ls_bit64 mid = ir_module_create(ib, name_ptr, name_len);

    // S5.3: 先扫所有类型声明，插 SymTab（全局 scope）
    symtab_push_scope(ib.st);
    // ★ 记住本模块顶层符号所属的 Parser，symtab_insert5 会把 cur_parser
    //   写进 sym_parser。否则为 0 → build_member_addr 拿不到结构体声明方 Parser。
    SymTab *bst = ib.st;
    bst.cur_parser = p;

    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl = ast_child(p, ast_id, i);
        ls_bit64 dk = get_ast_kind(p, decl);
        or (dk == AST_STRUCT_DECL) {
            SymTab *st_local = ib.st;
            ls_bit64 sc = st_local.cur_depth - 1;

            ls_bit64 dn_ptr = get_ast_name_ptr(p, decl);
            ls_bit64 dn_len = get_ast_name_len(p, decl);
            ls_bit64 si = symtab_insert5(st_local, (ls_bit64)SYM_TYPE, dn_ptr, dn_len, decl);
            symtab_set_type(st_local, si, decl);
            symtab_set_scope(st_local, si, sc);
            symtab_set_const(st_local, si, 0, 0);

            ls_bit64 en = ast_child_count(p, decl);
            ls_bit64 ej = 0;
            loop (; ej < en ; ; ;) {
                ls_bit64 ev = ast_child(p, decl, ej);
                ls_bit64 evn_ptr = get_ast_name_ptr(p, ev);
                ls_bit64 evn_len = get_ast_name_len(p, ev);
                ls_bit64 evv = get_ast_int(p, ev);
                ls_bit64 si2 = symtab_insert5(st_local, (ls_bit64)SYM_CONST, evn_ptr, evn_len, decl);
                symtab_set_type(st_local, si2, 0);
                symtab_set_scope(st_local, si2, sc);
                symtab_set_const(st_local, si2, evv, 1);
                ej = ej + 1;
            };
        };
        or (dk == AST_TYPEDEF_DECL) {
            SymTab *st_local_x14434 = ib.st;
            ls_bit64 sc_x14435 = st_local_x14434.cur_depth - 1;
            ls_bit64 dn_ptr_x14436 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_len_x14437 = get_ast_name_len(p, decl);
            ls_bit64 si_x14438 = symtab_insert5(st_local_x14434, (ls_bit64)SYM_TYPE, dn_ptr_x14436, dn_len_x14437, decl);
            symtab_set_type(st_local_x14434, si_x14438, decl);
            symtab_set_scope(st_local_x14434, si_x14438, sc_x14435);
            symtab_set_const(st_local_x14434, si_x14438, 0, 0);
        };
        or (dk == AST_ENUM_DECL) {
            // 1. 插入枚举类型名（SYM_TYPE）
            SymTab *st_local_x14445 = ib.st;
            ls_bit64 sc_x14446 = st_local_x14445.cur_depth - 1;

            ls_bit64 dn_ptr_x14448 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_len_x14449 = get_ast_name_len(p, decl);
            ls_bit64 si_x14450 = symtab_insert5(st_local_x14445, (ls_bit64)SYM_TYPE, dn_ptr_x14448, dn_len_x14449, decl);
            symtab_set_type(st_local_x14445, si_x14450, decl);
            symtab_set_scope(st_local_x14445, si_x14450, sc_x14446);
            symtab_set_const(st_local_x14445, si_x14450, 0, 0);





            // 2. 插入每个枚举值（SYM_CONST）
            ls_bit64 en_x14460 = ast_child_count(p, decl);
            ls_bit64 ej_x14461 = 0;
            loop (; ej_x14461 < en_x14460 ; ; ;) {
                ls_bit64 ev_x14463 = ast_child(p, decl, ej_x14461);
                ls_bit64 evn_ptr_x14464 = get_ast_name_ptr(p, ev_x14463);
                ls_bit64 evn_len_x14465 = get_ast_name_len(p, ev_x14463);
                ls_bit64 evv_x14466 = get_ast_int(p, ev_x14463);
                ls_bit64 si2_x14467 = symtab_insert5(st_local_x14445, (ls_bit64)SYM_CONST, evn_ptr_x14464, evn_len_x14465, decl);
                symtab_set_type(st_local_x14445, si2_x14467, 0);
                symtab_set_scope(st_local_x14445, si2_x14467, sc_x14446);
                symtab_set_const(st_local_x14445, si2_x14467, evv_x14466, 1);
                ej_x14461 = ej_x14461 + 1;
            };
        };
        or (dk == AST_FUNC_DECL) {
            SymTab *st_local_x14475 = ib.st;
            ls_bit64 sc_x14476 = st_local_x14475.cur_depth - 1;
            ls_bit64 dn_ptr_x14477 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_len_x14478 = get_ast_name_len(p, decl);
            ls_bit64 si_x14479 = symtab_insert5(st_local_x14475, (ls_bit64)SYM_FUNC, dn_ptr_x14477, dn_len_x14478, decl);
            symtab_set_type(st_local_x14475, si_x14479, decl);
            symtab_set_scope(st_local_x14475, si_x14479, sc_x14476);
            symtab_set_const(st_local_x14475, si_x14479, 0, 0);
        };
        // 顶层变量声明（AST_VAR_DECL）：
        //   const + 整数字面量 → SYM_CONST
        //   其它（可变变量 / 数组）→ SYM_VAR，并登记到模块 globals（.data）
        or (dk == AST_VAR_DECL) {
            ls_bit64 dn_ptr_x14488 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_len_x14489 = get_ast_name_len(p, decl);
            ls_bit64 init_id = get_ast_child2(p, decl);
            ls_bit64 is_cst = ast_get_is_const(p, decl);
            // const + 编译期常量表达式 → SYM_CONST（0 - 1 / 1 << 8 也能折叠）
            ls_bit64 cval = 0;
            ls_bit64 cval_ok = 0;
            or (is_cst == 1 && init_id != 0) {
                cval_ok = eval_const_int(p, init_id, &cval);
            };
            or (is_cst == 1 && cval_ok == 1) {
                SymTab *st_local_x14499 = ib.st;
                ls_bit64 sc_x14500 = st_local_x14499.cur_depth - 1;
                ls_bit64 si_x14501 = symtab_insert5(st_local_x14499, (ls_bit64)SYM_CONST, dn_ptr_x14488, dn_len_x14489, decl);
                symtab_set_type(st_local_x14499, si_x14501, decl);
                symtab_set_scope(st_local_x14499, si_x14501, sc_x14500);
                symtab_set_const(st_local_x14499, si_x14501, cval, 1);
            };
            // const 但不是常量表达式 → 也登记为 SYM_CONST（无折叠值），保持不可改语义
            or (is_cst == 1 && cval_ok == 0) {
                SymTab *st_local_x14508 = ib.st;
                ls_bit64 sc_x14509 = st_local_x14508.cur_depth - 1;
                ls_bit64 si_x14510 = symtab_insert5(st_local_x14508, (ls_bit64)SYM_CONST, dn_ptr_x14488, dn_len_x14489, decl);
                symtab_set_type(st_local_x14508, si_x14510, decl);
                symtab_set_scope(st_local_x14508, si_x14510, sc_x14509);
                symtab_set_const(st_local_x14508, si_x14510, 0, 0);
            };
            or (is_cst != 1) {
                SymTab *st_local_x14516 = ib.st;
                ls_bit64 sc_x14517 = st_local_x14516.cur_depth - 1;
                ls_bit64 si_x14518 = symtab_insert5(st_local_x14516, (ls_bit64)SYM_VAR, dn_ptr_x14488, dn_len_x14489, decl);
                symtab_set_type(st_local_x14516, si_x14518, decl);
                symtab_set_scope(st_local_x14516, si_x14518, sc_x14517);
                symtab_set_const(st_local_x14516, si_x14518, 0, 0);

                // 数组维度 + 大小
                ls_bit64 tsize = 8;
                ls_bit64 type_id = get_ast_child1(p, decl);
                or (type_id != 0 && get_ast_kind(p, type_id) == AST_TYPE) {
                    ls_bit64 asz = ast_get_array_size(p, type_id);
                    or (asz > 0) { tsize = asz * 8; };
                };
                // Bug C 修复：记录模块级数组维度数，供 build_ident 判断「裸名 = 首地址」
                ls_bit64 ndn = 0;
                or (type_id != 0 && get_ast_kind(p, type_id) == AST_TYPE) {
                    ndn = ast_get_n_dims(p, type_id);
                };
                or (ndn > 8) { ndn = 8; };
                symtab_set_dims_n(st_local_x14516, si_x14518, ndn);
                ls_ir_module_add_global(ib, mid, dn_ptr_x14488, dn_len_x14489, tsize, 0);
                or (tsize == 8 && init_id != 0 && get_ast_kind(p, init_id) == AST_INT_LIT) {
                    ls_ir_module_set_global_init(ib, mid, get_ast_int(p, init_id));
                };
            };
        };
        i = i + 1;
    };


    // ★ 方案 B：先扫一遍，找出所有「全无表达式协议调用点」的被调函数 → 穿透集合
    //   必须在 build_func 之前，否则被调函数已编译完，来不及改写 return
    trav_reset();
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 sdecl = ast_child(p, ast_id, i);
        or (get_ast_kind(p, sdecl) == AST_FUNC_DECL) {
            scan_trav(p, get_ast_child2(p, sdecl));
        };
        i = i + 1;
    };

    // 再 build_func
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl_x14562 = ast_child(p, ast_id, i);
        or (get_ast_kind(p, decl_x14562) == AST_FUNC_DECL) {
            IrFuncSoA *fs_before = ib.funcs;
            ls_bit64 n_before = fs_before.n_funcs;
            build_func(ib, decl_x14562);
            IrFuncSoA *fs_after = ib.funcs;
            ls_bit64 n_after = fs_after.n_funcs;
            or (n_after > n_before) {
                ls_ir_module_add_func(ib, mid, n_before);
            };
        };
        i = i + 1;
    };

    // ★ 2026-11-10 修（关键）：开头有 symtab_push_scope(ib.st)，这里必须配对 pop。
    //   原来没有 pop → 每构建一个依赖模块就多一层 scope，
    //   主模块的顶层声明落到 scope N 上，而 build_ident 用的是
    //   symtab_lookup_global（**只认 scope 0**）→ 主模块自己的
    //   open const / 模块级变量全部查不到。
    //   典型症状：文件里有 import 且自己声明 const → build_ident 失败。
    symtab_pop_scope(ib.st);

    return mid;
}

// ============================================================
// 模块级变量（.data）登记 —— 照 C 版 IrModule.globals
// ============================================================

// 给模块 mid 追加一个全局变量。每模块最多 128 个。
ls_bit64 ls_ir_module_add_global(IrBuilder *ib, ls_bit64 mid,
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

// 给「刚登记的」全局变量设初值
ls_bit64 ls_ir_module_set_global_init(IrBuilder *ib, ls_bit64 mid, ls_bit64 val){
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

// 输出某模块的 .data 段（照 C 版 ls_codegen_globals）
ls_bit64 ls_codegen_globals_module(Codegen *cg, IrBuilder *ib, ls_bit64 mid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *gcnt[] = ms.g_counts;
    ls_bit64 n = gcnt[mid];
    or (n <= 0) { return 0; };

    ls_bit64 *gnp[] = ms.g_names_ptr;
    ls_bit64 *gnl[] = ms.g_names_len;
    ls_bit64 *gsz[] = ms.g_sizes;
    ls_bit64 *ghi[] = ms.g_has_init;
    ls_bit64 *giv[] = ms.g_init_vals;

    emit_str(cg, lit_ptr("\n    .data\n"));
    ls_bit64 k = 0;
    loop (; k < n ; k = k + 1; ;) {
        ls_bit64 idx = mid * 128 + k;
        emit_str(cg, lit_ptr("    .p2align 3\n_"));
        ls_print_str_fd(cg.out_fd, gnp[idx], gnl[idx]);
        emit_str(cg, lit_ptr(":\n"));
        or (ghi[idx] == 1 && gsz[idx] == 8) {
            emit_str(cg, lit_ptr("    .quad "));
            ls_print_int_fd(cg.out_fd, giv[idx]);
            emit_str(cg, lit_ptr("\n"));
        };
        or (ghi[idx] != 1 || gsz[idx] != 8) {
            emit_str(cg, lit_ptr("    .space "));
            ls_print_int_fd(cg.out_fd, gsz[idx]);
            emit_str(cg, lit_ptr("\n"));
        };
    };
    return n;
}

// ============================================================
// S5.1.3: op 名表（43 项，逐项和 C 版 ir.c 的 op_names[] 对齐）
// 连山字符串 = ptr + len，所以拆 ptr / len 两个函数
// ============================================================

ls_bit64 ls_ir_op_name_ptr(ls_bit64 op){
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

ls_bit64 ls_ir_op_name_len(ls_bit64 op){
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

// 输出 n 个空格（模拟 fprintf("%-12s") 的右填充）
ls_bit64 ls_ir_dump_pad(ls_bit64 n){
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_emit_print_str(lit_ptr(" "));
        i = i + 1;
    };
    return 0;
}

// 输出整数（含负数，dst/src1/src2 可能是 -1）
ls_bit64 ls_ir_dump_int(ls_bit64 x){
    or (x < 0) {
        ls_emit_print_str(lit_ptr("-"));
        ls_print_int(0 - x);
        return 0;
    };
    ls_print_int(x);
    return 0;
}

// 单条指令 dump（照 C 版 ls_ir_inst_dump + 补 default 分支）
ls_bit64 ls_ir_inst_dump(IrBuilder *ib, ls_bit64 inst_idx){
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
    // 自举坑（2026-11-06 踩，2026-11-08 根治）：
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
    ls_emit_print_str(lit_ptr("  "));
    ls_bit64 op_ptr = ls_ir_op_name_ptr(op);
    ls_bit64 op_len = ls_ir_op_name_len(op);
    ls_print_str(op_ptr, op_len);
    or (op_len < 12) {
        ls_ir_dump_pad(12 - op_len);
    };
    or (op_len >= 12) {
        ls_ir_dump_pad(1);
    };

    // ===== 按 op dump =====
    or (op == 0) {    // NOP
        or (1) { ls_emit_print_str(lit_ptr("nop")); };
    }

    or (op == 50) {   // CONTRACT_CHECK（调用点契约守卫）
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(src2);
        ls_emit_print_str(lit_ptr(" if proto "));
        or (lbl_ptr != 0) { ls_print_str(lbl_ptr, lbl_len); };
        ls_emit_print_str(lit_ptr("(cond=v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(")"));
    }

    or (op == 1) {    // MOV
        or (src1 != BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(dst);
            ls_emit_print_str(lit_ptr(" = v"));
            ls_ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(dst);
            ls_emit_print_str(lit_ptr(" = "));
            ls_ir_dump_int(imm);
        };
    }
    or (op == 2) {    // LOAD
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = *v"));
        ls_ir_dump_int(src1);
    }
    or (op == 3) {    // STORE
        ls_emit_print_str(lit_ptr("*v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
    }
    or (op == 4) {    // ADDR
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = &v"));
        ls_ir_dump_int(src1);
    }
    or (op == 5) {    // ADD
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        or (src2 != BUILD_ERR) {
            ls_emit_print_str(lit_ptr(" = v"));
            ls_ir_dump_int(src1);
            ls_emit_print_str(lit_ptr(", v"));
            ls_ir_dump_int(src2);
        };
        or (src2 == BUILD_ERR) {
            ls_emit_print_str(lit_ptr(" = v"));
            ls_ir_dump_int(src1);
            ls_emit_print_str(lit_ptr(" + "));
            ls_ir_dump_int(imm);
        };
    }
    or (op == 6) {    // SUB
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 7) {    // MUL
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 8) {    // DIV
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 9) {    // MOD
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 10) {   // NEG
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = -v"));
        ls_ir_dump_int(src1);
    }
    // ===== 浮点（C 版走 default，S5.1.3 补）=====
    or (op == 11) {   // MOV_F
        or (src1 != BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(dst);
            ls_emit_print_str(lit_ptr(" = v"));
            ls_ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(dst);
            ls_emit_print_str(lit_ptr(" = "));
            ls_print_str(lbl_ptr, lbl_len);
        };
    }
    or (op == 12) {   // ADD_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 13) {   // SUB_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 14) {   // MUL_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 15) {   // DIV_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 16) {   // F2I
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = (int)v"));
        ls_ir_dump_int(src1);
    }
    or (op == 17) {   // CMP_EQ_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 18) {   // CMP_NE_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 19) {   // CMP_LT_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 20) {   // CMP_GT_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 21) {   // CMP_LE_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 22) {   // CMP_GE_F
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    // ===== 位运算（C 版走 default，S5.1.3 补）=====
    or (op == 23) {   // AND
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 24) {   // OR
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 25) {   // XOR
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 26) {   // NOT
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = ~v"));
        ls_ir_dump_int(src1);
    }
    or (op == 27) {   // SHL
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 28) {   // SHR
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    // ===== 比较 =====
    or (op == 29) {   // CMP_EQ
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 30) {   // CMP_NE
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 31) {   // CMP_LT
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 32) {   // CMP_GT
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 33) {   // CMP_LE
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    or (op == 34) {   // CMP_GE
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", v"));
        ls_ir_dump_int(src2);
    }
    // ===== 控制流 =====
    or (op == 35) {   // LABEL
        ls_emit_print_str(lit_ptr(".L"));
        ls_ir_dump_int(imm);
        ls_emit_print_str(lit_ptr(":"));
    }
    or (op == 36) {   // JUMP
        ls_emit_print_str(lit_ptr(".L"));
        ls_ir_dump_int(imm);
    }
    or (op == 37) {   // JUMP_IF
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", .L"));
        ls_ir_dump_int(imm);
    }
    or (op == 38) {   // JUMP_IF_NOT
        ls_emit_print_str(lit_ptr("!v"));
        ls_ir_dump_int(src1);
        ls_emit_print_str(lit_ptr(", .L"));
        ls_ir_dump_int(imm);
    }
    // ===== 函数 =====
    or (op == 39) {   // PARAM
        ls_emit_print_str(lit_ptr("param["));
        ls_ir_dump_int(imm);
        ls_emit_print_str(lit_ptr("] = v"));
        ls_ir_dump_int(src1);
    }
    or (op == 40) {   // CALL
        or (dst != BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(dst);
            ls_emit_print_str(lit_ptr(" = call "));
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str(lit_ptr("?"));
            };
        };
        or (dst == BUILD_ERR) {
            ls_emit_print_str(lit_ptr("call "));
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str(lit_ptr("?"));
            };
        };
    }
    or (op == 41) {   // RET
        or (src1 != BUILD_ERR) {
            ls_emit_print_str(lit_ptr("v"));
            ls_ir_dump_int(src1);
        };
        or (src1 == BUILD_ERR) {
            ls_emit_print_str(lit_ptr("void"));
        };
    }
    // ===== STR（C 版走 default，S5.1.3 补）=====
    or (op == 42) {   // STR
        ls_emit_print_str(lit_ptr("v"));
        ls_ir_dump_int(dst);
        ls_emit_print_str(lit_ptr(" = \""));
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str(lbl_ptr, lbl_len);
        };
        ls_emit_print_str(lit_ptr("\""));
    }
    // 兜底（不该走到，43 个 op 全覆盖了）
    or (1) {
        ls_emit_print_str(lit_ptr("? (op="));
        ls_ir_dump_int(op);
        ls_emit_print_str(lit_ptr(")"));
    };

    ls_print_ln();
    return 0;
}

// 单函数 dump（照 C 版 ls_ir_func_dump）
ls_bit64 ls_ir_func_dump(IrBuilder *ib, ls_bit64 fid){
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnp[]  = fs.name_ptr;
    ls_bit64 *fnl[]  = fs.name_len;
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 *fnh[]  = fs.head;

    // "func NAME (n_params=N, n_vregs=V, n_labels=L)\n"
    ls_emit_print_str(lit_ptr("func "));
    ls_print_str(fnp[fid], fnl[fid]);
    ls_emit_print_str(lit_ptr(" (n_params="));
    ls_ir_dump_int(fnp2[fid]);
    ls_emit_print_str(lit_ptr(", n_vregs="));
    ls_ir_dump_int(fnv[fid]);
    ls_emit_print_str(lit_ptr(", n_labels="));
    ls_ir_dump_int(fnlb[fid]);
    ls_emit_print_str(lit_ptr(")"));
    ls_print_ln();

    // 遍历 inst 链表
    IrInstSoA *is = ib.insts;
    ls_bit64 *next_arr[] = is.next;

    ls_bit64 cur = fnh[fid];
    loop (; cur != 0 ; ; ;) {
        ls_ir_inst_dump(ib, cur);
        cur = next_arr[cur];
    };

    ls_print_ln();
    return 0;
}


// 整模块 dump（照 C 版 ls_ir_module_dump）
ls_bit64 ls_ir_module_dump(IrBuilder *ib, ls_bit64 mid){
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mnp[] = ms.name_ptr;
    ls_bit64 *mnl[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // "module NAME (n_funcs=N)\n\n"
    ls_emit_print_str(lit_ptr("module "));
    ls_print_str(mnp[mid], mnl[mid]);
    ls_emit_print_str(lit_ptr(" (n_funcs="));
    ls_ir_dump_int(mfc[mid]);
    ls_emit_print_str(lit_ptr(")"));
    ls_print_ln();
    ls_print_ln();

    // 遍历 func（funcs_start 到 funcs_start+count）
    ls_bit64 start = mfs[mid];
    ls_bit64 cnt   = mfc[mid];
    ls_bit64 i = 0;
    loop (; i < cnt ; ; ;) {
        ls_ir_func_dump(ib, start + i);
        i = i + 1;
    };
    return 0;
}



// ============================================================
// S5.1.4: 手工构造 43 条 inst（覆盖 IrOp 全部 op）
// 只在 --manual-ir 时调用
// ============================================================
ls_bit64 manual_ir_test(){
    IrBuilder *ib = ir_builder_new(256);
    ls_bit64 mid = ir_module_create(ib, lit_ptr("test"), 4);
    ls_bit64 fid = ir_func_create(ib, lit_ptr("main"), 4, 0);
    ls_ir_module_add_func(ib, mid, fid);

    ls_bit64 v0 = ls_ir_new_vreg(ib, fid);
    ls_bit64 v1 = ls_ir_new_vreg(ib, fid);
    ls_bit64 v2 = ls_ir_new_vreg(ib, fid);
    ls_bit64 l0 = ls_ir_new_label(ib, fid);
    ls_bit64 l1 = ls_ir_new_label(ib, fid);

    // ===== 43 个 op 全覆盖（按 IrOp 数值 0..42）=====
    // 0  NOP
    ls_ir_emit_simple(ib, fid, (ls_bit64)IR_NOP);
    // 1  MOV (imm)
    ls_ir_emit_mov_imm(ib, fid, v0, 42);
    // 1  MOV (reg)
    ls_ir_emit_mov(ib, fid, v1, v0);
    // 2  LOAD
    ls_ir_emit_load(ib, fid, v2, v0);
    // 3  STORE
    ls_ir_emit_store(ib, fid, v0, v1);
    // 4  ADDR
    ls_ir_emit_addr(ib, fid, v2, v0);
    // 5  ADD (reg, reg)
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_ADD, v2, v0, v1);
    // 5  ADD (imm)
    ls_ir_emit_add_imm(ib, fid, v2, v0, 8);
    // 6  SUB
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_SUB, v2, v0, v1);
    // 7  MUL
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_MUL, v2, v0, v1);
    // 8  DIV
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_DIV, v2, v0, v1);
    // 9  MOD
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_MOD, v2, v0, v1);
    // 10 NEG
    ls_ir_emit_unary(ib, fid, (ls_bit64)IR_NEG, v2, v0);
    // 11 MOV_F (reg)
    ls_ir_emit_float_mov(ib, fid, v2, v0);
    // 11 MOV_F (const)
    ls_ir_emit_float_const(ib, fid, v2, lit_ptr("3.14"), 4);
    // 12 ADD_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_ADD_F, v2, v0, v1);
    // 13 SUB_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_SUB_F, v2, v0, v1);
    // 14 MUL_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_MUL_F, v2, v0, v1);
    // 15 DIV_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_DIV_F, v2, v0, v1);
    // 16 F2I
    ls_ir_emit_float_to_int(ib, fid, v2, v0);
    // 17 CMP_EQ_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_EQ_F, v2, v0, v1);
    // 18 CMP_NE_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_NE_F, v2, v0, v1);
    // 19 CMP_LT_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_LT_F, v2, v0, v1);
    // 20 CMP_GT_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_GT_F, v2, v0, v1);
    // 21 CMP_LE_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_LE_F, v2, v0, v1);
    // 22 CMP_GE_F
    ls_ir_emit_float_binary(ib, fid, (ls_bit64)IR_CMP_GE_F, v2, v0, v1);
    // 23 AND
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_AND, v2, v0, v1);
    // 24 OR
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_OR, v2, v0, v1);
    // 25 XOR
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_XOR, v2, v0, v1);
    // 26 NOT
    ls_ir_emit_unary(ib, fid, (ls_bit64)IR_NOT, v2, v0);
    // 27 SHL
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_SHL, v2, v0, v1);
    // 28 SHR
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_SHR, v2, v0, v1);
    // 29 CMP_EQ
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_EQ, v2, v0, v1);
    // 30 CMP_NE
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_NE, v2, v0, v1);
    // 31 CMP_LT
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_LT, v2, v0, v1);
    // 32 CMP_GT
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_GT, v2, v0, v1);
    // 33 CMP_LE
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_LE, v2, v0, v1);
    // 34 CMP_GE
    ls_ir_emit_binary(ib, fid, (ls_bit64)IR_CMP_GE, v2, v0, v1);
    // 35 LABEL
    ls_ir_emit_label(ib, fid, l0);
    // 36 JUMP
    ls_ir_emit_jump(ib, fid, l1);
    // 37 JUMP_IF
    ls_ir_emit_jump_if(ib, fid, v0, l0);
    // 38 JUMP_IF_NOT
    ls_ir_emit_jump_if_not(ib, fid, v0, l1);
    // 39 PARAM
    ls_ir_emit_param(ib, fid, 0, v0);
    // 40 CALL
    ls_ir_emit_call(ib, fid, v2, lit_ptr("foo"), 3);
    // 41 RET (reg)
    ls_ir_emit_ret(ib, fid, v0);
    // 41 RET (void)
    ls_ir_emit_ret(ib, fid, 0 - 1);
    // 42 STR
    ls_ir_emit_str(ib, fid, v2, lit_ptr("hello"), 5);

    // label l1 也 emit 一下（避免 l1 悬空）
    ls_ir_emit_label(ib, fid, l1);

    ls_ir_module_dump(ib, mid);
    return 0;
}



// ============================================================
// S7.2: 辅助函数
// ============================================================

// --emit-asm 分支（从原 main 里提取）
ls_bit64 main_emit_asm(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64 mpath_len = ml[li];

        ls_bit64 fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str(lit_ptr("error: cannot open file\n"));
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str(lit_ptr("error: build IR failed\n"));
            return 1;
        };

        li = li + 1;
    };

    Codegen *cg = ls_codegen_create(0, 1);
    ls_codegen_all(cg, big_ib);
    return 0;
}

// --dump-ir 分支（从原 main 里提取）
ls_bit64 main_dump_ir(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64 mpath_len = ml[li];

        ls_bit64 fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str(lit_ptr("error: cannot open file\n"));
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        IrBuilder *ib = ir_builder_new(256);
        ib.p = p;
        SymTab *st = symtab_new();
        ib.st = st;
        ls_bit64 mid = build_module(ib, ast_id);

        or (ib.status != 0) {
            ls_emit_print_str(lit_ptr("error: build IR failed\n"));
            return 1;
        };

        ls_ir_module_dump(ib, mid);
        li = li + 1;
    };
    return 0;
}

// 通用编译（-S / -c / -o）
//
// ⚠️ 连山函数参数上限 11 个，超了静默丢参（envp 被吃掉 → 第二层自举 rc=1）。
// 所以 -S 的输出目标直接复用 output 参数，不额外加参数、也不用全局变量。
// 与 C 版 src/main.c:164 一致：opts->asm_path = emit_asm_only ? output : "a.s"
// v2.0：打印 hint（字面量里已含真换行，直接写 stderr）
ls_bit64 print_err_hint(ls_bit64 p, ls_bit64 n){
    ls_print_str_fd(2, p, n);
    return 0;
}
ls_bit64 main_compile(ls_bit64 input, ls_bit64 input_len,
                      ls_bit64 output,
                      ls_bit64 emit_asm_only, ls_bit64 emit_obj_only,
                      ls_bit64 dump_ast, ls_bit64 dump_tokens, ls_bit64 dump_sema,
                      ls_bit64 verbose, ls_bit64 envp){
    // v2.0 契约开关：main_compile 已 10 参，逼近 11 参上限（超了静默丢参）
    //   → 开关走模块级全局 g_contract_check / g_contract_emit，由 main 解析参数时写好
    ls_bit64 fd = ls_open(input, 0, 0);
    or (fd < 0) {
        ls_emit_print_str(lit_ptr("error: cannot open file: "));
        ls_emit_print_str(input);
        ls_emit_print_str(lit_ptr("\n"));
        return 1;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    Parser *p = parser_new(buf, n, 256);
    tokenize(p);
    or (p.status != 0) {
        ls_emit_print_str(lit_ptr("error: "));
        ls_emit_print_str(p.err_msg_ptr);
        ls_emit_print_str(lit_ptr(" at "));
        ls_print_int(p.err_line);
        ls_emit_print_str(lit_ptr(":"));
        ls_print_int(p.err_col);
        ls_emit_print_str(lit_ptr("\n"));
        return 1;
    };
    // S9.2 阶段计时探针（测完保留注释，下次可直接复用）
    // or (emit_asm_only == 2) { return 0; };
    ls_bit64 ast_id = parse_module(p);
    or (p.status != 0) {
        ls_emit_print_str(lit_ptr("error: "));
        ls_emit_print_str(p.err_msg_ptr);
        ls_emit_print_str(lit_ptr(" at line "));
        ls_print_int(p.err_line);
        ls_emit_print_str(lit_ptr(":"));
        ls_print_int(p.err_col);
        ls_emit_print_str(lit_ptr("\n"));
        or (p.err_hint_ptr != 0) {
            print_err_hint(p.err_hint_ptr, p.err_hint_len);
            ls_emit_print_str(lit_ptr("\n"));
        };
        return 1;
    };
    // or (emit_asm_only == 3) { return 0; };

    // ===== v2.0 方案 A：语义检查（从 sema.ls 移植）=====
    //   走独立 SymTab（sema 侧不共享 IR 的符号表，避免互相污染）
    or (dump_tokens == 1) { dump_tokens_all(p); };
    or (dump_ast == 1) {
        ls_emit_print_str(lit_ptr("=== AST ===\n"));
        dump_ast(p, ast_id, 0);
    };

    IrBuilder *ib = ir_builder_new(256);
    SymTab *st = symtab_new();
    ib.st = st;

    // 先构建依赖模块（import 的库），让它们的符号进入 SymTab，
    // 再构建主模块——否则主模块引用跨模块类型/函数时查不到符号。
    Loader *ld = loader_new();
    collect_modules(ld, input, input_len);
    ls_bit64 dm = 0;
    loop (; dm < ld.n_mods ; ; ;) {
        ls_bit64 *dp[] = ld.mod_paths;
        ls_bit64 *dl[] = ld.mod_path_lens;
        ls_bit64 dpath = dp[dm];
        ls_bit64 dpath_len = dl[dm];
        or (dpath_len != input_len || str_eq(dpath, dpath_len, input, input_len) == 0) {
            ls_bit64 dfd = ls_open(dpath, 0, 0);
            or (dfd >= 0) {
                ls_mem *dbm = ls_alloc(1048576);
                ls_bit64 dbuf = dbm;
                ls_bit64 dn = ls_read(dfd, dbuf, 1048576);
                ls_close(dfd);
                Parser *dp2 = parser_new(dbuf, dn, 256);
                tokenize(dp2);
                or (dp2.status == 0) {
                    ls_bit64 dast = parse_module(dp2);
                    or (dp2.status == 0) {
                        ib.p = dp2;
                        build_module(ib, dast);
                    };
                };
            };
        };
        dm = dm + 1;
    };

    // ★ 2026-11-10 修（关键）：上面循环里每个依赖模块都改过 ib.p = dp2，
    //   循环结束后 **必须恢复成主模块的 p**。
    //   否则下面 build_module(ib, ast_id) 会拿「最后一个依赖模块的 Parser」
    //   去解释主模块的 ast_id → AST id 空间错位 →
    //   主模块自己的 open const / 变量全部查不到（LS_MEM_PAGE_SIZE 就是这个）。
    ib.p = p;

    // ===== v2.0 方案 A：语义检查 =====
    //   两遍走：① 所有模块（依赖在前）只收顶层声明 → 同一张 scope 0
    //           ② 只查函数体（此时跨模块符号都可见）
    //   独立 SymTab，不与 IR 的 st 共享，避免互相污染。
    SymTab *sst = symtab_new();
    Sema *sema = sema_new(sst);
    // v2.0：应用命令行契约开关（全局变量，见 main_compile 头部说明）
    sema_set_contract_flags(sema, g_contract_check, g_contract_emit);
    symtab_push_scope(sst);                    // scope 0 = 全局，跨模块共用

    ls_bit64 smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp[] = ld.mod_paths;
        ls_bit64 *sdl[] = ld.mod_path_lens;
        ls_bit64 spath = sdp[smi];
        ls_bit64 slen = sdl[smi];
        or (slen != input_len || str_eq(spath, slen, input, input_len) == 0) {
            ls_bit64 sfd = ls_open(spath, 0, 0);
            or (sfd >= 0) {
                ls_mem *sbm = ls_alloc(1048576);
                ls_bit64 sbuf = sbm;
                ls_bit64 sn2 = ls_read(sfd, sbuf, 1048576);
                ls_close(sfd);
                Parser *sp = parser_new(sbuf, sn2, 256);
                tokenize(sp);
                or (sp.status == 0) {
                    ls_bit64 sast = parse_module(sp);
                    or (sp.status == 0) { check_module_decls(sema, sp, sast); };
                };
            };
        };
        smi = smi + 1;
    };
    check_module_decls(sema, p, ast_id);

    // 第二遍：所有函数体
    smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp2[] = ld.mod_paths;
        ls_bit64 *sdl2[] = ld.mod_path_lens;
        ls_bit64 spath2 = sdp2[smi];
        ls_bit64 slen2 = sdl2[smi];
        or (slen2 != input_len || str_eq(spath2, slen2, input, input_len) == 0) {
            ls_bit64 sfd2 = ls_open(spath2, 0, 0);
            or (sfd2 >= 0) {
                ls_mem *sbm2 = ls_alloc(1048576);
                ls_bit64 sbuf2 = sbm2;
                ls_bit64 sn3 = ls_read(sfd2, sbuf2, 1048576);
                ls_close(sfd2);
                Parser *sp2 = parser_new(sbuf2, sn3, 256);
                tokenize(sp2);
                or (sp2.status == 0) {
                    ls_bit64 sast2 = parse_module(sp2);
                    or (sp2.status == 0) { check_module_bodies(sema, sp2, sast2); };
                };
            };
        };
        smi = smi + 1;
    };
    check_module_bodies(sema, p, ast_id);

    or (sema.n_errors > 0) {
        ls_bit64 ei = 0;
        ls_bit64 *el[] = sema.err_line;
        ls_bit64 *ec[] = sema.err_col;
        ls_bit64 *emp[] = sema.err_msg_ptr;
        ls_bit64 *ehp[] = sema.err_hint_ptr;
        ls_bit64 *ehl[] = sema.err_hint_len;
        loop (; ei < sema.n_errors ; ; ;) {
            ls_emit_print_str(lit_ptr("error: "));
            ls_print_int(el[ei]);
            ls_emit_print_str(lit_ptr(":"));
            ls_print_int(ec[ei]);
            ls_emit_print_str(lit_ptr(": "));
            ls_print_str(emp[ei], ls_strlen(emp[ei]));
            ls_emit_print_str(lit_ptr("\n"));
            or (ehp[ei] != 0) {
                ls_print_str(ehp[ei], ehl[ei]);
                ls_emit_print_str(lit_ptr("\n"));
            };
            ei = ei + 1;
        };
        return 1;
    };

    // 主模块
    ib.p = p;
    ls_bit64 mid = build_module(ib, ast_id);
    // or (emit_asm_only == 4) { return 0; };

    or ((ib.status & 0xFFFF) != 0) {          // ← 改成位掩码检查
        ls_emit_print_str(lit_ptr("error: build IR failed, status="));
        ls_print_uint(ib.status);
        ls_emit_print_str(lit_ptr("\n"));
        // 打印具体失败位
        or ((ib.status & IB_ERR_BUILD_IDENT) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_IDENT\n"));
        };
        or ((ib.status & IB_ERR_BUILD_BINARY) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_BINARY\n"));
        };
        or ((ib.status & IB_ERR_BUILD_CALL) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_CALL\n"));
        };
        or ((ib.status & IB_ERR_BUILD_MEMBER) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_MEMBER\n"));
        };
        or ((ib.status & IB_ERR_BUILD_SUBSCRIPT) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_SUBSCRIPT\n"));
        };
        or ((ib.status & IB_ERR_BUILD_ASSIGN) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_ASSIGN\n"));
        };
        or ((ib.status & IB_ERR_BUILD_ADDR) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_ADDR\n"));
        };
        or ((ib.status & IB_ERR_BUILD_UNARY) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_UNARY\n"));
        };
        or ((ib.status & IB_ERR_BUILD_STMT) != 0) {
            ls_emit_print_str(lit_ptr("  - IB_ERR_BUILD_STMT\n"));
        };
        return 1;
    };

    or (ib.status != 0) {
        ls_emit_print_str(lit_ptr("error: build IR failed\n"));
        return 1;
    };

        // -S：只出 .s，写到 output（与 C 版 opts->asm_path = output 一致）
    or (emit_asm_only == 1) {
        ls_bit64 sfd_x15727 = ls_open(output, 0x601, 420);
        or (sfd_x15727 < 0) {
            ls_emit_print_str(lit_ptr("error: cannot create .s\n"));
            return 1;
        };
        Codegen *cg = ls_codegen_create(sfd_x15727, 1);
        ls_codegen_all(cg, ib);
        ls_close(sfd_x15727);
        return 0;
    };

    // -c / -o：代码生成直接写入 .s 文件（不经 stdout 重定向，避免 fd 操作时序问题）
    ls_bit64 tmp_asm = "/tmp/lsc_tmp.s";
    ls_bit64 tmp_obj = "/tmp/lsc_tmp.o";

    ls_bit64 asm_fd = ls_open(tmp_asm, 0x601, 420);
    or (asm_fd < 0) {
        ls_emit_print_str(lit_ptr("error: cannot create .s\n"));
        return 1;
    };

    // 不用 dup2：codegen 直接用 out_fd 写文件
    // （_start 无 crt 时 dup2 重定向在 macOS 上有未解的平台怪癖）
    Codegen *cg_x15750 = ls_codegen_create(asm_fd, 1);
    ls_codegen_all(cg_x15750, ib);
    ls_close(asm_fd);

    or (emit_obj_only == 1) {
        return run_clang_assemble(tmp_asm, output, envp);
    };

    ls_bit64 rc1 = run_clang_assemble(tmp_asm, tmp_obj, envp);
    or (rc1 != 0) { return 1; };
    return run_clang_link(tmp_obj, output, envp);
}

// ============================================================
// S7.3: 编译流程（写 .s → clang -c → ld）
// ============================================================

// 汇编：clang -c asm_path -o obj_path
ls_bit64 run_clang_assemble(ls_bit64 asm_path, ls_bit64 obj_path, ls_bit64 envp){
    // clang -c -o obj asm
    ls_bit64 argv_buf = ls_alloc(6 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0] = "/usr/bin/clang";
    argv_arr[1] = "-c";
    argv_arr[2] = "-o";
    argv_arr[3] = obj_path;
    argv_arr[4] = asm_path;
    argv_arr[5] = 0;

    ls_bit64 envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_execve(lit_ptr("/usr/bin/clang"), argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc(8);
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

ls_bit64 run_clang_link(ls_bit64 obj_path, ls_bit64 out_path, ls_bit64 envp){
    // clang -o out -nostartfiles -Wl,-e,start -Wl,-arch,x86_64
    //   -Wl,-platform_version,macos,13.0,13.0
    //   runtime/start.o ... runtime/process.o runtime/platform.o obj_path
    ls_bit64 argv_buf = ls_alloc(30 * 8);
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
    ls_bit64 envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_execve(lit_ptr("/usr/bin/clang"), argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc(8);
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



// ============================================================
// main
// ============================================================
ls_bit64 main(ls_bit64 argc, ls_bit64 argv, ls_bit64 envp){
    ls_arena_init(134217728);
    ls_arena_reset_t();   /* v2.0：入口清 TRANSIENT 层（ls_arena_init 之后） */


    // 无参数 → usage
    or (argc < 2) {
        ls_emit_print_str(lit_ptr("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n"));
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
    ls_bit64 do_dump_ast = 0;
    ls_bit64 dump_tokens = 0;
    ls_bit64 do_dump_sema = 0;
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
        or (arg_len == 2 && str_eq(arg, 2, lit_ptr("-o"), 2) == 1) {
            i = i + 1;
            or (i < argc) { output = ls_argv_at(argv, i);            
            };
        };
        or (arg_len == 2 && str_eq(arg, 2, lit_ptr("-S"), 2) == 1) { emit_asm_only = 1; };
        or (arg_len == 3 && str_eq(arg, 3, lit_ptr("-S2"), 3) == 1) { emit_asm_only = 2; };
        or (arg_len == 3 && str_eq(arg, 3, lit_ptr("-S3"), 3) == 1) { emit_asm_only = 3; };
        or (arg_len == 3 && str_eq(arg, 3, lit_ptr("-S4"), 3) == 1) { emit_asm_only = 4; };
        or (arg_len == 2 && str_eq(arg, 2, lit_ptr("-c"), 2) == 1) { emit_obj_only = 1; };
        or (arg_len == 2 && str_eq(arg, 2, lit_ptr("-v"), 2) == 1) { verbose = 1; };
        or (arg_len == 2 && str_eq(arg, 2, lit_ptr("-h"), 2) == 1) { help = 1; };
        or (arg_len == 6 && str_eq(arg, 6, lit_ptr("--help"), 6) == 1) { help = 1; };
        or (arg_len == 10 && str_eq(arg, 10, lit_ptr("--dump-ast"), 10) == 1) { do_dump_ast = 1; };
        or (arg_len == 11 && str_eq(arg, 11, lit_ptr("--dump-sema"), 11) == 1) { do_dump_sema = 1; };
        // v2.0 契约开关（2026-11-11）
        or (arg_len == 10 && str_eq(arg, 10, lit_ptr("--contract"), 10) == 1) {
            check_contract = 1;
            emit_contract = 1;
        };
        or (arg_len == 13 && str_eq(arg, 13, lit_ptr("--no-contract"), 13) == 1) { check_contract = 0; };
        or (arg_len == 14 && str_eq(arg, 14, lit_ptr("--contract-bin"), 14) == 1) { emit_contract = 1; };
        or (arg_len == 17 && str_eq(arg, 17, lit_ptr("--no-contract-bin"), 17) == 1) { emit_contract = 0; };
        or (arg_len == 16 && str_eq(arg, 16, lit_ptr("--protocol-print"), 16) == 1) { ir_set_protocol_print(1); };
        or (arg_len == 19 && str_eq(arg, 19, lit_ptr("--no-protocol-print"), 19) == 1) { ir_set_protocol_print(0); };
        or (arg_len == 17 && str_eq(arg, 17, lit_ptr("--strict-contract"), 17) == 1) { strict_contract = 1; };
        or (arg_len == 13 && str_eq(arg, 13, lit_ptr("--dump-tokens"), 13) == 1) { dump_tokens = 1; };

        // --emit-asm / --dump-ir 需要参数
        or (arg_len == 10 && str_eq(arg, 10, lit_ptr("--emit-asm"), 10) == 1) {
            emit_asm_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };
        or (arg_len == 9 && str_eq(arg, 9, lit_ptr("--dump-ir"), 9) == 1) {
            dump_ir_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };

        // 其他 → 输入文件
        or (input == 0 && arg_len > 0 && ls_char_at(arg, 0) != 45) {
            input = arg;
            input_len = arg_len;
        };
        i = i + 1;
    };

    // v2.0：把解析出的契约开关写进模块级全局（main_compile 读它）
    g_contract_check = check_contract;
    or (check_contract != 0 && emit_contract != 0) { g_contract_emit = 1; };
    or (check_contract == 0 || emit_contract == 0) { g_contract_emit = 0; };
    or (strict_contract != 0) { g_contract_strict = 1; };
    g_contract_check = check_contract;

    or (help == 1) {
        ls_emit_print_str(lit_ptr("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n"));
        ls_emit_print_str(lit_ptr("       [--contract|--no-contract] [--contract-bin|--no-contract-bin]\n"));
        ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
        return 0;
    };

    or (emit_asm_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str(lit_ptr("error: no input file\n"));
            ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
            return 1;
        };
        return main_emit_asm(fpath_opt, ls_strlen(fpath_opt));
    };
    or (dump_ir_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str(lit_ptr("error: no input file\n"));
            ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
            return 1;
        };
        return main_dump_ir(fpath_opt, ls_strlen(fpath_opt));
    };

    or (input == 0) {
        ls_emit_print_str(lit_ptr("error: no input file\n"));
        ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
        return 1;
    };

    // -S 时 output 就是 .s 路径（默认 "a.out"，与 C 版一致）
    ls_bit64 rc = main_compile(input, input_len, output, emit_asm_only, emit_obj_only,
                        do_dump_ast, dump_tokens, do_dump_sema, verbose, envp);
    ls_arena_reset_t();   /* v2.0：出口清 TRANSIENT 层 */
    return rc;
}