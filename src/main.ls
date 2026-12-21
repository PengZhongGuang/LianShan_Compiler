module main_ls;

// ============================================================
// ===== 合并区块：源文件 ast_def.ls =====
// ============================================================
// ============================================================
// ast_def.ls —— AST / 语义 领域枚举的唯一定义中心
//   AstKind / AstOp / AstFlags / SymbolKind 全 open 导出，
//   供 parser、sema 等模块 import 引用。
//   TokenKind 属词法概念，保留在 lexer 模块。
// ============================================================


// ============================================================
// AstFlags（AST 节点标志位；取 sema 11 项全集，parser 9 项为子集）
// ============================================================
open bitSort ls_bit64 AstFlags {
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

    /* AST_CALL_CONTRACT（v3.0） */
    AST_FLAG_CONTRACT_RUNTIME       = 1024,     /* bit 10：谓词折叠不了，需运行期守卫 */
    AST_FLAG_CONTRACT_HAS_EXPR      = 2048      /* bit 11：协议传参中有表达式（全无 → 打印+穿透） */
}


// ============================================================
// SymbolKind（与 C 版 src/sema/symbol.h 逐项对齐）
// ============================================================
open bitSort ls_bit64 SymbolKind {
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
open bitSort ls_bit64 AstKind {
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
    AST_ENSURE_COND     = 40,   /* ★ 2026-12-02：伪节点，child1=cond，挂 ENSURE: 条件（child4/func） */
    AST_KIND_COUNT      = 41    /* 哨兵：AstKind 总数 */
}


// ============================================================
// AstOp（与 C 版 src/parser/ast.h 逐项对齐）
// ============================================================
open bitSort ls_bit64 AstOp {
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
    AST_OP_REQUIRE      = 99    /* 形参 REQUIRE 契约 */
}


// ============================================================
// ===== 合并区块：源文件 util_pure.ls =====
// ============================================================
// src/main_ls/util_pure.ls
//
// A-6 多文件自举 · 第一刀：纯工具块抽出
//
// 【模块边界】
//   只含三个零内部依赖的纯工具函数（只依赖 ls_char_at extern），
//   不碰 Parser / SymTab / AST 任何结构体。
//
// 【已知约定（必读）】
//   被 import 模块的 extern 是「模块私有」的，不继承主文件 extern。
//   所以本模块必须自带它用到的 extern 声明（ls_char_at）。
//
// 【L3 基线边界】
//   str_eq   : ("abc","abc")=1、("abc","abd")=0、长度不等=0
//   str_prefix: 前缀命中=1、len<lit_len 返回0、等长返回1
//   (match_kw 边界：只比前 n 字节，命中/不命中；长度边界由 n 控制)


extern ls_bit64 ls_char_at:(ls_bit64)s,i:(ls_bit64)i;

// 从 src 的偏移 s 起，与 kw 前缀比较 n 个字节；全等返回 1，否则 0
// （只比前 n 字节，长度边界由调用方控制的 n 决定）
open ls_bit64 match_kw:(ls_bit64)src, s:(ls_bit64)s, kw:(ls_bit64)kw, n:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 a = ls_char_at(src, s + i);
        ls_bit64 b = ls_char_at(kw, i);
        or (a != b) { return 0; };
        i = i + 1;
    };
    return 1;
}

// 字符串相等：长度必须相等且逐字节相等
open ls_bit64 str_eq:(ls_bit64)sp, len:(ls_bit64)len, lit:(ls_bit64)lit, lit_len:(ls_bit64)lit_len{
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

// 前缀判断：sp 的前 lit_len 字节是否等于 lit；len<lit_len 返回 0
open ls_bit64 str_prefix:(ls_bit64)sp, len:(ls_bit64)len, lit:(ls_bit64)lit, lit_len:(ls_bit64)lit_len{
    or (len < lit_len) { return 0; };
    ls_bit64 i = 0;
    loop (; i < lit_len ; ; ;) {
        or (ls_char_at(sp, i) != ls_char_at(lit, i)) { return 0; };
        i = i + 1;
    };
    return 1;
}


// ============================================================
// ===== 合并区块：源文件 util_alloc_t.ls =====
// ============================================================
// src/main_ls/util_alloc_t.ls
//
// A-6 第二刀-①：TRANSIENT 层分配工具抽出
//
// 【模块边界】
//   grow_arr_s —— 只在 TRANSIENT 层（ls_alloc）用的数组扩容。
//   不依赖任何结构体，裸 ls_bit64 参数。
//
// 【已知约定】
//   被 import 模块的 extern 是模块私有的，不继承主文件 → 自带 extern。
//   extern 返回类型原样搬（ls_mem *），不改写。
//
// 【注意】PERSISTENT 层扩容是 grow_arr_p（util_alloc_p.ls），不要混用：
//   TRANSIENT 的块不能给 PERSISTENT 数据用，生命周期会错乱。


extern ls_bit64 ls_memset:(ls_bit64)dst,val:(ls_bit64)val,n:(ls_bit64)n;

// 把数组从 old_bytes 扩到 new_bytes（TRANSIENT 层）；旧数据拷贝，新增区域清零
open ls_mem *grow_arr_s:(ls_bit64)old, old_bytes:(ls_bit64)old_bytes, new_bytes:(ls_bit64)new_bytes{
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


// ============================================================
// ===== 合并区块：源文件 util_alloc_p.ls =====
// ============================================================
// src/main_ls/util_alloc_p.ls
//
// A-6 第二刀-②：PERSISTENT 层分配工具抽出
//
// 【模块边界】
//   grow_arr_p —— 只在 PERSISTENT 层（ls_alloc_p）用的数组扩容。
//   不依赖任何结构体；old 按 ls_bit64 *（指针）传入，与 grow_arr_s 签名不同。
//
// 【已知约定】
//   被 import 模块的 extern 是模块私有的 → 自带 extern。
//   extern 返回类型原样搬（ls_mem *），不改写。
//
// 【★ 生命周期铁律】
//   PERSISTENT 层（AST/SymTab/IR/Loader）的数组扩容必须走 grow_arr_p。
//   若误用 grow_arr_s（TRANSIENT/ls_alloc）会悄悄掉到 TRANSIENT 层，
//   生命周期错乱（实测：type_name_ptrs 扩容后成 0，tns_add 写 0x1 段错误）。



// 把数组从 old_bytes 扩到 new_bytes（PERSISTENT 层）；旧数据拷贝，新增区域清零
open ls_mem *grow_arr_p:(ls_bit64 *)old, old_bytes:(ls_bit64)old_bytes, new_bytes:(ls_bit64)new_bytes{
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


// ============================================================
// ===== 合并区块：源文件 lexer.ls =====
// ============================================================
// ============================================================
// lexer.ls —— 自举编译器第 1 层：词法分析
//   读取源文件并扫描出 token，每个 token 含 kind / offset / line / col。
//   覆盖块注释、行注释、全关键字、全运算符、字符串、数字、浮点。
//   含文件 IO（ls_open / ls_read / ls_close）与 Arena 分配。
//   open 导出可复用 API，上层（parser 等）通过 import lexer 使用，
//   不依赖本模块内部实现细节。
// ============================================================

// ============================================================
// TokenKind（与 C 版 src/lexer/token.h 逐项对齐，显式赋值）
// ============================================================
open bitSort ls_bit64 TokenKind {
    /* ===== 特殊 ===== */
    TOK_EOF             = 0,    /* EOF */
    TOK_ERROR           = 1,    /* ERROR */

    /* ===== 字面量 ===== */
    TOK_IDENT           = 2,    /* IDENT：标识符 */
    TOK_INT_LIT         = 3,    /* INT_LIT：整数常量 */
    TOK_STRING_LIT      = 4,    /* STRING_LIT：字符串常量 */
    TOK_FLOAT_LIT       = 5,    /* FLOAT_LIT：浮点常量 */

    /* ===== 关键字 ===== */
    /* 6 = ls_void（连山侧 void 关键字，C 侧 void 已废弃）。枚举名保留历史名 TOK_KW_VOID */
    TOK_KW_VOID         = 6,    /* "ls_void" */
    /* 7 空出：原 TOK_KW_LS_VOID（数值弃用），ls_void 现归 6 */
    TOK_KW_LS_MEM       = 8,    /* "ls_mem" */
    TOK_KW_STRUCT       = 9,    /* "struct" */
    TOK_KW_ENUM         = 10,   /* "enum" */
    TOK_KW_RESERVED     = 11,   /* 保留：原 "static"（已废弃，占位防止数值漂移） */
    TOK_KW_TYPEDEF      = 12,   /* "typedef" */
    TOK_KW_CONST        = 13,   /* "const" */
    TOK_KW_BREAK        = 14,   /* loopStop */
    TOK_KW_RETURN       = 15,   /* "return" */
    TOK_KW_SIZEOF       = 16,   /* "sizeByte"（原 sizeof，2026-11-20 改名） */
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
    TOK_ARROW           = 36,   /* "->"*/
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

    /* ===== 自增/自减（2026-11-21 新增，对齐 C）===== */
    TOK_INC             = 71,   /* "++" */
    TOK_DEC             = 72,   /* "--" */

    TOK_KIND_COUNT      = 73    /* 哨兵：TokenKind 总数（C 侧=73，见 TD-1） */
}

// ===== 运行时依赖 =====
extern ls_bit64 ls_print_str:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_emit_print_str:(ls_bit8*)s_ptr;
extern ls_bit64 ls_print_ln:();
extern ls_bit64 ls_print_int:(ls_bit64)x;
extern ls_mem * ls_realloc:(ls_bit64 *)p,n:(ls_bit64)n;
extern ls_bit64 ls_memcpy:(ls_bit64)dst,src:(ls_bit64)src,n:(ls_bit64)n;

extern ls_bit64 ls_arena_init:(ls_bit64)size;
extern ls_mem * ls_alloc:(ls_bit64)n;
extern ls_bit64 ls_open:(ls_bit64)path,flags:(ls_bit64)flags,mode:(ls_bit64)mode;
extern ls_bit64 ls_read:(ls_bit64)fd,buf:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_close:(ls_bit64)fd;
extern ls_bit64 ls_argv_at:(ls_bit64)argv,i:(ls_bit64)i;

// ============================================================
// TokenKind → 名称字符串
// 参数 k 是 token 类型，用 TOK_XXX 比较
// ============================================================
open ls_bit64 token_kind_name:(ls_bit64)k{
    or (k == TOK_EOF)           { return "EOF"; }
    or (k == TOK_ERROR)         { return "ERROR"; }
    or (k == TOK_IDENT)         { return "IDENT"; }
    or (k == TOK_INT_LIT)       { return "INT_LIT"; }
    or (k == TOK_STRING_LIT)    { return "STRING_LIT"; }
    or (k == TOK_FLOAT_LIT)     { return "FLOAT_LIT"; }
    or (k == TOK_KW_VOID)       { return "void"; }
    or (k == TOK_KW_LS_MEM)     { return "ls_mem"; }
    or (k == TOK_KW_STRUCT)     { return "bitGroup"; }
    or (k == TOK_KW_ENUM)       { return "bitSort"; }
    or (k == TOK_KW_RESERVED)   { return "reserved"; }
    or (k == TOK_KW_TYPEDEF)    { return "bitNickName"; }
    or (k == TOK_KW_CONST)      { return "const"; }
    or (k == TOK_KW_BREAK)      { return "loopStop"; }
    or (k == TOK_KW_RETURN)     { return "return"; }
    or (k == TOK_KW_SIZEOF)     { return "sizeByte"; }
    or (k == TOK_KW_EXTERN)     { return "extern"; }
    or (k == TOK_KW_INLINE)     { return "inline"; }
    or (k == TOK_KW_IF)         { return "if"; }
    or (k == TOK_KW_ELSE)       { return "else"; }
    or (k == TOK_KW_FOR)        { return "loop"; }
    or (k == TOK_KW_OR)         { return "or"; };
    or (k == TOK_KW_OR_NEXT)    { return "orNext"; };
    or (k == TOK_KW_MODULE)     { return "module"; }
    or (k == TOK_KW_IMPORT)     { return "import"; }
    or (k == TOK_KW_OPEN)       { return "open"; }
    or (k == TOK_LPAREN)        { return "("; }
    or (k == TOK_RPAREN)        { return ")"; }
    or (k == TOK_LBRACE)        { return "{"; }
    or (k == TOK_RBRACE)        { return "}"; }
    or (k == TOK_LBRACKET)      { return "["; }
    or (k == TOK_RBRACKET)      { return "]"; }
    or (k == TOK_SEMI)          { return ";"; }
    or (k == TOK_COMMA)         { return ","; }
    or (k == TOK_DOT)           { return "."; }
    or (k == TOK_ARROW)         { return "->"; }
    or (k == TOK_COLON)         { return ":"; }
    or (k == TOK_AT)            { return "@"; }
    or (k == TOK_PLUS)          { return "+"; }
    or (k == TOK_MINUS)         { return "-"; }
    or (k == TOK_STAR)          { return "*"; }
    or (k == TOK_SLASH)         { return "/"; }
    or (k == TOK_PERCENT)       { return "%"; }
    or (k == TOK_ASSIGN)        { return "="; }
    or (k == TOK_EQ)            { return "=="; }
    or (k == TOK_NE)            { return "!="; }
    or (k == TOK_LT)            { return "<"; }
    or (k == TOK_GT)            { return ">"; }
    or (k == TOK_LE)            { return "<="; }
    or (k == TOK_GE)            { return ">="; }
    or (k == TOK_AMP)           { return "&"; }
    or (k == TOK_PIPE)          { return "|"; }
    or (k == TOK_CARET)         { return "^"; }
    or (k == TOK_TILDE)         { return "~"; }
    or (k == TOK_SHL)           { return "<<"; }
    or (k == TOK_SHR)           { return ">>"; }
    or (k == TOK_AND)           { return "&&"; }
    or (k == TOK_OR)            { return "||"; }
    or (k == TOK_NOT)           { return "!"; }
    or (k == TOK_QUESTION)      { return "?"; }
    or (k == TOK_PLUS_ASSIGN)   { return "+="; }
    or (k == TOK_MINUS_ASSIGN)  { return "-="; }
    or (k == TOK_STAR_ASSIGN)   { return "*="; }
    or (k == TOK_SLASH_ASSIGN)  { return "/="; }
    or (k == TOK_PERCENT_ASSIGN){ return "%="; }
    or (k == TOK_AMP_ASSIGN)    { return "&="; }
    or (k == TOK_PIPE_ASSIGN)   { return "|="; }
    or (k == TOK_CARET_ASSIGN)  { return "^="; }
    or (k == TOK_SHL_ASSIGN)    { return "<<="; }
    or (k == TOK_SHR_ASSIGN)    { return ">>="; }
    or (k == TOK_INC)           { return "++"; }
    or (k == TOK_DEC)           { return "--"; }
    or (1)                      { return "UNKNOWN";};
    return "UNKNOWN";
}

// ============================================================
// TokenKind → 打印（调试用）
// 参数 k 是 token 类型，用 TOK_XXX 比较
// ============================================================
ls_bit64 print_kind_name:(ls_bit64)k{
    or (k == TOK_EOF)           { ls_emit_print_str:"EOF"; return 0; };
    or (k == TOK_ERROR)         { ls_emit_print_str:"ERROR"; return 0; };
    or (k == TOK_IDENT)         { ls_emit_print_str:"IDENT"; return 0; };
    or (k == TOK_INT_LIT)       { ls_emit_print_str:"INT_LIT"; return 0; };
    or (k == TOK_STRING_LIT)    { ls_emit_print_str:"STRING_LIT"; return 0; };
    or (k == TOK_FLOAT_LIT)     { ls_emit_print_str:"FLOAT_LIT"; return 0; };
    or (k == TOK_KW_VOID)       { ls_emit_print_str:"void"; return 0; };
    or (k == TOK_KW_LS_MEM)     { ls_emit_print_str:"ls_mem"; return 0; };
    or (k == TOK_KW_STRUCT)     { ls_emit_print_str:"bitGroup"; return 0; };
    or (k == TOK_KW_ENUM)       { ls_emit_print_str:"bitSort"; return 0; };
    or (k == TOK_KW_RESERVED)   { ls_emit_print_str:"reserved"; return 0; };
    or (k == TOK_KW_TYPEDEF)    { ls_emit_print_str:"bitNickName"; return 0; };
    or (k == TOK_KW_CONST)      { ls_emit_print_str:"const"; return 0; };
    or (k == TOK_KW_BREAK)      { ls_emit_print_str:"loopStop"; return 0; };
    or (k == TOK_KW_RETURN)     { ls_emit_print_str:"return"; return 0; };
    or (k == TOK_KW_SIZEOF)     { ls_emit_print_str:"sizeByte"; return 0; };
    or (k == TOK_KW_EXTERN)     { ls_emit_print_str:"extern"; return 0; };
    or (k == TOK_KW_INLINE)     { ls_emit_print_str:"inline"; return 0; };
    or (k == TOK_KW_IF)         { ls_emit_print_str:"if"; return 0; };
    or (k == TOK_KW_ELSE)       { ls_emit_print_str:"else"; return 0; };
    or (k == TOK_KW_FOR)        { ls_emit_print_str:"loop"; return 0; };
    or (k == TOK_KW_OR)         { ls_emit_print_str:"or"; return 0; };
    or (k == TOK_KW_OR_NEXT)    { ls_emit_print_str:"orNext"; return 0; };
    or (k == TOK_KW_MODULE)     { ls_emit_print_str:"module"; return 0; };
    or (k == TOK_KW_IMPORT)     { ls_emit_print_str:"import"; return 0; };
    or (k == TOK_KW_OPEN)       { ls_emit_print_str:"open"; return 0; };
    or (k == TOK_LPAREN)        { ls_emit_print_str:"("; return 0; };
    or (k == TOK_RPAREN)        { ls_emit_print_str:")"; return 0; };
    or (k == TOK_LBRACE)        { ls_emit_print_str:"{"; return 0; };
    or (k == TOK_RBRACE)        { ls_emit_print_str:"}"; return 0; };
    or (k == TOK_LBRACKET)      { ls_emit_print_str:"["; return 0; };
    or (k == TOK_RBRACKET)      { ls_emit_print_str:"]"; return 0; };
    or (k == TOK_SEMI)          { ls_emit_print_str:";"; return 0; };
    or (k == TOK_COMMA)         { ls_emit_print_str:","; return 0; };
    or (k == TOK_DOT)           { ls_emit_print_str:"."; return 0; };
    or (k == TOK_ARROW)         { ls_emit_print_str:"->"; return 0; };
    or (k == TOK_COLON)         { ls_emit_print_str:":"; return 0; };
    or (k == TOK_AT)            { ls_emit_print_str:"@"; return 0; };
    or (k == TOK_PLUS)          { ls_emit_print_str:"+"; return 0; };
    or (k == TOK_MINUS)         { ls_emit_print_str:"-"; return 0; };
    or (k == TOK_STAR)          { ls_emit_print_str:"*"; return 0; };
    or (k == TOK_SLASH)         { ls_emit_print_str:"/"; return 0; };
    or (k == TOK_PERCENT)       { ls_emit_print_str:"%"; return 0; };
    or (k == TOK_ASSIGN)        { ls_emit_print_str:"="; return 0; };
    or (k == TOK_EQ)            { ls_emit_print_str:"=="; return 0; };
    or (k == TOK_NE)            { ls_emit_print_str:"!="; return 0; };
    or (k == TOK_LT)            { ls_emit_print_str:"<"; return 0; };
    or (k == TOK_GT)            { ls_emit_print_str:">"; return 0; };
    or (k == TOK_LE)            { ls_emit_print_str:"<="; return 0; };
    or (k == TOK_GE)            { ls_emit_print_str:">="; return 0; };
    or (k == TOK_AMP)           { ls_emit_print_str:"&"; return 0; };
    or (k == TOK_PIPE)          { ls_emit_print_str:"|"; return 0; };
    or (k == TOK_CARET)         { ls_emit_print_str:"^"; return 0; };
    or (k == TOK_TILDE)         { ls_emit_print_str:"~"; return 0; };
    or (k == TOK_SHL)           { ls_emit_print_str:"<<"; return 0; };
    or (k == TOK_SHR)           { ls_emit_print_str:">>"; return 0; };
    or (k == TOK_AND)           { ls_emit_print_str:"&&"; return 0; };
    or (k == TOK_OR)            { ls_emit_print_str:"||"; return 0; };
    or (k == TOK_NOT)           { ls_emit_print_str:"!"; return 0; };
    or (k == TOK_QUESTION)      { ls_emit_print_str:"?"; return 0; };
    or (k == TOK_PLUS_ASSIGN)   { ls_emit_print_str:"+="; return 0; };
    or (k == TOK_MINUS_ASSIGN)  { ls_emit_print_str:"-="; return 0; };
    or (k == TOK_STAR_ASSIGN)   { ls_emit_print_str:"*="; return 0; };
    or (k == TOK_SLASH_ASSIGN)  { ls_emit_print_str:"/="; return 0; };
    or (k == TOK_PERCENT_ASSIGN){ ls_emit_print_str:"%="; return 0; };
    or (k == TOK_AMP_ASSIGN)    { ls_emit_print_str:"&="; return 0; };
    or (k == TOK_PIPE_ASSIGN)   { ls_emit_print_str:"|="; return 0; };
    or (k == TOK_CARET_ASSIGN)  { ls_emit_print_str:"^="; return 0; };
    or (k == TOK_SHL_ASSIGN)    { ls_emit_print_str:"<<="; return 0; };
    or (k == TOK_SHR_ASSIGN)    { ls_emit_print_str:">>="; return 0; };
    or (k == TOK_INC)           { ls_emit_print_str:"++"; return 0; };
    or (k == TOK_DEC)           { ls_emit_print_str:"--"; return 0; };
    ls_emit_print_str:"UNKNOWN";
    return 0;
}

// ============================================================
// 字符判断（参数 c 是 ASCII 字符码，不是 TokenKind）
// ============================================================

open ls_bool is_hex_digit:(ls_bit64)c{
    or (c >= 48 && c <= 57) { return LS_TRUE; };   /* '0'-'9' */
    or (c >= 97 && c <= 102) { return LS_TRUE; };  /* 'a'-'f' */
    or (c >= 65 && c <= 70) { return LS_TRUE; };   /* 'A'-'F' */
    return LS_FALSE;
}

open ls_bool is_alpha:(ls_bit64)c{
    or (c >= 97 && c <= 122) { return LS_TRUE; };  /* 'a'-'z' */
    or (c >= 65 && c <= 90)  { return LS_TRUE; };  /* 'A'-'Z' */
    or (c == 95)             { return LS_TRUE; };  /* '_' */
    return LS_FALSE;
}

open ls_bool is_digit:(ls_bit64)c{
    or (c >= 48 && c <= 57) { return LS_TRUE; };   /* '0'-'9' */
    return LS_FALSE;
}

open ls_bool is_alnum:(ls_bit64)c{
    or ((is_alpha:c) == LS_TRUE) { return LS_TRUE; };
    or ((is_digit:c) == LS_TRUE) { return LS_TRUE; };
    return LS_FALSE;
}

open ls_bool is_space:(ls_bit64)c{
    or (c == 32) { return LS_TRUE; };   /* ' '  */
    or (c == 9)  { return LS_TRUE; };   /* '\t' */
    or (c == 13) { return LS_TRUE; };   /* '\r' */
    or (c == 10) { return LS_TRUE; };   /* '\n' */
    return LS_FALSE;
}

// ============================================================
// emit：输出一个 token（k 是 TokenKind）
// ============================================================
ls_bit64 emit:(TokenKind)k, offset:(ls_bit64)offset, line:(ls_bit64)line, col:(ls_bit64)col{
    ls_bit64 kv = k;
    ls_print_int:kv;
    ls_emit_print_str:" ";
    ls_print_int:offset;
    ls_emit_print_str:" ";
    ls_print_int:line;
    ls_emit_print_str:" ";
    ls_print_int:col;
    ls_print_ln();
    return 0;
}

// ============================================================
// 关键字识别
// 参数 src/s 是源码地址，比较的是字符码
// ============================================================

ls_bool is_kw_module:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 109) { return LS_FALSE; };  /* 'm' */
    or ((ls_char_at:src,i:(s + 1)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 2)) != 100) { return LS_FALSE; };  /* 'd' */
    or ((ls_char_at:src,i:(s + 3)) != 117) { return LS_FALSE; };  /* 'u' */
    or ((ls_char_at:src,i:(s + 4)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 5)) != 101) { return LS_FALSE; };  /* 'e' */
    return LS_TRUE;
}

ls_bool is_kw_open:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 1)) != 112) { return LS_FALSE; };  /* 'p' */
    or ((ls_char_at:src,i:(s + 2)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 3)) != 110) { return LS_FALSE; };  /* 'n' */
    return LS_TRUE;
}

ls_bool is_kw_return:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 1)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 2)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 3)) != 117) { return LS_FALSE; };  /* 'u' */
    or ((ls_char_at:src,i:(s + 4)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 5)) != 110) { return LS_FALSE; };  /* 'n' */
    return LS_TRUE;
}

ls_bool is_kw_extern:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 1)) != 120) { return LS_FALSE; };  /* 'x' */
    or ((ls_char_at:src,i:(s + 2)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 3)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 4)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 5)) != 110) { return LS_FALSE; };  /* 'n' */
    return LS_TRUE;
}

ls_bool is_kw_const:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 99)  { return LS_FALSE; };  /* 'c' */
    or ((ls_char_at:src,i:(s + 1)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 2)) != 110) { return LS_FALSE; };  /* 'n' */
    or ((ls_char_at:src,i:(s + 3)) != 115) { return LS_FALSE; };  /* 's' */
    or ((ls_char_at:src,i:(s + 4)) != 116) { return LS_FALSE; };  /* 't' */
    return LS_TRUE;
}

ls_bool is_kw_if:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 1)) != 102) { return LS_FALSE; };  /* 'f' */
    return LS_TRUE;
}

ls_bool is_kw_loop:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 1)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 2)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 3)) != 112) { return LS_FALSE; };  /* 'p' */
    return LS_TRUE;
}

ls_bool is_kw_loopStop:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 1)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 2)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 3)) != 112) { return LS_FALSE; };  /* 'p' */
    or ((ls_char_at:src,i:(s + 4)) != 83)  { return LS_FALSE; };  /* 'S' 大写 */
    or ((ls_char_at:src,i:(s + 5)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 6)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 7)) != 112) { return LS_FALSE; };  /* 'p' */
    return LS_TRUE;
}

ls_bool is_kw_else:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 1)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 2)) != 115) { return LS_FALSE; };  /* 's' */
    or ((ls_char_at:src,i:(s + 3)) != 101) { return LS_FALSE; };  /* 'e' */
    return LS_TRUE;
}

// bitGroup（8 字符）：原 struct
ls_bool is_kw_bitGroup:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 98)  { return LS_FALSE; };  /* 'b' */
    or ((ls_char_at:src,i:(s + 1)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 2)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 3)) != 71)  { return LS_FALSE; };  /* 'G' 大写 */
    or ((ls_char_at:src,i:(s + 4)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 5)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 6)) != 117) { return LS_FALSE; };  /* 'u' */
    or ((ls_char_at:src,i:(s + 7)) != 112) { return LS_FALSE; };  /* 'p' */
    return LS_TRUE;
}

// bitSort（7 字符）：原 enum
ls_bool is_kw_bitSort:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 98)  { return LS_FALSE; };  /* 'b' */
    or ((ls_char_at:src,i:(s + 1)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 2)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 3)) != 83)  { return LS_FALSE; };  /* 'S' 大写 */
    or ((ls_char_at:src,i:(s + 4)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 5)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 6)) != 116) { return LS_FALSE; };  /* 't' */
    return LS_TRUE;
}

// bitNickName（11 字符）：原 typedef。s+3 和 s+7 都是大写 N（78），易写错
ls_bool is_kw_bitNickName:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0))  != 98)  { return LS_FALSE; };  /* 'b' */
    or ((ls_char_at:src,i:(s + 1))  != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 2))  != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 3))  != 78)  { return LS_FALSE; };  /* 'N' 大写 */
    or ((ls_char_at:src,i:(s + 4))  != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 5))  != 99)  { return LS_FALSE; };  /* 'c' */
    or ((ls_char_at:src,i:(s + 6))  != 107) { return LS_FALSE; };  /* 'k' */
    or ((ls_char_at:src,i:(s + 7))  != 78)  { return LS_FALSE; };  /* 'N' 大写 */
    or ((ls_char_at:src,i:(s + 8))  != 97)  { return LS_FALSE; };  /* 'a' */
    or ((ls_char_at:src,i:(s + 9))  != 109) { return LS_FALSE; };  /* 'm' */
    or ((ls_char_at:src,i:(s + 10)) != 101) { return LS_FALSE; };  /* 'e' */
    return LS_TRUE;
}

// ls_void（7 字符）：连山侧 void 关键字（C 侧 void 已废弃，连山统一 ls_void）
ls_bool is_kw_ls_void:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 1)) != 115) { return LS_FALSE; };  /* 's' */
    or ((ls_char_at:src,i:(s + 2)) != 95)  { return LS_FALSE; };  /* '_' */
    or ((ls_char_at:src,i:(s + 3)) != 118) { return LS_FALSE; };  /* 'v' */
    or ((ls_char_at:src,i:(s + 4)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 5)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 6)) != 100) { return LS_FALSE; };  /* 'd' */
    return LS_TRUE;
}

// sizeByte（8 字符）：原 sizeof（2026-11-20 改名）
ls_bool is_kw_sizeByte:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 115) { return LS_FALSE; };  /* 's' */
    or ((ls_char_at:src,i:(s + 1)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 2)) != 122) { return LS_FALSE; };  /* 'z' */
    or ((ls_char_at:src,i:(s + 3)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 4)) != 66)  { return LS_FALSE; };  /* 'B' 大写 */
    or ((ls_char_at:src,i:(s + 5)) != 121) { return LS_FALSE; };  /* 'y' */
    or ((ls_char_at:src,i:(s + 6)) != 116) { return LS_FALSE; };  /* 't' */
    or ((ls_char_at:src,i:(s + 7)) != 101) { return LS_FALSE; };  /* 'e' */
    return LS_TRUE;
}

// import（6 字符）
ls_bool is_kw_import:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 105) { return LS_FALSE; };  /* 'i' */
    or ((ls_char_at:src,i:(s + 1)) != 109) { return LS_FALSE; };  /* 'm' */
    or ((ls_char_at:src,i:(s + 2)) != 112) { return LS_FALSE; };  /* 'p' */
    or ((ls_char_at:src,i:(s + 3)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 4)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 5)) != 116) { return LS_FALSE; };  /* 't' */
    return LS_TRUE;
}

ls_bool is_kw_ls_mem:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 108) { return LS_FALSE; };  /* 'l' */
    or ((ls_char_at:src,i:(s + 1)) != 115) { return LS_FALSE; };  /* 's' */
    or ((ls_char_at:src,i:(s + 2)) != 95)  { return LS_FALSE; };  /* '_' */
    or ((ls_char_at:src,i:(s + 3)) != 109) { return LS_FALSE; };  /* 'm' */
    or ((ls_char_at:src,i:(s + 4)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 5)) != 109) { return LS_FALSE; };  /* 'm' */
    return LS_TRUE;
}

ls_bool is_kw_or:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 1)) != 114) { return LS_FALSE; };  /* 'r' */
    return LS_TRUE;
}

// orNext（6 字符）：原 stop_or
ls_bool is_kw_orNext:(ls_bit64)src,s:(ls_bit64)s{
    or ((ls_char_at:src,i:(s + 0)) != 111) { return LS_FALSE; };  /* 'o' */
    or ((ls_char_at:src,i:(s + 1)) != 114) { return LS_FALSE; };  /* 'r' */
    or ((ls_char_at:src,i:(s + 2)) != 78)  { return LS_FALSE; };  /* 'N' 大写 */
    or ((ls_char_at:src,i:(s + 3)) != 101) { return LS_FALSE; };  /* 'e' */
    or ((ls_char_at:src,i:(s + 4)) != 120) { return LS_FALSE; };  /* 'x' */
    or ((ls_char_at:src,i:(s + 5)) != 116) { return LS_FALSE; };  /* 't' */
    return LS_TRUE;
}

// ============================================================
// 根据标识符长度和内容分类
// 参数 n 是标识符长度（字符数），不是 TokenKind
// ============================================================
open TokenKind classify_word:(ls_bit64)src,s:(ls_bit64)s,n:(ls_bit64)n{
    or (n == 2) {                                  /* 2 字符：if / or */
        or ((is_kw_if:src,s:s) == LS_TRUE)  { return TOK_KW_IF; };
        or ((is_kw_or:src,s:s) == LS_TRUE)  { return TOK_KW_OR; };
    };
    or (n == 4) {                                  /* 4 字符：open / else / loop */
        or ((is_kw_open:src,s:s) == LS_TRUE) { return TOK_KW_OPEN; };
        or ((is_kw_else:src,s:s) == LS_TRUE) { return TOK_KW_ELSE; };
        or ((is_kw_loop:src,s:s) == LS_TRUE) { return TOK_KW_FOR; };
    };
    or (n == 5) {                                  /* 5 字符：const */
        or ((is_kw_const:src,s:s) == LS_TRUE) { return TOK_KW_CONST; };
    };
    or (n == 6) {                                  /* 6 字符：module / return / extern / ls_mem / import */
        or ((is_kw_module:src,s:s) == LS_TRUE) { return TOK_KW_MODULE; };
        or ((is_kw_orNext:src,s:s) == LS_TRUE) { return TOK_KW_OR_NEXT; };
        or ((is_kw_return:src,s:s) == LS_TRUE) { return TOK_KW_RETURN; };
        or ((is_kw_extern:src,s:s) == LS_TRUE) { return TOK_KW_EXTERN; };
        or ((is_kw_ls_mem:src,s:s) == LS_TRUE) { return TOK_KW_LS_MEM; };
        or ((is_kw_import:src,s:s) == LS_TRUE) { return TOK_KW_IMPORT; };
    };
    or (n == 7) {                                  /* 7 字符：bitSort / ls_void */
        or ((is_kw_bitSort:src,s:s) == LS_TRUE) { return TOK_KW_ENUM; };
        or ((is_kw_ls_void:src,s:s) == LS_TRUE) { return TOK_KW_VOID; };
    };
    or (n == 8) {                                  /* 8 字符：bitGroup / loopStop / sizeByte */
        or ((is_kw_bitGroup:src,s:s) == LS_TRUE) { return TOK_KW_STRUCT; };
        or ((is_kw_loopStop:src,s:s) == LS_TRUE) { return TOK_KW_BREAK; };
        or ((is_kw_sizeByte:src,s:s) == LS_TRUE) { return TOK_KW_SIZEOF; };
    };
    or (n == 11) {                                 /* 11 字符：bitNickName */
        or ((is_kw_bitNickName:src,s:s) == LS_TRUE) { return TOK_KW_TYPEDEF; };
    };
    return TOK_IDENT;
}

// ============================================================
// lexer_run：扫描 argv[1] 指定的文件并打印 token（可复用入口）
// ★ 2026-12-08 Z-1 纯库：原 main 改名为 lexer_run 并 open 导出。
//   本模块不再提供 main（避免与上层 main 撞 _main）；
//   可执行入口由外壳 main_lexer.ls 提供。
// ============================================================
open ls_bit64 lexer_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:16777216;   // 16MB

    ls_bit64 path = ls_argv_at:argv,i:1;
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;

    or (fd < 0) {
        ls_emit_print_str:"open failed\n";
        return 1;
    } or (1) {
        ls_bit64 cap = 8388608;   // 8MB
        ls_bit64 buf = ls_alloc(cap);
        ls_bit64 total = 0;
        loop (; ; ; ;) {
            ls_bit64 n = ls_read:fd,buf:(buf + total),len:(cap - total);
            or (n <= 0) { loopStop; };
            total = total + n;
            or (total >= cap) { loopStop; };
        };

        ls_close:fd;

        ls_bit64 src = buf;
        ls_bit64_size src_len = total;
        ls_bit64 pos = 0;
        ls_bit64 line = 1;
        ls_bit64 col = 1;

        loop (; pos < src_len ; ; ;) {
            // 跳空白 + 注释
            loop (; pos < src_len ; ; ;) {
                ls_bit64 c = ls_char_at:src,i:pos;

                or (c == 10) {                     /* '\n' */
                    pos = pos + 1;
                    line = line + 1;
                    col = 1;
                } or (1) {
                    or ((is_space:c) == LS_TRUE) {
                        pos = pos + 1;
                        col = col + 1;
                    } or (1) {
                        or (c == 47) {             /* '/' */
                            ls_bit64 c2 = ls_char_at:src,i:(pos + 1);
                            or (c2 == 47) {        /* '/' ：行注释 */
                                loop (; pos < src_len ; ; ;) {
                                    ls_bit64 c3 = ls_char_at:src,i:pos;
                                    or (c3 == 10) { loopStop; };   /* '\n' */
                                    pos = pos + 1;
                                };
                            } or (1) {
                                or (c2 == 42) {    /* '*' ：块注释 */
                                    pos = pos + 2;
                                    col = col + 2;
                                    loop (; pos < src_len ; ; ;) {
                                        ls_bit64 c4 = ls_char_at:src,i:pos;
                                        or (c4 == 10) {        /* '\n' */
                                            pos = pos + 1;
                                            line = line + 1;
                                            col = 1;
                                        } or (1) {
                                            or (c4 == 42) {    /* '*' */
                                                ls_bit64 c5 = ls_char_at:src,i:(pos + 1);
                                                or (c5 == 47) {   /* '/' */
                                                    pos = pos + 2;
                                                    col = col + 2;
                                                    loopStop;
                                                } or (1) {
                                                    pos = pos + 1;
                                                    col = col + 1;
                                                };
                                            } or (1) {
                                                pos = pos + 1;
                                                col = col + 1;
                                            };
                                        };
                                    };
                                } or (1) {
                                    loopStop;
                                };
                            };
                        } or (1) {
                            loopStop;
                        };
                    };
                };
            };

            or (pos < src_len) {
                ls_bit64 c_cur = ls_char_at:src,i:pos;
                ls_bit64 tok_line = line;
                ls_bit64 tok_col = col;
                ls_bit64 tok_off = pos;

                or ((is_alpha:c_cur) == LS_TRUE) {
                    loop (; pos < src_len ; ; ;) {
                        ls_bit64 c6 = ls_char_at:src,i:pos;
                        or ((is_alnum:c6) == LS_FALSE) { loopStop; };
                        pos = pos + 1;
                        col = col + 1;
                    };
                    ls_bit64 n2 = pos - tok_off;
                    TokenKind k = classify_word:src,s:tok_off,n:n2;
                    emit(k, tok_off, tok_line, tok_col);
                } or (1) {
                    or ((is_digit:c_cur) == LS_TRUE) {
                        /* 检查 0x / 0X */
                        ls_bit64 is_hex = 0;
                        or (c_cur == 48) {                  /* '0' */
                            ls_bit64 c_next = ls_char_at:src,i:(pos + 1);
                            or (c_next == 120) {        /* 'x' */
                                is_hex = 1;
                                pos = pos + 2;
                                col = col + 2;
                            } or (1) {
                                or (c_next == 88) {     /* 'X' */
                                    is_hex = 1;
                                    pos = pos + 2;
                                    col = col + 2;
                                };
                            };
                        };

                        or (is_hex == 1) {
                            loop (; pos < src_len ; ; ;) {
                                ls_bit64 cn = ls_char_at:src,i:pos;
                                or ((is_hex_digit:cn) == LS_FALSE) { loopStop; };
                                pos = pos + 1;
                                col = col + 1;
                            };
                            emit(TOK_INT_LIT, tok_off, tok_line, tok_col);
                        } or (1) {
                            /* 十进制整数部分 */
                            loop (; pos < src_len ; ; ;) {
                                ls_bit64 c7 = ls_char_at:src,i:pos;
                                or ((is_digit:c7) == LS_FALSE) { loopStop; };
                                pos = pos + 1;
                                col = col + 1;
                            };

                            /* 浮点检测：'.' 后跟数字 */
                            ls_bit64 is_float = 0;
                            ls_bit64 cn1 = ls_char_at:src,i:pos;
                            or (cn1 == 46) {                 /* '.' */
                                ls_bit64 cn2 = ls_char_at:src,i:(pos + 1);
                                or ((is_digit:cn2) == LS_TRUE) {
                                    is_float = 1;
                                    pos = pos + 1;
                                    col = col + 1;
                                    loop (; pos < src_len ; ; ;) {
                                        ls_bit64 cf = ls_char_at:src,i:pos;
                                        or ((is_digit:cf) == LS_FALSE) { loopStop; };
                                        pos = pos + 1;
                                        col = col + 1;
                                    };
                                };
                            };

                            /* 浮点指数：'e' / 'E' */
                            ls_bit64 ce = ls_char_at:src,i:pos;
                            or (ce == 101 || ce == 69) {     /* 'e' / 'E' */
                                is_float = 1;
                                pos = pos + 1;
                                col = col + 1;
                                ls_bit64 cs = ls_char_at:src,i:pos;
                                or (cs == 43 || cs == 45) {  /* '+' / '-' */
                                    pos = pos + 1;
                                    col = col + 1;
                                };
                                loop (; pos < src_len ; ; ;) {
                                    ls_bit64 cd = ls_char_at:src,i:pos;
                                    or ((is_digit:cd) == LS_FALSE) { loopStop; };
                                    pos = pos + 1;
                                    col = col + 1;
                                };
                            };

                            or (is_float == 1) {
                                emit:TOK_FLOAT_LIT, offset:tok_off, line:tok_line, col:tok_col;
                            } or (1) {
                                emit:TOK_INT_LIT, offset:tok_off, line:tok_line, col:tok_col;
                            };
                        };
                    } or (1) {
                        or (c_cur == 34) {                       /* '"' ：字符串 */
                            pos = pos + 1;
                            col = col + 1;
                            loop (; pos < src_len ; ; ;) {
                                ls_bit64 c8 = ls_char_at:src,i:pos;
                                or (c8 == 34) { loopStop; };    /* '"' */
                                or (c8 == 92) {              /* '\\' */
                                    pos = pos + 2;
                                    col = col + 2;
                                } or (1) {
                                    pos = pos + 1;
                                    col = col + 1;
                                };
                            };
                            pos = pos + 1;
                            col = col + 1;
                            emit(TOK_STRING_LIT, tok_off, tok_line, tok_col);
                        } or (1) {
                            /* 单字符运算符 */
                            or (c_cur == 59)  { emit:TOK_SEMI, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };    /* ';' */
                            or (c_cur == 40)  { emit:TOK_LPAREN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };  /* '(' */
                            or (c_cur == 41)  { emit:TOK_RPAREN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };  /* ')' */
                            or (c_cur == 123) { emit:TOK_LBRACE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };  /* '{' */
                            or (c_cur == 125) { emit:TOK_RBRACE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };  /* '}' */
                            or (c_cur == 44)  { emit:TOK_COMMA, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };   /* ',' */
                            or (c_cur == 58)  { emit:TOK_COLON, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };   /* ':' */
                            or (c_cur == 46)  { emit:TOK_DOT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };     /* '.' */
                            or (c_cur == 33)  {                                                                                 /* '!' */
                                ls_bit64 c9 = ls_char_at:src,i:(pos + 1);
                                or (c9 == 61) { emit:TOK_NE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };  /* '=' */
                                or (c9 != 61) { emit:TOK_NOT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 61)  {                                                                                 /* '=' */
                                ls_bit64 c10 = ls_char_at:src,i:(pos + 1);
                                or (c10 == 61) { emit:TOK_EQ, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c10 != 61) { emit:TOK_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 60)  {                                                                                 /* '<' */
                                ls_bit64 c11 = ls_char_at:src,i:(pos + 1);
                                or (c11 == 61) { emit:TOK_LE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c11 == 60) {
                                    ls_bit64 c11b = ls_char_at:src,i:(pos + 2);
                                    or (c11b == 61) { emit:TOK_SHL_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 3; col = col + 3; };
                                    or (c11b != 61) { emit:TOK_SHL, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                };
                                or (c11 != 61 && c11 != 60) { emit:TOK_LT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 62)  {                                                                                  /* '>' */
                                ls_bit64 c12 = ls_char_at:src,i:(pos + 1);
                                or (c12 == 61) { emit:TOK_GE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c12 == 62) {
                                    ls_bit64 c12b = ls_char_at:src,i:(pos + 2);
                                    or (c12b == 61) { emit:TOK_SHR_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 3; col = col + 3; };
                                    or (c12b != 61) { emit:TOK_SHR, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                };
                                or (c12 != 61 && c12 != 62) { emit:TOK_GT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 38)  {                                                                                    /* '&' */
                                ls_bit64 c13 = ls_char_at:src,i:(pos + 1);
                                or (c13 == 38) { emit:TOK_AND, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c13 == 61) { emit:TOK_AMP_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c13 != 38 && c13 != 61) { emit:TOK_AMP, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 124) {                                                                                    /* '|' */
                                ls_bit64 c14 = ls_char_at:src,i:(pos + 1);
                                or (c14 == 124) { emit:TOK_OR, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c14 == 61) { emit:TOK_PIPE_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c14 != 124 && c14 != 61) { emit:TOK_PIPE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 43)  {                                                                                    /* '+' */
                                ls_bit64 c15 = ls_char_at:src,i:(pos + 1);
                                or (c15 == 61) { emit:TOK_PLUS_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };  /* '=' */
                                or (c15 == 43) { emit:TOK_INC, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };         /* '+' → ++ */
                                or (c15 != 61 && c15 != 43) { emit:TOK_PLUS, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 45)  {                                                                                    /* '-' */
                                ls_bit64 c16 = ls_char_at:src,i:(pos + 1);
                                or (c16 == 62) { emit:TOK_ARROW, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };        /* '>' */
                                or (c16 == 61) { emit:TOK_MINUS_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; }; /* '=' */
                                or (c16 == 45) { emit:TOK_DEC, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };          /* '-' → -- */
                                or (c16 != 62 && c16 != 61 && c16 != 45) { emit:TOK_MINUS, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 42)  {                                                                                    /* '*' */
                                ls_bit64 c17 = ls_char_at:src,i:(pos + 1);
                                or (c17 == 61) { emit:TOK_STAR_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };  /* '=' */
                                or (c17 != 61) { emit:TOK_STAR, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 47)  { emit:TOK_SLASH, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };    /* '/' */
                            or (c_cur == 37)  { emit:TOK_PERCENT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };  /* '%' */
                            or (c_cur == 94)  {                                                                                    /* '^' */
                                ls_bit64 c18 = ls_char_at:src,i:(pos + 1);
                                or (c18 == 61) { emit:TOK_CARET_ASSIGN, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 2; col = col + 2; };
                                or (c18 != 61) { emit:TOK_CARET, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };
                            };
                            or (c_cur == 126) { emit:TOK_TILDE, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };    /* '~' */
                            or (c_cur == 91)  { emit:TOK_LBRACKET, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; }; /* '[' */
                            or (c_cur == 93)  { emit:TOK_RBRACKET, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; }; /* ']' */
                            or (c_cur == 64)  { emit:TOK_AT, offset:tok_off, line:tok_line, col:tok_col; pos = pos + 1; col = col + 1; };       /* '@' */
                        };
                    };
                };
            };
        };
    };

    return 0;
}

// ============================================================
// ★ 2026-12-08 架构A：可复用词法分析层（Lexer + tokenize 全套）
//   从 parser.ls 迁移而来（原为 parser 内填充 Parser 结构的私有实现）。
//   Lexer 结构字段与 Parser 的 token 部分逐字段对齐，parser 可通过
//   指针共享 token 数组（见 parser.ls 的 lexer_tokenize 桥接）。
// ============================================================
open bitGroup Lexer {
    ls_bit64 src;
    ls_bit64 src_len;
    ls_bit64 pos;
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

    ls_bit64 status;
    ls_bit64 err_line;
    ls_bit64 err_col;
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
}

// Lexer 版 set_error（仅记录首个错误）
open ls_bit64 lexer_set_error:(Lexer *)p,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit8 *)msg_ptr,msg_len:(ls_bit64)msg_len{
    ls_bit64 mp = msg_ptr;
    or (p.status != 0){ return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = mp;
    p.err_msg_len = msg_len;
    p.status = 1;
    return 0;
}

open ls_bit64 lexer_ensure_cap:(Lexer *)p{
    or (p.tok_count < p.tok_cap){ return 0; };
    ls_bit64 new_cap = p.tok_cap * 2;
    ls_bit64 bytes = new_cap * 8;

    ls_mem *n;

    n = ls_realloc:(p.tok_kind),n:bytes;        p.tok_kind = n;
    n = ls_realloc:(p.tok_offset),n:bytes;      p.tok_offset = n;
    n = ls_realloc:(p.tok_line),n:bytes;        p.tok_line = n;
    n = ls_realloc:(p.tok_col),n:bytes;         p.tok_col = n;
    n = ls_realloc:(p.tok_int),n:bytes;         p.tok_int = n;
    n = ls_realloc:(p.tok_str_ptr),n:bytes;     p.tok_str_ptr = n;
    n = ls_realloc:(p.tok_str_len),n:bytes;     p.tok_str_len = n;
    p.tok_cap = new_cap;
    return 0;
}

open ls_bit64 lexer_push_token:(Lexer *)p,kind:(TokenKind)kind,offset:(ls_bit64)offset,line:(ls_bit64)line,col:(ls_bit64)col,int_val:(ls_bit64)int_val{
    lexer_ensure_cap:p;
    ls_bit64 kv = kind;

    ls_bit64 tk[] = p.tok_kind;
    ls_bit64 to[] = p.tok_offset;
    ls_bit64 tl[] = p.tok_line;
    ls_bit64 tc[] = p.tok_col;
    ls_bit64 ti[] = p.tok_int;
    ls_bit64 ts[] = p.tok_str_ptr;
    ls_bit64 tn[] = p.tok_str_len;

    tk[p.tok_count] = kv;
    to[p.tok_count] = offset;
    tl[p.tok_count] = line;
    tc[p.tok_count] = col;
    ti[p.tok_count] = int_val;
    ts[p.tok_count] = 0;
    tn[p.tok_count] = 0;
    p.tok_count = p.tok_count + 1;
    return 0;
}

open ls_bit64 lexer_set_token_str:(Lexer *)p,idx:(ls_bit64)idx,str_ptr:(ls_bit64)str_ptr,str_len:(ls_bit64)str_len{
    ls_bit64 ts[] = p.tok_str_ptr;
    ls_bit64 tn[] = p.tok_str_len;
    ts[idx] = str_ptr;
    tn[idx] = str_len;
    return 0;
}

open ls_bit64 skip_ws_and_comments:(Lexer *)p{
    loop (; p.pos < p.src_len ; ; ;){
        ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
        or ((is_space:c) == LS_TRUE){
            or (c == 10){                     /* '\n' */
                p.line = p.line + 1;
                p.col = 1;
            };
            or (c != 10){
                p.col = p.col + 1;
            };
            p.pos = p.pos + 1;
        };

        or ((is_space:c) == LS_FALSE){
            or (c == 47){                     /* '/' */
                ls_bit64 c2 = ls_char_at:(p.src),i:(p.pos + 1);
                or (c2 == 47){                /* '/' ：行注释 */
                    p.pos = p.pos + 2;
                    p.col = p.col + 2;
                    loop (; p.pos < p.src_len ; ; ;){
                        ls_bit64 cc = ls_char_at:(p.src),i:(p.pos);
                        or (cc == 10){ loopStop; };   /* '\n' */
                        p.pos = p.pos + 1;
                        p.col = p.col + 1;
                    };
                };
                or (c2 == 42){                /* '*' ：块注释 */
                    p.pos = p.pos + 2;
                    p.col = p.col + 2;
                    loop (; p.pos < p.src_len ; ; ;){
                        ls_bit64 cc_2 = ls_char_at:(p.src),i:(p.pos);
                        or (cc_2 == 10){        /* '\n' */
                            p.pos = p.pos + 1;
                            p.line = p.line + 1;
                            p.col = 1;
                        };
                        or (cc_2 != 10){
                            or (cc_2 == 42){    /* '*' */
                                ls_bit64 cn = ls_char_at:(p.src),i:(p.pos + 1);
                                or (cn == 47){   /* '/' */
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
                or (c2 != 47 && c2 != 42){
                    loopStop;
                };
            };
            or (c != 47){
                loopStop;
            };
        };
    };
    return 0;
}

open ls_bit64 scan_ident:(Lexer *)p{
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;

    loop (; p.pos < p.src_len ; ; ;){
        ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
        or ((is_alnum:c) == LS_FALSE){ loopStop; };
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    };
    ls_bit64 n = p.pos - start;

    // ★ 优化 #1：不复制，token 串 = 源缓冲 src+start（零 alloc）。
    TokenKind k = classify_word:(p.src),s:start,n:n;
    lexer_push_token:p,kind:k,offset:start,line:sline,col:scol,int_val:0;
    lexer_set_token_str:p,idx:(p.tok_count - 1),str_ptr:(p.src + start),str_len:n;
    return 0;
}

open ls_bit64 scan_number:(Lexer *)p{
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;
    ls_bit64 val = 0;

    ls_bit64 c0 = ls_char_at:(p.src),i:(p.pos);
    or (c0 == 48){                    /* '0' */
        ls_bit64 c1 = ls_char_at:(p.src),i:(p.pos + 1);
        or (c1 == 120){               /* 'x' */
            p.pos = p.pos + 2;
            p.col = p.col + 2;
            loop (; p.pos < p.src_len ; ; ;){
                ls_bit64 cc = ls_char_at:(p.src),i:(p.pos);
                or ((is_hex_digit:cc) == LS_FALSE){ loopStop; };
                ls_bit64 d = 0;
                or (cc >= 48 && cc <= 57){ d = cc - 48; };      /* '0'-'9' */
                or (cc >= 97 && cc <= 102){ d = cc - 97 + 10; }; /* 'a'-'f' */
                or (cc >= 65 && cc <= 70){ d = cc - 65 + 10; };  /* 'A'-'F' */
                val = val * 16 + d;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
            lexer_push_token:p,kind:TOK_INT_LIT,offset:start,line:sline,col:scol,int_val:val;
            return 0;
        };
        or (c1 == 88){                /* 'X' */
            p.pos = p.pos + 2;
            p.col = p.col + 2;
            loop (; p.pos < p.src_len ; ; ;){
                ls_bit64 cc_2 = ls_char_at:(p.src),i:(p.pos);
                or ((is_hex_digit:cc_2) == LS_FALSE){ loopStop; };
                ls_bit64 d_2 = 0;
                or (cc_2 >= 48 && cc_2 <= 57){ d_2 = cc_2 - 48; };
                or (cc_2 >= 97 && cc_2 <= 102){ d_2 = cc_2 - 97 + 10; };
                or (cc_2 >= 65 && cc_2 <= 70){ d_2 = cc_2 - 65 + 10; };
                val = val * 16 + d_2;
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
            lexer_push_token:p,kind:TOK_INT_LIT,offset:start,line:sline,col:scol,int_val:val;
            return 0;
        };
    };

    loop (; p.pos < p.src_len ; ; ;){
        ls_bit64 cc_3 = ls_char_at:(p.src),i:(p.pos);
        or ((is_digit:cc_3) == LS_FALSE){ loopStop; };
        val = val * 10 + (cc_3 - 48);    /* '0' */
        p.pos = p.pos + 1;
        p.col = p.col + 1;
    };

    ls_bit64 is_float = 0;
    ls_bit64 cn = ls_char_at:(p.src),i:(p.pos);
    or (cn == 46){                    /* '.' */
        ls_bit64 cn2 = ls_char_at:(p.src),i:(p.pos + 1);
        or ((is_digit:cn2) == LS_TRUE){
            is_float = 1;
            p.pos = p.pos + 1;
            p.col = p.col + 1;
            loop (; p.pos < p.src_len ; ; ;){
                ls_bit64 cf = ls_char_at:(p.src),i:(p.pos);
                or ((is_digit:cf) == LS_FALSE){ loopStop; };
                p.pos = p.pos + 1;
                p.col = p.col + 1;
            };
        };
    };

    ls_bit64 ce = ls_char_at:(p.src),i:(p.pos);
    or (ce == 101 || ce == 69){       /* 'e' / 'E' */
        is_float = 1;
        p.pos = p.pos + 1;
        p.col = p.col + 1;
        ls_bit64 cs = ls_char_at:(p.src),i:(p.pos);
        or (cs == 43 || cs == 45){    /* '+' / '-' */
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
        loop (; p.pos < p.src_len ; ; ;){
            ls_bit64 cd = ls_char_at:(p.src),i:(p.pos);
            or ((is_digit:cd) == LS_FALSE){ loopStop; };
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
    };

    or (is_float == 1){
        ls_bit64 n = p.pos - start;
        // ★ 优化 #1：浮点串不复制，直接引用 src+start。
        lexer_push_token:p,kind:TOK_FLOAT_LIT,offset:start,line:sline,col:scol,int_val:0;
        lexer_set_token_str:p,idx:(p.tok_count - 1),str_ptr:(p.src + start),str_len:n;
    };
    or (is_float == 0){
        lexer_push_token:p,kind:TOK_INT_LIT,offset:start,line:sline,col:scol,int_val:val;
    };
    return 0;
}

open ls_bit64 scan_string:(Lexer *)p{
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;

    p.pos = p.pos + 1;
    p.col = p.col + 1;

    ls_bit64 content_start = p.pos;
    loop (; p.pos < p.src_len ; ; ;){
        ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
        or (c == 34){ loopStop; };
        or (c == 92){
            p.pos = p.pos + 2;
            p.col = p.col + 2;
        };
        or (c != 92 && c != 34){
            p.pos = p.pos + 1;
            p.col = p.col + 1;
        };
    };
    ls_bit64_size content_len = p.pos - content_start;

    p.pos = p.pos + 1;
    p.col = p.col + 1;

    /* ★ 优化 #1：先扫一遍有无转义。无转义 → 零拷贝，直接引用 src+content_start。 */
    ls_bit64 has_esc = 0;
    ls_bit64 _k = 0;
    loop (; _k < content_len ; ; ;){
        ls_bit64 _kc = ls_char_at:(p.src),i:(content_start + _k);
        or (_kc == 92){ has_esc = 1; loopStop; };
        _k = _k + 1;
    };
    or (has_esc == 0){
        lexer_push_token:p,kind:TOK_STRING_LIT,offset:start,line:sline,col:scol,int_val:0;
        lexer_set_token_str:p,idx:(p.tok_count - 1),str_ptr:(p.src + content_start),str_len:content_len;
        return 0;
    };

    /* 有转义 → 逐字节写 buffer（转义展开，对齐 C 版 lexer；此类串仍需拷贝） */
    ls_bit64 buf = ls_alloc:(content_len + 1);
    ls_bit64 esc_tmp = ls_alloc:8;   // ← 循环外分配一次
    ls_bit64 *etp[] = esc_tmp;
    ls_bit64 si = 0;
    ls_bit64 di = 0;
    loop (; si < content_len ; ; ;){
        ls_bit64 c_2 = ls_char_at:(p.src),i:(content_start + si);
        ls_bit64 known = 0;
        or (c_2 == 92){
            or (si + 1 < content_len){
                ls_bit64 nc = ls_char_at:(p.src),i:(content_start + si + 1);
                or (nc == 110){
                    etp[0] = 10;
                    ls_memcpy:(buf + di),src:esc_tmp,n:1;
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 116){
                    etp[0] = 9;
                    ls_memcpy:(buf + di),src:esc_tmp,n:1;
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 114){
                    etp[0] = 13;
                    ls_memcpy:(buf + di),src:esc_tmp,n:1;
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 34){
                    etp[0] = 34;
                    ls_memcpy:(buf + di),src:esc_tmp,n:1;
                    di = di + 1; si = si + 2; known = 1;
                };
                or (nc == 92){
                    etp[0] = 92;
                    ls_memcpy:(buf + di),src:esc_tmp,n:1;
                    di = di + 1; si = si + 2; known = 1;
                };
            };
            or (known == 0){
                ls_memcpy:(buf + di),src:(p.src + content_start + si),n:1;
                di = di + 1;
                si = si + 1;
            };
        };
        or (c_2 != 92){
            ls_memcpy:(buf + di),src:(p.src + content_start + si),n:1;
            di = di + 1;
            si = si + 1;
        };
    };

    lexer_push_token:p,kind:TOK_STRING_LIT,offset:start,line:sline,col:scol,int_val:0;
    lexer_set_token_str:p,idx:(p.tok_count - 1),str_ptr:buf,str_len:di;
    return 0;
}

open ls_bit64 scan_operator:(Lexer *)p{
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;


    ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
    ls_bit64 c2 = ls_char_at:(p.src),i:(p.pos + 1);

    or (c == 40){ lexer_push_token:p,kind:TOK_LPAREN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '(' */ or (c == 41){ lexer_push_token:p,kind:TOK_RPAREN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* ')' */
    or (c == 123){ lexer_push_token:p,kind:TOK_LBRACE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '{' */
    or (c == 125){ lexer_push_token:p,kind:TOK_RBRACE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* '}' */
    or (c == 91){ lexer_push_token:p,kind:TOK_LBRACKET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* '[' */
    or (c == 93){ lexer_push_token:p,kind:TOK_RBRACKET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }; /* ']' */
    or (c == 59){ lexer_push_token:p,kind:TOK_SEMI,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* ';' */
    or (c == 44){ lexer_push_token:p,kind:TOK_COMMA,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ',' */
    or (c == 46){ lexer_push_token:p,kind:TOK_DOT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };      /* '.' */
    or (c == 58){ lexer_push_token:p,kind:TOK_COLON,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };    /* ':' */
    or (c == 64){ lexer_push_token:p,kind:TOK_AT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };       /* '@' */
    or (c == 43){                                                                                                        /* '+' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_PLUS_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        lexer_push_token:p,kind:TOK_PLUS,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 42){                                                                                                        /* '*' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_STAR_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        lexer_push_token:p,kind:TOK_STAR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 47){                                                                                                        /* '/' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_SLASH_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        lexer_push_token:p,kind:TOK_SLASH,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 37){                                                                                                        /* '%' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_PERCENT_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        lexer_push_token:p,kind:TOK_PERCENT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 94){ lexer_push_token:p,kind:TOK_CARET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '^' */
    or (c == 126){ lexer_push_token:p,kind:TOK_TILDE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '~' */

    or (c == 45){                                                                                                         /* '-' */
        or (c2 == 62){ lexer_push_token:p,kind:TOK_ARROW,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };         /* '>' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_MINUS_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        lexer_push_token:p,kind:TOK_MINUS,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 61){                                                                                                         /* '=' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_EQ,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        lexer_push_token:p,kind:TOK_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 33){                                                                                                         /* '!' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_NE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        lexer_push_token:p,kind:TOK_NOT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 60){                                                                                                         /* '<' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_LE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 60){ lexer_push_token:p,kind:TOK_SHL,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '<' */
        lexer_push_token:p,kind:TOK_LT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 62){                                                                                                         /* '>' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_GE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 62){ lexer_push_token:p,kind:TOK_SHR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '>' */
        lexer_push_token:p,kind:TOK_GT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 38){                                                                                                         /* '&' */
        or (c2 == 38){ lexer_push_token:p,kind:TOK_AND,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '&' */
        lexer_push_token:p,kind:TOK_AMP,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };
    or (c == 124){                                                                                                        /* '|' */
        or (c2 == 124){ lexer_push_token:p,kind:TOK_OR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '|' */
        lexer_push_token:p,kind:TOK_PIPE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };

    lexer_set_error:p,line:sline,col:scol,msg_ptr:"unexpected character",msg_len:20;
    p.pos = p.pos + 1;
    p.col = p.col + 1;
    return 0;
}

open ls_bit64 tokenize:(Lexer *)p{
    loop (; p.pos < p.src_len ; ; ;){
        skip_ws_and_comments:p;
        or (p.pos >= p.src_len){ loopStop; };
        or (p.status != 0){ loopStop; };

        ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
        or ((is_alpha:c) == LS_TRUE){ scan_ident:p; };
        or ((is_digit:c) == LS_TRUE){ scan_number:p; };
        or (c == 34){ scan_string:p; };            /* '"' */
        or ((is_alpha:c) == LS_FALSE && (is_digit:c) == LS_FALSE && c != 34){ scan_operator:p; };
    };
    return 0;
}


// ============================================================
// ===== 合并区块：源文件 parser.ls =====
// ============================================================
// ============================================================
// parser.ls —— 自举编译器第 2 层：语法分析
//   读取 lexer 产出的 token，构建 AST（parse + dump_ast）。
//   - Parser 结构体持有全部状态（无全局变量）
//   - Token SoA 数组 + AST SoA 数组，按需扩容
//   - Token 文本（IDENT/STRING/FLOAT）拷到 Arena
//   - 错误格式 path:line:col: error: msg
// ============================================================



// ===== 运行时依赖 =====
extern ls_bit64 ls_ar_alloc_t:(ls_bit64)n;   // v2.0：hint 缓冲（TRANSIENT 层）
extern ls_bit64 ls_strlen:(ls_bit64)s;

// ===== Parser 结构体 =====
// ★ 2026-12-07：拍平为单层 Parser（与 sema_ls / ir_ls 同构，62 字段 < 64 上限）。
//   原先分成 ParserSrc/ParserTok/... 6 个子结构，导致字段偏移分层累加，
//   与 ir_ls 扁平布局不兼容。拍平后三层 Parser 布局一致，parser 可整体复用。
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
    ls_bit64 err_hint_ptr;
    ls_bit64 err_hint_len;
    ls_bit64 status;
    ls_bit64 call_chk_module;   // ★ 2026-12-10：调用实参校验期指向当前 module AST（0=不在校验）

    ls_bit64 *ast_kind;
    ls_bit64 *ast_line;
    ls_bit64 *ast_col;
    ls_bit64 *ast_name_ptr;
    ls_bit64 *ast_name_len;
    ls_bit64 *ast_child1;
    ls_bit64 *ast_child2;
    ls_bit64 *ast_child3;
    ls_bit64 *ast_child4;
    ls_bit64 *ast_child5;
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
    ls_bit64 *ast_array_dims_start;
    ls_bit64 *ast_n_dims;
    ls_bit64 *ast_array_size;

    ls_bit64 *type_name_ptrs;
    ls_bit64 *type_name_lens;
    ls_bit64 n_type_names;
    ls_bit64 cap_type_names;

    ls_bit64 *func_req_start;
    ls_bit64 *func_req_count;
    ls_bit64 *req_cond;
    ls_bit64 *req_msg_ptr;
    ls_bit64 *req_msg_len;
    ls_bit64 *req_is_pre;
    ls_bit64 n_reqs;
    ls_bit64 cap_reqs;
    ls_bit64 *req_is_type_form;
    ls_bit64 *req_type_ast;
    ls_bit64 *req_init_ast;
    ls_bit64 *req_name_ptr;
    ls_bit64 *req_name_len;
}
// 扫描一个 or 臂（对齐 C 版 parse_or_chain 单臂结构）
//   返回：1 = 该臂完整且后面不是 or；2 = 该臂后又是 or；0 = 结构非法
ls_bit64 or_arm_scan:(Parser *)p;
ls_bit64 or_chain_to_if:(Parser *)p;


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

    // ★ 2026-12-10：模块搜索目录（--module-dir，可重复，按顺序查找）
    ls_bit64 *module_dirs;       // 目录 ptr 数组
    ls_bit64 *module_dir_lens;   // 目录长度数组
    ls_bit64 n_module_dirs;
    ls_bit64 cap_module_dirs;
}


// ============================================================
// Token SoA getter
// ============================================================
open ls_bit64 get_tok_kind:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_kind;
    return tk[i];
}
open ls_bit64 get_tok_line:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_line;
    return tk[i];
}
open ls_bit64 get_tok_col:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_col;
    return tk[i];
}
open ls_bit64 get_tok_int:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_int;
    return tk[i];
}
open ls_bit64 get_tok_str_ptr:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_str_ptr;
    return tk[i];
}
open ls_bit64 get_tok_str_len:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_str_len;
    return tk[i];
}

// ============================================================
// 关键字识别
// ============================================================


ls_bool is_builtin_type_name:(ls_bit64)sp,len:(ls_bit64)len{
    ls_bit64 _hv1 = as_lit:"ls_bit8";
    or (str_eq:sp,len:len,lit:_hv1,lit_len:7){ return LS_TRUE; };
    ls_bit64 _hv2 = as_lit:"ls_bool";
    or (str_eq:sp,len:len,lit:_hv2,lit_len:7){ return LS_TRUE; };
    ls_bit64 _hv3 = as_lit:"ls_bit16";
    or (str_eq:sp,len:len,lit:_hv3,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv4 = as_lit:"ls_bit32";
    or (str_eq:sp,len:len,lit:_hv4,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv5 = as_lit:"ls_bit64";
    or (str_eq:sp,len:len,lit:_hv5,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv6 = as_lit:"ls_bit8_symbol";
    or (str_eq:sp,len:len,lit:_hv6,lit_len:14){ return LS_TRUE; };
    ls_bit64 _hv7 = as_lit:"ls_bit16_symbol";
    or (str_eq:sp,len:len,lit:_hv7,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv8 = as_lit:"ls_bit32_symbol";
    or (str_eq:sp,len:len,lit:_hv8,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv9 = as_lit:"ls_bit64_symbol";
    or (str_eq:sp,len:len,lit:_hv9,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv10 = as_lit:"ls_bit1_bit8_bit23";
    or (str_eq:sp,len:len,lit:_hv10,lit_len:18){ return LS_TRUE; };
    ls_bit64 _hv11 = as_lit:"ls_bit1_bit11_bit52";
    or (str_eq:sp,len:len,lit:_hv11,lit_len:19){ return LS_TRUE; };
    ls_bit64 _hv12 = as_lit:"ls_bit64_bit64";
    or (str_eq:sp,len:len,lit:_hv12,lit_len:14){ return LS_TRUE; };
    ls_bit64 _hv13 = as_lit:"ls_bit64_size";
    or (str_eq:sp,len:len,lit:_hv13,lit_len:13){ return LS_TRUE; };
    ls_bit64 _hv14 = as_lit:"ls_bit64_symbol_size";
    or (str_eq:sp,len:len,lit:_hv14,lit_len:20){ return LS_TRUE; };
    ls_bit64 _hv15 = as_lit:"ls_bit64_symbol_ptrdiff";
    or (str_eq:sp,len:len,lit:_hv15,lit_len:23){ return LS_TRUE; };
    ls_bit64 _hv16 = as_lit:"ls_bit64_uintptr";
    or (str_eq:sp,len:len,lit:_hv16,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv17 = as_lit:"ls_bit64_uint";
    or (str_eq:sp,len:len,lit:_hv17,lit_len:13){ return LS_TRUE; };   // S8.10 无符号 64 位
    ls_bit64 _hv18 = as_lit:"ls_bit64_symbol_intptr";
    or (str_eq:sp,len:len,lit:_hv18,lit_len:22){ return LS_TRUE; };
    ls_bit64 _hv19 = as_lit:"ls_bit128";
    or (str_eq:sp,len:len,lit:_hv19,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv20 = as_lit:"ls_bit128_symbol";
    or (str_eq:sp,len:len,lit:_hv20,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv21 = as_lit:"ls_bit256";
    or (str_eq:sp,len:len,lit:_hv21,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv22 = as_lit:"ls_bit256_symbol";
    or (str_eq:sp,len:len,lit:_hv22,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv23 = as_lit:"ls_bit512";
    or (str_eq:sp,len:len,lit:_hv23,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv24 = as_lit:"ls_bit512_symbol";
    or (str_eq:sp,len:len,lit:_hv24,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv25 = as_lit:"ls_bit64_bit64";
    or (str_eq:sp,len:len,lit:_hv25,lit_len:14){ return LS_TRUE; };
    return LS_FALSE;
}

// classify_word：根据标识符长度和内容分类
// 参数 n 是标识符长度（字符数），不是 TokenKind
// ============================================================
// 扩容
// ============================================================
// 把字符串字面量转成 ls_bit64 地址（用于需要 ls_bit64 形参的场合）
open ls_bit64 as_lit:(ls_bit8 *)s{
    ls_bit64 v = s;
    return v;
}

// 字符串字面量拷贝：把 src 字面量拷进 dst（ls_memcpy 的 src 形参是 ls_bit64，字面量需此包装）
open ls_bit64 put_str:(ls_bit64)dst,src:(ls_bit8 *)src,n:(ls_bit64)n{
    ls_bit64 sv = src;
    ls_memcpy:dst,src:sv,n:n;
    return 0;
}

open ls_mem * grow_arr:(ls_bit64 *)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_bit64 *np = ls_alloc:new_bytes;
    or (old != 0){
        // ★ 不能用 np[i] = old[i]：old 是「指针参数」，索引取到的是地址而非值
        //   （GCC_ls_bin 对指针形参下标取值生成 address-of 的既有 bug）。
        //   改用 ls_memcpy 做字节拷贝，与 runtime/mem.ls 一致。
        ls_bit64 ov = old;
        ls_bit64 nv = np;
        ls_memcpy(nv, ov, old_bytes);
    };
    return np;
}


// ============================================================
// ★ 2026-12-08 架构A：词法分析委托给 lexer_ls 模块
//   parser 不再自带 tokenize/scan_*/classify_word；
//   构造一个 Lexer（借用 parser 已分配的 tok 数组），调 lexer_ls 的 tokenize，
//   扫描完成后把结果（可能被 realloc 扩容的指针 + 计数 + 错误）回写 Parser。
// ============================================================
open ls_bit64 parser_tokenize:(Parser *)p{
    Lexer *lx = ls_alloc:256;

    lx.src       = p.src;
    lx.src_len   = p.src_len;
    lx.pos       = 0;
    lx.line      = 1;
    lx.col       = 1;

    // 借用 parser 已分配的 token SoA 数组（避免二次分配）
    lx.tok_kind    = p.tok_kind;
    lx.tok_offset  = p.tok_offset;
    lx.tok_line    = p.tok_line;
    lx.tok_col     = p.tok_col;
    lx.tok_int     = p.tok_int;
    lx.tok_str_ptr = p.tok_str_ptr;
    lx.tok_str_len = p.tok_str_len;
    lx.tok_count   = 0;
    lx.tok_cap     = p.tok_cap;
    lx.status      = 0;

    tokenize:lx;

    // 回写（ensure_cap 里的 realloc 可能换了指针）
    p.tok_kind    = lx.tok_kind;
    p.tok_offset  = lx.tok_offset;
    p.tok_line    = lx.tok_line;
    p.tok_col     = lx.tok_col;
    p.tok_int     = lx.tok_int;
    p.tok_str_ptr = lx.tok_str_ptr;
    p.tok_str_len = lx.tok_str_len;
    p.tok_count   = lx.tok_count;
    p.tok_cap     = lx.tok_cap;
    p.status      = lx.status;
    p.err_line    = lx.err_line;
    p.err_col     = lx.err_col;
    p.err_msg_ptr = lx.err_msg_ptr;
    p.err_msg_len = lx.err_msg_len;
    return 0;
}


// ============================================================
// 错误
// ============================================================
ls_bit64 set_error:(Parser *)p,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit8 *)msg_ptr,msg_len:(ls_bit64)msg_len{
    ls_bit64 mp = msg_ptr;
    or (p.status != 0){ return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = mp;
    p.err_msg_len = ls_strlen:mp;
    p.status = 1;
    return 0;
}

// ===== v2.0 hint（sync_v2_hint.py）=====
// v2.0：带「正确写法示例」的报错（C 版 set_error_ex 的 .ls 实现）
//   msg / hint 都是 (ptr, len)；len 传 0 表示「没有 hint」
//   ⚠️ 只在 status == 0 时生效（与 set_error 一致：只记第一个错误）
open ls_bit64 set_error_ex:(Parser *)p,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit8 *)msg_ptr,msg_len:(ls_bit64)msg_len,hint_ptr:(ls_bit64)hint_ptr,hint_len:(ls_bit64)hint_len{
    ls_bit64 mp = msg_ptr;
    ls_bit64 hp = hint_ptr;
    or (p.status != 0){ return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = mp;
    p.err_msg_len = msg_len;
    p.err_hint_ptr = hp;
    p.err_hint_len = hint_len;
    p.status = 1;
    return 0;
}

// ============================================================
// AST 扩容
// ============================================================
ls_bit64 ast_ensure_cap:(Parser *)p{
    or (p.ast_count < p.ast_cap){ return 0; };
    ls_bit64 ncap = p.ast_cap * 2;
    ls_bit64 old_bytes = p.ast_cap * 8;
    ls_bit64 nbytes = ncap * 8;

    p.ast_kind       = grow_arr:(p.ast_kind),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_line       = grow_arr:(p.ast_line),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_col        = grow_arr:(p.ast_col),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_name_ptr   = grow_arr:(p.ast_name_ptr),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_name_len   = grow_arr:(p.ast_name_len),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child1     = grow_arr:(p.ast_child1),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child2     = grow_arr:(p.ast_child2),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child3     = grow_arr:(p.ast_child3),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child4     = grow_arr:(p.ast_child4),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child5     = grow_arr:(p.ast_child5),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_int        = grow_arr:(p.ast_int),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_op         = grow_arr:(p.ast_op),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_flags      = grow_arr:(p.ast_flags),old_bytes:old_bytes,new_bytes:nbytes;

    p.ast_children_start = grow_arr:(p.ast_children_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_children_count = grow_arr:(p.ast_children_count),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_children_cap_per = grow_arr:(p.ast_children_cap_per),old_bytes:old_bytes,new_bytes:nbytes;

    p.ast_array_dims_start = grow_arr:(p.ast_array_dims_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_n_dims = grow_arr:(p.ast_n_dims),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_array_size = grow_arr:(p.ast_array_size),old_bytes:old_bytes,new_bytes:nbytes;

    p.func_req_start = grow_arr:(p.func_req_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.func_req_count = grow_arr:(p.func_req_count),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_cap = ncap;
    return 0;
}

// ============================================================
// AST 节点创建 / 填充
// ============================================================
open ls_bit64 ast_new:(Parser *)p,kind:(ls_bit64)kind,line:(ls_bit64)line,col:(ls_bit64)col{
    ast_ensure_cap:p;
    ls_bit64 kv = kind;
    ls_bit64 id = p.ast_count;
    ls_bit64 ak[] = p.ast_kind;
    ls_bit64 al[] = p.ast_line;
    ls_bit64 ac[] = p.ast_col;
    ls_bit64 anp[] = p.ast_name_ptr;
    ls_bit64 anl[] = p.ast_name_len;
    ls_bit64 a1[] = p.ast_child1;
    ls_bit64 a2[] = p.ast_child2;
    ls_bit64 a3[] = p.ast_child3;
    ls_bit64 a4[] = p.ast_child4;
    ls_bit64 a5[] = p.ast_child5;
    ls_bit64 ai[] = p.ast_int;
    ls_bit64 ao[] = p.ast_op;
    ls_bit64 af[] = p.ast_flags;
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    ls_bit64 acp[] = p.ast_children_cap_per;

    ak[id] = kv;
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

    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 ands[] = p.ast_n_dims;
    ls_bit64 asz[] = p.ast_array_size;
    aads[id] = 0;
    ands[id] = 0;
    asz[id] = 0;


    ls_bit64 frs[] = p.func_req_start;
    ls_bit64 frc[] = p.func_req_count;
    frs[id] = 0;
    frc[id] = 0;

    p.ast_count = id + 1;
    return id;
}

ls_bit64 ast_set_name:(Parser *)p,id:(ls_bit64)id,ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 pv = ptr;
    ls_bit64 anp[] = p.ast_name_ptr;
    ls_bit64 anl[] = p.ast_name_len;
    anp[id] = pv;
    anl[id] = len;
    return 0;
}
open ls_bit64 ast_set_int:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 ai[] = p.ast_int;
    ai[id] = v;
    return 0;
}
ls_bit64 ast_set_op:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 vv = v;
    ls_bit64 ao[] = p.ast_op;
    ao[id] = vv;
    return 0;
}
open ls_bit64 ast_set_flags:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 af[] = p.ast_flags;
    af[id] = v;
    return 0;
}
// ============================================================
// AST 数组维度读写
// ============================================================

// 设置节点第 k 维大小（k = 0..7）
// 如果块未分配，分配 64 字节并清零
ls_bit64 ast_set_array_dim:(Parser *)p,id:(ls_bit64)id,k:(ls_bit64)k,v:(ls_bit64)v{
    or (k < 0 || k >= 8){ return 0; };

    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 block = aads[id];
    or (block == 0){
        ls_mem *np = ls_alloc:64;
        block = np;
        aads[id] = block;
        // 初始化 8 个 0
        ls_bit64 barr[] = block;
        ls_bit64 i = 0;
        loop (; i < 8 ; ; ;){
            barr[i] = 0;
            i = i + 1;
        };
    };

    ls_bit64 barr_2[] = block;
    barr_2[k] = v;
    return 0;
}

// 设置维度数
ls_bit64 ast_set_n_dims:(Parser *)p,id:(ls_bit64)id,n:(ls_bit64)n{
    ls_bit64 ands[] = p.ast_n_dims;
    ands[id] = n;
    return 0;
}

// 设置 array_size（各维乘积）
ls_bit64 ast_set_array_size:(Parser *)p,id:(ls_bit64)id,sz:(ls_bit64)sz{
    ls_bit64 asz[] = p.ast_array_size;
    asz[id] = sz;
    return 0;
}

// 读维度数
open ls_bit64_size ast_get_n_dims:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 ands[] = p.ast_n_dims;
    return ands[id];
}

// 读第 k 维大小
open ls_bit64_size ast_get_array_dim:(Parser *)p,id:(ls_bit64)id,k:(ls_bit64)k{
    or (k < 0 || k >= 8){ return 0; };
    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 block = aads[id];
    or (block == 0){ return 0; };
    ls_bit64 barr[] = block;
    return barr[k];
}

// 读 array_size
open ls_bit64_size ast_get_array_size:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 asz[] = p.ast_array_size;
    return asz[id];
}

// 设置节点的数组维度：
//   n_dims：维度数（0 = 非数组，1-8）
//   dims[]：各维大小
//   array_size：各维乘积
ls_bit64 ast_set_array_dims:(Parser *)p,id:(ls_bit64)id,n_dims:(ls_bit64)n_dims,dims:(ls_bit64 *)dims,array_size:(ls_bit64)array_size{
    or (n_dims < 0 || n_dims > 8){ return 0; };

    or (n_dims == 0){
        // 非数组：不分配块
        ls_bit64 aads[] = p.ast_array_dims_start;
        ls_bit64 ands[] = p.ast_n_dims;
        ls_bit64 asz[] = p.ast_array_size;
        aads[id] = 0;
        ands[id] = 0;
        asz[id] = 0;
        return 0;
    };

    // 分配 8 * 8 字节块
    ls_mem *np = ls_alloc:64;
    ls_bit64 block[] = np;
    ls_bit64 i = 0;
    loop (; i < 8 ; ; ;){
        ls_bit64 v = 0;
        or (i < n_dims){
            ls_bit64 dims_i[] = dims;
            v = dims_i[i];
        };
        block[i] = v;
        i = i + 1;
    };

    ls_bit64 aads_e[] = p.ast_array_dims_start;
    ls_bit64 ands_e[] = p.ast_n_dims;
    ls_bit64 asz_e[] = p.ast_array_size;
    aads_e[id] = block;
    ands_e[id] = n_dims;
    asz_e[id] = array_size;
    return 0;
}


open ls_bit64 ast_set_child1:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a1[] = p.ast_child1;
    a1[id] = c;
    return 0;
}
open ls_bit64 ast_set_child2:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a2[] = p.ast_child2;
    a2[id] = c;
    return 0;
}
open ls_bit64 ast_set_child3:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a3[] = p.ast_child3;
    a3[id] = c;
    return 0;
}
open ls_bit64 ast_set_child4:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a4[] = p.ast_child4;
    a4[id] = c;
    return 0;
}
open ls_bit64 get_ast_child3:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child3;
    return a[id];
}
open ls_bit64 get_ast_child4:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child4;
    return a[id];
}
open ls_bit64 ast_set_child5:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a5[] = p.ast_child5;
    a5[id] = c;
    return 0;
}
open ls_bit64 get_ast_child5:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child5;
    return a[id];
}
open ls_bit64 ast_add_child:(Parser *)p,id:(ls_bit64)id,child:(ls_bit64)child{
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    ls_bit64 acp[] = p.ast_children_cap_per;

    or (acp[id] == 0){
        ls_mem *np = ls_alloc:64;
        acs[id] = np;
        acp[id] = 8;
    };

    or (acc[id] >= acp[id]){
        ls_bit64 new_cap = acp[id] * 2;
        ls_bit64 np2 = ls_alloc:(new_cap * 8);
        ls_memcpy:np2,src:(acs[id]),n:(acc[id] * 8);
        acs[id] = np2;
        acp[id] = new_cap;
    };

    ls_bit64 ptr[] = acs[id];
    ptr[acc[id]] = child;
    acc[id] = acc[id] + 1;
    return 0;
}

open ls_bit64 ast_child:(Parser *)p,id:(ls_bit64)id,i:(ls_bit64)i{
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    or (i >= acc[id]){ return 0; };
    ls_bit64 ptr[] = acs[id];
    return ptr[i];
}
open ls_bit64_size ast_child_count:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 acc[] = p.ast_children_count;
    return acc[id];
}

// ============================================================
// AST getter
// ============================================================
open ls_bit64 get_ast_kind:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_kind;
    return a[id];
}
open ls_bit64 get_ast_name_ptr:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_name_ptr;
    return a[id];
}
open ls_bit64_size get_ast_name_len:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_name_len;
    return a[id];
}
open ls_bit64 get_ast_child1:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child1;
    return a[id];
}
open ls_bit64 get_ast_child2:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child2;
    return a[id];
}
open ls_bit64 get_ast_int:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_int;
    return a[id];
}
open ls_bit64 get_ast_op:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_op;
    return a[id];
}
open ls_bit64 get_ast_flags:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_flags;
    return a[id];
}

// ============================================================
// Token 当前 / 前进
// ============================================================
open ls_bit64 cur_kind:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return TOK_EOF; };
    return get_tok_kind:p,i:(p.tok_pos);
}
open ls_bit64 cur_line:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_line:p,i:(p.tok_pos);
}
open ls_bit64 cur_col:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_col:p,i:(p.tok_pos);
}
ls_bit64 cur_int:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_int:p,i:(p.tok_pos);
}
ls_bit64 cur_str_ptr:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };

    return get_tok_str_ptr:p,i:(p.tok_pos);
}
ls_bit64_size cur_str_len:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_str_len:p,i:(p.tok_pos);
}
open ls_bit64 peek_kind:(Parser *)p,off:(ls_bit64)off{
    ls_bit64 idx = p.tok_pos + off;
    or (idx >= p.tok_count){ return TOK_EOF; };
    return get_tok_kind:p,i:idx;
}
// 模块级变量声明判定（对齐 C 版 parser.c peek_is_var_decl，2026-12-08 从 sema 归位）
open ls_bool peek_is_var_decl:(Parser *)p{
    ls_bit64 k1 = peek_kind:p,off:1;
    or (k1 == TOK_STAR) {
        ls_bit64 off = 1;
        loop (; (peek_kind:p,off:off) == TOK_STAR ; ; ;) { off = off + 1; };
        ls_bit64 nmk = peek_kind:p,off:off;
        or (nmk == TOK_IDENT) {
            ls_bit64 sfx = peek_kind:p,off:(off + 1);
            or (sfx == TOK_LBRACKET || sfx == TOK_ASSIGN || sfx == TOK_SEMI || sfx == TOK_COMMA) {
                return LS_TRUE;
            };
        };
        return LS_FALSE;
    };
    or (k1 != TOK_IDENT) { return LS_FALSE; };
    ls_bit64 after = peek_kind:p,off:2;
    or (after == TOK_LPAREN) { return LS_FALSE; };
    or (after == TOK_LBRACKET) { return LS_TRUE; };
    or (after == TOK_ASSIGN) { return LS_TRUE; };
    or (after == TOK_SEMI) { return LS_TRUE; };
    or (after == TOK_COMMA) { return LS_TRUE; };
    return LS_FALSE;
}

// token 是否算术/比较/位运算符（2026-12-08 从 sema 归位，原名 sema_tok_is_arith）
open ls_bool tok_is_arith:(ls_bit64)k{
    or (k == TOK_PLUS) { return LS_TRUE; };
    or (k == TOK_MINUS) { return LS_TRUE; };
    or (k == TOK_STAR) { return LS_TRUE; };
    or (k == TOK_SLASH) { return LS_TRUE; };
    or (k == TOK_PERCENT) { return LS_TRUE; };
    or (k == TOK_EQ) { return LS_TRUE; };
    or (k == TOK_NE) { return LS_TRUE; };
    or (k == TOK_LT) { return LS_TRUE; };
    or (k == TOK_GT) { return LS_TRUE; };
    or (k == TOK_LE) { return LS_TRUE; };
    or (k == TOK_GE) { return LS_TRUE; };
    or (k == TOK_AMP) { return LS_TRUE; };
    or (k == TOK_PIPE) { return LS_TRUE; };
    or (k == TOK_CARET) { return LS_TRUE; };
    or (k == TOK_SHL) { return LS_TRUE; };
    or (k == TOK_SHR) { return LS_TRUE; };
    return LS_FALSE;
}

open ls_bit64 advance:(Parser *)p{
    or (p.tok_pos < p.tok_count){ p.tok_pos = p.tok_pos + 1; };
    return 0;
}
open ls_bit64 expect:(Parser *)p,kind:(ls_bit64)kind,msg:(ls_bit8 *)msg,msglen:(ls_bit64)msglen{
    ls_bit64 msgv = msg;
    ls_bit64 kindv = kind;
    or ((cur_kind:p)!= kind){
        ls_bit64 _hv26 = cur_line:p;
        ls_bit64 _hv27 = cur_col:p;
        set_error:p,line:_hv26,col:_hv27,msg_ptr:msg,msg_len:msglen;
        return 0;
    };
    advance:p;
    return 1;
}

// ============================================================
// 表达式解析（前置声明）
// ============================================================
ls_bit64 parse_assignment:(Parser *)p;
ls_bit64 parse_logic_or:(Parser *)p;
ls_bit64 parse_logic_and:(Parser *)p;
ls_bit64 parse_bit_or:(Parser *)p;
ls_bit64 parse_bit_xor:(Parser *)p;
ls_bit64 parse_bit_and:(Parser *)p;
ls_bit64 parse_equality:(Parser *)p;
ls_bit64 parse_comparison:(Parser *)p;
ls_bit64 parse_shift:(Parser *)p;
ls_bit64 parse_additive:(Parser *)p;
ls_bit64 parse_multiplicative:(Parser *)p;
ls_bit64 parse_unary:(Parser *)p;
ls_bit64 parse_postfix:(Parser *)p;
ls_bit64 parse_primary:(Parser *)p;
ls_bit64 parse_call:(Parser *)p,callee:(ls_bit64)callee;
ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee;
ls_bit64 parse_type:(Parser *)p;

ls_bit64 parse_int_lit:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 v = cur_int:p;
    advance:p;
    ls_bit64 id = ast_new:p,kind:AST_INT_LIT,line:line,col:col;
    ast_set_int:p,id:id,v:v;
    return id;
}

ls_bit64 parse_ident_node:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 ptr = cur_str_ptr:p;
    ls_bit64 len = cur_str_len:p;
    advance:p;
    ls_bit64 id = ast_new:p,kind:AST_IDENT,line:line,col:col;
    ast_set_name:p,id:id,ptr:ptr,len:len;
    return id;
}

open ls_bit64 parse_expr:(Parser *)p{
    return parse_assignment:p;
}

ls_bit64 parse_assignment:(Parser *)p{
    ls_bit64 lhs = parse_logic_or:p;
    or (lhs == 0){ return 0; };
    ls_bit64 k = cur_kind:p;
    AstOp op = AST_OP_NONE;
    or (k == TOK_ASSIGN){ op = AST_OP_ASSIGN; };
    or (k == TOK_PLUS_ASSIGN){ op = AST_OP_ADD_ASSIGN; };
    or (k == TOK_MINUS_ASSIGN){ op = AST_OP_SUB_ASSIGN; };
    or (k == TOK_STAR_ASSIGN){ op = AST_OP_MUL_ASSIGN; };
    or (k == TOK_SLASH_ASSIGN){ op = AST_OP_DIV_ASSIGN; };
    or (k == TOK_PERCENT_ASSIGN){ op = AST_OP_MOD_ASSIGN; };
    or (k == TOK_AMP_ASSIGN){ op = AST_OP_AND_ASSIGN; };
    or (k == TOK_PIPE_ASSIGN){ op = AST_OP_OR_ASSIGN; };
    or (k == TOK_CARET_ASSIGN){ op = AST_OP_XOR_ASSIGN; };
    or (k == TOK_SHL_ASSIGN){ op = AST_OP_SHL_ASSIGN; };
    or (k == TOK_SHR_ASSIGN){ op = AST_OP_SHR_ASSIGN; };
    or (op == 0){ return lhs; };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    ls_bit64 rhs = parse_assignment:p;
    or (rhs == 0){ return 0; };
    ls_bit64 nid = ast_new:p,kind:AST_ASSIGN,line:line,col:col;
    ast_set_op:p,id:nid,v:op;
    ast_set_child1:p,id:nid,c:lhs;
    ast_set_child2:p,id:nid,c:rhs;
    return nid;
}

ls_bit64 parse_logic_or:(Parser *)p{
    ls_bit64 lhs = parse_logic_and:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_OR){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_logic_and:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_LOR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_logic_and:(Parser *)p{
    ls_bit64 lhs = parse_bit_or:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_AND){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_or:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_LAND;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_or:(Parser *)p{
    ls_bit64 lhs = parse_bit_xor:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_PIPE){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_xor:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_OR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_xor:(Parser *)p{
    ls_bit64 lhs = parse_bit_and:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_CARET){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_and:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_XOR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_and:(Parser *)p{
    ls_bit64 lhs = parse_equality:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_AMP){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_equality:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_AND;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_equality:(Parser *)p{
    ls_bit64 lhs = parse_comparison:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        AstOp op = AST_OP_NONE;
        or (k == TOK_EQ){ op = AST_OP_EQ; };
        or (k == TOK_NE){ op = AST_OP_NE; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_comparison:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_comparison:(Parser *)p{
    ls_bit64 lhs = parse_shift:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        AstOp op = AST_OP_NONE;
        or (k == TOK_LT){ op = AST_OP_LT; };
        or (k == TOK_GT){ op = AST_OP_GT; };
        or (k == TOK_LE){ op = AST_OP_LE; };
        or (k == TOK_GE){ op = AST_OP_GE; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_shift:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_shift:(Parser *)p{
    ls_bit64 lhs = parse_additive:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        AstOp op = AST_OP_NONE;
        or (k == TOK_SHL){ op = AST_OP_SHL; };
        or (k == TOK_SHR){ op = AST_OP_SHR; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_additive:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_additive:(Parser *)p{
    ls_bit64 lhs = parse_multiplicative:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        AstOp op = AST_OP_NONE;
        or (k == TOK_PLUS){ op = AST_OP_ADD; };
        or (k == TOK_MINUS){ op = AST_OP_SUB; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_multiplicative:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_multiplicative:(Parser *)p{
    ls_bit64 lhs = parse_unary:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        AstOp op = AST_OP_NONE;
        or (k == TOK_STAR){op = AST_OP_MUL;};
        or (k == TOK_SLASH){ op = AST_OP_DIV; };
        or (k == TOK_PERCENT){ op = AST_OP_MOD; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_unary:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_unary:(Parser *)p{
    ls_bit64 k = cur_kind:p;

    /* 一元负号 -x */
    or (k == TOK_MINUS){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 operand = parse_unary:p;
        or (operand == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_UNARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_NEG;
        ast_set_child1:p,id:nid,c:operand;
        return nid;
    };

    /* 逻辑非 !x */
    or (k == TOK_NOT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        ls_bit64 operand_2 = parse_unary:p;
        or (operand_2 == 0){ return 0; };
        ls_bit64 nid_2 = ast_new:p,kind:AST_UNARY,line:line_2,col:col_2;
        ast_set_op:p,id:nid_2,v:AST_OP_LNOT;
        ast_set_child1:p,id:nid_2,c:operand_2;
        return nid_2;
    };

    /* 按位取反 ~x */
    or (k == TOK_TILDE){
        ls_bit64 line_3 = cur_line:p;
        ls_bit64 col_3 = cur_col:p;
        advance:p;
        ls_bit64 operand_3 = parse_unary:p;
        or (operand_3 == 0){ return 0; };
        ls_bit64 nid_3 = ast_new:p,kind:AST_UNARY,line:line_3,col:col_3;
        ast_set_op:p,id:nid_3,v:AST_OP_NOT;
        ast_set_child1:p,id:nid_3,c:operand_3;
        return nid_3;
    };

    /* 解引用 *p：* 后必须紧贴变量名 */
    or (k == TOK_STAR){
        ls_bit64 line_4 = cur_line:p;
        ls_bit64 col_4 = cur_col:p;
        advance:p;
        ls_bit64 operand_4 = parse_unary:p;
        or (operand_4 == 0){ return 0; };
        ls_bit64 nid_4 = ast_new:p,kind:AST_DEREF,line:line_4,col:col_4;
        ast_set_child1:p,id:nid_4,c:operand_4;
        return nid_4;
    };

    /* 取地址 &x */
    or (k == TOK_AMP){
        ls_bit64 line_5 = cur_line:p;
        ls_bit64 col_5 = cur_col:p;
        advance:p;
        ls_bit64 operand_5 = parse_unary:p;
        or (operand_5 == 0){ return 0; };
        ls_bit64 nid_5 = ast_new:p,kind:AST_ADDR,line:line_5,col:col_5;
        ast_set_child1:p,id:nid_5,c:operand_5;
        return nid_5;
    };

    /* sizeof(T)—— 2026-11-17 新增，与 C 侧 / 生产侧一致 */
    or (k == TOK_KW_SIZEOF){
        ls_bit64 line_6 = cur_line:p;
        ls_bit64 col_6 = cur_col:p;
        advance:p;
        or ((cur_kind:p)!= TOK_LPAREN){
            ls_bit64 _hv28 = cur_line:p;
            ls_bit64 _hv29 = cur_col:p;
            ls_bit8 * _hv30 = "sizeof 后必须跟 '(' ，形如 sizeof(ls_bit64)";
            set_error:p,line:_hv28,col:_hv29,msg_ptr:_hv30,msg_len:44;
            return 0;
        };
        advance:p;
        ls_bit64 ttype = parse_type:p;
        or (ttype == 0){ return 0; };
        or ((cur_kind:p)!= TOK_RPAREN){
            ls_bit64 _hv31 = cur_line:p;
            ls_bit64 _hv32 = cur_col:p;
            set_error:p,line:_hv31,col:_hv32,msg_ptr:"sizeof(...)缺右括号 ')'",msg_len:26;
            return 0;
        };
        advance:p;
        ls_bit64 nid_6 = ast_new:p,kind:AST_SIZE_OF,line:line_6,col:col_6;
        ast_set_child1:p,id:nid_6,c:ttype;
        return nid_6;
    };

    return parse_postfix:p;
}

ls_bit64 parse_postfix:(Parser *)p{
    ls_bit64 e = parse_primary:p;
    or (e == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        or (k == TOK_DOT){   /* . */
            ls_bit64 line = cur_line:p;
            ls_bit64 col = cur_col:p;
            advance:p;
            or ((cur_kind:p)!= TOK_IDENT){
                ls_bit64 _hv33 = cur_line:p;
                ls_bit64 _hv34 = cur_col:p;
                set_error:p,line:_hv33,col:_hv34,msg_ptr:"expected field name",msg_len:19;
                return 0;
            };
            ls_bit64 field_ptr = cur_str_ptr:p;
            ls_bit64_size field_len = cur_str_len:p;
            advance:p;
            ls_bit64 mid = ast_new:p,kind:AST_MEMBER_ACCESS,line:line,col:col;
            ast_set_child1:p,id:mid,c:e;
            ast_set_name:p,id:mid,ptr:field_ptr,len:field_len;
            e = mid;
        };
        or (k == TOK_LBRACKET){   /* [ */
            ls_bit64 line_2 = cur_line:p;
            ls_bit64 col_2 = cur_col:p;
            advance:p;
            ls_bit64 idx = parse_expr:p;
            or (idx == 0){ return 0; };
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
            ls_bit64 sid = ast_new:p,kind:AST_ARRAY_SUBSCRIPT,line:line_2,col:col_2;
            ast_set_child1:p,id:sid,c:e;
            ast_set_child2:p,id:sid,c:idx;
            e = sid;
        };
        or (k != TOK_DOT && k != TOK_LBRACKET){ loopStop; };
    };
    return e;
}

ls_bit64 parse_call:(Parser *)p,callee:(ls_bit64)callee{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    ls_bit64 cid = ast_new:p,kind:AST_CALL,line:line,col:col;
    ast_set_child1:p,id:cid,c:callee;
    loop (; ; ; ;){
        or ((cur_kind:p)== TOK_RPAREN || (cur_kind:p)== TOK_EOF){ loopStop; };
        ls_bit64 a = parse_expr:p;
        or (a == 0){ return 0; };
        ast_add_child:p,id:cid,child:a;
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
    };
    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:11;
    return cid;
}

// 函数名 f:实参,标签:实参 -- 连山绑定式调用
// 首个 token 为冒号，实参写法：
//     - 裸表达式 f:3,str:b        （规范写法）
//     - 括号包裹 f:x,b:(1+2)    （兼容写法，一律剥括号）
//   裸写法以 IDENT ':' 开头 → 按标签处理（即 advance 两次）
//   嵌套调用必须带括号 f:(g:c)；f:g:c 会把 g: 当标签
ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 cid = ast_new:p,kind:AST_CALL,line:line,col:col;
    advance:p;                      // ':'
    ast_set_child1:p,id:cid,c:callee;
    /* ★ 2026-12-10：绑定式调用标记（flags bit1 = 2），供调用实参数量/名称校验 */
    ls_bit64 _cf0 = get_ast_flags:p,id:cid;
    ast_set_flags:p,id:cid,v:(_cf0 + 2);
    or ((cur_kind:p)== TOK_SEMI){ return cid; };
    or ((cur_kind:p)== TOK_RPAREN){ return cid; };
    loop (; ; ; ;){
        // 标签剥离：IDENT ':' 开头一律当标签
        ls_bit64 cur_lbl = 0;
        ls_bit64 cur_lbl_len = 0;
        or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){
            cur_lbl = cur_str_ptr:p;
            cur_lbl_len = cur_str_len:p;
            advance:p;
            advance:p;
        };
        ls_bit64 a = 0;
        ls_bit64 arg_sl = cur_line:p;
        ls_bit64 arg_sc = cur_col:p;
        or ((cur_kind:p)== TOK_LPAREN){
            // 括号包裹：剥 '(' parse_expr 剥 ')'
            advance:p;
            arg_sl = cur_line:p;
            arg_sc = cur_col:p;
            a = parse_expr:p;
            or (a == 0){ return 0; };
            or ((cur_kind:p) != TOK_RPAREN){
                ls_bit64 el = cur_line:p;
                ls_bit64 ec = cur_col:p;
                ls_bit64 _hvX = as_lit:"";
                set_error_ex:p,line:el,col:ec,msg_ptr:"实参括号不匹配",msg_len:21,hint_ptr:_hvX,hint_len:0;
                return 0;
            };
            advance:p;
        };
        or (a == 0){
            a = parse_unary:p;
            or (a == 0){ return 0; };
            ls_bit64 _ck_ar = cur_kind:p;
            or ((tok_is_arith:_ck_ar) == LS_TRUE){
                ls_bit64 al2 = cur_line:p;
                ls_bit64 ac2 = cur_col:p;
                ls_mem *_armsg = as_lit:"运算的变量需要加 `()`";
                set_error_ex:p,line:al2,col:ac2,msg_ptr:_armsg,msg_len:29,hint_ptr:0,hint_len:0;
                return 0;
            };
        };
        or ((get_ast_kind:p,id:a) == AST_CALL){
            ls_mem *_cm2 = as_lit:"实参中不允许调用函数：被调函数的实参不能是函数调用";
            set_error_ex:p,line:arg_sl,col:arg_sc,msg_ptr:_cm2,msg_len:75,hint_ptr:0,hint_len:0;
            return 0;
        };
        ast_add_child:p,id:cid,child:a;
        /* 记本实参的标签名 ptr（0=无标签）。
         * ★ 2026-12-10 修复：标签不能存 child2 —— 实参可能是 SUBSCRIPT/BINARY/ASSIGN
         *   等「child2 已是语义子节点」的节点，存标签会踩坏下标/右操作数（跨模块数组下标
         *   LOOKUP 失败的根因）。改存 child4（标签名）+ child5（标签长度），
         *   实参节点类型（IDENT/INT/FLOAT/SUBSCRIPT/BINARY/UNARY/MEMBER）均不占用 child4/5。 */
        or (cur_lbl != 0){
            ast_set_child4:p,id:a,c:cur_lbl;
            ast_set_child5:p,id:a,c:cur_lbl_len;
        };
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
        or ((cur_kind:p)!= TOK_COMMA){
            // 无逗号：下一个 token 不是标签开头则结束
            or ((cur_kind:p)== TOK_SEMI){ loopStop; };
            or ((cur_kind:p)== TOK_RPAREN){ loopStop; };
            or ((cur_kind:p)== TOK_RBRACE){ loopStop; };
            // 否则继续（下一个标签式实参）
        };
    };
    return cid;
}

// v3.0：@fun(cond)调用点契约
//   AST_CALL_CONTRACT（函数协议 @名(传参列表)）
//     child1 = AST_IDENT（被调函数名）
//     child2 = AST_BLOCK（传参列表），ast_int = 传参个数
//     flags bit 11 (2048)= 传参中有表达式（全无 → 打印 + 穿透）
// 传参是否「有表达式」：IDENT/字面量/下标/成员/解引用/强转 视为无表达式
open ls_bit64 arg_has_expr:(Parser *)p,arg_id:(ls_bit64)arg_id{
    or (arg_id == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:arg_id;
    or (k == AST_IDENT){ return 0; };
    or (k == AST_INT_LIT){ return 0; };
    or (k == AST_FLOAT_LIT){ return 0; };
    or (k == AST_STRING_LIT){ return 0; };
    or (k == AST_ARRAY_SUBSCRIPT){ return 0; };
    or (k == AST_MEMBER_ACCESS){ return 0; };
    or (k == AST_DEREF){ return 0; };
    or (k == AST_CAST){ return 0; };
    return 1;
}

// ------------------------------------------------------------
// ============================================================
// ★ 2026-12-08：@ 契约语法整体废弃，与 sema 对齐
//   改用 ENSURE:(条件) 返回契约 / REQUIRE:(条件) 传参契约
//   旧写法 @(...) / @f(...) 一律报错引导
// ============================================================
ls_bit64 at_deprecated:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 _al247 = as_lit:"@ 契约语法已废弃，请改用 ENSURE: / REQUIRE:";
    ls_bit64 _al248 = as_lit:"返回契约写 ENSURE:(条件) T f:(...)，传参契约写 f:(REQUIRE:(条件) T*)a；旧写法 @(...) / @f(...) 一律不再支持";
    ls_bit64 _hv369 = ls_strlen:_al247;
    ls_bit64 _hv370 = ls_strlen:_al248;
    set_error_ex:p,line:line,col:col,msg_ptr:"@ 契约语法已废弃，请改用 ENSURE: / REQUIRE:",msg_len:_hv369,hint_ptr:_al248,hint_len:_hv370;
    return 0;
}

// 以下 4 个入口保留声明（调用方仍可能引用），统一转 at_deprecated 报错
ls_bit64 parse_at_cond:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_contract_var:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_contract_return:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_call_contract:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_primary:(Parser *)p{
    ls_bit64 k = cur_kind:p;

    /* v3.1：@ 三路分派
     *   @(P) → 谓词（只能出现在 return / 变量声明里，走到这里就是错）
     *   @名字(    → 函数契约
     *   其它      → 报错 */
    or (k == TOK_AT){
        or ((peek_kind:p,off:1)== TOK_LPAREN){
            ls_bit64 _al12 = as_lit:"正确写法：T x = @(条件)(初值);";
            ls_bit64 _bv17 = cur_line:p;
            ls_bit64 _bv18 = cur_col:p;
            set_error_ex:p,line:_bv17,col:_bv18,msg_ptr:"语句级的 @(条件)不成立：变量契约必须写在变量声明里",msg_len:74,hint_ptr:_al12,hint_len:39;
            return 0;
        };
        or ((peek_kind:p,off:2)== TOK_LPAREN){ return parse_call_contract:p; };
        ls_bit64 _al13 = as_lit:"正确写法：return @(条件);";
        ls_bit64 _bv19 = cur_line:p;
        ls_bit64 _bv20 = cur_col:p;
        set_error_ex:p,line:_bv19,col:_bv20,msg_ptr:"返回契约只能在 return 之后出现",msg_len:41,hint_ptr:_al13,hint_len:32;
        return 0;
    };

    or (k == TOK_INT_LIT){ return parse_int_lit:p; };

    or (k == TOK_STRING_LIT){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        ls_bit64 sptr = cur_str_ptr:p;
        ls_bit64 slen = cur_str_len:p;
        advance:p;
        ls_bit64 nid = ast_new:p,kind:AST_STRING_LIT,line:line,col:col;
        ast_set_name:p,id:nid,ptr:sptr,len:slen;
        return nid;
    };

    or (k == TOK_FLOAT_LIT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        ls_bit64 sptr_2 = cur_str_ptr:p;
        ls_bit64 slen_2 = cur_str_len:p;
        advance:p;
        ls_bit64 nid_2 = ast_new:p,kind:AST_FLOAT_LIT,line:line_2,col:col_2;
        ast_set_name:p,id:nid_2,ptr:sptr_2,len:slen_2;
        return nid_2;
    };

    or (k == TOK_IDENT){
        ls_bit64 id = parse_ident_node:p;
        or ((cur_kind:p)== TOK_LPAREN){ return parse_call:p,callee:id; };
        or ((cur_kind:p)== TOK_COLON){ return parse_call_colon:p,callee:id; };
        return id;
    };
    or (k == TOK_LPAREN){
        // ===== 显式强转 (T)expr —— 对齐 C 的 (int64_t)x =====
        // 判据："( IDENT " 且 IDENT 是内置类型名
        //      ")" 后面紧跟表达式起始 → 强转；否则普通括号表达式
        ls_bit64 is_cast = 0;
        ls_bit64 cast_is_ptr = 0;
        or ((peek_kind:p,off:1)== TOK_IDENT){
            ls_bit64 ti = p.tok_pos + 1;
            ls_bit64 tptr = get_tok_str_ptr:p,i:ti;
            ls_bit64 tlen = get_tok_str_len:p,i:ti;
            or ((is_builtin_type_name:tptr,len:tlen)== LS_TRUE){
                is_cast = 1;
                or ((peek_kind:p,off:2)== TOK_STAR){ cast_is_ptr = 1; };
            };
        };

        or (is_cast == 1){
            ls_bit64 cline = cur_line:p;
            ls_bit64 ccol  = cur_col:p;
            advance:p;                     // (
            ls_bit64 ti2 = p.tok_pos;
            ls_bit64 tptr2 = get_tok_str_ptr:p,i:ti2;
            ls_bit64 tlen2 = get_tok_str_len:p,i:ti2;
            advance:p;                     // IDENT
            or (cast_is_ptr == 1){ advance:p; };   // *
            or ((cur_kind:p)!= TOK_RPAREN){
                ls_bit64 _bv21 = cur_line:p;
                ls_bit64 _bv22 = cur_col:p;
                set_error:p,line:_bv21,col:_bv22,msg_ptr:"强转缺少 ')'",msg_len:16;
                return 0;
            };
            advance:p;                     // )

            // ")" 后面必须是表达式起始
            ls_bit64 nk = cur_kind:p;
            ls_bit64 starts = 0;
            or (nk == TOK_IDENT || nk == TOK_INT_LIT || nk == TOK_FLOAT_LIT ||
                nk == TOK_STRING_LIT || nk == TOK_LPAREN || nk == TOK_MINUS ||
                nk == TOK_NOT || nk == TOK_TILDE || nk == TOK_PLUS){ starts = 1; };
            or (starts == 0){
                ls_bit64 _bv23 = cur_line:p;
                ls_bit64 _bv24 = cur_col:p;
                set_error:p,line:_bv23,col:_bv24,msg_ptr:"强转后缺少表达式",msg_len:24;
                return 0;
            };

            ls_bit64 operand = parse_unary:p;
            or (operand == 0){ return 0; };
            ls_bit64 nid_3 = ast_new:p,kind:AST_CAST,line:cline,col:ccol;
            ls_bit64 np[] = p.ast_name_ptr;
            ls_bit64 nl[] = p.ast_name_len;
            np[nid_3] = tptr2;
            nl[nid_3] = tlen2;
            ast_set_int:p,id:nid_3,v:cast_is_ptr;   // ast_int 存 is_ptr
            ast_set_child1:p,id:nid_3,c:operand;
            return nid_3;
        };

        advance:p;
        ls_bit64 e = parse_expr:p;
        expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:11;
        return e;
    };
    ls_bit64 _bv25 = cur_line:p;
    ls_bit64 _bv26 = cur_col:p;
    set_error:p,line:_bv25,col:_bv26,msg_ptr:"expected expression语法错误",msg_len:31;
    return 0;
}

// ============================================================
// 类型解析
// ============================================================
ls_bit64 parse_type:(Parser *)p{

    ls_bit64 t = cur_kind:p;

    /* const 前缀（唯一合法位置） */
    ls_bit64 is_const = 0;
    or (t == TOK_KW_CONST){
        advance:p;
        is_const = 1;
        t = cur_kind:p;
    };

    /* void / ls_void：不能有 * 和 const */
    or (t == TOK_KW_VOID){
        or (is_const == 1){
            ls_bit64 _bv27 = cur_line:p;
            ls_bit64 _bv28 = cur_col:p;
            set_error:p,line:_bv27,col:_bv28,msg_ptr:"void/ls_void 不能有 const",msg_len:28;
            return 0;
        };
        advance:p;
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        ls_bit64 tid = ast_new:p,kind:AST_TYPE,line:line,col:col;
        ls_bit64 _al14 = as_lit:"ls_void";
        ast_set_name:p,id:tid,ptr:_al14,len:7;
        or ((cur_kind:p)== TOK_STAR){
            ls_bit8 * _al15 = "void/ls_void 不能有指针";
            ls_bit64 _bv29 = cur_line:p;
            ls_bit64 _bv30 = cur_col:p;
            set_error:p,line:_bv29,col:_bv30,msg_ptr:_al15,msg_len:28;
            return 0;
        };
        or ((cur_kind:p)== TOK_LBRACKET){
            ls_bit8 * _al16 = "void/ls_void 不能是数组";
            ls_bit64 _bv31 = cur_line:p;
            ls_bit64 _bv32 = cur_col:p;
            set_error:p,line:_bv31,col:_bv32,msg_ptr:_al16,msg_len:28;
            return 0;
        };
        return tid;
    };

    /* ls_mem：至少一个 * */
    or (t == TOK_KW_LS_MEM){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        ls_bit64 tid_2 = ast_new:p,kind:AST_TYPE,line:line_2,col:col_2;
        ls_bit64 _al17 = as_lit:"ls_mem";
        ast_set_name:p,id:tid_2,ptr:_al17,len:6;
        ls_bit64 flags = 0;
        or (is_const == 1){ flags = flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
        ls_bit64 depth = 0;

        loop (; (cur_kind:p)== TOK_STAR ; ; ;){
            advance:p;
            depth = depth + 1;
        };
        or (depth == 0){
            ls_bit8 * _al18 = "ls_mem 后必须跟至少一个 '*'";
            set_error:p,line:line_2,col:col_2,msg_ptr:_al18,msg_len:35;
            return 0;
        };
        ast_set_flags:p,id:tid_2,v:(flags + depth);   // ← ptr_depth 在 bit 0-3
        return tid_2;
    };

    or (t != TOK_IDENT){
        ls_bit64 _bv33 = cur_line:p;
        ls_bit64 _bv34 = cur_col:p;
        set_error:p,line:_bv33,col:_bv34,msg_ptr:"expected type name",msg_len:17;
        return 0;
    };
    ls_bit64 line_3 = cur_line:p;
    ls_bit64 col_3 = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;
    ls_bit64 tid_3 = ast_new:p,kind:AST_TYPE,line:line_3,col:col_3;
    ast_set_name:p,id:tid_3,ptr:name_ptr,len:name_len;
    ls_bit64 base_flags = 0;
    or (is_const == 1){ base_flags = base_flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
    ast_set_flags:p,id:tid_3,v:base_flags;

    /* 禁止 const 出现在类型名后 */
    or ((cur_kind:p)== TOK_KW_CONST){
        ls_bit8 * _al19 = "const 必须出现在声明第一位（'const T ...'），不能出现在类型名后";
        ls_bit64 _bv35 = cur_line:p;
        ls_bit64 _bv36 = cur_col:p;
        set_error:p,line:_bv35,col:_bv36,msg_ptr:_al19,msg_len:85;
        return 0;
    };

    /* 指针：* / ** / ... */
    loop (; (cur_kind:p)== TOK_STAR ; ; ;){
        advance:p;
        ls_bit64 f0 = get_ast_flags:p,id:tid_3;
        ast_set_flags:p,id:tid_3,v:(f0 + 1);   // ← ptr_depth++，bit 0-3
    };

    /* 数组 */
    ls_bit64 dims[8];
    ls_bit64 di = 0;
    loop (; di < 8 ; di = di + 1; ;){
        dims[di] = 0;
        di = di + 1;
    };
    ls_bit64 n_dims = 0;
    ls_bit64 array_size = 0;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET){
            advance:p;
            // 动态数组 []：n_dims = 0，array_size = -1（哨兵）
            array_size = 0 - 1;
            loopStop;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            ls_bit64 sz = cur_int:p;
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
            or (n_dims < 8){
                dims[n_dims] = sz;
                n_dims = n_dims + 1;
            };
        };
    };

    // 计算 array_size（各维乘积）
    or (n_dims > 0 && array_size != 0 - 1){
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < n_dims ; ; ;){
            total = total * dims[k];
            k = k + 1;
        };
        array_size = total;
    };

    ast_set_n_dims:p,id:tid_3,n:0;
    ast_set_array_size:p,id:tid_3,sz:0;
    or (n_dims > 0){
        ls_bit64 k_2 = 0;
        loop (; k_2 < n_dims ;; ;){
            ast_set_array_dim:p,id:tid_3,k:k_2,v:(dims[k_2]);
            k_2 = k_2 + 1;
        };
        ast_set_n_dims:p,id:tid_3,n:n_dims;
        ast_set_array_size:p,id:tid_3,sz:array_size;
    };
    return tid_3;
}


// ============================================================
// 语句解析
// ============================================================
open ls_bit64 parse_block:(Parser *)p;
ls_bit64 parse_stmt:(Parser *)p;
ls_bit64 parse_if:(Parser *)p;
ls_bit64 parse_for:(Parser *)p;
open ls_bit64 parse_or_chain:(Parser *)p;
ls_bit64 parse_expr_stmt:(Parser *)p;
ls_bit64 parse_return:(Parser *)p;
ls_bit64 parse_at_cond:(Parser *)p;
ls_bit64 parse_contract_var:(Parser *)p;
ls_bit64 parse_contract_return:(Parser *)p;
ls_bit64 parse_call_contract:(Parser *)p;
ls_bit64 parse_var_decl_c_style:(Parser *)p,is_const:(ls_bit64)is_const;
open ls_bit64 parse_var_decl_c_style_no_semi:(Parser *)p,is_const:(ls_bit64)is_const;
ls_bit64 parse_func:(Parser *)p,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open;
ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id;
ls_bit64 parse_one_param:(Parser *)p,fid:(ls_bit64)fid;
ls_bit64 parse_contract_pred:(Parser *)p;
ls_bit64 parse_struct:(Parser *)p;
ls_bit64 parse_enum:(Parser *)p;
ls_bit64 parse_typedef:(Parser *)p;
ls_bit64 parse_module:(Parser *)p;
ls_bit64 dump_indent:(ls_bit64)n;
ls_bit64 dump_ast:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 dump_ast_body:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent,base:(ls_bit64)base;
ls_bit64 dump_ast_first:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 dump_child_extra:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id;

// ============================================================
// 语句
// ============================================================
open ls_bit64 parse_block:(Parser *)p{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    or ((cur_kind:p)!= TOK_LBRACE){
        set_error:p,line:line,col:col,msg_ptr:"expected '{'",msg_len:10;
        return 0;
    };
    advance:p;
    ls_bit64 blk = ast_new:p,kind:AST_BLOCK,line:line,col:col;
    // ★ 空块不推荐（不是错误）：打印提示，照常建 BLOCK 节点
    or ((cur_kind:p)== TOK_RBRACE){
        ls_emit_print_str:"发现空块，连山不推荐没有意义的空块 '{}' ";
    };
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 s = parse_stmt:p;
        or (s == 0){ return 0; };
        ast_add_child:p,id:blk,child:s;
    };
    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
    return blk;
}

ls_bit64 parse_return:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    // v3.1：return @ 后只有两种可能（守门员已保证）
    //   return @(P);     → 返回契约 AST_RETURN_CONTRACT
    //   return @名字(    → 函数契约，当返回值用（包一层 AST_RETURN）
    or ((cur_kind:p)== TOK_AT){
        ls_bit64 inner = 0;
        or ((peek_kind:p,off:1)== TOK_LPAREN){
            inner = parse_contract_return:p;
        };
        or (inner == 0){ return 0; };
        // 返回契约自己已吃掉 ';'；函数契约还要补一个
        or ((get_ast_kind:p,id:inner)== AST_RETURN_CONTRACT){ return inner; };
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        ls_bit64 rw = ast_new:p,kind:AST_RETURN,line:line,col:col;
        ast_set_child1:p,id:rw,c:inner;
        return rw;
    };

    ls_bit64 expr = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        expr = parse_expr:p;
        or (expr == 0){ return 0; };
    };
    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
    ls_bit64 rid = ast_new:p,kind:AST_RETURN,line:line,col:col;
    or (expr != 0){ ast_set_child1:p,id:rid,c:expr; };
    return rid;
}
 
ls_bit64 parse_for:(Parser *)p
{
// ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
    // 4 段报错共用的 hint 缓冲（连山没有块作用域，声明一次即可）
    ls_bit64_size hs_len = 0;
    ls_bit64 hs_p = 0;

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;
    /* init */
    ls_bit64 init = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        or ((cur_kind:p)== TOK_KW_CONST){   /* const */
            advance:p;
            init = parse_var_decl_c_style_no_semi:p,is_const:1;
        };
        or (init == 0 && (cur_kind:p)== TOK_IDENT){
            ls_bit64 pk = peek_kind:p,off:1;
            or (pk == TOK_IDENT){
                init = parse_var_decl_c_style_no_semi:p,is_const:0;
            };
            or (pk == TOK_STAR){
                init = parse_var_decl_c_style_no_semi:p,is_const:0;
            };
        };
        or ((cur_kind:p)== TOK_KW_LS_MEM){   /* ls_mem */
            init = parse_var_decl_c_style_no_semi:p,is_const:0;
        };
        or (init == 0){
            ls_bit64 e0 = parse_expr:p;
            or (e0 == 0){ return 0; };
            ls_bit64 stmt = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
            ast_set_child1:p,id:stmt,c:e0;
            init = stmt;
        };
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_a = 277;
        ls_mem *hs_mb_a = ls_ar_alloc_t:(hs_len_a + 1);
        ls_bit64 hs_p_a = hs_mb_a;
        put_str:(hs_p_a + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_a + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_a + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_a + 165),src:"示例： ",n:10;
        put_str:(hs_p_a + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_a + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_a + 277),src:"",n:1;
        ls_bit64 _bv37 = cur_line:p;
        ls_bit64 _bv38 = cur_col:p;
        set_error_ex:p,line:_bv37,col:_bv38,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_a,hint_len:hs_len_a;
        return 0;
    };
    advance:p;


    /* cond */
    ls_bit64 cond = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        cond = parse_expr:p;
        or (cond == 0){ return 0; };
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_b = 277;
        ls_mem *hs_mb_b = ls_ar_alloc_t:(hs_len_b + 1);
        ls_bit64 hs_p_b = hs_mb_b;
        put_str:(hs_p_b + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_b + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_b + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_b + 165),src:"示例： ",n:10;
        put_str:(hs_p_b + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_b + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_b + 277),src:"",n:1;
        ls_bit64 _bv39 = cur_line:p;
        ls_bit64 _bv40 = cur_col:p;
        set_error_ex:p,line:_bv39,col:_bv40,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_b,hint_len:hs_len_b;
        return 0;
    };
    advance:p;


    /* step */
    ls_bit64 step = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        step = parse_expr:p;
        or (step == 0){ return 0; };
        ls_bit64 stmt2 = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
        ast_set_child1:p,id:stmt2,c:step;
        step = stmt2;
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_c = 277;
        ls_mem *hs_mb_c = ls_ar_alloc_t:(hs_len_c + 1);
        ls_bit64 hs_p_c = hs_mb_c;
        put_str:(hs_p_c + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_c + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_c + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_c + 165),src:"示例： ",n:10;
        put_str:(hs_p_c + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_c + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_c + 277),src:"",n:1;
        ls_bit64 _bv41 = cur_line:p;
        ls_bit64 _bv42 = cur_col:p;
        set_error_ex:p,line:_bv41,col:_bv42,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_c,hint_len:hs_len_c;
        return 0;
    };
    advance:p;


    /* extra：第 4 段，与 init/cond/step 同在括号内
     *   0 / 省略 → 先判断后执行（loop / while）
     *   1 / LS_TRUE / LS_UNKNOWN → 先执行后判断（do-while）
     *   其它常量 → 先判断后执行；变量 → 报错 */
    ls_bit64 extra = 0;
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;                 /* 空 extra：loop (a; b; c; ;)*/
    };
    or ((cur_kind:p)!= TOK_SEMI && (cur_kind:p)!= TOK_RPAREN){
        extra = parse_expr:p;
        or (extra == 0){ return 0; };
            or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_d = 277;
        ls_mem *hs_mb_d = ls_ar_alloc_t:(hs_len_d + 1);
        ls_bit64 hs_p_d = hs_mb_d;
        put_str:(hs_p_d + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_d + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_d + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_d + 165),src:"示例： ",n:10;
        put_str:(hs_p_d + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_d + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_d + 277),src:"",n:1;
        ls_bit64 _bv43 = cur_line:p;
        ls_bit64 _bv44 = cur_col:p;
        set_error_ex:p,line:_bv43,col:_bv44,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_d,hint_len:hs_len_d;
        return 0;
    };
    advance:p;

    };

    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;

    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };

    // ★ 2026-12-06：loop 语句必须以 ';' 结尾（与 C 版一致）
    or ((cur_kind:p)!= TOK_SEMI){
        ls_bit64 hs_len_s = 97;
        ls_mem *hs_mb_s = ls_ar_alloc_t:(hs_len_s + 1);
        ls_bit64 hs_p_s = hs_mb_s;
        put_str:(hs_p_s + 0),src:"loop 是完整语句，必须以 ';' 结尾：\n",n:47;
        put_str:(hs_p_s + 47),src:"  ✗ loop (...) { ... }\n",n:25;
        put_str:(hs_p_s + 72),src:"  ✓ loop (...) { ... };",n:25;
        put_str:(hs_p_s + 97),src:"",n:1;
        set_error_ex:p,line:line,col:col,msg_ptr:"loop 循环体后缺少 ';'",msg_len:27,hint_ptr:hs_p_s,hint_len:hs_len_s;
        return 0;
    };
    advance:p;

    ls_bit64 nid = ast_new:p,kind:AST_FOR,line:line,col:col;
    or (init != 0){ ast_set_child1:p,id:nid,c:init; };
    or (cond != 0){ ast_set_child2:p,id:nid,c:cond; };
    or (step != 0){ ast_set_child3:p,id:nid,c:step; };
    ast_set_child4:p,id:nid,c:body;
    or (extra != 0){ ast_set_child5:p,id:nid,c:extra; };
    return nid;
}

// ============================================================
// if 降级为 or 链（对齐 C 版 parse_if）
//   if (C){ A } else { B }  →  or (C){ A } or (1){ B };
//   判定「语句开头是不是变量声明」需要作用域类型表（known_types）
// ============================================================

// k 这个 token 能否当类型名用（ls_mem / 已知类型名）
ls_bool tok_is_type_kind:(Parser *)p,idx:(ls_bit64)idx{
    ls_bit64 k = get_tok_kind:p,i:idx;
    or (k == TOK_KW_LS_MEM){ return LS_TRUE; };
    or (k != TOK_IDENT){ return LS_FALSE; };
    ls_bit64 ptr = get_tok_str_ptr:p,i:idx;
    ls_bit64 len = get_tok_str_len:p,i:idx;
    or (ptr == 0 || len == 0){ return LS_FALSE; };
    or ((tns_has_ls:p,name_ptr:ptr,len:len)== 1){ return LS_TRUE; };
    return LS_FALSE;
}

ls_bool tok_is_lit:(Parser *)p,idx:(ls_bit64)idx{
    ls_bit64 k = get_tok_kind:p,i:idx;
    or (k == TOK_INT_LIT){ return LS_TRUE; };
    or (k == TOK_FLOAT_LIT){ return LS_TRUE; };
    or (k == TOK_STRING_LIT){ return LS_TRUE; };
    return LS_FALSE;
}

// 语句开头是不是变量声明（对齐 C 版 if_start_collect）
ls_bit64 if_start_collect:(Parser *)p{
    ls_bit64 idx = p.tok_pos;
    or ((get_tok_kind:p,i:idx)== TOK_KW_CONST){
        idx = idx + 1;
    };
    or ((tok_is_type_kind:p,idx:idx)== LS_TRUE){ return 1; };
    or ((get_tok_kind:p,i:idx)== TOK_STAR){ idx = idx + 1; };
    or ((tok_is_type_kind:p,idx:idx)== LS_FALSE){ return 0; };
    or ((get_tok_kind:p,i:(idx + 1))== TOK_IDENT || (tok_is_lit:p,idx:(idx + 1))== LS_TRUE){ return 1; };
    return 0;
}

// 收集语句序列（到 '}' 或 EOF），返回第一句 ast_id，n 存到 p.ast_int? 改用 out 缓冲
//   这里用「块内连续 ast_id」—— ast_new 是顺序分配，所以首尾 id 连续
ls_bit64 parse_stmt_seq:(Parser *)p,out_first:(ls_bit64 *)out_first,out_n:(ls_bit64 *)out_n,out_last:(ls_bit64 *)out_last{
    *out_first = 0;
    *out_n = 0;
    *out_last = 0;
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 sid = parse_stmt:p;
        or (sid == 0){ return 0; };
        or (*out_n == 0){ *out_first = sid; };
        *out_last = sid;
        *out_n = *out_n + 1;
    };
    return 1;
}

// ============================================================
// ★ 2026-12-08：if/else 已废弃（对齐 C 版 2026-11-09），改报错引导 or 链
//   if(C){A}else{B}  →  or(C){A} or(1){B};
// ============================================================
ls_bit64 parse_if:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64_size hi_len = 203;
    ls_mem *hi_mb = ls_ar_alloc_t:(hi_len + 1);
    ls_bit64 hi_p = hi_mb;
    put_str:(hi_p + 0),src:"正确写法： ",n:16;
    put_str:(hi_p + 16),src:"  if (C){ A } else { B } ",n:26;
    put_str:(hi_p + 42),src:"  → or (C){ A } ",n:19;
    put_str:(hi_p + 61),src:"    or (1){ B }; ",n:18;
    put_str:(hi_p + 79),src:" ",n:1;
    put_str:(hi_p + 80),src:"else if 链： ",n:15;
    put_str:(hi_p + 95),src:"  if (C1){ A1 } else if (C2){ A2 } else { A3 }\n",n:49;
    put_str:(hi_p + 144),src:"  → or (C1){ A1 }\n",n:21;
    put_str:(hi_p + 165),src:"    or (C2){ A2 } ",n:19;
    put_str:(hi_p + 184),src:"    or (1){ A3 };",n:19;
    put_str:(hi_p + 203),src:"",n:1;
    set_error_ex:p,line:line,col:col,msg_ptr:"if 已废弃，请用 or 链（if(C){A}else{B} → or(C){A}or(1){B};）",msg_len:71,hint_ptr:hi_p,hint_len:hi_len;
    return 0;
}
open ls_bit64 parse_or_chain:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 chain = ast_new:p,kind:AST_OR_CHAIN,line:line,col:col;
    loop (; (cur_kind:p)== TOK_KW_OR ; ; ;){
        advance:p;
        expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;
        ls_bit64 cond = parse_expr:p;
        or (cond == 0){ return 0; };
        expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;
        ls_bit64 body = parse_block:p;
        or (body == 0){ return 0; };
        ls_bit64 branch = ast_new:p,kind:AST_OR_BRANCH,line:line,col:col;
        ast_set_child1:p,id:branch,c:cond;
        ast_set_child2:p,id:branch,c:body;
        ast_add_child:p,id:chain,child:branch;
        or ((cur_kind:p)== TOK_SEMI){
            advance:p;
            loopStop;
        };
        or ((cur_kind:p)!= TOK_KW_OR){
            // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
            ls_bit64_size ho_len = 280;
            ls_mem *ho_mb = ls_ar_alloc_t:(ho_len + 1);
            ls_bit64 ho_p = ho_mb;
            put_str:(ho_p + 0),src:"原因：or 链中间不能插入其它语句。 ",n:49;
            put_str:(ho_p + 49),src:"正确写法 A（整条链结束）： ",n:39;
            put_str:(ho_p + 88),src:"  or (C1){ A1 } ",n:16;
            put_str:(ho_p + 104),src:"  or (C2){ A2 };   ← 加 ; 结束整链 ",n:42;
            put_str:(ho_p + 146),src:"\n",n:1;
            put_str:(ho_p + 147),src:"正确写法 B（两条独立链）： ",n:39;
            put_str:(ho_p + 186),src:"  or (C1){ A1 };   ← 链 1 结束 ",n:36;
            put_str:(ho_p + 222),src:"  其它语句; ",n:16;
            put_str:(ho_p + 238),src:"  or (C2){ A2 };   ← 链 2 开始/结束",n:42;
            ls_bit64 _bv49 = cur_line:p;
            ls_bit64 _bv50 = cur_col:p;
            set_error_ex:p,line:_bv49,col:_bv50,msg_ptr:"一个or组成的or链必须有';'结尾。(no code between or blocks)",msg_len:70,hint_ptr:ho_p,hint_len:ho_len;
            return 0;
        };
    };
    return chain;
}

// === or 链多臂 → SWITCH 分派标记（对齐 C 版 parser.c mark_or_chain_dispatch）===
// 判定每臂都是 `ident == 常量` 形态，且 body 无 stop_or，则给 chain 打 AST_FLAG_OR_SWITCH(256)，
// 供 ir 的 build_or_chain 生成 SWITCH 跳转表（否则退化成 if 链）。
ls_bit64 or_cond_is_eq_ident_int:(Parser *)p,cond:(ls_bit64)cond{
    ls_bit64 ck = get_ast_kind:p,id:cond;
    or (ck != AST_BINARY){ return 0; };
    ls_bit64 cop = get_ast_op:p,id:cond;
    or (cop != AST_OP_EQ){ return 0; };
    ls_bit64 lhs = get_ast_child1:p,id:cond;
    ls_bit64 rhs = get_ast_child2:p,id:cond;
    or (lhs == 0 || rhs == 0){ return 0; };
    ls_bit64 lk = get_ast_kind:p,id:lhs;
    or (lk != AST_IDENT){ return 0; };
    ls_bit64 rk = get_ast_kind:p,id:rhs;
    or (rk != AST_INT_LIT){ return 0; };
    return 1;
}

ls_bit64 or_body_is_terminal:(Parser *)p,body:(ls_bit64)body{
    or (body == 0){ return 0; };
    ls_bit64 bk = get_ast_kind:p,id:body;
    or (bk != AST_BLOCK){ return 0; };
    ls_bit64 n = ast_child_count:p,id:body;
    or (n == 0){ return 0; };
    ls_bit64 last = ast_child:p,id:body,i:(n - 1);
    or (last == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:last;
    or (k == AST_RETURN){ return 1; };
    or (k == AST_BREAK){ return 1; };
    return 0;
}

ls_bit64 or_body_has_stop_or:(Parser *)p,body:(ls_bit64)body{
    or (body == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:body;
    or (k == AST_STOP_OR){ return 1; };
    or (k == AST_BLOCK){
        ls_bit64 n = ast_child_count:p,id:body;
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            ls_bit64 _ch = ast_child:p,id:body,i:i;
            ls_bit64 r = or_body_has_stop_or:p,body:_ch;
            or (r == 1){ return 1; };
            i = i + 1;
        };
        return 0;
    };
    or (k == AST_IF){
        ls_bit64 _c2 = get_ast_child2:p,id:body;
        ls_bit64 r2 = or_body_has_stop_or:p,body:_c2;
        or (r2 == 1){ return 1; };
        ls_bit64 _c3 = get_ast_child3:p,id:body;
        ls_bit64 r3 = or_body_has_stop_or:p,body:_c3;
        or (r3 == 1){ return 1; };
        return 0;
    };
    or (k == AST_FOR){
        ls_bit64 _fb = get_ast_child3:p,id:body;
        return or_body_has_stop_or:p,body:_fb;
    };
    or (k == AST_OR_CHAIN){
        ls_bit64 nr = ast_child_count:p,id:body;
        ls_bit64 ir = 0;
        loop (; ir < nr ; ; ;) {
            ls_bit64 b = ast_child:p,id:body,i:ir;
            or (b != 0){
                ls_bit64 _ob = get_ast_child2:p,id:b;
                ls_bit64 ro = or_body_has_stop_or:p,body:_ob;
                or (ro == 1){ return 1; };
            };
            ir = ir + 1;
        };
        return 0;
    };
    return 0;
}

ls_bit64 mark_or_chain_dispatch:(Parser *)p,chain:(ls_bit64)chain{
    ls_bit64 n = ast_child_count:p,id:chain;
    or (n < 3){ return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b = ast_child:p,id:chain,i:i;
        or (b == 0){ return 0; };
        ls_bit64 cond = get_ast_child1:p,id:b;
        ls_bit64 eqc = or_cond_is_eq_ident_int:p,cond:cond;
        or (eqc == 0){ return 0; };
        ls_bit64 body = get_ast_child2:p,id:b;
        ls_bit64 hs = or_body_has_stop_or:p,body:body;
        or (hs == 1){ return 0; };
        i = i + 1;
    };
    ls_bit64 _cf = get_ast_flags:p,id:chain;
    ast_set_flags:p,id:chain,v:(_cf + 256);
    ls_bit64 unreachable = 0;
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 br = ast_child:p,id:chain,i:i;
        or (br != 0){
            or (unreachable == 1){
                ls_bit64 _bf = get_ast_flags:p,id:br;
                ast_set_flags:p,id:br,v:(_bf + 512);
            };
            ls_bit64 _tb = get_ast_child2:p,id:br;
            ls_bit64 term = or_body_is_terminal:p,body:_tb;
            or (term == 1){
                unreachable = 1;
            };
        };
        i = i + 1;
    };
    return 0;
}

// 单遍解析 + 事后降级：单臂 or 链 → BLOCK{IF}，对齐 C 版 ls_ast_chain_as_single_statement
ls_bit64 or_chain_to_if:(Parser *)p{
    ls_bit64 chain = parse_or_chain:p;
    or (chain == 0){ return 0; };
    or ((ast_child_count:p,id:chain)== 1){
        ls_bit64 br = ast_child:p,id:chain,i:0;
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        ls_bit64 ifn = ast_new:p,kind:AST_IF,line:line,col:col;
        ls_bit64 child1_L2997 = get_ast_child1:p,id:br;
        ast_set_child1:p,id:ifn,c:child1_L2997;
        ls_bit64 child2_L2999 = get_ast_child2:p,id:br;
        ast_set_child2:p,id:ifn,c:child2_L2999;
        ls_bit64 wrap = ast_new:p,kind:AST_BLOCK,line:line,col:col;
        ast_add_child:p,id:wrap,child:ifn;
        return wrap;
    };
    mark_or_chain_dispatch:p,chain:chain;
    return chain;
}

ls_bit64 parse_expr_stmt:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 e = parse_expr:p;
    or (e == 0){ return 0; };
    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
    /* v3.0：@fun(...)作独立语句时直接返回契约节点 */
    or ((get_ast_kind:p,id:e)== AST_CALL_CONTRACT){ return e; };
    ls_bit64 sid = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
    ast_set_child1:p,id:sid,c:e;
    return sid;
}



ls_bit64 parse_stmt:(Parser *)p{

    ls_bit64 k = cur_kind:p;

    /* const */
    or (k == TOK_KW_CONST){
        advance:p;
        return parse_var_decl_c_style:p,is_const:1;
    };

    /* { */
    or (k == TOK_LBRACE){ return parse_block:p; };

    /* loopStop */
    or (k == TOK_KW_BREAK){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        ls_bit64 nid = ast_new:p,kind:AST_BREAK,line:line,col:col;
        return nid;
    };

    /* stop_or */
    or (k == TOK_KW_OR_NEXT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        ls_bit64 nid_2 = ast_new:p,kind:AST_STOP_OR,line:line_2,col:col_2;
        return nid_2;
    };

    /* if */
    or (k == TOK_KW_IF){ return parse_if:p; };

    /* for */
    or (k == TOK_KW_FOR){ return parse_for:p; };

    /* or 链 */
    or (k == TOK_KW_OR){ return or_chain_to_if:p; };

    /* return */
    or (k == TOK_KW_RETURN){ return parse_return:p; };

    /* ls_void 不能声明变量 */
    or (k == TOK_KW_VOID){
        ls_bit8 * _al21 = "void/ls_void 不能声明变量";
        ls_bit64 _bv51 = cur_line:p;
        ls_bit64 _bv52 = cur_col:p;
        set_error:p,line:_bv51,col:_bv52,msg_ptr:_al21,msg_len:31;
        return 0;
    };

    /* ls_mem *mem = ...; */
    or (k == TOK_KW_LS_MEM){ return parse_var_decl_c_style:p,is_const:0; };

    /* IDENT 开头：C 风格变量声明 或 表达式 */
    or (k == TOK_IDENT){
        ls_bit64 pk = peek_kind:p,off:1;

        /* a b; → 一定是声明 */
        or (pk == TOK_IDENT){
            return parse_var_decl_c_style:p,is_const:0;
        };

        /* a * ...; → 一律当声明（连山语法里 a*b 语句开头无意义） */
        or (pk == TOK_STAR){
            return parse_var_decl_c_style:p,is_const:0;
        };

        /* 其他 → 表达式 */
        return parse_expr_stmt:p;
    };

    return parse_expr_stmt:p;
}

/* C 风格变量声明：type name [= init]; */
ls_bit64 parse_var_decl_c_style:(Parser *)p,is_const:(ls_bit64)is_const{

    ls_bit64 type = parse_type:p;
    or (type == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv53 = cur_line:p;
        ls_bit64 _bv54 = cur_col:p;
        set_error:p,line:_bv53,col:_bv54,msg_ptr:"expected variable name",msg_len:22;
        return 0;
    };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 数组维度 name[N][M] 或 name[]（S5.3：存到 AST_TYPE） */
    ls_bit64 d_dims[8];
    ls_bit64 d_di = 0;
    loop (; d_di < 8 ; ;){ d_dims[d_di] = 0; d_di = d_di + 1; };
    ls_bit64 d_n_dims = 0;
    ls_bit64 d_is_dynamic = 0;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET){
            advance:p;
            d_is_dynamic = 1;
            loopStop;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            ls_bit64 sz = cur_int:p;
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
            or (d_n_dims < 8){
                d_dims[d_n_dims] = sz;
                d_n_dims = d_n_dims + 1;
            };
        };
    };

    // 写 type：array_size / n_dims / array_dims（照 C 版）
    ast_set_n_dims:p,id:type,n:0;
    ast_set_array_size:p,id:type,sz:0;






    or (d_is_dynamic == 1){
        ast_set_array_size:p,id:type,sz:(0 - 1);
    };
    or (d_n_dims > 0 && d_is_dynamic == 0){
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < d_n_dims ; ;){ total = total * d_dims[k]; k = k + 1; };
        k = 0;
        loop (; k < d_n_dims ; ; ;){
            ast_set_array_dim:p,id:type,k:k,v:(d_dims[k]);
            k = k + 1;
        };
        ast_set_n_dims:p,id:type,n:d_n_dims;
        ast_set_array_size:p,id:type,sz:total;
    };

    ls_bit64 init = 0;
    or ((cur_kind:p)== TOK_ASSIGN){
        advance:p;
        // v3.1：= 后接 @( → 变量契约；接 @名字( → 函数契约表达式
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)== TOK_LPAREN){
            init = parse_contract_var:p;
        };
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)!= TOK_LPAREN){
            init = parse_expr:p;
        };
        or ((cur_kind:p)!= TOK_AT){
            init = parse_expr:p;
        };
        or (init == 0){ return 0; };
    };

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

    ls_bit64 vid = ast_new:p,kind:AST_VAR_DECL,line:line,col:col;
    ast_set_name:p,id:vid,ptr:name_ptr,len:name_len;
    ast_set_child1:p,id:vid,c:type;
    or (init != 0){ ast_set_child2:p,id:vid,c:init; };
    or (is_const == 1){
        ls_bit64 f0 = get_ast_flags:p,id:vid;
        ast_set_flags:p,id:vid,v:(f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

/* C 风格变量声明（不消费 ;）—— for init 用 */
open ls_bit64 parse_var_decl_c_style_no_semi:(Parser *)p,is_const:(ls_bit64)is_const{
    ls_bit64 type = parse_type:p;
    or (type == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv55 = cur_line:p;
        ls_bit64 _bv56 = cur_col:p;
        set_error:p,line:_bv55,col:_bv56,msg_ptr:"expected variable name",msg_len:22;
        return 0;
    };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_SEMI){
            advance:p;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
        };
    };

    ls_bit64 init = 0;
    or ((cur_kind:p)== TOK_ASSIGN){
        advance:p;
        // v3.1：= 后接 @( → 变量契约；接 @名字( → 函数契约表达式
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)== TOK_LPAREN){
            init = parse_contract_var:p;
        };
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)!= TOK_LPAREN){
            init = parse_expr:p;
        };
        or ((cur_kind:p)!= TOK_AT){
            init = parse_expr:p;
        };
        or (init == 0){ return 0; };
    };

    ls_bit64 vid = ast_new:p,kind:4,line:line,col:col;
    ast_set_name:p,id:vid,ptr:name_ptr,len:name_len;
    ast_set_child1:p,id:vid,c:type;
    or (init != 0){ ast_set_child2:p,id:vid,c:init; };
    or (is_const == 1){
        ls_bit64 f0 = get_ast_flags:p,id:vid;
        ast_set_flags:p,id:vid,v:(f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

// ============================================================
// 函数解析
// ============================================================
ls_bit64 parse_func:(Parser *)p,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    /* ★ 2026-12-03（对齐 C 版 parse_func）：ENSURE:(条件) T f:(...) —— 返回契约。
       连山侧 AST_FUNC_DECL 没有 ensure_cond 字段，只做语法接受（消费谓词），
       语义检查（sema）待另有契约时再补。 */
    ls_bit64 ensure_id = parse_contract_pred:p;
    or ((p.status)!= 0){ return 0; };
    /* 返回类型 */
    ls_bit64 ret_type = parse_type:p;
    or (ret_type == 0){ return 0; };

    /* 返回类型不能 const */
    ls_bit64 rf = get_ast_flags:p,id:ret_type;
    or ((rf & AST_FLAG_TYPE_IS_CONST)!= 0){
        set_error:p,line:line,col:col,msg_ptr:"函数返回类型不能用 const",msg_len:33;
        return 0;
    };

    /* 函数名 */
    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv57 = cur_line:p;
        ls_bit64 _bv58 = cur_col:p;
        set_error:p,line:_bv57,col:_bv58,msg_ptr:"expected function name",msg_len:21;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 新语法：函数名后紧跟 ':' → 双份形参声明 */
    or ((cur_kind:p)== TOK_COLON){
        return parse_func_colon:p,ret_type:ret_type,name_ptr:name_ptr,name_len:name_len,is_static:is_static,is_extern:is_extern,is_open:is_open,ensure_id:ensure_id;
    };

    expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;

    /* 禁止 (void)/ (ls_void)空参数 */
    or ((cur_kind:p)== TOK_KW_VOID && (peek_kind:p,off:1)== TOK_RPAREN){
        ls_bit8 * _al22 = "空参数请用 '()'，不要用 '(void)' 或 '(ls_void)'";
        ls_bit64 _bv59 = cur_line:p;
        ls_bit64 _bv60 = cur_col:p;
        set_error:p,line:_bv59,col:_bv60,msg_ptr:_al22,msg_len:57;
        return 0;
    };

    ls_bit64 fid = ast_new:p,kind:AST_FUNC_DECL,line:line,col:col;
    ast_set_name:p,id:fid,ptr:name_ptr,len:name_len;
    ast_set_int:p,id:fid,v:0;   // 参数个数累计（对齐 C 版 n_params）
    ls_bit64 f0 = 0;
    or (is_extern != 0){ f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0){ f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags:p,id:fid,v:f0;
    ast_set_child3:p,id:fid,c:ret_type;   // S4: 存 ret_type
    // ★ 2026-12-03（对齐 sema_ls get_ensure_cond）：ENSURE: 条件挂 child4
    or (ensure_id != 0){
        ls_bit64 en = ast_new:p,kind:AST_ENSURE_COND,line:line,col:col;
        ast_set_child1:p,id:en,c:ensure_id;
        ast_set_child4:p,id:fid,c:en;
    };

    /* 参数循环 */
    loop (; ; ; ;){
        or ((cur_kind:p)== TOK_RPAREN || (cur_kind:p)== TOK_EOF){ loopStop; };

        /* 参数开头 const 报错 */
        or ((cur_kind:p)== TOK_KW_CONST){
            ls_bit8 * _al23 = "函数参数不能用const，传参用指针来判断是否能修改（'*'传参可在函数体内修改，否则禁止函数体内修改）";
            ls_bit64 _bv61 = cur_line:p;
            ls_bit64 _bv62 = cur_col:p;
            set_error:p,line:_bv61,col:_bv62,msg_ptr:_al23,msg_len:140;
            return 0;
        };

        ls_bit64 ptype = parse_type:p;
        or (ptype == 0){ return 0; };

        /* 参数类型里 is_const 报错 */
        ls_bit64 pf = get_ast_flags:p,id:ptype;
        or ((pf & AST_FLAG_TYPE_IS_CONST)!= 0){
            ls_bit8 * _al24 = "函数参数不能用 const";
            ls_bit64 _bv63 = cur_line:p;
            ls_bit64 _bv64 = cur_col:p;
            set_error:p,line:_bv63,col:_bv64,msg_ptr:_al24,msg_len:27;
            return 0;
        };

        /* void / ls_void 不能作参数类型 */
        ls_bit64 tn_ptr = get_ast_name_ptr:p,id:ptype;
        ls_bit64_size tn_len = get_ast_name_len:p,id:ptype;
        ls_bit64 _al25 = as_lit:"void";
        or (str_eq:tn_ptr,len:tn_len,lit:_al25,lit_len:4){
            ls_bit8 * _al26 = "void/ls_void 不能作参数类型";
            ls_bit64 _bv65 = cur_line:p;
            ls_bit64 _bv66 = cur_col:p;
            set_error:p,line:_bv65,col:_bv66,msg_ptr:_al26,msg_len:34;
            return 0;
        };
        ls_bit64 _al27 = as_lit:"ls_void";
        or (str_eq:tn_ptr,len:tn_len,lit:_al27,lit_len:7){
            ls_bit8 * _al28 = "void/ls_void 不能作参数类型";
            ls_bit64 _bv67 = cur_line:p;
            ls_bit64 _bv68 = cur_col:p;
            set_error:p,line:_bv67,col:_bv68,msg_ptr:_al28,msg_len:34;
            return 0;
        };

        /* 参数名 */
        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv69 = cur_line:p;
            ls_bit64 _bv70 = cur_col:p;
            set_error:p,line:_bv69,col:_bv70,msg_ptr:"expected parameter name",msg_len:23;
            return 0;
        };
        ls_bit64 pline = cur_line:p;
        ls_bit64 pcol = cur_col:p;
        ls_bit64 pp = cur_str_ptr:p;
        ls_bit64 pl = cur_str_len:p;
        advance:p;

        ls_bit64 pid = ast_new:p,kind:AST_PARAM,line:pline,col:pcol;
        ast_set_name:p,id:pid,ptr:pp,len:pl;
        ast_set_child1:p,id:pid,c:ptype;
        ast_add_child:p,id:fid,child:pid;
        ls_bit64 _ai = get_ast_int:p,id:fid;
        ast_set_int:p,id:fid,v:(_ai + 1);

        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
    };
    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;

    /* 禁止 -> 返回类型 */
    or ((cur_kind:p)== TOK_ARROW){
        ls_bit8 * _al29 = "返回类型应写在函数名之前，不要用 '->'";
        ls_bit64 _bv71 = cur_line:p;
        ls_bit64 _bv72 = cur_col:p;
        set_error:p,line:_bv71,col:_bv72,msg_ptr:_al29,msg_len:53;
        return 0;
    };

    /* v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
     * 契约只认 '@' 三种形态：函数契约 @f(args)、返回契约 return @(P)、变量契约 T x=@(P)(E)。
     * 函数头后不再接受任何 @ 声明。 */
    or ((cur_kind:p)== TOK_AT){
        ls_bit64 _al30 = as_lit:"契约写法：函数契约 @f(参数)、返回契约 return @(条件)、变量契约 T x = @(条件)(初值);";
        ls_bit64 _bv73 = cur_line:p;
        ls_bit64 _bv74 = cur_col:p;
        set_error_ex:p,line:_bv73,col:_bv74,msg_ptr:"函数头后不能再写 @ 契约声明（@EnterMust/@OutputEnsures 已删除）",msg_len:80,hint_ptr:_al30,hint_len:110;
        return 0;
    };

    /* extern 函数无体 */
    or (is_extern != 0){
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        return fid;
    };

    /* 前向声明 */
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 ff = get_ast_flags:p,id:fid;
        ast_set_flags:p,id:fid,v:(ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };

    /* 函数体 */
    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };
    ast_set_child2:p,id:fid,c:body;
    return fid;
}


// ============================================================
// 新语法函数声明（双份形参）的解析 —— 照搬 C 版 parse_func_colon
//   ls_bit64 f:(ls_bit64)a,str:(ls_bit64*)b{ ... }
//   extern ls_bit64 f:(ls_bit64)a;
//   ls_bit64 f:(ls_bit64)a;              ← 前向声明
// 形参类型名必须保存（括号里写的类型），裸形参默认 ls_bit64。
// ============================================================

// 解析单个形参，成功 add_child 到 fid 并返回 1；遇到结束返回 0
// 解析 REQUIRE:cond，返回 cond AST id（无则 0）
ls_bit64 parse_contract_pred:(Parser *)p{
    or ((cur_kind:p)!= TOK_IDENT){ return 0; };
    or ((peek_kind:p,off:1)!= TOK_COLON){ return 0; };
    ls_bit64 sp = cur_str_ptr:p;
    ls_bit64 sl = cur_str_len:p;
    // 支持 ENSURE:(...)：6 字符；REQUIRE:(...)：7 字符（对齐 C 版 parse_contract_pred）
    ls_bit64 is_ensure = 0;
    ls_bit64 _al31 = as_lit:"ENSURE";
    or ((str_eq:sp,len:sl,lit:_al31,lit_len:6) == 1){ is_ensure = 1; };
    ls_bit64 is_require = 0;
    ls_bit64 _al32 = as_lit:"REQUIRE";
    or ((str_eq:sp,len:sl,lit:_al32,lit_len:7) == 1){ is_require = 1; };
    or (is_ensure == 0 && is_require == 0){ return 0; };
    advance:p;   // 名字
    advance:p;   // ':'
    ls_bit64 lp_cur = cur_kind:p;
    or (lp_cur == TOK_LPAREN){
        advance:p;
    };
    // ⚠️ 连山 or 链坑：不能在 or 块里 return，也不能靠「第二个 or 判定」接续；
    //    统一先设标志，块外再判死。
    ls_bit64 no_lp = 0;
    or (lp_cur != TOK_LPAREN){ no_lp = 1; };
    or (no_lp == 1 && is_ensure == 1){
        ls_bit8 * _al33 = "ENSURE: 后面必须跟 (条件)，例如 ENSURE:(b != 0)";
        ls_bit64 _bv75 = cur_line:p;
        ls_bit64 _bv76 = cur_col:p;
        set_error:p,line:_bv75,col:_bv76,msg_ptr:_al33,msg_len:59;
        return 0;
    };
    or (no_lp == 1 && is_require == 1){
        ls_bit8 * _al34 = "REQUIRE: 后面必须跟 (条件)，例如 REQUIRE:(b != 0)";
        ls_bit64 _bv77 = cur_line:p;
        ls_bit64 _bv78 = cur_col:p;
        set_error:p,line:_bv77,col:_bv78,msg_ptr:_al34,msg_len:60;
        return 0;
    };
    ls_bit64 c = parse_expr:p;
    or (c == 0){ return 0; };
    ls_bit64 rp_cur = cur_kind:p;
    ls_bit64 no_rp = 0;
    or (rp_cur != TOK_RPAREN){ no_rp = 1; };
    or (rp_cur == TOK_RPAREN){ advance:p; };
    or (no_rp == 1 && is_ensure == 1){
        ls_bit8 * _al35 = "ENSURE: 的条件缺少 ')'";
        ls_bit64 _bv79 = cur_line:p;
        ls_bit64 _bv80 = cur_col:p;
        set_error:p,line:_bv79,col:_bv80,msg_ptr:_al35,msg_len:26;
        return 0;
    };
    or (no_rp == 1 && is_require == 1){
        ls_bit8 * _al36 = "REQUIRE: 的条件缺少 ')'";
        ls_bit64 _bv81 = cur_line:p;
        ls_bit64 _bv82 = cur_col:p;
        set_error:p,line:_bv81,col:_bv82,msg_ptr:_al36,msg_len:27;
        return 0;
    };
    return c;
}

ls_bit64 parse_one_param:(Parser *)p,fid:(ls_bit64)fid{
    ls_bit64 type_ptr = as_lit:"ls_bit64";
    ls_bit64_size type_len = 8;
    ls_bit64 t_ptr = 0;
    ls_bit64 require_cond = 0;

    /* 形态一：标签:(类型[*])名字 —— 只在 f1 为空时探测一次 */
    ls_bit64 f1 = 0;
    or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){ f1 = 1; };

    /* ★ 2026-12-10（函数声明/实现规范语法检查）：
     *   冒号形参**首参**不能带标签。首参写成 `IDENT :` 即非法（标签在了首参位置），
     *   不论后面跟 `(` 还是别的。合法单参是 `(类型)名`（LPAREN 开头，f1=0）。
     *   对齐 C 版 parse_func_colon 的 guard==0 判定：这里用「已加形参数==0」判首参。 */
    ls_bit64 _is_first = 0;
    or ((get_ast_int:p,id:fid)== 0){ _is_first = 1; };
    or (_is_first != 0 && f1 != 0){
        ls_bit64 _cl = cur_line:p;
        ls_bit64 _cc = cur_col:p;
        set_error:p,line:_cl,col:_cc,msg_ptr:"该函数声明/实现不合法，`func_ensure_cap:`实参没有写数据类型和变量名。形参的正确写法是 `标签:(类型)变量名`",msg_len:65;
        return 0;
    };

    /* 形态二：括号开头 */
    ls_bit64 f2 = 0;
    or ((cur_kind:p)== TOK_LPAREN){ f2 = 1; };

    /* 标签名（仅形态一，供调用点按名绑定校验） */
    ls_bit64 p_label = 0;
    ls_bit64 p_label_len = 0;
    or (f1 != 0){ p_label = cur_str_ptr:p; };
    or (f1 != 0){ p_label_len = cur_str_len:p; };

    /* --- 形态一分支（显式 or 链，无嵌套） --- */
    or (f1 != 0){ advance:p; };
    or (f1 != 0){ advance:p; };

    /* 形态一括号内 或 形态二括号 —— 统一处理一次 '(' */
    ls_bit64 have_lp = 0;
    or ((f1 != 0 || f2 != 0) && (cur_kind:p)== TOK_LPAREN){ have_lp = 1; };
    or (have_lp != 0){ advance:p; };
    or (have_lp != 0){ require_cond = parse_contract_pred:p; };

    /* 括号内（或形态一裸类型）读类型名 */
    ls_bit64 have_ty = 0;
    or ((have_lp != 0 || f1 != 0) && (cur_kind:p)== TOK_IDENT){ have_ty = 1; };
    or (have_ty != 0){ type_ptr = cur_str_ptr:p; };
    or (have_ty != 0){ type_len = cur_str_len:p; };
    or (have_ty != 0){ advance:p; };

    /* 读 '*' */
    ls_bit64 star = 0;
    or (have_ty != 0 && (cur_kind:p)== TOK_STAR){ star = 1; };
    loop (; (have_ty != 0) && (cur_kind:p)== TOK_STAR ; ; ;){
        advance:p;
        t_ptr = t_ptr + 1;
    };

    /* 括号收尾 */
    or (have_lp != 0 && (cur_kind:p)!= TOK_RPAREN){
        ls_bit8 * _al37 = "形参类型括号不匹配，例如 str:(ls_bit64*)b";
        ls_bit64 _bv83 = cur_line:p;
        ls_bit64 _bv84 = cur_col:p;
        set_error:p,line:_bv83,col:_bv84,msg_ptr:_al37,msg_len:53;
        return 0;
    };
    or (have_lp != 0){ advance:p; };

    /* 形态一裸类型（f1 且无 '('）：读完后什么都不用做（已读完） */

    /* 参数名 */
    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv85 = cur_line:p;
        ls_bit64 _bv86 = cur_col:p;
        set_error:p,line:_bv85,col:_bv86,msg_ptr:"expected parameter name",msg_len:23;
        return 0;
    };
    ls_bit64 pline = cur_line:p;
    ls_bit64 pcol = cur_col:p;
    ls_bit64 pp = cur_str_ptr:p;
    ls_bit64 pl = cur_str_len:p;
    advance:p;
    loop (; (cur_kind:p)== TOK_STAR ; ; ;){ advance:p; t_ptr = t_ptr + 1; };

    ls_bit64 ptype = ast_new:p,kind:AST_TYPE,line:pline,col:pcol;
    ast_set_name:p,id:ptype,ptr:type_ptr,len:type_len;
    ast_set_flags:p,id:ptype,v:t_ptr;
    ls_bit64 pid = ast_new:p,kind:AST_PARAM,line:pline,col:pcol;
    ast_set_name:p,id:pid,ptr:pp,len:pl;
    ast_set_child1:p,id:pid,c:ptype;
    /* ★ 2026-12-10：记标签名，供「名称对」校验。标签存 child2，param 名(pp/pl)保持变量名不变。
     *   标签长度由 checker 用 ls_strlen 现算（ast_int 已被上面 require_cond 占用，不能用）。 */
    or (p_label != 0){
        ast_set_child2:p,id:pid,c:p_label;
        /* ★ #1 零拷贝后 label 不再 NUL 终止，必须存长度（child3 存 label 长度） */
        ast_set_child3:p,id:pid,c:p_label_len;
    };
    or (require_cond != 0){
        ast_set_op:p,id:pid,v:AST_OP_REQUIRE;
        ast_set_int:p,id:pid,v:require_cond;
    };
    ast_add_child:p,id:fid,child:pid;
    ls_bit64 _ai2 = get_ast_int:p,id:fid;
    ast_set_int:p,id:fid,v:(_ai2 + 1);
    return 1;
}

ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;

    expect:p,kind:TOK_COLON,msg:"expected ':'",msglen:10;
    or ((p.status)!= 0){ return 0; };

    /* 零参声明：冒号后紧跟空括号 '()' → 零参函数（对齐自举版 parser.ls） */
    ls_bit64 _zk0 = cur_kind:p;
    ls_bit64 _zk1 = peek_kind:p,off:1;
    ls_bit64 _zero_param = 0;
    or (_zk0 == TOK_LPAREN && _zk1 == TOK_RPAREN){
        advance:p;
        advance:p;
        _zero_param = 1;
    };

    ls_bit64 fid = ast_new:p,kind:AST_FUNC_DECL,line:line,col:col;
    ast_set_name:p,id:fid,ptr:name_ptr,len:name_len;
    ast_set_int:p,id:fid,v:0;   // 参数个数
    ls_bit64 f0 = 0;
    or (is_extern != 0){ f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0){ f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags:p,id:fid,v:f0;
    ast_set_child3:p,id:fid,c:ret_type;   // S4: ret_type
    // ★ 2026-12-03（对齐 sema_ls get_ensure_cond）：ENSURE: 条件挂 child4
    or (ensure_id != 0){
        ls_bit64 en = ast_new:p,kind:AST_ENSURE_COND,line:line,col:col;
        ast_set_child1:p,id:en,c:ensure_id;
        ast_set_child4:p,id:fid,c:en;
    };

    /* 形参循环（最多 64 个，同 C 版 guard）；零参已吃完 '()' 则跳过 */
    or (_zero_param == 0 && (cur_kind:p)!= TOK_RPAREN && (cur_kind:p)!= TOK_LBRACE){
        ls_bit64 guard = 0;
        loop (; guard < 64 ; ; ;){
            guard = guard + 1;
            or ((parse_one_param:p,fid:fid) == 0){
                return 0;
            };
            or ((cur_kind:p)!= TOK_COMMA){ loopStop; };
            advance:p;
        };
    };
    /* 有包裹的右括号 */
    or ((cur_kind:p)== TOK_RPAREN){ advance:p; };

    or (is_extern != 0){
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        or ((p.status)!= 0){ return 0; };
        return fid;
    };
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 ff = get_ast_flags:p,id:fid;
        ast_set_flags:p,id:fid,v:(ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };
    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };
    ast_set_child2:p,id:fid,c:body;
    return fid;
}

// ============================================================
// struct / enum / typedef
// ============================================================
ls_bit64 parse_struct:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv87 = cur_line:p;
        ls_bit64 _bv88 = cur_col:p;
        set_error:p,line:_bv87,col:_bv88,msg_ptr:"expected bitGroup name",msg_len:22;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 前向声明 struct Name; */
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 sid = ast_new:p,kind:AST_STRUCT_DECL,line:line,col:col;
        ast_set_name:p,id:sid,ptr:name_ptr,len:name_len;
        tns_add_ls:p,name_ptr:name_ptr,len:name_len;
        ast_set_flags:p,id:sid,v:(0 + AST_FLAG_STRUCT_IS_FORWARD);   /* is_forward = 2 */
        return sid;
    };

    expect:p,kind:TOK_LBRACE,msg:"expected '{'",msglen:10;

    ls_bit64 sid_2 = ast_new:p,kind:AST_STRUCT_DECL,line:line,col:col;
    ast_set_name:p,id:sid_2,ptr:name_ptr,len:name_len;
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;





    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        /* C 风格：type name [N] [M] ...; */
        ls_bit64 ftype = parse_type:p;
        or (ftype == 0){ return 0; };

        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv89 = cur_line:p;
            ls_bit64 _bv90 = cur_col:p;
            set_error:p,line:_bv89,col:_bv90,msg_ptr:"expected field name",msg_len:19;
            return 0;
        };
        ls_bit64 fline = cur_line:p;
        ls_bit64 fcol = cur_col:p;
        ls_bit64 fptr = cur_str_ptr:p;
        ls_bit64 flen = cur_str_len:p;
        advance:p;

        /* 新增：字段数组维度 type name[N][M]... 或 type name[] */
        ls_bit64 fdims[8];
        ls_bit64 fdi = 0;
        loop (; fdi < 8 ;; ;){
            fdims[fdi] = 0;
            fdi = fdi + 1;
        };
        ls_bit64 fn_dims = 0;
        ls_bit64 farray_size = 0;
        ls_bit64 is_dynamic = 0;

        loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
            advance:p;
            or ((cur_kind:p)== TOK_RBRACKET){
                advance:p;
                // 动态数组 []：struct 字段不支持
                ls_bit8 * _al38 = "struct 字段不支持动态数组 '[]'，请用定长 '[N]'";
                ls_bit64 _bv91 = cur_line:p;
                ls_bit64 _bv92 = cur_col:p;
                set_error:p,line:_bv91,col:_bv92,msg_ptr:_al38,msg_len:60;
                return 0;
            };
            or ((cur_kind:p)== TOK_INT_LIT){
                ls_bit64 sz = cur_int:p;
                advance:p;
                expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
                or (fn_dims < 8){
                    fdims[fn_dims] = sz;
                    fn_dims = fn_dims + 1;
                };
            };
        };

        // 计算 array_size
        or (fn_dims > 0){
            ls_bit64 total = 1;
            ls_bit64 k = 0;
            loop (; k < fn_dims ; ; ;){
                total = total * fdims[k];
                k = k + 1;
            };
            farray_size = total;
        };

        // 写 ftype 的数组维度（如果 ftype 不是数组，fn_dims=0，ast_set_array_dims 清零）
        ast_set_n_dims:p,id:ftype,n:0;
        ast_set_array_size:p,id:ftype,sz:0;
        or (fn_dims > 0){
            ls_bit64 fk = 0;
            loop (; fk < fn_dims ;; ;){
                ast_set_array_dim:p,id:ftype,k:fk,v:(fdims[fk]);
                fk = fk + 1;
            };
            ast_set_n_dims:p,id:ftype,n:fn_dims;
            ast_set_array_size:p,id:ftype,sz:farray_size;
        };

        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

        ls_bit64 fid = ast_new:p,kind:AST_VAR_DECL,line:fline,col:fcol;
        ast_set_name:p,id:fid,ptr:fptr,len:flen;
        ast_set_child1:p,id:fid,c:ftype;
        ast_add_child:p,id:sid_2,child:fid;
    };




    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    return sid_2;
}

ls_bit64 parse_enum:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    // ★ 2026-12-11（对齐 C 版 parse_enum，补显式底层类型语法）：
    //   bitSort ls_bit32 E { ... }   —— 第一个名字是底层类型，第二个是枚举名
    //   bitSort E { ... }            —— 老写法（第一个名字就是枚举名），保留兼容
    //   判据：当前 IDENT + 下一个也 IDENT → 「类型 + 名」；否则老写法。
    ls_bit64 base_ty = 0;
    or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_IDENT){
        ls_bit64 cand_ptr = cur_str_ptr:p;
        ls_bit64_size cand_len = cur_str_len:p;
        or (is_builtin_type_name:cand_ptr,len:cand_len){
            ls_bit64 bline = cur_line:p;
            ls_bit64 bcol = cur_col:p;
            ls_bit64 bid = ast_new:p,kind:AST_TYPE,line:bline,col:bcol;
            ast_set_name:p,id:bid,ptr:cand_ptr,len:cand_len;
            base_ty = bid;
            advance:p;   // 吃掉底层类型 token
        };
    };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv93 = cur_line:p;
        ls_bit64 _bv94 = cur_col:p;
        set_error:p,line:_bv93,col:_bv94,msg_ptr:"expected bitSort name",msg_len:21;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_LBRACE,msg:"expected '{'",msglen:10;

    ls_bit64 eid = ast_new:p,kind:AST_ENUM_DECL,line:line,col:col;
    ast_set_name:p,id:eid,ptr:name_ptr,len:name_len;
    // ★ 2026-12-11：底层类型节点存入 child1 槽（枚举值用 ast_child 列表，不冲突）
    or (base_ty != 0) { ast_set_child1:p,id:eid,c:base_ty; };
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;

    ls_bit64 enum_next_val = 0;
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv95 = cur_line:p;
            ls_bit64 _bv96 = cur_col:p;
            set_error:p,line:_bv95,col:_bv96,msg_ptr:"expected bitSort value name",msg_len:27;
            return 0;
        };
        ls_bit64 vline = cur_line:p;
        ls_bit64 vcol = cur_col:p;
        ls_bit64 vptr = cur_str_ptr:p;
        ls_bit64 vlen = cur_str_len:p;
        advance:p;

        ls_bit64 vval = 0;
        ls_bit64 had_init = 0;
        or ((cur_kind:p)== TOK_ASSIGN){
            advance:p;
            ls_bit64 vexpr = parse_expr:p;
            or (vexpr == 0){ return 0; };
            had_init = 1;
            // 折叠为数值：字面量直接取（完整 const 求值后续下沉）
            or ((get_ast_kind:p,id:vexpr) == 27){ vval = get_ast_int:p,id:vexpr; };
        };
        // 无显式初值 → 沿用自增计数
        or (had_init == 0){ vval = enum_next_val; };
        enum_next_val = vval + 1;
        ls_bit64 vid = ast_new:p,kind:AST_IDENT,line:vline,col:vcol;
        ast_set_name:p,id:vid,ptr:vptr,len:vlen;
        ast_set_int:p,id:vid,v:vval;
        ast_add_child:p,id:eid,child:vid;
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
        or ((cur_kind:p)== TOK_RBRACE || (cur_kind:p)== 0){ loopStop; };
    };
    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    return eid;
}

// ============================================================
// 绑定式调用「实参数量/名称」校验（★ 2026-12-10，对齐 C 版 parser_check_pending_calls）
//   遍历整棵 module AST，对每条绑定式调用 f:...,标签:值：
//     1) 实参数量 == 形参数量，否则「被调函数实参数量不对」
//     2) 带标签实参的标签 == 对应形参标签，否则「被调函数实参名称不对」
// ============================================================

// 在 module decls 里查同名函数定义（跳过前向声明）。注意形参名不能叫 module（关键字）
open ls_bit64 find_func_sig:(Parser *)p,mod_ast:(ls_bit64)mod_ast,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 best = 0;
    ls_bit64 best_n = 0;
    ls_bit64 nd = ast_child_count:p,id:mod_ast;
    ls_bit64 di = 0;
    loop (; di < nd ; ; ;){
        ls_bit64 d = ast_child:p,id:mod_ast,i:di;
        ls_bit64 dk = get_ast_kind:p,id:d;
        or (dk == AST_FUNC_DECL){
            ls_bit64 dnp = get_ast_name_ptr:p,id:d;
            ls_bit64 dnl = get_ast_name_len:p,id:d;
            ls_bit64 fl = get_ast_flags:p,id:d;
            ls_bit64 is_fwd = fl & AST_FLAG_FUNC_IS_FORWARD;
            or (is_fwd == 0 && str_eq:dnp,len:dnl,lit:fname_ptr,lit_len:fname_len){
                ls_bit64 dpn = get_ast_int:p,id:d;
                or (best == 0 || dpn > best_n){
                    best = d;
                    best_n = dpn;
                };
            };
        };
        di = di + 1;
    };
    return best;
}

// 遍历 module AST，校验绑定式调用数量/名称（chk=1 时校验自身，所有节点都下钻子节点）
ls_bit64 check_call_rec:(Parser *)p,node:(ls_bit64)node,chk:(ls_bit64)chk{
    or (node == 0){ return 0; };
    or (node >= p.ast_count){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;

    or (chk != 0 && k == AST_CALL){
        ls_bit64 fl = get_ast_flags:p,id:node;
        or ((fl & 2)!= 0){
            ls_bit64 callee = get_ast_child1:p,id:node;
            ls_bit64 ck = get_ast_kind:p,id:callee;
            or (ck == AST_IDENT){
                ls_bit64 fnp = get_ast_name_ptr:p,id:callee;
                ls_bit64 fnl = get_ast_name_len:p,id:callee;
                ls_bit64 chkm = p.call_chk_module;
                ls_bit64 fn = find_func_sig:p,mod_ast:chkm,fname_ptr:fnp,fname_len:fnl;
                or (fn != 0){
                    ls_bit64 expected = get_ast_int:p,id:fn;
                    or (expected > 0){
                        ls_bit64 actual = ast_child_count:p,id:node;
                        or (actual != expected){
                            ls_bit64 _al[] = p.ast_line;
                            ls_bit64 _ac[] = p.ast_col;
                            set_error:p,line:_al[node],col:_ac[node],msg_ptr:"被调函数实参数量不对",msg_len:27;
                            return 0;
                        };
                        ls_bit64 pi = 0;
                        loop (; pi < actual ; ; ;){
                            ls_bit64 param = ast_child:p,id:fn,i:pi;
                            ls_bit64 pk = get_ast_kind:p,id:param;
                            or (pk == AST_PARAM){
                                ls_bit64 want = get_ast_child2:p,id:param;
                                or (want != 0){
                                    ls_bit64 a = ast_child:p,id:node,i:pi;
                                    ls_bit64 got = get_ast_child4:p,id:a;
                                    /* ★ 2026-12-10：实参标签改存 child4/child5（不撞语义 child2） */
                                    ls_bit64 wl = get_ast_child3:p,id:param;
                                    ls_bit64 gl = 0;
                                    or (got != 0){ gl = get_ast_child5:p,id:a; };
                                    ls_bit64 ok = 0;
                                    or (got != 0 && wl == gl && str_eq:want,len:wl,lit:got,lit_len:gl){ ok = 1; };
                                    or (ok == 0){
                                        ls_bit64 _al2[] = p.ast_line;
                                        ls_bit64 _ac2[] = p.ast_col;
                                        set_error:p,line:_al2[a],col:_ac2[a],msg_ptr:"被调函数实参名称不对",msg_len:27;
                                        return 0;
                                    };
                                };
                            };
                            pi = pi + 1;
                        };
                    };
                };
            };
        };
    };

    or (k == AST_MODULE || k == AST_BLOCK || k == AST_OR_CHAIN || k == AST_CALL || k == AST_MEMBER_ACCESS){
        ls_bit64 n = ast_child_count:p,id:node;
        ls_bit64 i = 0;
        loop (; i < n ; ; ;){
            ls_bit64 ch = ast_child:p,id:node,i:i;
            check_call_rec:p,node:ch,chk:chk;
            or (p.status != 0){ return 0; };
            i = i + 1;
        };
        return 0;
    };
    or (k == AST_FUNC_DECL || k == AST_VAR_DECL){
        ls_bit64 _recur2_1 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_1,chk:chk;
        return 0;
    };
    or (k == AST_ASSIGN || k == AST_BINARY || k == AST_ARRAY_SUBSCRIPT){
        ls_bit64 _recur1_2 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_2,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_3 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_3,chk:chk;
        return 0;
    };
    or (k == AST_IF){
        ls_bit64 _recur1_4 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_4,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_5 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_5,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_6 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_6,chk:chk;
        return 0;
    };
    or (k == AST_FOR){
        ls_bit64 _recur1_7 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_7,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_8 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_8,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_9 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_9,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur4_10 = get_ast_child4:p,id:node;
        check_call_rec:p,node:_recur4_10,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur5_11 = get_ast_child5:p,id:node;
        check_call_rec:p,node:_recur5_11,chk:chk;
        return 0;
    };
    or (k == AST_OR_BRANCH){
        ls_bit64 _recur1_12 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_12,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_13 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_13,chk:chk;
        return 0;
    };
    or (k == AST_RETURN || k == AST_EXPR_STMT || k == AST_CAST || k == AST_UNARY || k == AST_DEREF || k == AST_ADDR){
        ls_bit64 _recur1_14 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_14,chk:chk;
        return 0;
    };
    return 0;
}

ls_bit64 parse_typedef:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    ls_bit64 base = parse_type:p;
    or (base == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv97 = cur_line:p;
        ls_bit64 _bv98 = cur_col:p;
        set_error:p,line:_bv97,col:_bv98,msg_ptr:"expected bitNickName alias name",msg_len:31;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

    ls_bit64 tid = ast_new:p,kind:AST_TYPEDEF_DECL,line:line,col:col;
    ast_set_name:p,id:tid,ptr:name_ptr,len:name_len;
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;

    ast_set_child1:p,id:tid,c:base;
    return tid;
}

// ============================================================
// module 解析
// ============================================================
open ls_bit64 parse_module:(Parser *)p{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    or ((cur_kind:p)!= TOK_KW_MODULE){
        set_error:p,line:line,col:col,msg_ptr:"expected 'module'",msg_len:16;
        return 0;
    };
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv99 = cur_line:p;
        ls_bit64 _bv100 = cur_col:p;
        set_error:p,line:_bv99,col:_bv100,msg_ptr:"expected module name",msg_len:20;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

    ls_bit64 mid = ast_new:p,kind:AST_MODULE,line:line,col:col;
    ast_set_name:p,id:mid,ptr:name_ptr,len:name_len;

    /* import */
    loop (; (cur_kind:p)== TOK_KW_IMPORT ; ; ;){
        ls_bit64 iline = cur_line:p;
        ls_bit64 icol = cur_col:p;
        advance:p;

        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv101 = cur_line:p;
            ls_bit64 _bv102 = cur_col:p;
            set_error:p,line:_bv101,col:_bv102,msg_ptr:"expected module name",msg_len:20;
            return 0;
        };
        ls_bit64 mptr = cur_str_ptr:p;
        ls_bit64 mlen = cur_str_len:p;
        advance:p;

        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

        ls_bit64 imp = ast_new:p,kind:AST_IMPORT,line:iline,col:icol;
        ast_set_name:p,id:imp,ptr:mptr,len:mlen;
        ast_add_child:p,id:mid,child:imp;
    };

    //or(){}后没有";"的命中跳出整个or链。
    loop (; (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 start_pos = p.tok_pos;
        ls_bit64 k = cur_kind:p;
        ls_bit64 is_extern = 0;

        //第一个or链开始
        /* extern */
        or (k == TOK_KW_EXTERN){
            is_extern = 1;
            advance:p;
            k = cur_kind:p;
        };

        //第二个or链开始
        /* open */
        or (k == TOK_KW_OPEN){
            advance:p;
            ls_bit64 pk = cur_kind:p;
            ls_bit64 open_done = 0;

            /* open const T x = ...; */
            or (pk == TOK_KW_CONST && open_done == 0){
                advance:p;
                ls_bit64 v = parse_var_decl_c_style:p,is_const:1;
                or (v == 0){ return 0; };
                ls_bit64 f0 = get_ast_flags:p,id:v;
                ast_set_flags:p,id:v,v:(f0 + AST_FLAG_VAR_IS_OPEN);    // ← bit 3 = is_open
                ast_add_child:p,id:mid,child:v;
                open_done = 1;
            };
            /* open bitGroup */
            or (pk == TOK_KW_STRUCT && open_done == 0){
                ls_bit64 s = parse_struct:p;
                or (s == 0){ return 0; };
                ls_bit64 f = get_ast_flags:p,id:s;
                ast_set_flags:p,id:s,v:(f + AST_FLAG_OPEN_IS_OPEN);   /* is_open = 1 */
                ast_add_child:p,id:mid,child:s;
                open_done = 1;
            };
            /* open enum */
            or (pk == TOK_KW_ENUM && open_done == 0){
                ls_bit64 e = parse_enum:p;
                or (e == 0){ return 0; };
                ls_bit64 f_2 = get_ast_flags:p,id:e;
                ast_set_flags:p,id:e,v:(f_2 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child:p,id:mid,child:e;
                open_done = 1;
            };
            /* open typedef */
            or (pk == TOK_KW_TYPEDEF && open_done == 0){
                ls_bit64 td = parse_typedef:p;
                or (td == 0){ return 0; };
                ls_bit64 f_3 = get_ast_flags:p,id:td;
                ast_set_flags:p,id:td,v:(f_3 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child:p,id:mid,child:td;
                open_done = 1;
            };
            /* open 函数（内置关键字类型 / 内置类型名 / 用户类型名） */
            or ((pk == TOK_KW_VOID || pk == TOK_KW_LS_MEM || pk == TOK_IDENT)&& open_done == 0){
                ls_bit64 fn = parse_func:p,is_static:0,is_extern:is_extern,is_open:1;
                or (fn == 0){ return 0; };
                ast_add_child:p,id:mid,child:fn;
                open_done = 1;
            };
            /* open 后无合法声明 */
            or (open_done == 0){
                ls_bit8 * _al39 = "open 只能用于 const / struct / enum / typedef / 函数";
                ls_bit64 _bv103 = cur_line:p;
                ls_bit64 _bv104 = cur_col:p;
                set_error:p,line:_bv103,col:_bv104,msg_ptr:_al39,msg_len:58;
                return 0;
            };
        };

        //第三个or链开始
        /* static 报错 */
        or (k == TOK_IDENT){
            ls_bit64 sp = cur_str_ptr:p;
            ls_bit64 sl = cur_str_len:p;
            ls_bit64 _al40 = as_lit:"static";
            or (str_eq:sp,len:sl,lit:_al40,lit_len:6){
                ls_bit64 _bv105 = cur_line:p;
                ls_bit64 _bv106 = cur_col:p;
                set_error:p,line:_bv105,col:_bv106,msg_ptr:"static 不支持，所有声明默认私有，公有请用 open",msg_len:63;
                return 0;
            };
            ls_bit64 _al41 = as_lit:"inline";
            or (str_eq:sp,len:sl,lit:_al41,lit_len:6){
                ls_bit64 _bv107 = cur_line:p;
                ls_bit64 _bv108 = cur_col:p;
                set_error:p,line:_bv107,col:_bv108,msg_ptr:"inline 不支持，所有函数默认内联，请删除 inline",msg_len:62;
                return 0;
            };
        };

        //模块级变量声明（2026-12-08 从 sema 归位，对齐 C 版 parser.c 4330 区）
        /* 非 const：类型 + 名字 + ; = [ , → 变量；否则函数。extern 仍只当函数/声明 */
        ls_bit64 is_type_head = 0;
        or (k == TOK_IDENT){ is_type_head = 1; };
        or (k == TOK_KW_VOID || k == TOK_KW_LS_MEM){ is_type_head = 1; };
        or (is_type_head == 1 && is_extern == 0){
            or ((peek_is_var_decl:p) == LS_TRUE){
                ls_bit64 mv = parse_var_decl_c_style:p,is_const:0;
                or (mv == 0){ return 0; };
                ast_add_child:p,id:mid,child:mv;
                is_type_head = 2;   // 2 = 已处理为变量，跳过函数分支
            };
        };

        //第四个or链开始
        /* 函数声明：k==TOK_IDENT（IDENT 类型名）或 k==TOK_KW_VOID/LS_MEM（内置关键字类型） */
        ls_bit64 is_func_decl = 0;
        or (is_type_head == 1){ is_func_decl = 1; };
        or (is_func_decl == 1){
            ls_bit64 fn_2 = parse_func:p,is_static:0,is_extern:is_extern,is_open:0;
            or (fn_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:fn_2;
        };

        //第五个or链开始
        /* struct / enum / typedef */
        or (k == TOK_KW_STRUCT){
            ls_bit64 s_2 = parse_struct:p;
            or (s_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:s_2;
        }
        or (k == TOK_KW_ENUM){
            ls_bit64 e_2 = parse_enum:p;
            or (e_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:e_2;
        }
        or (k == TOK_KW_TYPEDEF){
            ls_bit64 td_2 = parse_typedef:p;
            or (td_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:td_2;
        }
        /* 模块级 const */
        or (k == TOK_KW_CONST){
            advance:p;
            ls_bit64 v_2 = parse_var_decl_c_style:p,is_const:1;
            or (v_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:v_2;
        }

        //第六个or链开始
        /* 哨兵 */
        or(p.tok_pos == start_pos){
            ls_bit64 _bv109 = cur_line:p;
            ls_bit64 _bv110 = cur_col:p;
            set_error:p,line:_bv109,col:_bv110,msg_ptr:"函数返回类型的声明缺失",msg_len:33;
            return 0;
        };
    };
    /* ★ 2026-12-10：整树已解析完 → 校验绑定式调用数量/名称（对齐 C 版 parser_check_pending_calls） */
    p.call_chk_module = mid;
    check_call_rec:p,node:mid,chk:1;
    p.call_chk_module = 0;
    or (p.status != 0){ return 0; };
    return mid;
}

// ============================================================
// dump_ast（对齐 C 版 ls_ast_dump）
// ============================================================
ls_bit64 dump_indent:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; ; ;){
        ls_emit_print_str:"  ";
        i = i + 1;
    };
    return 0;
}

ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 ptr = get_ast_name_ptr:p,id:id;
    ls_bit64 len = get_ast_name_len:p,id:id;
    ls_bit64 i = 0;
    loop (; i < len ; ; ;){
        ls_print_str:(ptr + i),len:1;
        i = i + 1;
    };
    return 0;
}

// ============================================================
// op 名字（对齐 C 版 ls_ast_op_name）
// ============================================================
ls_bit64 print_op_name:(ls_bit64)op{
    or (op == AST_OP_ADD)     { ls_emit_print_str:"+"; return 0; };
    or (op == AST_OP_SUB)     { ls_emit_print_str:"-"; return 0; };
    or (op == AST_OP_MUL)     { ls_emit_print_str:"*"; return 0; };
    or (op == AST_OP_DIV)     { ls_emit_print_str:"/"; return 0; };
    or (op == AST_OP_MOD)     { ls_emit_print_str:"%"; return 0; };
    or (op == AST_OP_NEG)     { ls_emit_print_str:"-"; return 0; };
    or (op == AST_OP_AND)     { ls_emit_print_str:"&"; return 0; };
    or (op == AST_OP_OR)      { ls_emit_print_str:"|"; return 0; };
    or (op == AST_OP_XOR)     { ls_emit_print_str:"^"; return 0; };
    or (op == AST_OP_NOT)     { ls_emit_print_str:"~"; return 0; };
    or (op == AST_OP_SHL)     { ls_emit_print_str:"<<"; return 0; };
    or (op == AST_OP_SHR)     { ls_emit_print_str:">>"; return 0; };
    or (op == AST_OP_LAND)    { ls_emit_print_str:"&&"; return 0; };
    or (op == AST_OP_LOR)     { ls_emit_print_str:"||"; return 0; };
    or (op == AST_OP_LNOT)    { ls_emit_print_str:"!"; return 0; };
    or (op == AST_OP_EQ)      { ls_emit_print_str:"=="; return 0; };
    or (op == AST_OP_NE)      { ls_emit_print_str:"!="; return 0; };
    or (op == AST_OP_LT)      { ls_emit_print_str:"<"; return 0; };
    or (op == AST_OP_GT)      { ls_emit_print_str:">"; return 0; };
    or (op == AST_OP_LE)      { ls_emit_print_str:"<="; return 0; };
    or (op == AST_OP_GE)      { ls_emit_print_str:">="; return 0; };
    or (op == AST_OP_ASSIGN)  { ls_emit_print_str:"="; return 0; };
    or (op == AST_OP_ADD_ASSIGN){ ls_emit_print_str:"+="; return 0; };
    or (op == AST_OP_SUB_ASSIGN){ ls_emit_print_str:"-="; return 0; };
    or (op == AST_OP_MUL_ASSIGN){ ls_emit_print_str:"*="; return 0; };
    or (op == AST_OP_DIV_ASSIGN){ ls_emit_print_str:"/="; return 0; };
    or (op == AST_OP_MOD_ASSIGN){ ls_emit_print_str:"%="; return 0; };
    or (op == AST_OP_AND_ASSIGN){ ls_emit_print_str:"&="; return 0; };
    or (op == AST_OP_OR_ASSIGN){ ls_emit_print_str:"|="; return 0; };
    or (op == AST_OP_XOR_ASSIGN){ ls_emit_print_str:"^="; return 0; };
    or (op == AST_OP_SHL_ASSIGN){ ls_emit_print_str:"<<="; return 0; };
    or (op == AST_OP_SHR_ASSIGN){ ls_emit_print_str:">>="; return 0; };
    ls_emit_print_str:"?";
    return 0;
}

// 打印子节点（缩进 indent 层）
// 打印子节点：C 版对绝大多数节点**不增加缩进**（与父节点齐平），
// 只有 MODULE 子节点缩进 1、IF/FOR 带标签分支缩进 2。
ls_bit64 dump_child:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_ast:p,id:id,indent:indent;
    return 0;
}

// C 版 IF/FOR 的标签分支：indent(out,2)只作用于**第一个**子节点，
// 之后兄弟节点回到 indent(out,1)。dump_ast 递归时会带 1 层缩进，
// 所以这里先多打 1 层，把多出的那层「抵掉」。
ls_bit64 dump_child_extra:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_indent:1;
    dump_ast:p,id:id,indent:indent;
    return 0;
}

// dump_ast（对齐 C 版 ls_ast_dump 的全部 case，2026-11-18 重写）
// 缩进由调用方传入 indent，节点自己打 indent 层（MODULE 除外）
// IF/FOR 标签分支：C 版 indent(out,2)后紧跟 dump —— 首行缩进 indent+1，子节点按 indent
ls_bit64 dump_ast_first:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_ast_body:p,id:id,indent:(indent + 1),base:(indent + 1);
    return 0;
}

open ls_bit64 dump_ast:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    dump_ast_body:p,id:id,indent:indent,base:indent;
    return 0;
}
ls_bit64 dump_ast_body:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent,base:(ls_bit64)base{
    or (id == 0){
        dump_indent:indent;
        ls_emit_print_str:"(null)";
        ls_print_ln();
        return 0;
    };
    ls_bit64 kind = get_ast_kind:p,id:id;
    or (kind != AST_MODULE){ dump_indent:base; };

    // ---------- 模块 ----------
    or (kind == AST_MODULE){
        ls_emit_print_str:"MODULE ";
        print_name:p,id:id;
        ls_print_ln();
        ls_bit64 n = ast_child_count:p,id:id;
        ls_bit64 i = 0;
        loop (; i < n ; ; ;){
            ls_bit64 child_L4152 = ast_child:p,id:id,i:i;
            dump_ast:p,id:child_L4152,indent:1;
            i = i + 1;
        };
        return 0;
    };

    // ---------- import ----------
    or (kind == AST_IMPORT){
        ls_emit_print_str:"IMPORT ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    // ---------- 函数 ----------
    or (kind == AST_FUNC_DECL){
        ls_emit_print_str:"FUNC ";
        ls_bit64 fl = get_ast_flags:p,id:id;
        or ((fl & AST_FLAG_FUNC_IS_OPEN)!= 0){ ls_emit_print_str:"open "; };
        print_name:p,id:id;
        or ((fl & AST_FLAG_FUNC_IS_FORWARD)!= 0){ ls_emit_print_str:" (forward)"; };
        ls_emit_print_str:" (";
        ls_bit64 nparam = get_ast_int:p,id:id;
        ls_print_int:nparam;
        ls_emit_print_str:" params)";
        ls_print_ln();
        ls_bit64 n_2 = ast_child_count:p,id:id;
        ls_bit64 i_2 = 0;
        loop (; i_2 < nparam && i_2 < n_2 ; ; ;){
            ls_bit64 p_L4182 = ast_child:p,id:id,i:i_2;
            dump_child:p,id:p_L4182,indent:indent;
            i_2 = i_2 + 1;
        };
        // 参数之后剩下的是函数体
        ls_bit64 init_expr_L4187 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4187,indent:indent;
        return 0;
    };

    or (kind == AST_PARAM){
        ls_emit_print_str:"PARAM ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    // ---------- 变量声明 ----------
    or (kind == AST_VAR_DECL){
        ls_emit_print_str:"VAR ";
        print_name:p,id:id;
        ls_print_ln();
        // child1 = 类型（C 版不打印），child2 = 初始化表达式
        ls_bit64 init_expr_L4205 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4205,indent:indent;
        return 0;
    };

    or (kind == AST_TYPE){
        ls_emit_print_str:"TYPE ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    // ---------- 语句 ----------
    or (kind == AST_BLOCK){
        ls_emit_print_str:"BLOCK (";
        ls_bit64 child_L4220 = ast_child_count:p,id:id;
        ls_print_int:child_L4220;
        ls_emit_print_str:" stmts)";
        ls_print_ln();
        ls_bit64 n_3 = ast_child_count:p,id:id;
        ls_bit64 i_3 = 0;
        loop (; i_3 < n_3 ; ; ;){
            ls_bit64 p_L4227 = ast_child:p,id:id,i:i_3;
            dump_child:p,id:p_L4227,indent:indent;
            i_3 = i_3 + 1;
        };
        return 0;
    };

    or (kind == AST_RETURN){
        ls_emit_print_str:"RETURN";
        ls_print_ln();
        ls_bit64 child1_L4237 = get_ast_child1:p,id:id;
        dump_child:p,id:child1_L4237,indent:indent;
        return 0;
    };

    or (kind == AST_IF){
        ls_emit_print_str:"IF";
        ls_print_ln();
        dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln();
        ls_bit64 p1_L4246 = get_ast_child1:p,id:id;
        dump_child_extra:p,id:p1_L4246,indent:indent;
        dump_indent:indent; ls_emit_print_str:"then:"; ls_print_ln();
        ls_bit64 _gc2 = get_ast_child2:p,id:id;
        dump_child_extra:p,id:_gc2,indent:indent;
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"else:"; ls_print_ln();
            ls_bit64 _gc3 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:_gc3,indent:indent;
        };
        return 0;
    };

    or (kind == AST_FOR){
        ls_emit_print_str:"FOR";
        ls_print_ln();
        or ((get_ast_child1:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"init:"; ls_print_ln();
            ls_bit64 p2_L4264 = get_ast_child1:p,id:id;
            dump_child_extra:p,id:p2_L4264,indent:indent;
        };
        or ((get_ast_child2:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln();
            ls_bit64 p3_L4269 = get_ast_child2:p,id:id;
            dump_child_extra:p,id:p3_L4269,indent:indent;
        };
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"step:"; ls_print_ln();
            ls_bit64 p4_L4274 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:p4_L4274,indent:indent;
        };
        or ((get_ast_child5:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"extra:"; ls_print_ln();
            ls_bit64 p5 = get_ast_child5:p,id:id;
            dump_child_extra:p,id:p5,indent:indent;
        };
        or ((get_ast_child4:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"body:"; ls_print_ln();
            ls_bit64 p6 = get_ast_child4:p,id:id;
            dump_child_extra:p,id:p6,indent:indent;
        };
        return 0;
    };

    or (kind == AST_ASSIGN){
        ls_emit_print_str:"ASSIGN ";
        ls_bit64 op1 = get_ast_op:p,id:id;
        print_op_name:op1;
        ls_print_ln();
        ls_bit64 child2_L4295 = get_ast_child1:p,id:id;
        dump_child:p,id:child2_L4295,indent:indent;
        ls_bit64 init_expr_L4297 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4297,indent:indent;
        return 0;
    };

    or (kind == AST_EXPR_STMT){
        ls_emit_print_str:"EXPR_STMT";
        ls_print_ln();
        ls_bit64 child3_L4305 = get_ast_child1:p,id:id;
        dump_child:p,id:child3_L4305,indent:indent;
        return 0;
    };

    or (kind == AST_BREAK){
        ls_emit_print_str:"(BREAK)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STOP_OR){
        ls_emit_print_str:"STOP_OR_CHAIN";
        ls_print_ln();
        return 0;
    };

    // ---------- 声明 ----------
    or (kind == AST_STRUCT_DECL){
        ls_emit_print_str:"STRUCT ";
        print_name:p,id:id;
        ls_emit_print_str:" (";
        ls_bit64 child_L4327 = ast_child_count:p,id:id;
        ls_print_int:child_L4327;
        ls_emit_print_str:" fields)";
        ls_print_ln();
        ls_bit64 n_4 = ast_child_count:p,id:id;
        ls_bit64 i_4 = 0;
        loop (; i_4 < n_4 ; ; ;){
            ls_bit64 p_L4334 = ast_child:p,id:id,i:i_4;
            dump_child:p,id:p_L4334,indent:indent;
            i_4 = i_4 + 1;
        };
        return 0;
    };

    or (kind == AST_ENUM_DECL){
        ls_emit_print_str:"(ENUM_DECL)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_TYPEDEF_DECL){
        ls_emit_print_str:"(TYPEDEF_DECL)";
        ls_print_ln();
        return 0;
    };

    // ---------- 表达式 ----------
    or (kind == AST_MEMBER_ACCESS){
        ls_emit_print_str:"MEMBER";
        ls_print_ln();
        ls_bit64 child4 = get_ast_child1:p,id:id;
        dump_child:p,id:child4,indent:indent;
        ls_emit_print_str:"  .";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_ADDR){
        ls_emit_print_str:"ADDR";
        ls_print_ln();
        ls_bit64 child5 = get_ast_child1:p,id:id;
        dump_child:p,id:child5,indent:indent;
        return 0;
    };

    or (kind == AST_DEREF){
        ls_emit_print_str:"DEREF";
        ls_print_ln();
        ls_bit64 child6 = get_ast_child1:p,id:id;
        dump_child:p,id:child6,indent:indent;
        return 0;
    };

    or (kind == AST_ARRAY_SUBSCRIPT){
        ls_emit_print_str:"SUBSCRIPT";
        ls_print_ln();
        ls_bit64 child7 = get_ast_child1:p,id:id;
        dump_child:p,id:child7,indent:indent;
        ls_bit64 init_expr_L4386 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4386,indent:indent;
        return 0;
    };

    or (kind == AST_BINARY){
        ls_emit_print_str:"BINARY ";
        ls_bit64 op2 = get_ast_op:p,id:id;
        print_op_name:op2;
        ls_print_ln();
        ls_bit64 child8 = get_ast_child1:p,id:id;
        dump_child:p,id:child8,indent:indent;
        ls_bit64 init_expr_L4398 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4398,indent:indent;
        return 0;
    };

    or (kind == AST_UNARY){
        ls_emit_print_str:"UNARY ";
        ls_bit64 op3 = get_ast_op:p,id:id;
        print_op_name:op3;
        ls_print_ln();
        ls_bit64 child9 = get_ast_child1:p,id:id;
        dump_child:p,id:child9,indent:indent;
        return 0;
    };

    or (kind == AST_CALL){
        ls_emit_print_str:"CALL (";
        ls_bit64 child_L4415 = ast_child_count:p,id:id;
        ls_print_int:child_L4415;
        ls_emit_print_str:" args)";
        ls_print_ln();
        // 实参存在 children（callee 在 child1，不在 children 里）
        ls_bit64 child10 = get_ast_child1:p,id:id;
        dump_child:p,id:child10,indent:indent;
        ls_bit64 n_5 = ast_child_count:p,id:id;
        ls_bit64 i_5 = 0;
        loop (; i_5 < n_5 ; ; ;){
            ls_bit64 p2_L4425 = ast_child:p,id:id,i:i_5;
            dump_child:p,id:p2_L4425,indent:indent;
            i_5 = i_5 + 1;
        };
        return 0;
    };

    or (kind == AST_IDENT){
        ls_emit_print_str:"IDENT ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_INT_LIT){
        ls_emit_print_str:"INT ";
        ls_bit64 v1 = get_ast_int:p,id:id;
        ls_print_int:v1;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_FLOAT_LIT){
        ls_emit_print_str:"(FLOAT_LIT)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STRING_LIT){
        ls_emit_print_str:"STRING \"";
        ls_bit64 sptr = get_ast_name_ptr:p,id:id;
        ls_bit64 slen = get_ast_name_len:p,id:id;
        ls_bit64 i_6 = 0;
        loop (; i_6 < slen ; ; ;){
            ls_bit64 c = ls_char_at:sptr,i:i_6;
            ls_bit64 handled = 0;
            or (c == 92 && i_6 + 1 < slen){
                ls_bit64 nc = ls_char_at:sptr,i:(i_6 + 1);
                or (nc == 110){ ls_print_ln(); i_6 = i_6 + 2; handled = 1; };
                or (nc == 116){ ls_emit_print_str:"\t"; i_6 = i_6 + 2; handled = 1; };
                or (nc == 34){ ls_emit_print_str:"\""; i_6 = i_6 + 2; handled = 1; };
                or (nc == 92){ ls_emit_print_str:"\\"; i_6 = i_6 + 2; handled = 1; };
            };
            or (handled == 0){
                ls_print_str:(sptr + i_6),len:1;
                i_6 = i_6 + 1;
            };
        };
        ls_emit_print_str:"\"";
        ls_print_ln();
        return 0;
    };

    // ---------- or 链 ----------
    or (kind == AST_OR_CHAIN){
        ls_emit_print_str:"(OR_CHAIN)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_OR_BRANCH){
        ls_emit_print_str:"(OR_BRANCH)";
        ls_print_ln();
        return 0;
    };

    // ---------- 契约 ----------
    or (kind == AST_REQUIRES) { ls_emit_print_str:"REQUIRES"; ls_print_ln(); return 0; };
    or (kind == AST_ENSURES)  { ls_emit_print_str:"ENSURES"; ls_print_ln(); return 0; };
    or (kind == AST_CALL_CONTRACT){ ls_emit_print_str:"(CALL_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_RETURN_CONTRACT){ ls_emit_print_str:"(RETURN_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_VAR_CONTRACT){ ls_emit_print_str:"(VAR_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_SIZE_OF)  { ls_emit_print_str:"SIZEOF"; ls_print_ln(); return 0; };
    or (kind == AST_CAST)     { ls_emit_print_str:"(CAST)"; ls_print_ln(); return 0; };

    // ---------- 兜底 ----------
    ls_emit_print_str:"(";
    ls_print_int:kind;
    ls_emit_print_str:")";
    ls_print_ln();
    return 0;
}


ls_bit64 tns_has_ls:(Parser *)p,name_ptr:(ls_bit64)name_ptr,len:(ls_bit64)len{

    ls_bit64 i = 0;
    loop (; i < p.n_type_names ; ; ;){
        ls_bit64 ptrs[] = p.type_name_ptrs;
        ls_bit64 lens[] = p.type_name_lens;

//        or (ptrs[i] == 0){ i = i + 1; };   // ← 跳过空槽
//        or (lens[i] == len && str_eq(ptrs[i], lens, name_ptr, len)== 1){
//ls_emit_print_str("HIT i=");
//ls_print_int(i);
//ls_print_ln();
//            return 1;
//        };




        ls_bit64 pi = ptrs[i];
        ls_bit64 li = lens[i];
        or (li == len){
            or ((str_eq:pi,len:li,lit:name_ptr,lit_len:len)== 1){
                return 1;
            };
        };



        i = i + 1;
    };
    return 0;
}

ls_bit64 tns_add_ls:(Parser *)p,name_ptr:(ls_bit64)name_ptr,len:(ls_bit64)len{
    or ((tns_has_ls:p,name_ptr:name_ptr,len:len)== 1){ return 0; };
    or (p.n_type_names >= p.cap_type_names){
        ls_bit64 new_cap = p.cap_type_names * 2;
        ls_bit64 old_bytes = p.cap_type_names * 8;
        ls_bit64 new_bytes = new_cap * 8;
        p.type_name_ptrs = grow_arr:(p.type_name_ptrs),old_bytes:old_bytes,new_bytes:new_bytes;
        p.type_name_lens = grow_arr:(p.type_name_lens),old_bytes:old_bytes,new_bytes:new_bytes;
        p.cap_type_names = new_cap;
    };
    ls_bit64 copy = ls_alloc:(len + 1);
    ls_memcpy:copy,src:name_ptr,n:len;
    ls_bit64 ptrs[] = p.type_name_ptrs;
    ls_bit64 lens[] = p.type_name_lens;
    ptrs[p.n_type_names] = copy;
    lens[p.n_type_names] = len;
    p.n_type_names = p.n_type_names + 1;
    return 0;
}


open Loader *loader_new:(){
    ls_mem *lm = ls_alloc:256;
    Loader *l = lm;

    ls_bit64 cap = 64;
    ls_bit64 bytes = cap * 8;

    ls_mem *m;
    m = ls_alloc:bytes; l.parsers          = m;
    m = ls_alloc:bytes; l.mod_asts         = m;
    m = ls_alloc:bytes; l.mod_names        = m;
    m = ls_alloc:bytes; l.mod_name_lens    = m;
    m = ls_alloc:bytes; l.mod_paths        = m;
    m = ls_alloc:bytes; l.mod_path_lens    = m;
    l.n_mods = 0;
    l.cap_mods = cap;

    m = ls_alloc:bytes; l.visited_names     = m;
    m = ls_alloc:bytes; l.visited_name_lens = m;
    m = ls_alloc:bytes; l.visited_paths     = m;
    m = ls_alloc:bytes; l.visited_path_lens = m;
    l.n_visited = 0;
    l.cap_visited = cap;

    // ★ 2026-12-10：模块搜索目录
    m = ls_alloc:bytes; l.module_dirs      = m;
    m = ls_alloc:bytes; l.module_dir_lens  = m;
    l.n_module_dirs = 0;
    l.cap_module_dirs = cap;
    return l;
}

// 追加一个模块搜索目录（--module-dir 的值）
// 规整：统一存成「带尾 '/'」形式，便于 make_import_path 直接拼 <dir>/<name>.ls
open ls_bit64 loader_add_module_dir:(Loader *)l,dir:(ls_bit64)dir,dir_len:(ls_bit64)dir_len{
    ls_bit64 norm_ptr = dir;
    ls_bit64_size norm_len = dir_len;
    or (dir_len > 0){
        ls_mem *nb = ls_alloc:(dir_len + 2);
        ls_bit64 np = nb;
        ls_memcpy:np,src:dir,n:dir_len;
        // 读原 dir 末字符（用指针算术，避免依赖 plat load8 签名）
        ls_mem *lp = dir + (dir_len - 1);
        ls_bit64 lastc = lp[0];
        or (lastc != 47){   // 47 = '/'
            ls_bit8 *sc = "/";
            ls_bit64 scp = sc;
            ls_memcpy:(np + dir_len),src:scp,n:1;
            norm_len = dir_len + 1;
        };
        norm_ptr = np;
    };
    ls_bit64 *dp[] = l.module_dirs;
    ls_bit64 *dl[] = l.module_dir_lens;
    ls_bit64 k = l.n_module_dirs;
    dp[k] = norm_ptr;
    dl[k] = norm_len;
    l.n_module_dirs = k + 1;
    return 0;
}

// ============================================================
// 初始化
// ============================================================
open Parser * parser_new:(ls_bit64)src,src_len:(ls_bit64)src_len,init_cap:(ls_bit64)init_cap{
    ls_mem *pm = ls_alloc:512;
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
    m = ls_alloc:bytes; p.tok_kind    = m;
    m = ls_alloc:bytes; p.tok_offset  = m;
    m = ls_alloc:bytes; p.tok_line    = m;
    m = ls_alloc:bytes; p.tok_col     = m;
    m = ls_alloc:bytes; p.tok_int     = m;
    m = ls_alloc:bytes; p.tok_str_ptr = m;
    m = ls_alloc:bytes; p.tok_str_len = m;
    p.tok_count = 0;
    p.tok_cap = cap;

    p.err_line = 0;
    p.err_col = 0;
    p.err_msg_ptr = 0;
    p.err_msg_len = 0;
    p.status = 0;
    p.call_chk_module = 0;

    ls_bit64 acap = init_cap;
    ls_bit64 abytes = acap * 8;
    m = ls_alloc:abytes; p.ast_kind       = m;
    m = ls_alloc:abytes; p.ast_line       = m;
    m = ls_alloc:abytes; p.ast_col        = m;
    m = ls_alloc:abytes; p.ast_name_ptr   = m;
    m = ls_alloc:abytes; p.ast_name_len   = m;
    m = ls_alloc:abytes; p.ast_child1     = m;
    m = ls_alloc:abytes; p.ast_child2     = m;
    m = ls_alloc:abytes; p.ast_child3     = m;
    m = ls_alloc:abytes; p.ast_child4     = m;
    m = ls_alloc:abytes; p.ast_child5     = m;
    m = ls_alloc:abytes; p.ast_int        = m;
    m = ls_alloc:abytes; p.ast_op         = m;
    m = ls_alloc:abytes; p.ast_flags      = m;
    m = ls_alloc:abytes; p.ast_children_start = m;
    m = ls_alloc:abytes; p.ast_children_count = m;
    m = ls_alloc:abytes; p.ast_children_cap_per = m;

    m = ls_alloc:abytes; p.ast_array_dims_start = m;
    m = ls_alloc:abytes; p.ast_n_dims = m;
    m = ls_alloc:abytes; p.ast_array_size = m;

    p.ast_count = 1;
    p.ast_cap = acap;
    p.ast_children_count_total = 0;
    p.ast_children_cap = acap * 4;

    /* ★ 新增：TypeNameSet 初始化 */
    p.type_name_ptrs = ls_alloc:128;
    p.type_name_lens = ls_alloc:128;
    p.n_type_names = 0;
    p.cap_type_names = 16;



    /* S3.3: FUNC 契约存储 */
    p.func_req_start = ls_alloc:abytes;
    p.func_req_count = ls_alloc:abytes;
    p.req_cond    = ls_alloc:128;
    p.req_msg_ptr = ls_alloc:128;
    p.req_msg_len = ls_alloc:128;
    p.req_is_pre  = ls_alloc:128;
    /* v2.0：契约类型声明形态新列 */
    p.req_is_type_form = ls_alloc:128;
    p.req_type_ast     = ls_alloc:128;
    p.req_init_ast     = ls_alloc:128;
    p.req_name_ptr     = ls_alloc:128;
    p.req_name_len     = ls_alloc:128;
    p.n_reqs = 0;
    p.cap_reqs = 16;
    p.n_reqs = 0;



    /* 预置内置类型 */
    ls_bit64 _al42 = as_lit:"ls_bit8";
    tns_add_ls:p,name_ptr:_al42,len:7;
    ls_bit64 _al43 = as_lit:"ls_bit8_symbol";
    tns_add_ls:p,name_ptr:_al43,len:14;
    ls_bit64 _al44 = as_lit:"ls_bit16";
    tns_add_ls:p,name_ptr:_al44,len:8;
    ls_bit64 _al45 = as_lit:"ls_bit16_symbol";
    tns_add_ls:p,name_ptr:_al45,len:15;
    ls_bit64 _al46 = as_lit:"ls_bit32";
    tns_add_ls:p,name_ptr:_al46,len:8;
    ls_bit64 _al47 = as_lit:"ls_bit32_symbol";
    tns_add_ls:p,name_ptr:_al47,len:15;
    ls_bit64 _al48 = as_lit:"ls_bit64";
    tns_add_ls:p,name_ptr:_al48,len:8;
    ls_bit64 _al49 = as_lit:"ls_bit64_symbol";
    tns_add_ls:p,name_ptr:_al49,len:15;

    ls_bit64 _al50 = as_lit:"ls_bit1_bit8_bit23";
    tns_add_ls:p,name_ptr:_al50,len:18;
    ls_bit64 _al51 = as_lit:"ls_bit1_bit11_bit52";
    tns_add_ls:p,name_ptr:_al51,len:19;
    ls_bit64 _al52 = as_lit:"ls_bit64_bit64";
    tns_add_ls:p,name_ptr:_al52,len:14;

    ls_bit64 _al53 = as_lit:"ls_bool";
    tns_add_ls:p,name_ptr:_al53,len:7;
    ls_bit64 _al54 = as_lit:"ls_mem";
    tns_add_ls:p,name_ptr:_al54,len:6;
    ls_bit64 _al55 = as_lit:"ls_bit64_size";
    tns_add_ls:p,name_ptr:_al55,len:13;
    ls_bit64 _al56 = as_lit:"ls_bit64_symbol_size";
    tns_add_ls:p,name_ptr:_al56,len:20;
    ls_bit64 _al57 = as_lit:"ls_bit64_symbol_ptrdiff";
    tns_add_ls:p,name_ptr:_al57,len:23;
    ls_bit64 _al58 = as_lit:"ls_bit64_uintptr";
    tns_add_ls:p,name_ptr:_al58,len:16;
    ls_bit64 _al59 = as_lit:"ls_bit64_symbol_intptr";
    tns_add_ls:p,name_ptr:_al59,len:22;

    ls_bit64 _al60 = as_lit:"ls_bit128";
    tns_add_ls:p,name_ptr:_al60,len:9;
    ls_bit64 _al61 = as_lit:"ls_bit128_symbol";
    tns_add_ls:p,name_ptr:_al61,len:16;
    ls_bit64 _al62 = as_lit:"ls_bit256";
    tns_add_ls:p,name_ptr:_al62,len:9;
    ls_bit64 _al63 = as_lit:"ls_bit256_symbol";
    tns_add_ls:p,name_ptr:_al63,len:16;
    ls_bit64 _al64 = as_lit:"ls_bit512";
    tns_add_ls:p,name_ptr:_al64,len:9;
    ls_bit64 _al65 = as_lit:"ls_bit512_symbol";
    tns_add_ls:p,name_ptr:_al65,len:16;
    ls_bit64 _al66 = as_lit:"ls_bit64_bit64";
    tns_add_ls:p,name_ptr:_al66,len:14;

    return p;
}



// 从 path 取目录部分（到最后一个 '/'），拼 X.ls
// 返回新分配的字符串（Arena），存到 *out_ptr/*out_len
ls_bit64 make_import_path:(ls_bit64)dir_ptr,dir_len:(ls_bit64)dir_len,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64_size ext_len = 3;   // ".ls"
    ls_bit64 total = dir_len + name_len + ext_len;
    ls_mem *buf = ls_alloc:(total + 1);
    ls_bit64 bp = buf;

    // 复制目录
    or (dir_len > 0){
        ls_memcpy:bp,src:dir_ptr,n:dir_len;
    };
    // 复制名字
    ls_memcpy:(bp + dir_len),src:name_ptr,n:name_len;
    // 加 ".ls"
    put_str:(bp + dir_len + name_len),src:".ls",n:3;

    return bp;
}


// 找 path 最后一个 '/'，返回目录长度（不含 '/'）
ls_bit64 dir_len_of:(ls_bit64)path,len:(ls_bit64)len{
    ls_bit64 i = 0;
    ls_bit64 last = 0;
    loop (; i < len ; ; ;){
        or ((ls_char_at:path,i:i)== 47){ last = i + 1; };   // '/' = 47
        i = i + 1;
    };
    return last;
}

// 文件是否存在（能打开即存在）—— 用于 --module-dir 候选搜索
ls_bit64 ls_file_exists:(ls_bit64)path,len:(ls_bit64)len{
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0){ return 0; };
    ls_close:fd;
    return 1;
}

// 第一遍：收集模块名 + 重名检测 + 循环 import
open ls_bit64 collect_modules:(Loader *)l,path:(ls_bit64)path,path_len:(ls_bit64)path_len{

    // 1. 读文件
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0){
        ls_emit_print_str:"error: cannot open file: ";
        ls_bit64 i = 0;
        loop (; i < path_len ; ;){ ls_print_str:(path + i),len:1; i = i + 1; };
        ls_print_ln();
        return 0;
    };
    ls_mem *bm = ls_alloc:1048576;
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
    ls_close:fd;

    // 2. tokenize
    Parser *p = parser_new:buf,src_len:n,init_cap:256;
    parser_tokenize:p;

    // 3. 扫 module 名
    or ((cur_kind:p)!= TOK_KW_MODULE){   // module
        ls_emit_print_str:"error: expected 'module' in: ";
        ls_bit64 i_err = 0;
        loop (; i_err < path_len ; ;){ ls_print_str:(path + i_err),len:1; i_err = i_err + 1; };
        ls_print_ln();
        return 0;
    };
    advance:p;
    or ((cur_kind:p)!= TOK_IDENT){   // IDENT
        ls_emit_print_str:"error: expected module name\n";
        return 0;
    };
    ls_bit64 mod_name_ptr = cur_str_ptr:p;
    ls_bit64_size mod_name_len = cur_str_len:p;
    advance:p;
    // 跳过 ';'
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    // 4. 查 visited（重名 / 循环 import）
    ls_bit64 i_3 = 0;
    loop (; i_3 < l.n_visited ; ; ;){
        ls_bit64 vn_ptr[] = l.visited_names;
        ls_bit64 vn_len[] = l.visited_name_lens;
        or (vn_len[i_3] == mod_name_len){
            or ((str_eq:(vn_ptr[i_3]),len:(vn_len[i_3]),lit:mod_name_ptr,lit_len:mod_name_len)== 1){
                ls_bit64 vp_ptr[] = l.visited_paths;
                ls_bit64 vp_len[] = l.visited_path_lens;
                // 同一文件 → 循环 import，跳过
                or (vp_len[i_3] == path_len){
                    or ((str_eq:(vp_ptr[i_3]),len:(vp_len[i_3]),lit:path,lit_len:path_len)== 1){
                        return 0;
                    };
                };
                // 不同文件 → 重名报错
                ls_emit_print_str:"error: module name '";
                ls_bit64 k = 0;
                loop (; k < mod_name_len ; ;){ ls_print_str:(mod_name_ptr + k),len:1; k = k + 1; };
                ls_emit_print_str:"' defined in two files\n";
                return 0;
            };
        };
        i_3 = i_3 + 1;
    };

    // 5. 存 visited
    ls_bit64 vi = l.n_visited;
    ls_bit64 vn_ptr_2[] = l.visited_names;
    ls_bit64 vn_len_2[] = l.visited_name_lens;
    ls_bit64 vp_ptr_2[] = l.visited_paths;
    ls_bit64 vp_len_2[] = l.visited_path_lens;
    vn_ptr_2[vi] = mod_name_ptr;
    vn_len_2[vi] = mod_name_len;
    vp_ptr_2[vi] = path;
    vp_len_2[vi] = path_len;
    l.n_visited = l.n_visited + 1;

    // 6. 扫 import，递归
    ls_bit64_size dir_len = dir_len_of:path,len:path_len;
    loop (; (cur_kind:p)== TOK_KW_IMPORT ; ; ;){   // import
        advance:p;
        or ((cur_kind:p)!= TOK_IDENT){
            ls_emit_print_str:"error: expected import name\n";
            return 0;
        };
        ls_bit64 imp_ptr = cur_str_ptr:p;
        ls_bit64_size imp_len = cur_str_len:p;
        advance:p;
        // 跳过 ';'
        or ((cur_kind:p)== TOK_SEMI){ advance:p; };

        // 拼路径并按候选目录搜索（对齐 C 版 load_module_by_name）：
        //   ① 当前文件所在目录  ② --module-dir 列表（按顺序）
        ls_bit64 full_ptr = make_import_path:path,dir_len:dir_len,name_ptr:imp_ptr,name_len:imp_len;
        ls_bit64_size full_len = dir_len + imp_len + 3;   // dir + name + ".ls"
        ls_bit64 found = 0;
        or (ls_file_exists:full_ptr,len:full_len){
            // ① 命中：当前目录
            found = 1;
            collect_modules:l,path:full_ptr,path_len:full_len;
        };
        // ② 逐个试模块搜索目录
        ls_bit64 mdi = 0;
        ls_bit64 nmd = l.n_module_dirs;
        ls_bit64 *mdv[] = l.module_dirs;
        ls_bit64 *mdl[] = l.module_dir_lens;
        loop (; found == 0 && mdi < nmd ; ; ;){
            // 用模块搜索目录作 dir，拼 <module-dir>/<name>.ls
            ls_bit64 cand_ptr = make_import_path:mdv[mdi],dir_len:mdl[mdi],name_ptr:imp_ptr,name_len:imp_len;
            ls_bit64_size cand_len = mdl[mdi] + imp_len + 3;
            or (ls_file_exists:cand_ptr,len:cand_len){
                found = 1;
                collect_modules:l,path:cand_ptr,path_len:cand_len;
            };
            mdi = mdi + 1;
        };
        // ③ 当前目录兜底（与旧行为一致：让 collect_modules 打印友好错误）
        or (found == 0){
            collect_modules:l,path:full_ptr,path_len:full_len;
        };
    };

    // 7. 存 loaded（后序，dump 顺序）
    ls_bit64 mi = l.n_mods;
    ls_bit64 mp[] = l.mod_names;
    ls_bit64 ml[] = l.mod_name_lens;
    ls_bit64 mt[] = l.mod_paths;
    ls_bit64 mtl[] = l.mod_path_lens;
    ls_bit64 ma[] = l.mod_asts;

    mp[mi] = mod_name_ptr;
    ml[mi] = mod_name_len;
    mt[mi] = path;
    mtl[mi] = path_len;
    ma[mi] = 0;   // 第二遍填
    l.n_mods = l.n_mods + 1;

    return 0;
}


// 第二遍：按 loaded 顺序 parse + dump
open ls_bit64 parse_and_dump:(Loader *)l{
    // 1. parse 每个模块
    ls_bit64 i = 0;
    loop (; i < l.n_mods ; ; ;){
        ls_bit64 mp[] = l.mod_paths;
        ls_bit64 ml[] = l.mod_path_lens;
        ls_bit64 path = mp[i];
        ls_bit64_size path_len = ml[i];

        ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
        or (fd < 0){
            ls_emit_print_str:"error: cannot open file\n";
            return 0;
        };
        ls_mem *bm = ls_alloc:1048576;
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
        ls_close:fd;

        Parser *p = parser_new:buf,src_len:n,init_cap:256;
        parser_tokenize:p;
        ls_bit64 ast_id = parse_module:p;

        or (p.status != 0){
            ls_emit_print_str:"error in: ";
            ls_bit64 k = 0;
            loop (; k < path_len ; ;){ ls_print_str:(path + k),len:1; k = k + 1; };
            ls_print_ln();
            return 0;
        };

        // 存 Parser* 和 AST
        ls_bit64 ps[] = l.parsers;
        ls_bit64 ma[] = l.mod_asts;
        ps[i] = p;
        ma[i] = ast_id;
        i = i + 1;
    };

    // 2. dump 每个模块（按 mod_asts 顺序）
    i = 0;
    loop (; i < l.n_mods ; ; ;){
        ls_bit64 ps_2[] = l.parsers;
        ls_bit64 ma_2[] = l.mod_asts;
        ls_bit64 mt[] = l.mod_paths;
        ls_bit64 mtl[] = l.mod_path_lens;

        Parser *pp = ps_2[i];
        ls_bit64 ast_id_2 = ma_2[i];

        ls_emit_print_str:"=== AST: ";
        ls_bit64 k_2 = 0;
        loop (; k_2 < mtl[i] ; ;){ ls_print_str:(mt[i] + k_2),len:1; k_2 = k_2 + 1; };
        ls_emit_print_str:" ===\n";

        dump_ast:pp,id:ast_id_2,indent:1;
        i = i + 1;
    };

    return 0;
}



// ============================================================
// main
// ============================================================
open ls_bit64 parser_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:67108864;   // 64MB

    Loader *l = loader_new();

    // 解析参数：<input.ls> [--module-dir <dir>]...
    ls_bit64 md_tag = as_lit("--module-dir");
    ls_bit64 path = 0;
    ls_bit64 i = 1;
    loop (; i < argc ; ; ;){
        ls_bit64 arg = ls_argv_at:argv,i:i;
        ls_bit64_size arg_len = ls_strlen:arg;
        or (arg_len == 12 && str_eq:arg,len:12,lit:md_tag,lit_len:12){
            or (i + 1 < argc){
                i = i + 1;
                ls_bit64 md = ls_argv_at:argv,i:i;
                ls_bit64_size md_len = ls_strlen:md;
                loader_add_module_dir:l,dir:md,dir_len:md_len;
            };
        };
        ls_bit64 c0 = ls_char_at:arg,i:0;
        or (path == 0 && arg_len > 0 && c0 != 45){   // 非 '-' 开头 → 输入文件
            path = arg;
        };
        i = i + 1;
    };
    ls_bit64_size path_len = ls_strlen:path;

    // 第一遍：收集模块名 + 重名检测
    collect_modules:l,path:path,path_len:path_len;
    // 第二遍：parse + dump
    parse_and_dump:l;

    return 0;
}


// ============================================================
// ===== 合并区块：源文件 sema.ls =====
// ============================================================
// ============================================================
// sema.ls —— 自举编译器第 3 层：语义分析
//   遍历 AST 做语义检查，维护 SymTab（线性 SoA，无哈希）。
//   提供 check_module（检查入口）与 dump_sema（语义信息输出）。
// ============================================================



// S2: 前置声明（互相递归调用）
ls_bit64 check_block:(Sema*)s,p:(Parser*)p,blk:(ls_bit64)blk,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_func_body:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d;
ls_bit64 check_if_body:(Sema*)s,p:(Parser*)p,s2:(ls_bit64)s2,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_for_body:(Sema*)s,p:(Parser*)p,s2:(ls_bit64)s2,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_var_decl_local:(Sema*)s,p:(Parser*)p,s2:(ls_bit64)s2;
ls_bit64 check_return_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 check_var_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 check_pred_form:(Parser*)p,s:(Sema*)s,cond:(ls_bit64)cond,what_ptr:(ls_bit64)what_ptr,what_len:(ls_bit64)what_len;
ls_bit64 pred_has_at:(Parser*)p,n:(ls_bit64)n;
ls_bit64 ast_refs_ident:(Parser*)p,n:(ls_bit64)n,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 ast_has_ident_in:(Parser*)p,n:(ls_bit64)n,init:(ls_bit64)init;
open ls_bit64 check_module:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id;
ls_bit64 check_expr_s31:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

ls_bit64 check_struct_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v;
ls_bit64 struct_msg_over64:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_fields:(ls_bit64)n_fields;
ls_bit64 check_enum_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 check_typedef_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 check_func_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
ls_bit64 check_var_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d;
// ★ 2026-12-11（阶段2）：枚举类型检查专项（对齐自举版 sema.ls）
ls_bit64 sema_is_enum_type_name:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 sema_enum_underlying_type:(Sema*)s,p:(Parser*)p,enum_ptr:(ls_bit64)enum_ptr,enum_len:(ls_bit64)enum_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len,out_w:(ls_bit64*)out_w;
ls_bit64 sema_enum_type_of_const:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len;
ls_bit64 sema_expr_enum_type:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len;
ls_bit64 enum_call_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_node:(ls_bit64)arg_node;

// ===== SymTab 结构体（线性 SoA，无哈希）=====
// S0 只声明，S1 填逻辑
open bitGroup SymTab {
    // 作用域栈：每个 scope 是 [scope_start[i], scope_end[i]) 的 sym 区间
    ls_bit64 *scope_start;
    ls_bit64 *scope_end;
    ls_bit64 n_scopes;
    ls_bit64 cap_scopes;

    // 符号 SoA
    ls_bit64 *sym_kind;        // SymbolKind：SYM_NONE / SYM_VAR / ...
    ls_bit64 *sym_name_ptr;
    ls_bit64 *sym_name_len;
    ls_bit64 *sym_node;        // AST id
    ls_bit64 *sym_type_node;   // AST_TYPE id（0 = 无类型）
    ls_bit64 *sym_scope;       // 所属 scope
    ls_bit64 n_syms;
    ls_bit64 cap_syms;

    // const 值
    ls_bit64 *sym_const_val;
    ls_bit64 *sym_has_const;

    // FUNC 参数个数（注册时本地 Parser 算好，避免跨模块 AST id 空间错位）
    ls_bit64 *sym_param_count;

    // S3: 类型字符串（S3.1 先声明，S3.2 才填）
    ls_bit64 *sym_type_str_ptr;   // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 *sym_type_str_len;   // 类型名 len
    ls_bit64 *sym_type_depth;     // 指针层数
    ls_bit64 *sym_type_is_float;  // 是否浮点
    ls_bit64 *sym_type_is_struct; // 是否结构体
    ls_bit64 cur_depth;   // ← 新增：当前栈深

    // ★ 2026-12-09 跨模块结构体根治：结构体字段布局预计算（对齐 C 版 Symbol.field_*）。
    //   声明时用定义它的 Parser 算好，跨模块访问只读本表，不再碰 AST id。
    ls_bit64 *sym_n_fields;     // 该符号若是结构体：字段数（非结构体 = 0）
    ls_bit64 *sym_field_base;   // 该符号字段在扁平池 field_* 的起始下标
    ls_bit64 n_fields;          // 扁平字段池总数
    ls_bit64 cap_fields;        // 扁平字段池容量
    ls_bit64 *field_name_ptr;
    ls_bit64 *field_name_len;
    ls_bit64 *field_type_ptr;   // 归一化基础类型名 ptr
    ls_bit64 *field_type_len;
    ls_bit64 *field_type_depth;
    ls_bit64 *field_type_is_float;
    ls_bit64 *field_type_is_struct;   // 字段本身是结构体（嵌套）
    ls_bit64 *field_type_struct_sym;  // 字段若是结构体，指向 SymTab 里该结构体符号索引（0-1 = 无）
    ls_bit64 *field_offset;     // 字节偏移（预计算）
    ls_bit64 *sym_struct_size;  // 结构体总大小（字节，对齐 C 版 Symbol.struct_size）
}


// ===== S3: Sema 结构体（错误收集）=====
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
    ls_bit64 in_or_chain;   // S3.3: 当前是否在 or 链内（stop_or 检查）
    // v2.0 契约开关（2026-11-11）：与 C 侧 ls_sema_set_contract_flags 对齐
    //   check_contract : 1 = @yes（默认），0 = @no
    //   emit_contract  : 1 = @yes_bin（默认），0 = @no_bin
    ls_bit64 check_contract;
    ls_bit64 emit_contract;
    // v2.0（2026-11-11）：当前正在检查的函数节点 id（规则 18 用）
    //   与 C 侧 ls_sema_set_current_func / get_current_func 对齐
    //   0 = 不在函数体内
    ls_bit64 cur_func;
    // ★ 2026-12-02（对齐 C 侧 func.ensure_cond）：ENSURE:cond 返回契约条件 AST id
    //   顶层是函数时 = 该函数 ensure_cond；进函数体时 = check_func_body 处 save/restore
    ls_bit64 cur_ensure_cond;
    ls_bit64 saved_ensure;
    // ★ 2026-12-04（对齐 C 版语义）：当前函数体的符号起点（进入函数作用域那刻的 st.n_syms）
    //   命名唯一性检查只在此下标之后查，天然不串到上一个函数。-1 = 不在函数体内
    ls_bit64 cur_func_sym_start;
}

open bitGroup ErrMsg {
    ls_bit64 ptr;
    ls_bit64 len;
};

TypeStr *make_type_str:(ls_bit64)ptr,len:(ls_bit64)len,depth:(ls_bit64)depth,is_float:(ls_bit64)is_float,is_struct:(ls_bit64)is_struct;
TypeStr *type_from_ast:(Parser*)p,st:(SymTab*)st,type_node:(ls_bit64)type_node;
ls_bit64 type_eq:(TypeStr*)a,b:(TypeStr*)b;
ls_bit64 type_compat:(TypeStr*)a,b:(TypeStr*)b;
ls_bit64 type_bits:(TypeStr*)t;
TypeStr * check_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 check_assign_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 eval_const_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,ctx:(EvalCtx*)ctx,out_val:(ls_bit64*)out_val;
ls_bit64 check_call_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 mem_param_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len;
TypeStr * check_call_contract_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

// 传参是否「有表达式」
//   IDENT / 字面量 / 下标 / 成员 / 解引用 / 强转 → 无表达式（0）
//   其余（二元、一元、调用、赋值…）→ 有表达式（1）


ls_bit64 contract_cmp_op:(ls_bit64)op;
ls_bit64 contract_pred_call:(Sema*)s,p:(Parser*)p,cond:(ls_bit64)cond,out_val:(ls_bit64*)out_val;

ls_bit64 check_return_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,fn_ret_ts:(TypeStr*)fn_ret_ts;
ls_bit64 expr_contains_name:(Parser*)p,node:(ls_bit64)node,nptr:(ls_bit64)nptr,nlen:(ls_bit64)nlen;
ls_bit64 contract_check_return_ident:(Sema*)s,p:(Parser*)p,ret_id:(ls_bit64)ret_id,ret_expr:(ls_bit64)ret_expr;
TypeStr * check_binary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_unary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;

TypeStr * check_member_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_subscript_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_addr_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
TypeStr * check_deref_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id;
ls_bit64 check_addr_stars:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,operand_id:(ls_bit64)operand_id;

ls_bit64_symbol symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;



// ===== S3.2: 类型表示 =====
open bitGroup TypeStr {
    ls_bit64 ptr;        // 类型名 ptr（如 "ls_bit64"）
    ls_bit64 len;        // 类型名 len
    ls_bit64 depth;      // 指针层数（S3.2 用 flags 近似）
    ls_bit64 is_float;
    ls_bit64 is_struct;
};

// ============================================================
// 类型名字符串常量（字面量直传 ls_bit64 形参被 C 版禁止 → 统一经命名函数取地址）
// ============================================================
ls_bit64 cs_ty_int_lit:(){
    return "ls_int_lit";
}

ls_bit64 cs_ty_ls_bool:(){
    return "ls_bool";
}

ls_bit64 cs_ty_ls_bit:(){
    return "ls_bit";
}

ls_bit64 cs_ty_ls_bit8:(){
    return "ls_bit8";
}

ls_bit64 cs_ty_ls_bit16:(){
    return "ls_bit16";
}

ls_bit64 cs_ty_ls_bit32:(){
    return "ls_bit32";
}

ls_bit64 cs_ty_ls_bit64:(){
    return "ls_bit64";
}

ls_bit64 cs_ty_ls_bit128:(){
    return "ls_bit128";
}

ls_bit64 cs_ty_ls_bit256:(){
    return "ls_bit256";
}

ls_bit64 cs_ty_ls_bit512:(){
    return "ls_bit512";
}

ls_bit64 cs_ty_ls_mem:(){
    return "ls_mem";
}

ls_bit64 cs_ty_f64:(){
    return "ls_bit1_bit11_bit52";
}

ls_bit64 cs_ty_f32:(){
    return "ls_bit1_bit8_bit23";
}

ls_bit64 cs_ty_u64:(){
    return "ls_bit64_bit64";
}





open bitGroup EvalCtx {
    ls_bit64 *param_names;
    ls_bit64 *param_name_lens;
    ls_bit64 *param_const_vals;
    ls_bit64 n_params;
};

// S0：空实现，S1 填
open SymTab * symtab_new:(){
    ls_mem *sm = ls_alloc(256);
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
    st.sym_param_count = 0;
    st.sym_type_str_ptr = 0;
    st.sym_type_str_len = 0;
    st.sym_type_depth = 0;
    st.sym_type_is_float = 0;
    st.sym_type_is_struct = 0;
    st.sym_n_fields = 0;
    st.sym_field_base = 0;
    st.n_fields = 0;
    st.cap_fields = 0;
    st.field_name_ptr = 0;
    st.field_name_len = 0;
    st.field_type_ptr = 0;
    st.field_type_len = 0;
    st.field_type_depth = 0;
    st.field_type_is_float = 0;
    st.field_type_is_struct = 0;
    st.field_type_struct_sym = 0;
    st.field_offset = 0;
    st.sym_struct_size = 0;
    return st;
}


// ============================================================
// S3.1: Sema 生命周期 + 错误收集
// ============================================================
open Sema * sema_new:(SymTab*)st{
    ls_mem *sm = ls_alloc(200);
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
    s.check_contract = g_contract_check;   // 默认 @yes（可被命令行提前改）
    s.emit_contract = 1;                   // 默认 @yes_bin
    s.cur_func_sym_start = 0 - 1;          // 不在函数体内
    return s;
}


// ============================================================
// v2.0 契约开关（2026-11-11）
//   语义检查 @yes/@no + 是否编进二进制 @yes_bin/@no_bin
//   g_contract_emit 是模块级镜像，供 IR 阶段查询（那层拿不到 Sema）
// ============================================================
ls_bit64 g_contract_emit = 1;
// v2.0（2026-11-11）：模块级检查开关镜像，供 main() 在 sema_new 之前设置
//   （命令行 --no-contract 早于 Sema 创建，只能先落全局，再同步进 Sema）
ls_bit64 g_contract_check = 1;

open ls_bit64 sema_set_contract_flags:(Sema*)s,check:(ls_bit64)check,emit:(ls_bit64)emit{
    or (s == 0) { return 0; };
    s.check_contract = check;
    s.emit_contract = emit;
    g_contract_check = check;
    or (check != 0 && emit != 0) { g_contract_emit = 1; };
    or (check == 0 || emit == 0) { g_contract_emit = 0; };
    return 0;
}


ls_bit64 sema_check_contract:(Sema*)s{
    or (s == 0) { return 0; };
    return s.check_contract;
}


ls_bit64 sema_emit_contract:(Sema*)s{
    // @no 时忽略 @yes_bin
    or (s == 0) { return 0; };
    or (s.check_contract == 0) { return 0; };
    return s.emit_contract;
}


ls_bit64 contract_emit_enabled:(){
    return g_contract_emit;
}


// --protocol-print：协议打印开关（默认 0）
//   1 = 每个函数协议传参在运行期打一行 [proto] <名>#<序号> = <值> 到 stderr
ls_bit64 g_protocol_print = 0;

ls_bit64 protocol_print_enabled:(){
    return g_protocol_print;
}


open ls_bit64 ir_set_protocol_print:(ls_bit64)on{
    g_protocol_print = on;
    return 0;
}


// 严格契约模式（--strict-contract），默认 0
//   1 = 强制「必须写」类规则：
//       open + 有参数     → 必须有 @EnterMust
//       open + 非 ls_void → 必须有 @OutputEnsures
//   默认关的原因：存量 351 个 open 函数未补契约。
ls_bit64 g_contract_strict = 0;

open ls_bit64 sema_set_contract_strict:(Sema*)s,strict:(ls_bit64)strict{
    or (s == 0) { return 0; };
    or (strict != 0) { g_contract_strict = 1; };
    or (strict == 0) { g_contract_strict = 0; };
    return 0;
}


ls_bit64 contract_strict_enabled:(){
    return g_contract_strict;
}


// ============================================================
// S3.2: 类型构造 / 判断
// ============================================================
TypeStr *make_type_str:(ls_bit64)ptr,len:(ls_bit64)len,depth:(ls_bit64)depth,is_float:(ls_bit64)is_float,is_struct:(ls_bit64)is_struct{
    ls_mem *tm = ls_alloc(40);
    TypeStr *t = tm;
    t.ptr = ptr;
    t.len = len;
    t.depth = depth;
    t.is_float = is_float;
    t.is_struct = is_struct;
    return t;
}


TypeStr *type_from_ast:(Parser*)p,st:(SymTab*)st,type_node:(ls_bit64)type_node{
    or (type_node == 0) {
        ls_bit64 _hv349 = cs_ty_ls_bit64();
        return make_type_str:_hv349,len:8,depth:0,is_float:0,is_struct:0;
    };
    or (get_ast_kind(p, type_node) != AST_TYPE) {
        ls_bit64 _hv352 = cs_ty_ls_bit64();
        return make_type_str:_hv352,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 name_ptr = get_ast_name_ptr(p, type_node);
    ls_bit64_size name_len = get_ast_name_len(p, type_node);

    /* ← 新增：归一化（保留类型 → 基础类型） */
    ls_bit64 _hv73 = as_lit:"ls_bit128";
    or ((str_eq:name_ptr,len:name_len,lit:_hv73,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv74 = as_lit:"ls_bit128_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv74,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv75 = as_lit:"ls_bit256";
    or ((str_eq:name_ptr,len:name_len,lit:_hv75,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv76 = as_lit:"ls_bit256_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv76,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv77 = as_lit:"ls_bit512";
    or ((str_eq:name_ptr,len:name_len,lit:_hv77,lit_len:9) == 1) {
        name_ptr = "ls_bit64"; name_len = 8;
    };
    ls_bit64 _hv78 = as_lit:"ls_bit512_symbol";
    or ((str_eq:name_ptr,len:name_len,lit:_hv78,lit_len:16) == 1) {
        name_ptr = "ls_bit64_symbol"; name_len = 15;
    };
    ls_bit64 _hv80 = as_lit:"ls_bit64_bit64";
    or ((str_eq:name_ptr,len:name_len,lit:_hv80,lit_len:14) == 1) {
        name_ptr = "ls_bit1_bit11_bit52"; name_len = 19;
    };
    
    ls_bit64 flags = get_ast_flags(p, type_node);
    ls_bit64 depth = flags & AST_FLAG_TYPE_PTR_DEPTH_MASK;    /* bit 0-3 = ptr_depth */

    
    // 如果 name 是 typedef，穿透到 base_type
    ls_bit64_symbol tsym0 = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym0 < st.n_syms) {
        ls_bit64 tk0[] = st.sym_kind;
        or (tk0[tsym0] == SYM_TYPE) {
            ls_bit64 sn0[] = st.sym_node;
            ls_bit64 node0 = sn0[tsym0];
            or (node0 != 0 && get_ast_kind(p, node0) == AST_TYPEDEF_DECL) {
                ls_bit64 base_type = get_ast_child1(p, node0);
                TypeStr *base_ts = type_from_ast(p, st, base_type);
                or (base_ts != 0) {
                    return make_type_str:(base_ts.ptr),len:(base_ts.len),depth:(base_ts.depth + depth),is_float:(base_ts.is_float),is_struct:(base_ts.is_struct);
                };
            };
        };
    };

    ls_bit64 is_float = 0;
    ls_bit64 _hv89 = as_lit:"ls_bit1_bit8_bit23";
    ls_bit64 _hv90 = as_lit:"ls_bit1_bit11_bit52";
    ls_bit64 _hv91 = as_lit:"ls_bit64_bit64";
    or ((str_eq:name_ptr,len:name_len,lit:_hv89,lit_len:18) == 1 ||
        (str_eq:name_ptr,len:name_len,lit:_hv90,lit_len:19) == 1 ||
        (str_eq:name_ptr,len:name_len,lit:_hv91,lit_len:14) == 1) {
        is_float = 1;
    };

    ls_bit64 is_struct = 0;
    ls_bit64_symbol tsym = symtab_lookup_global(st, name_ptr, name_len);
    or (tsym < st.n_syms) {
        ls_bit64 tk[] = st.sym_kind;
        or (tk[tsym] == SYM_TYPE) {
            // ★ 2026-12-09：is_struct 以「符号表里有预计算字段布局」为主判据（跨模块稳）
            ls_bit64 tnf[] = st.sym_n_fields;
            or (tnf[tsym] > 0) {
                is_struct = 1;
            } or (1) {
                ls_bit64 sn2[] = st.sym_node;
                ls_bit64 node2 = sn2[tsym];
                or (node2 != 0 && get_ast_kind(p, node2) == AST_STRUCT_DECL) {
                    is_struct = 1;
                };
            };
        };
    };



    return make_type_str:name_ptr,len:name_len,depth:depth,is_float:is_float,is_struct:is_struct;
}


ls_bit64 type_eq:(TypeStr*)a,b:(TypeStr*)b{
    ls_bit64 av = a;
    ls_bit64 bv = b;
    or (av == 0 || bv == 0) { return 0; };
    or (a.depth != b.depth) { return 0; };
    or (a.len != b.len) { return 0; };
    or ((str_eq:(a.ptr),len:(a.len),lit:(b.ptr),lit_len:(b.len)) != 1) { return 0; };
    return 1;
}


ls_bit64 type_compat:(TypeStr*)a,b:(TypeStr*)b{
    ls_bit64 av = a;
    ls_bit64 bv = b;
    or (av == 0 || bv == 0) { return 1; };
    or (type_eq(a, b) == 1) { return 1; };

    ls_bit64 _hv92 = as_lit:"ls_int_lit";
    ls_bit64 a_intlit = str_eq:(a.ptr),len:(a.len),lit:_hv92,lit_len:10;
    ls_bit64 _hv93 = as_lit:"ls_int_lit";
    ls_bit64 b_intlit = str_eq:(b.ptr),len:(b.len),lit:_hv93,lit_len:10;
    /* ★ 2026-12-21 对齐自举版 sema.ls：ls_int_lit 与任何类型兼容 */
    or (a_intlit == 1) { return 1; };
    or (b_intlit == 1) { return 1; };

    ls_bit64 _hv97 = as_lit:"ls_mem";
    ls_bit64 a_mem = (str_eq:(a.ptr),len:(a.len),lit:_hv97,lit_len:6) == 1;
    ls_bit64 _hv98 = as_lit:"ls_mem";
    ls_bit64 b_mem = (str_eq:(b.ptr),len:(b.len),lit:_hv98,lit_len:6) == 1;
    /* ★ 2026-12-21 对齐自举版 sema.ls：ls_mem 通用指针与任意类型兼容 */
    or (a_mem == 1) { return 1; };
    or (b_mem == 1) { return 1; };

    // 指针 vs 非指针：非指针是 ls_bit* 兼容（C 版 types_compatible 同款）
    or (a.depth > 0 && b.depth == 0) {
        ls_bit64 _hv99 = as_lit:"ls_bit";
        or (b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv99,lit_len:6) == 1) { return 1; };
    };


    or (a.depth > 0 && b.depth > 0) { return 1; };

    /* v2.0：连山铁律 —— ls_bit64 是 64 位通用槽。
     *   "ls_bit64 p = ls_alloc(n);" / "ls_bit64 c = some_bool;" 是全项目
     *   标准写法，所以只要有一侧是裸的 ls_bit64，就直接兼容。 */
                          ls_bit64 _hv101 = as_lit:"ls_bit64";
    ls_bit64 a_u64 = (a.depth == 0 && a.is_float == 0 && a.len == 8 &&
                      (str_eq:(a.ptr),len:8,lit:_hv101,lit_len:8) == 1);
                          ls_bit64 _hv103 = as_lit:"ls_bit64";
    ls_bit64 b_u64 = (b.depth == 0 && b.is_float == 0 && b.len == 8 &&
                      (str_eq:(b.ptr),len:8,lit:_hv103,lit_len:8) == 1);
    or (a_u64 == 1) { return 1; };
    or (b_u64 == 1) { return 1; };

    ls_bit64 _hv106 = as_lit:"ls_bit";
    ls_bit64 a_int = (a.len >= 6 && (str_eq:(a.ptr),len:6,lit:_hv106,lit_len:6) == 1 && a.depth == 0 && a.is_float == 0);
    ls_bit64 _hv107 = as_lit:"ls_bit";
    ls_bit64 b_int = (b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv107,lit_len:6) == 1 && b.depth == 0 && b.is_float == 0);
    or (a_int == 1 && b_int == 1) { return 1; };

    or (a.is_float == 1 && b.is_float == 1) { return 1; };

    // 浮点和整数兼容（C 版 F2I 允许）
    ls_bit64 _hv108 = as_lit:"ls_bit";
    or (a.is_float == 1 && b.depth == 0 && b.len >= 6 && (str_eq:(b.ptr),len:6,lit:_hv108,lit_len:6) == 1) { return 1; };
    ls_bit64 _hv109 = as_lit:"ls_bit";
    or (b.is_float == 1 && a.depth == 0 && a.len >= 6 && (str_eq:(a.ptr),len:6,lit:_hv109,lit_len:6) == 1) { return 1; };

    return 0;
}



ls_bit64 type_bits:(TypeStr*)t{
    or (t == 0) { return 64; };
    ls_bit64 _hv110 = as_lit:"ls_int_lit";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv110,lit_len:10) == 1) { return 64; };
    ls_bit64 _hv111 = as_lit:"ls_bit8";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv111,lit_len:7) == 1) { return 8; };
    ls_bit64 _hv113 = as_lit:"ls_bit8_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv113,lit_len:14) == 1) { return 8; };
    ls_bit64 _hv116 = as_lit:"ls_bit16";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv116,lit_len:8) == 1) { return 16; };
    ls_bit64 _hv135 = as_lit:"ls_bit16_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv135,lit_len:15) == 1) { return 16; };
    ls_bit64 _hv136 = as_lit:"ls_bit32";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv136,lit_len:8) == 1) { return 32; };
    ls_bit64 _hv137 = as_lit:"ls_bit32_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv137,lit_len:15) == 1) { return 32; };
    ls_bit64 _hv138 = as_lit:"ls_bit64";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv138,lit_len:8) == 1) { return 64; };
    ls_bit64 _hv139 = as_lit:"ls_bit64_symbol";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv139,lit_len:15) == 1) { return 64; };
    ls_bit64 _hv140 = as_lit:"ls_bit1_bit8_bit23";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv140,lit_len:18) == 1) { return 32; };
    ls_bit64 _hv141 = as_lit:"ls_bit1_bit11_bit52";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv141,lit_len:19) == 1) { return 64; };
    ls_bit64 _hv142 = as_lit:"ls_bit64_bit64";
    or ((str_eq:(t.ptr),len:(t.len),lit:_hv142,lit_len:14) == 1) { return 64; };
    return 64;
}


ls_bit64 sema_ensure_err_cap:(Sema*)s{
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


ls_bit64 sema_add_error:(Sema*)s,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit64)msg_ptr,msg_len:(ls_bit64)msg_len{
    return sema_add_error_ex(s, line, col, msg_ptr, msg_len, 0, 0);
}


/* v2.0：带「正确写法示例」的报错（hint_ptr == 0 表示无） */
ls_bit64 sema_add_error_ex:(Sema*)s,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit64)msg_ptr,msg_len:(ls_bit64)msg_len,hint_ptr:(ls_bit64)hint_ptr,hint_len:(ls_bit64)hint_len{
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
ErrMsg *make_err_msg:(Parser *)p,
                     prefix_ptr:(ls_bit64)prefix_ptr, prefix_len:(ls_bit64)prefix_len,
                     name_ptr:(ls_bit64)name_ptr,   name_len:(ls_bit64)name_len,
                     suffix_ptr:(ls_bit64)suffix_ptr, suffix_len:(ls_bit64)suffix_len{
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

ls_bit64 symtab_ensure_sym_cap:(SymTab*)st{
    or (st.n_syms < st.cap_syms) { return 0; };
    ls_bit64 new_cap = st.cap_syms * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = st.cap_syms * 8;
    ls_bit64 new_bytes = new_cap * 8;

    st.sym_kind       = grow_arr(st.sym_kind,       old_bytes, new_bytes);
    st.sym_name_ptr   = grow_arr(st.sym_name_ptr,   old_bytes, new_bytes);
    st.sym_name_len   = grow_arr(st.sym_name_len,   old_bytes, new_bytes);
    st.sym_node       = grow_arr(st.sym_node,       old_bytes, new_bytes);
    st.sym_type_node  = grow_arr(st.sym_type_node,  old_bytes, new_bytes);
    st.sym_scope      = grow_arr(st.sym_scope,      old_bytes, new_bytes);
    st.sym_const_val  = grow_arr(st.sym_const_val,  old_bytes, new_bytes);
    st.sym_has_const  = grow_arr(st.sym_has_const,  old_bytes, new_bytes);
    st.sym_param_count = grow_arr(st.sym_param_count, old_bytes, new_bytes);
    st.sym_n_fields     = grow_arr(st.sym_n_fields,     old_bytes, new_bytes);
    st.sym_field_base   = grow_arr(st.sym_field_base,   old_bytes, new_bytes);
    st.sym_struct_size  = grow_arr(st.sym_struct_size,  old_bytes, new_bytes);
    st.cap_syms = new_cap;
    return 0;
}


ls_bit64 symtab_ensure_field_cap:(SymTab*)st,need:(ls_bit64)need{
    or (st.n_fields + need <= st.cap_fields) { return 0; };
    ls_bit64 new_cap = st.cap_fields;
    or (new_cap == 0) { new_cap = 64; };
    loop (; new_cap < st.n_fields + need ; ; ;) {
        new_cap = new_cap * 2;
    };
    ls_bit64 old_bytes = st.cap_fields * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.field_name_ptr       = grow_arr(st.field_name_ptr,       old_bytes, new_bytes);
    st.field_name_len       = grow_arr(st.field_name_len,       old_bytes, new_bytes);
    st.field_type_ptr       = grow_arr(st.field_type_ptr,       old_bytes, new_bytes);
    st.field_type_len       = grow_arr(st.field_type_len,       old_bytes, new_bytes);
    st.field_type_depth     = grow_arr(st.field_type_depth,     old_bytes, new_bytes);
    st.field_type_is_float  = grow_arr(st.field_type_is_float,  old_bytes, new_bytes);
    st.field_type_is_struct = grow_arr(st.field_type_is_struct, old_bytes, new_bytes);
    st.field_type_struct_sym= grow_arr(st.field_type_struct_sym,old_bytes, new_bytes);
    st.field_offset         = grow_arr(st.field_offset,         old_bytes, new_bytes);
    st.cap_fields = new_cap;
    return 0;
}


ls_bit64 symtab_ensure_scope_cap:(SymTab*)st{
    or (st.n_scopes < st.cap_scopes) { return 0; };
    ls_bit64 new_cap = st.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = st.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    st.scope_start = grow_arr(st.scope_start, old_bytes, new_bytes);
    st.scope_end   = grow_arr(st.scope_end,   old_bytes, new_bytes);
    st.cap_scopes = new_cap;
    return 0;
}


open ls_bit64 symtab_push_scope:(SymTab*)st{
    symtab_ensure_scope_cap(st);
    ls_bit64 idx = st.n_scopes;
    ls_bit64 ss[] = st.scope_start;
    ls_bit64 se[] = st.scope_end;
    ss[idx] = st.n_syms;
    se[idx] = st.n_syms;
    st.n_scopes = idx + 1;
    st.cur_depth = st.cur_depth + 1;
    return 0;
}


open ls_bit64 symtab_pop_scope:(SymTab*)st{
    or (st.n_scopes == 0) { return 0; };
    ls_bit64 idx = st.n_scopes - 1;
    ls_bit64 se[] = st.scope_end;
    se[idx] = st.n_syms;
    st.cur_depth = st.cur_depth - 1;
    return 0;
}


// 插入符号。返回插入的 sym 索引。
// kind 是 SymbolKind：SYM_VAR / SYM_PARAM / SYM_FUNC / SYM_TYPE / SYM_CONST
open ls_bit64 symtab_insert:(SymTab*)st,kind:(ls_bit64)kind,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,node:(ls_bit64)node,type_node:(ls_bit64)type_node,const_val:(ls_bit64)const_val,has_const:(ls_bit64)has_const{
    symtab_ensure_sym_cap(st);
    ls_bit64 kvk = kind;
    ls_bit64 idx = st.n_syms;
    ls_bit64 sk[]  = st.sym_kind;
    ls_bit64 snp[] = st.sym_name_ptr;
    ls_bit64 snl[] = st.sym_name_len;
    ls_bit64 sn[]  = st.sym_node;
    ls_bit64 stn[] = st.sym_type_node;
    ls_bit64 ss[]  = st.sym_scope;
    ls_bit64 scv[] = st.sym_const_val;
    ls_bit64 shc[] = st.sym_has_const;
    ls_bit64 spc[] = st.sym_param_count;

    sk[idx]  = kvk;
    snp[idx] = name_ptr;
    snl[idx] = name_len;
    sn[idx]  = node;
    stn[idx] = type_node;
    ss[idx]  = st.cur_depth - 1;
    scv[idx] = const_val;
    shc[idx] = has_const;
    spc[idx] = 0;
    ls_bit64 snf[] = st.sym_n_fields;
    ls_bit64 sfb[] = st.sym_field_base;
    snf[idx] = 0;
    sfb[idx] = 0;
    st.n_syms = idx + 1;
    return idx;
}


// 查全局 scope（scope 0）。返回 sym 索引；未找到返回 st.n_syms。
open ls_bit64_symbol symtab_lookup_global:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 j = 0;
    loop (; j < st.n_syms ; ; ;) {
        ls_bit64 ss[] = st.sym_scope;
        or (ss[j] == 0) {
            ls_bit64 snl[] = st.sym_name_len;
            or (snl[j] == name_len) {
                ls_bit64 snp[] = st.sym_name_ptr;
                or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                    return j;
                };
            };
        };
        j = j + 1;
    };

    return st.n_syms;
}


// S3.1: 从内层到外层查符号。返回 sym 索引；未找到返回 st.n_syms。
ls_bit64_symbol symtab_lookup:(SymTab*)st,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = st.cur_depth;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = st.n_syms;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 ss[] = st.sym_scope;
            or (ss[j] == d) {
                ls_bit64 snl[] = st.sym_name_len;
                or (snl[j] == name_len) {
                    ls_bit64 snp[] = st.sym_name_ptr;
                    or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                        return j;
                    };
                };
            };
        };

    };

    return st.n_syms;
}


// ★ 2026-12-04：函数体内命名唯一性 —— 在 [cur_func_sym_start, n_syms) 里按名字查。
//   只查函数体作用域范围，天然不串到上一个函数（cur_func_sym_start 由 check_func_body 记录）。
//   返回 sym 索引；未找到返回 st.n_syms。
//   ⚠️ 连山限制：or 块不能再套 or 块 → 全部摊平成单层 or + 状态变量。
ls_bit64_symbol symtab_lookup_in_func_body:(SymTab*)st,s:(Sema*)s,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,skip_node:(ls_bit64)skip_node{
    ls_bit64 start = s.cur_func_sym_start;
    or (start == 0 - 1) { return st.n_syms; };
    ls_bit64 j = st.n_syms;
    ls_bit64 hit1 = 0;
    ls_bit64 hit2 = 0;
    loop (; j > start ; ; ;) {
        j = j - 1;
        hit1 = 0;
        hit2 = 0;
        ls_bit64 sn[] = st.sym_node;
        or (sn[j] != skip_node) { hit1 = 1; };
        ls_bit64 snl[] = st.sym_name_len;
        or (snl[j] == name_len) { hit2 = 1; };
        or (hit1 == 1 && hit2 == 1) {
            ls_bit64 snp[] = st.sym_name_ptr;
            or ((str_eq:(snp[j]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
                return j;
            };
        };
    };
    return st.n_syms;
}


// KIND 名（对齐 C 版 ls_symbol_kind_name）
ls_bit64 kind_name:(ls_bit64)kind{
    or (kind == SYM_NONE)  { return "NONE"; };
    or (kind == SYM_VAR)   { return "VAR"; };
    or (kind == SYM_PARAM) { return "PARAM"; };
    or (kind == SYM_FUNC)  { return "FUNC"; };
    or (kind == SYM_TYPE)  { return "TYPE"; };
    or (kind == SYM_CONST) { return "CONST"; };
    return "UNKNOWN";
}


ls_bit64_size kind_name_len:(ls_bit64)kind{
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

open ls_bit64 check_struct_decl:(Sema*)s,p:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64_size name_len = get_ast_name_len(p, d);
    // ★ 2026-12-01：bitGroup 单层字段数上限 64 —— 超过直接报错。
    //   原因：C 侧 Symbol 的 field_* 表是定长数组 [64]，超出会静默截断，
    //   导致「字段明明声明了却报 bitGroup 中无 X 字段」，极难定位。
    //   宁可在声明处明确报错，让人优化结构体（嵌套或拆分）。
    ls_bit64 n_decl_fields = ast_child_count(p, d);
    or (n_decl_fields >= 64) {
        struct_msg_over64(s, p, d, name_ptr, name_len, n_decl_fields);
    };
    ls_bit64 sidx = symtab_insert(st, SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);
    // ★ 2026-12-09：声明时用定义它的 Parser 预计算字段布局（跨模块根治）
    struct_compute_layout(st, p, d, sidx);
    return 0;
}


// ★ 2026-12-09 跨模块结构体根治：把结构体字段布局预计算进 SymTab 扁平池。
//   此时 p 是「定义该结构体的 Parser」，AST id 正确，之后访问只读本表。
ls_bit64 struct_compute_layout:(SymTab*)st,p:(Parser*)p,d:(ls_bit64)d,sidx:(ls_bit64)sidx{
    ls_bit64 nf = ast_child_count(p, d);
    ls_bit64 dnp = get_ast_name_ptr(p, d);
    ls_bit64 dnl = get_ast_name_len(p, d);
    symtab_ensure_field_cap(st, nf + 1);
    ls_bit64 base = st.n_fields;
    ls_bit64 offset = 0;
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 f = ast_child(p, d, fi);
        or (get_ast_kind(p, f) == AST_VAR_DECL) {
            ls_bit64 fp = get_ast_name_ptr(p, f);
            ls_bit64 fl = get_ast_name_len(p, f);
            ls_bit64 ftype = get_ast_child1(p, f);
            ls_bit64 fflags = get_ast_flags(p, f);

            // 字段类型名（归一化 ls_bit* 变体）——用临时 Parser 解释？不，仍用定义 Parser
            ls_bit64 tptr = 0;
            ls_bit64 tlen = 8;
            ls_bit64 tdepth = 0;
            ls_bit64 tifloat = 0;
            ls_bit64 tistruct = 0;
            ls_bit64 tstructsym = 0 - 1;
            ls_bit64 elem = 8;
            or (ftype != 0 && get_ast_kind(p, ftype) == AST_TYPE) {
                tptr = get_ast_name_ptr(p, ftype);
                tlen = get_ast_name_len(p, ftype);
                tptr = struct_norm_type_ptr(tptr, tlen);
                tlen = struct_norm_type_len(tptr, tlen);
                ls_bit64 tfl = get_ast_flags(p, ftype);
                tdepth = tfl & AST_FLAG_TYPE_PTR_DEPTH_MASK;
                tifloat = struct_type_is_float(tptr, tlen);
                // 是结构体？（在 SymTab 里查 SYM_TYPE 且已算字段布局）
                ls_bit64_symbol tj = symtab_lookup_global(st, tptr, tlen);
                or (tj < st.n_syms) {
                    ls_bit64 tk[] = st.sym_kind;
                    or (tk[tj] == SYM_TYPE) {
                        ls_bit64 tnf[] = st.sym_n_fields;
                        ls_bit64 tn[] = st.sym_node;
                        or (tn[tj] != 0 && get_ast_kind(p, tn[tj]) == AST_STRUCT_DECL) {
                            tistruct = 1;
                            tstructsym = tj;
                        };
                    };
                };
                // 数组：（flags 维度位；或先按 8 字节宽）简化：有维度位则元素宽按基础类型
                or (tifloat == 1) { elem = 8; };
            };
            // ★ 字段元素宽：窄整数按实际字节；浮点/指针/结构体/未知名回退 8
            or (tdepth > 0 || tistruct == 1) { elem = 8; };
            or (tdepth == 0 && tistruct == 0) {
                ls_bit64 w = type_name_width(tptr, tlen);
                or (w > 0) { elem = w; };
            };

            ls_bit64 fidx = st.n_fields;
            ls_bit64 nfp[] = st.field_name_ptr;   nfp[fidx] = fp;
            ls_bit64 nfl[] = st.field_name_len;   nfl[fidx] = fl;
            ls_bit64 ftp[] = st.field_type_ptr;   ftp[fidx] = tptr;
            ls_bit64 ftl[] = st.field_type_len;   ftl[fidx] = tlen;
            ls_bit64 fdp[] = st.field_type_depth; fdp[fidx] = tdepth;
            ls_bit64 fif[] = st.field_type_is_float;  fif[fidx] = tifloat;
            ls_bit64 fis[] = st.field_type_is_struct; fis[fidx] = tistruct;
            ls_bit64 fss[] = st.field_type_struct_sym; fss[fidx] = tstructsym;
            ls_bit64 fof[] = st.field_offset;     fof[fidx] = offset;
            st.n_fields = fidx + 1;

            // 偏移推进：数组字段 = 维度乘积 × 元素宽；标量 = 元素宽（窄整数按实际字节）
            ls_bit64 step = elem;
            or (ftype != 0 && get_ast_kind(p, ftype) == AST_TYPE) {
                ls_bit64 fnd = ast_get_n_dims(p, ftype);
                or (fnd > 0) {
                    ls_bit64 fsz = ast_get_array_size(p, ftype);
                    or (fsz > 0) { step = elem * fsz; };
                };
            };
            offset = offset + step;
        };
        fi = fi + 1;
    };
    ls_bit64 snf[] = st.sym_n_fields;
    ls_bit64 sfb[] = st.sym_field_base;
    snf[sidx] = st.n_fields - base;
    sfb[sidx] = base;
    // 结构体总大小（对齐 C 版 Symbol.struct_size；0 字段前向声明记 0）
    ls_bit64 sss[] = st.sym_struct_size;
    sss[sidx] = offset;
    return 0;
}


// 类型名归一化（ls_bit128/256/512 → ls_bit64 等），返回新 ptr / len
ls_bit64 struct_norm_type_ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv128 = as_lit:"ls_bit128";
    or ((str_eq:ptr,len:len,lit:_hv128,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv256 = as_lit:"ls_bit256";
    or ((str_eq:ptr,len:len,lit:_hv256,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv512 = as_lit:"ls_bit512";
    or ((str_eq:ptr,len:len,lit:_hv512,lit_len:9) == 1) { return "ls_bit64"; };
    ls_bit64 _hv128s = as_lit:"ls_bit128_symbol";
    or ((str_eq:ptr,len:len,lit:_hv128s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    ls_bit64 _hv256s = as_lit:"ls_bit256_symbol";
    or ((str_eq:ptr,len:len,lit:_hv256s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    ls_bit64 _hv512s = as_lit:"ls_bit512_symbol";
    or ((str_eq:ptr,len:len,lit:_hv512s,lit_len:16) == 1) { return "ls_bit64_symbol"; };
    return ptr;
}
ls_bit64 struct_norm_type_len:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv128 = as_lit:"ls_bit128";
    or ((str_eq:ptr,len:len,lit:_hv128,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv256 = as_lit:"ls_bit256";
    or ((str_eq:ptr,len:len,lit:_hv256,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv512 = as_lit:"ls_bit512";
    or ((str_eq:ptr,len:len,lit:_hv512,lit_len:9) == 1) { return 8; };
    ls_bit64 _hv128s = as_lit:"ls_bit128_symbol";
    or ((str_eq:ptr,len:len,lit:_hv128s,lit_len:16) == 1) { return 15; };
    ls_bit64 _hv256s = as_lit:"ls_bit256_symbol";
    or ((str_eq:ptr,len:len,lit:_hv256s,lit_len:16) == 1) { return 15; };
    ls_bit64 _hv512s = as_lit:"ls_bit512_symbol";
    or ((str_eq:ptr,len:len,lit:_hv512s,lit_len:16) == 1) { return 15; };
    return len;
}
ls_bit64 struct_type_is_float:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 _hv89 = as_lit:"ls_bit1_bit8_bit23";
    ls_bit64 _hv90 = as_lit:"ls_bit1_bit11_bit52";
    ls_bit64 _hv91 = as_lit:"ls_bit64_bit64";
    or ((str_eq:ptr,len:len,lit:_hv89,lit_len:18) == 1 ||
        (str_eq:ptr,len:len,lit:_hv90,lit_len:19) == 1 ||
        (str_eq:ptr,len:len,lit:_hv91,lit_len:14) == 1) {
        return 1;
    };
    return 0;
}


// bitGroup 字段数超 64 的报错消息拼装（名字 + 中文前缀 + 字段数 + 中文后缀）
ls_bit64 struct_msg_over64:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_fields:(ls_bit64)n_fields{
    ls_bit64 tag[] = " 结构体中单层变量已经超过64最大值，请优化你的结构体（当前 ";
    ls_bit64 tail[] = " 个）";
    ls_bit64 numbuf[] = ls_alloc(32);
    ls_bit64 nlen = sw_int_to_dec(numbuf, 32, n_fields);
    ls_bit64_size tag_len = ls_strlen(tag);
    ls_bit64_size tail_len = ls_strlen(tail);
    ls_bit64 buflen = name_len + tag_len + nlen + tail_len;
    ls_bit64 buf[] = ls_alloc(buflen + 1);
    ls_memcpy(buf, name_ptr, name_len);
    ls_memcpy(buf + name_len, tag, tag_len);
    ls_memcpy(buf + name_len + tag_len, numbuf, nlen);
    ls_memcpy(buf + name_len + tag_len + nlen, tail, tail_len);
    ls_bit64 _hv1 = get_ast_line(p, d);
    ls_bit64 _hv2 = get_ast_col(p, d);
    sema_add_error(s, _hv1, _hv2, buf, buflen);
    return 0;
}


// 十进制整数 → 缓冲区（返回长度）。sema 侧拼错误消息里的数字用。
ls_bit64 sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v{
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


open ls_bit64 check_enum_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64_size name_len = get_ast_name_len(p, d);
    symtab_insert(st, SYM_TYPE, name_ptr, name_len, d, 0, 0, 0);

    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 v = ast_child(p, d, i);
        ls_bit64 vname_ptr = get_ast_name_ptr(p, v);
        ls_bit64_size vname_len = get_ast_name_len(p, v);
        ls_bit64 vval = get_ast_int(p, v);
        symtab_insert(st, SYM_CONST, vname_ptr, vname_len, d, 0, vval, 1);
        i = i + 1;
    };

    return 0;
}


// ★ 2026-12-11（阶段2）：枚举类型检查专项（对齐自举版 sema.ls）
ls_bit64 sema_is_enum_type_name:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (name_ptr == 0) { return 0; };
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:name_ptr,name_len:name_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_TYPE) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 nk = get_ast_kind:p,id:node;
    or (nk == AST_ENUM_DECL) { return 1; };
    return 0;
}

// 取枚举底层整数类型：优先显式 base_type（child1），否则按成员最大值推断宽度。
//   返回状态：2 = 显式类型（写回 out_ptr/out_len）；1 = 无显式类型需推断（写回推断宽度 out_w）；0 = 不是枚举
ls_bit64 sema_enum_underlying_type:(Sema*)s,p:(Parser*)p,enum_ptr:(ls_bit64)enum_ptr,enum_len:(ls_bit64)enum_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len,out_w:(ls_bit64*)out_w{
    out_ptr[0] = 0;
    out_len[0] = 0;
    out_w[0] = 0;
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:enum_ptr,name_len:enum_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_TYPE) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 nk = get_ast_kind:p,id:node;
    or (nk != AST_ENUM_DECL) { return 0; };
    // 显式底层类型：child1 是 AST_TYPE 节点
    ls_bit64 bt = get_ast_child1:p,id:node;
    or (bt != 0) {
        ls_bit64 btk = get_ast_kind:p,id:bt;
        or (btk == AST_TYPE) {
            ls_bit64 bp = get_ast_name_ptr:p,id:bt;
            ls_bit64 bl = get_ast_name_len:p,id:bt;
            or (bp != 0) { out_ptr[0] = bp; out_len[0] = bl; return 2; };
        };
    };
    // 无显式类型 → 按成员最大值推断宽度（字节）
    ls_bit64 n = ast_child_count:p,id:node;
    ls_bit64 i = 0;
    ls_bit64 maxv = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 v = ast_child:p,id:node,i:i;
        ls_bit64 vv = get_ast_int:p,id:v;
        or (vv > maxv) { maxv = vv; };
        i = i + 1;
    };
    ls_bit64 w = 8;
    or (maxv <= 255) { w = 1; } or (maxv <= 65535) { w = 2; } or (maxv <= 4294967295) { w = 4; } or (1) { w = 8; };
    out_w[0] = w;
    return 1;
}

// 常量名若是某 bitSort 的成员 → 返回所属 bitSort（写 out_ptr/out_len，返回 1）；否则 0。
ls_bit64 sema_enum_type_of_const:(Sema*)s,p:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len{
    out_ptr[0] = 0;
    out_len[0] = 0;
    or (name_ptr == 0) { return 0; };
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:name_ptr,name_len:name_len;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 sk[] = st.sym_kind;
    or (sk[j] != SYM_CONST) { return 0; };
    ls_bit64 sn[] = st.sym_node;
    ls_bit64 node = sn[j];
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;
    or (k != AST_ENUM_DECL) { return 0; };
    out_ptr[0] = get_ast_name_ptr:p,id:node;
    out_len[0] = get_ast_name_len:p,id:node;
    return 1;
}

// 表达式若是枚举（仅处理 IDENT：枚举成员常量 → 所属 bitSort；枚举变量 → 其类型是 bitSort）
ls_bit64 sema_expr_enum_type:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,out_ptr:(ls_bit64*)out_ptr,out_len:(ls_bit64*)out_len{
    out_ptr[0] = 0;
    out_len[0] = 0;
    or (id == 0) { return 0; };
    ls_bit64 ek = get_ast_kind:p,id:id;
    or (ek != AST_IDENT) { return 0; };
    ls_bit64 np = get_ast_name_ptr:p,id:id;
    ls_bit64 nl = get_ast_name_len:p,id:id;
    or (np == 0) { return 0; };
    // ① 枚举成员常量
    or (sema_enum_type_of_const:s,p:p,name_ptr:np,name_len:nl,out_ptr:out_ptr,out_len:out_len) { return 1; };
    // ② 枚举变量：查符号的类型节点（AST_TYPE）名字是否 bitSort 名
    SymTab *st = s.st;
    ls_bit64_symbol j = symtab_lookup:st,name_ptr:np,name_len:nl;
    or (j >= st.n_syms) { return 0; };
    ls_bit64 stn2[] = st.sym_type_node;
    ls_bit64 tnode = stn2[j];
    or (tnode == 0) { return 0; };
    or (tnode >= p.ast_count) { return 0; };
    ls_bit64 tnk = get_ast_kind:p,id:tnode;
    or (tnk != AST_TYPE) { return 0; };
    ls_bit64 tynp = get_ast_name_ptr:p,id:tnode;
    ls_bit64 tynl = get_ast_name_len:p,id:tnode;
    or (tynp == 0) { return 0; };
    or (sema_is_enum_type_name:s,p:p,name_ptr:tynp,name_len:tynl) {
        out_ptr[0] = tynp;
        out_len[0] = tynl;
        return 1;
    };
    return 0;
}

// ★ 2026-12-11（阶段2）：调用传参枚举专项检查。
//   返回 1 = 命中枚举（已判定并报错或放行），调用方跳过通用 type_compat。
//   返回 0 = 与枚举无关，调用方走常规 type_compat。
ls_bit64 enum_call_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_node:(ls_bit64)arg_node{
    ls_bit64 eap = 0;
    ls_bit64 eal = 0;
    ls_bit64 arg_is_enum = sema_expr_enum_type:s,p:p,id:arg_node,out_ptr:(&eap),out_len:(&eal);
    ls_bit64 pp = param_ts.ptr;
    ls_bit64 pl = param_ts.len;
    ls_bit64 par_is_enum = sema_is_enum_type_name:s,p:p,name_ptr:pp,name_len:pl;
    or (arg_is_enum == 0 && par_is_enum == 0) { return 0; };

    ls_bit64 ok = 0;

    // ① 枚举 → 枚举：同一 bitSort
    or (arg_is_enum == 1 && par_is_enum == 1) {
        or (eal == pl) {
            or ((str_eq:eap,len:eal,lit:pp,lit_len:pl) == 1) { ok = 1; };
        };
    };
    // ② 枚举 → 整数形参：枚举底层 == 形参类型
    or (arg_is_enum == 1 && par_is_enum == 0) {
        ls_bit64 uptr2 = 0;
        ls_bit64 ulen2 = 0;
        ls_bit64 uw2 = 0;
        ls_bit64 st2a = sema_enum_underlying_type:s,p:p,enum_ptr:eap,enum_len:eal,out_ptr:(&uptr2),out_len:(&ulen2),out_w:(&uw2);
        or (st2a == 2) {
            or (ulen2 == pl) {
                or ((str_eq:uptr2,len:ulen2,lit:pp,lit_len:pl) == 1) { ok = 1; };
            };
        } or (st2a == 1) {
            ls_bit64 lit_ptr2 = 0;
            ls_bit64 lit_len2 = 0;
            or (uw2 == 1) { lit_ptr2 = as_lit:"ls_bit8"; lit_len2 = 7; }
            or (uw2 == 2) { lit_ptr2 = as_lit:"ls_bit16"; lit_len2 = 8; }
            or (uw2 == 4) { lit_ptr2 = as_lit:"ls_bit32"; lit_len2 = 8; }
            or (uw2 == 8) { lit_ptr2 = as_lit:"ls_bit64"; lit_len2 = 8; };
            or (lit_len2 == pl) {
                or ((str_eq:lit_ptr2,len:lit_len2,lit:pp,lit_len:pl) == 1) { ok = 1; };
            };
        };
    };
    // ③ 整数 → 枚举形参：交回通用 type_compat（避免互递归）
    or (arg_is_enum == 0 && par_is_enum == 1) {
        return 0;
    };

    or (ok == 0) {
        ls_bit64 _hel = get_ast_line:p,id:arg_node;
        ls_bit64 _hec = get_ast_col:p,id:arg_node;
        ls_bit64 _hem = as_lit:"枚举数据类型不匹配";
        sema_add_error:s,line:_hel,col:_hec,msg_ptr:_hem,msg_len:27;
    };
    return 1;
}

open ls_bit64 check_typedef_decl:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 alias_ptr = get_ast_name_ptr(p, d);
    ls_bit64_size alias_len = get_ast_name_len(p, d);
    ls_bit64 base = get_ast_child1(p, d);
    symtab_insert(st, SYM_TYPE, alias_ptr, alias_len, d, base, 0, 0);
    return 0;
}


open ls_bit64 check_func_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64_size name_len = get_ast_name_len(p, d);

    ls_bit64_symbol existing = symtab_lookup_global(st, name_ptr, name_len);
    or (existing < st.n_syms) {
        ls_bit64 sk[] = st.sym_kind;
        or (sk[existing] == SYM_FUNC) {
            return 0;
        };
    };

    symtab_insert(st, SYM_FUNC, name_ptr, name_len, d, 0, 0, 0);
    // 用本地 Parser 算参数个数并存入符号表（避免跨模块时用他人的 AST id 数参数）
    ls_bit64 n_ch = ast_child_count(p, d);
    ls_bit64 cp = 0;
    ls_bit64 kp = 0;
    loop (; kp < n_ch ; ; ;) {
        ls_bit64 cc = ast_child(p, d, kp);
        or (get_ast_kind(p, cc) == AST_PARAM) { cp = cp + 1; };
        kp = kp + 1;
    };
    // 找到刚插入的符号（全局最后一条同名）回填
    ls_bit64_symbol fi = symtab_lookup_global(st, name_ptr, name_len);
    or (fi < st.n_syms) {
        ls_bit64 spc2[] = st.sym_param_count;
        spc2[fi] = cp;
    };
    return 0;
}


// body_has_return：递归扫描函数体，是否存在 AST_RETURN。
// 用于「ls_void 函数不能 return / 非 ls_void 函数必须 return」的整体校验。
ls_bit64 body_has_return:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, node);
    or (kind == AST_RETURN) { return 1; };
    or (kind == AST_RETURN_CONTRACT) { return 1; };
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, node);
        ls_bit64 i = 0;
        ls_bit64 hit = 0;
        loop (; i < n ; ; ;) {
            ls_bit64 _hv404 = ast_child(p, node, i);
            or (hit == 0 && body_has_return(p, _hv404) == 1) { hit = 1; };
            i = i + 1;
        };

        or (hit == 1) { return 1; };
        return 0;
    };
    or (kind == AST_IF) {
        ls_bit64 _hv405 = get_ast_child1(p, node);
        or (body_has_return(p, _hv405) == 1) { return 1; };
        ls_bit64 _hv406 = get_ast_child2(p, node);
        or (body_has_return(p, _hv406) == 1) { return 1; };
        ls_bit64 _hv407 = get_ast_child3(p, node);
        or (body_has_return(p, _hv407) == 1) { return 1; };
        return 0;
    };
    or (kind == AST_FOR) {
        ls_bit64 n2 = ast_child_count(p, node);
        ls_bit64 i2 = 0;
        ls_bit64 hit2 = 0;
        loop (; i2 < n2 ; ; ;) {
            ls_bit64 _hv408 = ast_child(p, node, i2);
            or (hit2 == 0 && body_has_return(p, _hv408) == 1) { hit2 = 1; };
            i2 = i2 + 1;
        };

        or (hit2 == 1) { return 1; };
        return 0;
    };
    or (kind == AST_OR_CHAIN) {
        ls_bit64 n3 = ast_child_count(p, node);
        ls_bit64 i3 = 0;
        ls_bit64 hit3 = 0;
        loop (; i3 < n3 ; ; ;) {
            ls_bit64 _hv409 = ast_child(p, node, i3);
            or (hit3 == 0 && body_has_return(p, _hv409) == 1) { hit3 = 1; };
            i3 = i3 + 1;
        };

        or (hit3 == 1) { return 1; };
        return 0;
    };
    // OR_BRANCH：child1 = cond，child2 = body。C 侧只扫 body，这里同样只看 body。
    or (kind == AST_OR_BRANCH) {
        ls_bit64 _hv79 = get_ast_child2(p, node);
        return body_has_return(p, _hv79);
    };
    return 0;
}

// ============================================================
// ★ 2026-12-04（报错飘移修复，与 C 侧 find_fallthrough_stmt 对齐）：
//   非 void 函数缺兜底 return 时，找到「最后一条不必然离开函数」的语句，
//   把错误定位到它本身（or 链 → `or` 关键字行），而不是签名行/函数尾 `}`。
//   纯定位用途，不改任何生成结果。
// ============================================================
// 定位函数体里「最后一条不必然离开」的语句，返回其 AST id（找不到返回 0）
ls_bit64 find_fallthrough_stmt:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 kind = get_ast_kind(p, node);
    or (kind == AST_BLOCK) {
        ls_bit64 n = ast_child_count(p, node);
        or (n <= 0) { return 0; };
        ls_bit64 i = 0;
        loop (; i < n ; ; ;) {
            ls_bit64 _hv410 = ast_child(p, node, i);
            or (body_has_return(p, _hv410) == 1) { return 0; };
            i = i + 1;
        };
        // 最后一条语句本身是否必然离开？不必然 → 递归（BLOCK 内层再钻），
        // 否则（必然离开）上面的循环已 return 0。
        ls_bit64 last = ast_child(p, node, n - 1);
        ls_bit64 inner = find_fallthrough_stmt(p, last);
        or (inner != 0) { return inner; };
        return last;
    };
    or (kind == AST_IF) { return node; };
    or (kind == AST_OR_CHAIN) { return node; };
    return node;
}


// ============================================================
// v3.1 strict-contract 规则 A/B（对齐 C 侧 sema.c / 生产侧 main.ls / 自举侧 main_ls）
//   规则 A：open + 有参数 → 必须有 函数契约 @f(...) OR 返回契约 return @(P);
//   规则 B：open + 非 ls_void → 必须有 返回契约 return @(P);
//   ⚠️ 默认关（g_contract_strict = 0，存量契约未补齐），仅 --strict-contract 开启。
//   ⚠️ 与 C 侧的差别：连山有 ast_child / ast_child_count 通用访问器，
//      直接遍历 children 即可，不需要按 kind 手写 switch。
//   ★★ 血泪坑（docs/DEV_NOTES.md 2026-11-15 坑 1）：递归函数**不能传指针输出参数**，
//      递归下去指针失效为 0 → SIGSEGV。改成「返回位标志」。
// ============================================================
ls_bit64 contract_scan_in_body:(Parser*)p,node:(ls_bit64)node{
    or (node == 0) { return 0; };
    ls_bit64 hit = 0;
    ls_bit64 k = get_ast_kind(p, node);
    or (k == AST_CALL_CONTRACT)   { hit = hit | 1; };   // bit0 = 函数契约
    or (k == AST_RETURN_CONTRACT) { hit = hit | 2; };   // bit1 = 返回契约
    ls_bit64 n = ast_child_count(p, node);
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 _hv81 = ast_child(p, node, i);
        hit = hit | contract_scan_in_body(p, _hv81);
    };

    ls_bit64 _hv82 = get_ast_child1(p, node);
    hit = hit | contract_scan_in_body(p, _hv82);
    ls_bit64 _hv83 = get_ast_child2(p, node);
    hit = hit | contract_scan_in_body(p, _hv83);
    ls_bit64 _hv84 = get_ast_child3(p, node);
    hit = hit | contract_scan_in_body(p, _hv84);
    return hit;
}


// ★ 2026-12-02：取函数节点上的 ENSURE: 返回契约条件 AST id（无则 0）
//   ENSURE 节点存在 FUNC_DECL 的 child4（ast_set_child4，不占参数列表）
ls_bit64 get_ensure_cond:(Parser*)p,fid:(ls_bit64)fid{
    ls_bit64 en = get_ast_child4(p, fid);
    or (en == 0 || get_ast_kind(p, en) != AST_ENSURE_COND) { return 0; };
    return get_ast_child1(p, en);
}

// ★ 2026-12-03（对齐 C 版 check_contract_cond_syms）：
//   契约条件里调用的函数必须已声明。连山版没有 kind 过滤的 lookup，
//   用 symtab_lookup（任意 kind）近似，命中即认为「可见」。
ls_bit64 check_contract_cond_syms:(Sema*)s,p:(Parser*)p,n:(ls_bit64)n{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, n);
        or (callee != 0 && get_ast_kind(p, callee) == AST_IDENT) {
            ls_bit64 cnp = get_ast_name_ptr(p, callee);
            ls_bit64 cnl = get_ast_name_len(p, callee);
            SymTab *stp = s.st;
            ls_bit64_symbol hit = symtab_lookup(stp, cnp, cnl);
            ls_bit64 nsyms = stp.n_syms;
            or (hit >= nsyms) {
                ls_bit64 _hv3 = get_ast_line(p, callee);
                ls_bit64 _hv4 = get_ast_col(p, callee);
                ls_bit64 _hv143 = as_lit:"契约条件里调用了未声明的函数";
                sema_add_error:s,line:_hv3,col:_hv4,msg_ptr:_hv143,msg_len:45;
            };
        };
        ls_bit64 nc = ast_child_count(p, n);
        ls_bit64 ic = 1;
        loop (; ic < nc ; ; ;) {
            ls_bit64 _hv85 = ast_child(p, n, ic);
            check_contract_cond_syms(s, p, _hv85);
            ic = ic + 1;
        };

        return 0;
    };
    or (k == AST_BINARY) {
        ls_bit64 _hv86 = get_ast_child1(p, n);
        check_contract_cond_syms(s, p, _hv86);
        ls_bit64 _hv87 = get_ast_child2(p, n);
        check_contract_cond_syms(s, p, _hv87);
        return 0;
    };
    or (k == AST_UNARY || k == AST_DEREF || k == AST_ADDR || k == AST_CAST) {
        ls_bit64 _hv88 = get_ast_child1(p, n);
        check_contract_cond_syms(s, p, _hv88);
        return 0;
    };
    return 0;
}

// ★ 2026-12-03（对齐 C 版 check_return 的 ENSURE 分支）：
//   ENSURE:cond —— 条件里不能有未声明名字；编译期可折叠为假 → 报错。
//   C 版在每次 return 都查（重复报），这里进函数体前查一次，结果等价。
ls_bit64 ensure_first_ident_id:(Parser*)p,n:(ls_bit64)n{
    ls_bit64 cur = n;
    loop (; cur != 0 ; ; ;) {
        ls_bit64 k = get_ast_kind(p, cur);
        or (k == AST_IDENT) { return cur; };
        or (k == AST_BINARY) { cur = get_ast_child1(p, cur); } or (1) {
            or (k == AST_UNARY || k == AST_DEREF || k == AST_ADDR || k == AST_CAST) {
                cur = get_ast_child1(p, cur);
            } or (1) {
                return 0;
            };
        };
    };
    return 0;
}

ls_bit64 ensure_ret_ident:(Parser*)p,en:(ls_bit64)en{
    or (en == 0) { return 0; };
    or (get_ast_kind(p, en) != AST_ENSURE_COND) { return 0; };
    ls_bit64 id = get_ast_child1(p, en);
    return ensure_first_ident_id(p, id);
}

ls_bit64 check_ensure_cond:(Sema*)s,p:(Parser*)p,fid:(ls_bit64)fid{
    ls_bit64 cnd = get_ensure_cond(p, fid);
    or (cnd == 0) { return 0; };
    ls_bit64 en = get_ast_child4(p, fid);
    ls_bit64 rid = ensure_ret_ident(p, en);
    or (rid != 0) {
        ls_bit64 rnp = get_ast_name_ptr(p, rid);
        ls_bit64 rnl = get_ast_name_len(p, rid);
        ls_bit64 clash = 0;
        ls_bit64 np2 = ast_child_count(p, fid);
        ls_bit64 pi2 = 0;
        loop (; pi2 < np2 ; ; ;) {
            ls_bit64 pc2 = ast_child(p, fid, pi2);
            or (get_ast_kind(p, pc2) == AST_PARAM) {
                ls_bit64 pp2 = get_ast_name_ptr(p, pc2);
                ls_bit64 pl2 = get_ast_name_len(p, pc2);
                or (str_eq(pp2, pl2, rnp, rnl) == 1) { clash = 1; };
            };
            pi2 = pi2 + 1;
        };
        or (clash == 1) {
            ls_bit64 _yq4 = as_lit("ENSURE 返回协议只管返回值：'");
            ls_bit64 _yq5 = as_lit("' 是形参名，形参请用 REQUIRE 声明");
            ErrMsg *emx = make_err_msg(p, _yq4, 38, rnp, rnl, _yq5, 44);
            ls_bit64 _xq403 = get_ast_col(p, rid);
            ls_bit64 _xq404 = get_ast_line(p, rid);
            sema_add_error(s, _xq404, _xq403, emx.ptr, emx.len);
        };
    };
    check_contract_cond_syms(s, p, cnd);
    // 编译期折叠：假 → 报错（空 EvalCtx：无参数常量）
    EvalCtx *ectx = ls_alloc(40);
    ectx.param_names = 0;
    ectx.param_name_lens = 0;
    ectx.param_const_vals = 0;
    ectx.n_params = 0;
    ls_bit64 v = 0;
    or (eval_const_expr(s, p, cnd, ectx, &v) == 1) {
        or (v == 0) {
            ls_bit64 _hv5 = get_ast_line(p, cnd);
            ls_bit64 _hv6 = get_ast_col(p, cnd);
            ls_bit64 _hv144 = as_lit:"ENSURE 契约违反：返回条件编译期为假";
            sema_add_error:s,line:_hv5,col:_hv6,msg_ptr:_hv144,msg_len:50;
        };
    };
    return 0;
}

ls_bit64 check_strict_contract:(Sema*)s,p:(Parser*)p,fn_node:(ls_bit64)fn_node{
    or (g_contract_strict != 1) { return 0; };
    or (fn_node == 0 || get_ast_kind(p, fn_node) != AST_FUNC_DECL) { return 0; };

    ls_bit64 flags = get_ast_flags(p, fn_node);
    ls_bit64 is_open = (flags & AST_FLAG_FUNC_IS_OPEN) / AST_FLAG_FUNC_IS_OPEN;
    or (is_open == 0) { return 0; };

    // 数参数
    ls_bit64 n = ast_child_count(p, fn_node);
    ls_bit64 n_params = 0;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 c = ast_child(p, fn_node, i);
        or (get_ast_kind(p, c) == AST_PARAM) { n_params = n_params + 1; };
        i = i + 0;
    };


    // 扫 body 里的契约节点
    ls_bit64 hit = 0;
    ls_bit64 body = get_ast_child2(p, fn_node);
    or (body != 0) { hit = contract_scan_in_body(p, body); };
    ls_bit64 has_call_c = hit & 1;
    ls_bit64 has_ret_c = (hit >> 1) & 1;
    // ★ 2026-12-02：ENSURE:P 等价旧「返回契约 return @(P);」；形参 REQUIRE 等价旧「函数契约」
    or (get_ensure_cond(p, fn_node) != 0) { has_ret_c = 1; };
    {
        ls_bit64 pi = 0;
        loop (; pi < n ; pi = pi + 1;) {
            ls_bit64 pc = ast_child(p, fn_node, pi);
            or (get_ast_kind(p, pc) == AST_PARAM && get_ast_op(p, pc) == AST_OP_REQUIRE) { has_call_c = 1; };
            pi = pi + 0;
        };
    }

    // 规则 A：open 有参数 → 必须有函数契约 OR 返回契约
    or (n_params > 0 && has_call_c == 0 && has_ret_c == 0) {
        ls_bit64 _hv7 = get_ast_line(p, fn_node);
        ls_bit64 _hv8 = get_ast_col(p, fn_node);
        ls_bit64 _hv145 = as_lit:"open 函数有参数时必须写函数契约 @被调函数(传参)";
        ls_bit64 _hv445 = as_lit:"open 函数有参数时必须写函数契约 @被调函数(传参)";
        ls_bit64 _hv355 = ls_strlen(_hv445);
        sema_add_error:s,line:_hv7,col:_hv8,msg_ptr:_hv145,msg_len:_hv355;
    };

    // 规则 B：open 非 ls_void → 必须有返回契约
    //   ★ 不能调 type_from_ast（坑 3：内部 malloc），直接读 name_ptr/len
    ls_bit64 ret_node = get_ast_child3(p, fn_node);
    or (ret_node != 0 && get_ast_kind(p, ret_node) == AST_TYPE) {
        ls_bit64 rp = get_ast_name_ptr(p, ret_node);
        ls_bit64 rl = get_ast_name_len(p, ret_node);
        ls_bit64 is_void = 0;
        ls_bit64 _hv146 = as_lit:"void";
        or ((str_eq:rp,len:rl,lit:_hv146,lit_len:4) == 1) { is_void = 1; };
        ls_bit64 _hv147 = as_lit:"ls_void";
        or ((str_eq:rp,len:rl,lit:_hv147,lit_len:7) == 1) { is_void = 1; };
        or (is_void == 0 && has_ret_c == 0) {
            ls_bit64 _hv9 = get_ast_line(p, fn_node);
            ls_bit64 _hv10 = get_ast_col(p, fn_node);
            ls_bit64 _hv148 = as_lit:"open 非 ls_void 函数必须写返回契约 return @(条件);";
            ls_bit64 _hv446 = as_lit:"open 非 ls_void 函数必须写返回契约 return @(条件);";
            ls_bit64 _hv358 = ls_strlen(_hv446);
            sema_add_error:s,line:_hv9,col:_hv10,msg_ptr:_hv148,msg_len:_hv358;
        };
    };
    return 0;
}


open ls_bit64 check_func_body:(Sema*)s,p:(Parser*)p,d:(ls_bit64)d{
    // 进函数 scope（depth=1）
    symtab_push_scope(s.st);
    // ★ 2026-12-04：记录本函数体符号起点（此时形参尚未插入 → 起点含形参）
    //   命名唯一性检查只在此下标之后查，天然不串到上一个函数。
    {
        SymTab *stc = s.st;
        s.cur_func_sym_start = stc.n_syms;
    }

    // ★ 2026-12-02：保存外层 ensure，登记本函数 ENSURE 契约（函数体/return 检查用）
    s.saved_ensure = s.cur_ensure_cond;
    s.cur_ensure_cond = get_ensure_cond(p, d);
    // ★ 2026-12-03（对齐 C 版 check_return 的 ENSURE 分支）：
    //   ENSURE:cond 里出现未声明的名字 / 编译期可折叠为假 → 报错。
    //   C 版是在每个 return 里查（会重复报），这里在进函数体前查一次即可，
    //   结果等价且不刷屏。放在参数登记（下面 for 循环）之后，形参才可见。

    // ============================================================
    // v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
    // 规则 A/B/C/E（open 函数必须/禁止写旧契约）一并作废，契约只走 '@' 三种形态。
    // v2.0：登记当前函数节点（规则 18 用），函数体检查完恢复 0
    s.cur_func = d;

    // ★ v3.1 strict-contract 规则 A/B（对齐 main_ls / C 侧 check_strict_contract）
    //   放在参数收集之前：先判「契约写没写」，再建符号表。
    check_strict_contract(s, p, d);

    // 收集参数（PARAM，depth=1）
    ls_bit64 n = ast_child_count(p, d);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, d, i);
        or (get_ast_kind(p, c) == AST_PARAM) {
            ls_bit64 pname_ptr = get_ast_name_ptr(p, c);
            ls_bit64_size pname_len = get_ast_name_len(p, c);
            ls_bit64 ptype = get_ast_child1(p, c);
            symtab_insert(s.st, SYM_PARAM, pname_ptr, pname_len, c, ptype, 0, 0);
        };
        i = i + 1;
    };


    // v2.0：契约类型声明形态的变量也入符号表（供函数体引用）
    {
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
        };

    }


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
            ls_bit64 _hv149 = as_lit:"ls_void";
            or ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv149,lit_len:7) == 1) { ret_is_void = 1; };
            ls_bit64 _hv150 = as_lit:"void";
            or ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv150,lit_len:4) == 1) { ret_is_void = 1; };
            ls_bit64 has_ret = body_has_return(p, body);
            /* ★ 2026-12-21 对齐自举版 sema.ls：ls_void 函数允许 return;（裸 return 早退） */
            or (ret_is_void == 0 && has_ret == 0) {
                // ★ 2026-12-04：定位到最后一条不必然离开的语句（or 链 → `or` 行），
                //   找不到再退回签名行（与 C 侧 find_fallthrough_stmt 对齐）
                ls_bit64 ffs = find_fallthrough_stmt(p, body);
                ls_bit64 e_line = get_ast_line(p, d);
                ls_bit64 e_col  = get_ast_col(p, d);
                or (ffs != 0) {
                    e_line = get_ast_line(p, ffs);
                    e_col  = get_ast_col(p, ffs);
                };
                ls_bit64 _hv152 = as_lit:"非 ls_void 函数内必须有 return";
                sema_add_error:s,line:e_line,col:e_col,msg_ptr:_hv152,msg_len:37;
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
    // ★ 2026-12-04：离开函数体，作废起点（防止跨函数串号）
    s.cur_func_sym_start = 0 - 1;
    return 0;
}


ls_bit64 check_block:(Sema*)s,p:(Parser*)p,blk:(ls_bit64)blk,fn_ret_ts:(TypeStr*)fn_ret_ts{
    // ★ 2026-12-04（对齐 C 版 check_block）：块不再新开作用域。
    //   整个函数体共用一个作用域 → 无论嵌套多少层，名字都不许重名。
    //   作用域由 check_func_body 统一 push/pop，这里只管走语句。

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
        or (ks == AST_RETURN_CONTRACT) {
            check_return_contract_s(s, p, stmt, fn_ret_ts);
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

                // ===== S5.2 临时检查：同一个 or 块内不能同时有 stop_or + loopStop / return =====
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
                        ls_bit64 _hv447 = as_lit:"orNext 和 loopStop 不能同时出现在同一个 or 块中";
                        ls_bit64_size msg_len = ls_strlen(_hv447);
                        ls_bit64 _hv13 = get_ast_line(p, branch);
                        ls_bit64 _hv14 = get_ast_col(p, branch);
                        ls_bit64 _hv153 = as_lit:"orNext 和 loopStop 不能同时出现在同一个 or 块中";
                        sema_add_error:s,line:_hv13,col:_hv14,msg_ptr:_hv153,msg_len:msg_len;
                    };
                    or (has_stop_or == 1 && has_return == 1) {
                        ls_bit64 _hv448 = as_lit:"orNext 和 return 不能同时出现在同一个 or 块中";
                        ls_bit64 msg_len2 = ls_strlen(_hv448);
                        ls_bit64 _hv15 = get_ast_line(p, branch);
                        ls_bit64 _hv16 = get_ast_col(p, branch);
                        ls_bit64 _hv154 = as_lit:"orNext 和 return 不能同时出现在同一个 or 块中";
                        sema_add_error:s,line:_hv15,col:_hv16,msg_ptr:_hv154,msg_len:msg_len2;
                    };
                };

                or (body2 != 0) { check_block(s, p, body2,fn_ret_ts); };
                jo = jo + 1;
            };

            s.in_or_chain = s.in_or_chain - 1;
        };
        or (ks == AST_STOP_OR) {
            or (s.in_or_chain == 0) {
                ls_bit64 _hv17 = get_ast_line(p, stmt);
                ls_bit64 _hv18 = get_ast_col(p, stmt);
                ls_bit64 _hv155 = as_lit:"orNext不跳出继续下一个or";
                ls_bit64 _hv449 = as_lit:"orNext不跳出继续下一个or";
                ls_bit64 _hv359 = ls_strlen(_hv449);
                sema_add_error:s,line:_hv17,col:_hv18,msg_ptr:_hv155,msg_len:_hv359;
            };
        };

        i = i + 1;
    };

    return 0;
}

// ============================================================
// v2.0（2026-11-11）：规则 18 —— return 表达式必须包含
//   @OutputEnsures 声明的变量。与 C 侧 ls_outputEnsures_check_return 对齐。
//
// ★ 这是**无条件语义规则**，不受 --no-contract 影响：
//   用户写了 @OutputEnsures(ls_bit64 R)，就声明「返回对象是 R」。
//   return 不含 R → 契约没有可验证对象，阶段 2 的运行期守卫也无从展开。
//
// 用通用 ast_child 递归，不用按 kind 分支（连山有 ast_child/ast_child_count）。
// 返回 1 = 找到了，0 = 没找到
// ============================================================
ls_bit64 expr_contains_name:(Parser*)p,node:(ls_bit64)node,nptr:(ls_bit64)nptr,nlen:(ls_bit64)nlen{
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) == AST_IDENT) {
        ls_bit64 iptr = get_ast_name_ptr(p, node);
        ls_bit64 ilen = get_ast_name_len(p, node);
        // str_eq:sp,len:len,lit:lit,lit_len:lit_len 是按长度逐字节比较，两个指针都行
        or (iptr != 0 && (str_eq:iptr,len:ilen,lit:nptr,lit_len:nlen) == 1) { return 1; };
    };
    ls_bit64 n = ast_child_count(p, node);
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1;) {
        ls_bit64 _hv411 = ast_child(p, node, i);
        or (expr_contains_name(p, _hv411, nptr, nlen) == 1) { return 1; };
    };

    return 0;
}


// 规则 18 主检查：ret_expr 是否含 @OutputEnsures 声明形态的变量
// 返回 0 = 通过（或不需要检查），1 = 已报错
ls_bit64 contract_check_return_ident:(Sema*)s,p:(Parser*)p,ret_id:(ls_bit64)ret_id,ret_expr:(ls_bit64)ret_expr{
    or (ret_expr == 0) { return 0; };
    ls_bit64 fn = s.cur_func;
    or (fn == 0) { return 0; };

    ls_bit64 *fs[] = p.func_req_start;
    ls_bit64 *fc[] = p.func_req_count;
    ls_bit64 start = fs[fn];
    ls_bit64 cnt = fc[fn];
    or (cnt == 0) { return 0; };

    ls_bit64 *fpre[] = p.req_is_pre;
    ls_bit64 *ftf[]  = p.req_is_type_form;
    ls_bit64 *fnp[]  = p.req_name_ptr;
    ls_bit64 *fnl[]  = p.req_name_len;

    ls_bit64 n_decl = 0;
    ls_bit64 i = 0;
    loop (; i < cnt ; i = i + 1;) {
        ls_bit64 k = start + i;
        // 只看 @OutputEnsures（is_pre == 0）且类型声明形态
        or (fpre[k] == 0 && ftf[k] == 1 && fnp[k] != 0) {
            or (expr_contains_name(p, ret_expr, fnp[k], fnl[k]) == 1) { return 0; };
            n_decl = n_decl + 1;
        };
    };


    // 有声明形态但 return 表达式一个都没引用 → 报错
    or (n_decl > 0) {
        ls_bit64 _hv19 = get_ast_line(p, ret_id);
        ls_bit64 _hv20 = get_ast_col(p, ret_id);
        ls_bit64 _hv156 = as_lit:"@OutputEnsures return 表达式必须包含 @OutputEnsures 声明的变量";
        sema_add_error:s,line:_hv19,col:_hv20,msg_ptr:_hv156,msg_len:74;
        return 1;
    };
    return 0;
}


ls_bit64 check_return_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,fn_ret_ts:(TypeStr*)fn_ret_ts{
    ls_bit64 expr_id = get_ast_child1(p, id);

    // v2.0（2026-11-11）：规则 18 —— return 必须含 @OutputEnsures 声明变量
    //   ★ 无条件执行，不受 check_contract / strict 影响（与 C 侧一致）
    contract_check_return_ident(s, p, id, expr_id);

    // S4: 返回类型匹配
    or (fn_ret_ts != 0) {
        ls_bit64 _hv157 = as_lit:"void";
                                    ls_bit64 _hv158 = as_lit:"ls_void";
        ls_bit64 is_void = ((str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv157,lit_len:4) == 1 ||
                            (str_eq:(fn_ret_ts.ptr),len:(fn_ret_ts.len),lit:_hv158,lit_len:7) == 1);
        or (is_void == 1) {
            or (expr_id != 0) {
                ls_bit64 _hv21 = get_ast_line(p, id);
                ls_bit64 _hv22 = get_ast_col(p, id);
                ls_bit64 _hv159 = as_lit:"void 函数不能 return 值";
                sema_add_error:s,line:_hv21,col:_hv22,msg_ptr:_hv159,msg_len:28;
            };
            return 0;
        };
        or (expr_id == 0) {
            ls_bit64 _hv23 = get_ast_line(p, id);
            ls_bit64 _hv24 = get_ast_col(p, id);
            ls_bit64 _hv160 = as_lit:"非 void 函数必须 return 值";
            sema_add_error:s,line:_hv23,col:_hv24,msg_ptr:_hv160,msg_len:32;
            return 0;
        };
        TypeStr *et = check_expr(s, p, expr_id);



        ls_bit64 etv = et;
        or (etv != 0 && type_compat(et, fn_ret_ts) != 1) {
            // return 类型不匹配
            ls_bit64 _hv25 = get_ast_line(p, id);
            ls_bit64 _hv26 = get_ast_col(p, id);
            ls_bit64 _hv161 = as_lit:"return type mismatch";
            sema_add_error:s,line:_hv25,col:_hv26,msg_ptr:_hv161,msg_len:20;
        };
    };

    or (expr_id != 0) {
        check_expr(s, p, expr_id);
    };
    return 0;
}



// ============================================================
// v3.1 三种契约：返回契约 / 变量契约（对齐 C 侧 sema.c）
// ============================================================

// 谓词里是否残留未解析的契约节点
ls_bit64 pred_has_at:(Parser*)p,n:(ls_bit64)n{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);
    or (k == AST_CALL_CONTRACT) { return 1; };
    or (k == AST_RETURN_CONTRACT) { return 1; };
    or (k == AST_VAR_CONTRACT) { return 1; };

    ls_bit64 _hv412 = get_ast_child1(p, n);
    or (k == AST_UNARY) { return pred_has_at(p, _hv412); };
    ls_bit64 _hv413 = get_ast_child1(p, n);
    or (k == AST_ADDR)  { return pred_has_at(p, _hv413); };
    ls_bit64 _hv414 = get_ast_child1(p, n);
    or (k == AST_DEREF) { return pred_has_at(p, _hv414); };
    ls_bit64 _hv415 = get_ast_child1(p, n);
    or (k == AST_CAST)  { return pred_has_at(p, _hv415); };
    or (k == AST_BINARY) {
        ls_bit64 _hv416 = get_ast_child1(p, n);
        or (pred_has_at(p, _hv416) == 1) { return 1; };
        ls_bit64 _hv95 = get_ast_child2(p, n);
        return pred_has_at(p, _hv95);
    };
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count(p, n);
        ls_bit64 ic = 1;
        loop (; ic < nc ; ; ;) {
            ls_bit64 _hv417 = ast_child(p, n, ic);
            or (pred_has_at(p, _hv417) == 1) { return 1; };
            ic = ic + 1;
        };

        return 0;
    };
    return 0;
}


// AST 是否引用了指定名字
ls_bit64 ast_refs_ident:(Parser*)p,n:(ls_bit64)n,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr(p, n);
        ls_bit64 nl = get_ast_name_len(p, n);
        or (nl == name_len && (str_eq:np,len:nl,lit:name_ptr,lit_len:name_len) == 1) { return 1; };
        return 0;
    };
    ls_bit64 _hv418 = get_ast_child1(p, n);
    or (k == AST_UNARY) { return ast_refs_ident(p, _hv418, name_ptr, name_len); };
    ls_bit64 _hv419 = get_ast_child1(p, n);
    or (k == AST_ADDR)  { return ast_refs_ident(p, _hv419, name_ptr, name_len); };
    ls_bit64 _hv420 = get_ast_child1(p, n);
    or (k == AST_DEREF) { return ast_refs_ident(p, _hv420, name_ptr, name_len); };
    ls_bit64 _hv421 = get_ast_child1(p, n);
    or (k == AST_CAST)  { return ast_refs_ident(p, _hv421, name_ptr, name_len); };
    or (k == AST_BINARY) {
        ls_bit64 _hv422 = get_ast_child1(p, n);
        or (ast_refs_ident(p, _hv422, name_ptr, name_len) == 1) { return 1; };
        ls_bit64 _hv102 = get_ast_child2(p, n);
        return ast_refs_ident(p, _hv102, name_ptr, name_len);
    };
    or (k == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 _hv423 = get_ast_child1(p, n);
        or (ast_refs_ident(p, _hv423, name_ptr, name_len) == 1) { return 1; };
        ls_bit64 _hv104 = get_ast_child2(p, n);
        return ast_refs_ident(p, _hv104, name_ptr, name_len);
    };
    or (k == AST_MEMBER_ACCESS) {
        ls_bit64 _hv105 = get_ast_child1(p, n);
        return ast_refs_ident(p, _hv105, name_ptr, name_len);
    };
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count(p, n);
        ls_bit64 ic = 0;
        loop (; ic < nc ; ; ;) {
            ls_bit64 _hv424 = ast_child(p, n, ic);
            or (ast_refs_ident(p, _hv424, name_ptr, name_len) == 1) { return 1; };
            ic = ic + 1;
        };

        return 0;
    };
    return 0;
}


// AST 里是否含「init 中出现过的标识符」
ls_bit64 ast_has_ident_in:(Parser*)p,n:(ls_bit64)n,init:(ls_bit64)init{
    or (n == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);
    or (k == AST_IDENT) {
        ls_bit64 np = get_ast_name_ptr(p, n);
        ls_bit64 nl = get_ast_name_len(p, n);
        or (init == 0) { return 1; };
        return ast_refs_ident(p, init, np, nl);
    };
    ls_bit64 _hv425 = get_ast_child1(p, n);
    or (k == AST_UNARY) { return ast_has_ident_in(p, _hv425, init); };
    ls_bit64 _hv426 = get_ast_child1(p, n);
    or (k == AST_ADDR)  { return ast_has_ident_in(p, _hv426, init); };
    ls_bit64 _hv427 = get_ast_child1(p, n);
    or (k == AST_DEREF) { return ast_has_ident_in(p, _hv427, init); };
    ls_bit64 _hv428 = get_ast_child1(p, n);
    or (k == AST_CAST)  { return ast_has_ident_in(p, _hv428, init); };
    or (k == AST_BINARY) {
        ls_bit64 _hv429 = get_ast_child1(p, n);
        or (ast_has_ident_in(p, _hv429, init) == 1) { return 1; };
        ls_bit64 _hv112 = get_ast_child2(p, n);
        return ast_has_ident_in(p, _hv112, init);
    };
    or (k == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 _hv430 = get_ast_child1(p, n);
        or (ast_has_ident_in(p, _hv430, init) == 1) { return 1; };
        ls_bit64 _hv114 = get_ast_child2(p, n);
        return ast_has_ident_in(p, _hv114, init);
    };
    or (k == AST_MEMBER_ACCESS) {
        ls_bit64 _hv115 = get_ast_child1(p, n);
        return ast_has_ident_in(p, _hv115, init);
    };
    or (k == AST_CALL) {
        ls_bit64 nc = ast_child_count(p, n);
        ls_bit64 ic = 0;
        loop (; ic < nc ; ; ;) {
            ls_bit64 _hv431 = ast_child(p, n, ic);
            or (ast_has_ident_in(p, _hv431, init) == 1) { return 1; };
            ic = ic + 1;
        };

        return 0;
    };
    return 0;
}


// 谓词形态校验：只允许「单一比较」或「布尔返回函数调用」
//   what_ptr/what_len = "返回契约" / "变量契约"
ls_bit64 check_pred_form:(Parser*)p,s:(Sema*)s,cond:(ls_bit64)cond,what_ptr:(ls_bit64)what_ptr,what_len:(ls_bit64)what_len{
    or (cond == 0) { return 0; };

    or (pred_has_at(p, cond) == 1) {
        ls_bit64 _hv27 = get_ast_line(p, cond);
        ls_bit64 _hv28 = get_ast_col(p, cond);
        ls_bit64 _hv162 = as_lit:"谓词内不能出现 @";
        sema_add_error:s,line:_hv27,col:_hv28,msg_ptr:_hv162,msg_len:23;
        return 0;
    };

    // A：单一比较
    ls_bit64 k = get_ast_kind(p, cond);
    or (k == AST_BINARY) {
        ls_bit64 op = get_ast_op(p, cond);
        or (op == AST_OP_EQ) { return 1; };
        or (op == AST_OP_NE) { return 1; };
        or (op == AST_OP_LT) { return 1; };
        or (op == AST_OP_GT) { return 1; };
        or (op == AST_OP_LE) { return 1; };
        or (op == AST_OP_GE) { return 1; };
    };

    // B：布尔返回函数调用
    or (k == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, cond);
        or (get_ast_kind(p, callee) == AST_IDENT) { return 1; };
    };

    ls_bit64 _hv29 = get_ast_line(p, cond);
    ls_bit64 _hv30 = get_ast_col(p, cond);
    ls_bit64 _hv163 = as_lit:"谓词的形态不合法：只允许单一比较或布尔返回函数调用";
    sema_add_error:s,line:_hv29,col:_hv30,msg_ptr:_hv163,msg_len:75;
    return 0;
}


// 返回契约 return @(P);
ls_bit64 check_return_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,fn_ret_ts:(TypeStr*)fn_ret_ts{
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) != AST_RETURN_CONTRACT) { return 0; };

    // ls_void 函数禁止
    or (fn_ret_ts != 0) {
        ls_bit64 tp = fn_ret_ts[0];
        ls_bit64 tl = fn_ret_ts[1];
        ls_bit64 _hv164 = as_lit:"void";
        ls_bit64 _hv165 = as_lit:"ls_void";
        or ((str_eq:tp,len:tl,lit:_hv164,lit_len:4) == 1 || (str_eq:tp,len:tl,lit:_hv165,lit_len:7) == 1) {
            ls_bit64 _hv31 = get_ast_line(p, node);
            ls_bit64 _hv32 = get_ast_col(p, node);
            ls_bit64 _hv166 = as_lit:"ls_void 函数不能用返回契约";
            sema_add_error:s,line:_hv31,col:_hv32,msg_ptr:_hv166,msg_len:35;
            return 0;
        };
    };

    ls_bit64 cond = get_ast_child1(p, node);
    or (cond == 0) {
        ls_bit64 _hv33 = get_ast_line(p, node);
        ls_bit64 _hv34 = get_ast_col(p, node);
        ls_bit64 _hv167 = as_lit:"返回契约缺少谓词";
        sema_add_error:s,line:_hv33,col:_hv34,msg_ptr:_hv167,msg_len:24;
        return 0;
    };

    ls_bit64 _hv168 = as_lit:"返回契约";
    or ((check_pred_form:p,s:s,cond:cond,what_ptr:_hv168,what_len:12) == 0) { return 0; };
    check_expr(s, p, cond);

    // 编译期折叠：假 → 报错（空 EvalCtx：无参数常量）
    EvalCtx *ectx = ls_alloc(40);
    ectx.param_names = 0;
    ectx.param_name_lens = 0;
    ectx.param_const_vals = 0;
    ectx.n_params = 0;
    ls_bit64 v = 0;
    or (eval_const_expr(s, p, cond, ectx, &v) == 1) {
        or (v == 0) {
            ls_bit64 _hv35 = get_ast_line(p, node);
            ls_bit64 _hv36 = get_ast_col(p, node);
            ls_bit64 _hv169 = as_lit:"返回契约违反：条件在编译期求值为假";
            sema_add_error:s,line:_hv35,col:_hv36,msg_ptr:_hv169,msg_len:51;
        };
    };
    return 0;
}


// 变量契约 T x = @(P)(E);
ls_bit64 check_var_contract_s:(Sema*)s,p:(Parser*)p,node:(ls_bit64)node,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (node == 0) { return 0; };
    or (get_ast_kind(p, node) != AST_VAR_CONTRACT) { return 0; };

    ls_bit64 cond = get_ast_child1(p, node);
    ls_bit64 init = get_ast_child2(p, node);

    or (cond == 0) {
        ls_bit64 _hv37 = get_ast_line(p, node);
        ls_bit64 _hv38 = get_ast_col(p, node);
        ls_bit64 _hv170 = as_lit:"变量契约缺少谓词";
        sema_add_error:s,line:_hv37,col:_hv38,msg_ptr:_hv170,msg_len:24;
        return 0;
    };

    ls_bit64 _hv171 = as_lit:"变量契约";
    or ((check_pred_form:p,s:s,cond:cond,what_ptr:_hv171,what_len:12) == 0) { return 0; };

    // 引用约束
    or (init == 0) {
        or (ast_refs_ident(p, cond, name_ptr, name_len) == 0) {
            ls_bit64 _hv39 = get_ast_line(p, node);
            ls_bit64 _hv40 = get_ast_col(p, node);
            ls_bit64 _hv172 = as_lit:"变量契约的谓词必须引用被声明变量";
            sema_add_error:s,line:_hv39,col:_hv40,msg_ptr:_hv172,msg_len:48;
            return 0;
        };
    };
    or (init != 0) {
        or (ast_refs_ident(p, cond, name_ptr, name_len) == 0) {
            or (ast_has_ident_in(p, cond, init) == 0) {
                ls_bit64 _hv41 = get_ast_line(p, node);
                ls_bit64 _hv42 = get_ast_col(p, node);
                ls_bit64 _hv173 = as_lit:"变量契约的谓词必须引用初始值里出现的变量";
                sema_add_error:s,line:_hv41,col:_hv42,msg_ptr:_hv173,msg_len:60;
                return 0;
            };
        };
    };

    check_expr(s, p, cond);
    or (init != 0) { check_expr(s, p, init); };
    return 0;
}


ls_bit64 check_var_decl_local:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt{
    ls_bit64 name_ptr = get_ast_name_ptr(p, stmt);
    ls_bit64_size name_len = get_ast_name_len(p, stmt);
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

    // v3.1：变量契约 T x = @(P)(E);
    or (init != 0 && get_ast_kind(p, init) == AST_VAR_CONTRACT) {
        check_var_contract_s(s, p, init, name_ptr, name_len);
        ls_bit64 flags2 = get_ast_flags(p, stmt);
        ls_bit64 is_const2 = flags2 & AST_FLAG_VAR_IS_CONST;
        ls_bit64 kind2 = SYM_VAR;
        or (is_const2 == 1) { kind2 = SYM_CONST; };
        symtab_insert(s.st, kind2, name_ptr, name_len, stmt, vtype, 0, 0);
        return 0;
    };

    // S4: 初始化类型匹配
    or (init != 0) {
        TypeStr *vt = type_from_ast(p, s.st, vtype);
        TypeStr *it = check_expr(s, p, init);
        ls_bit64 vtv = vt;
        ls_bit64 itv = it;
        ls_bit64 tcres = 0;
        or (vtv != 0 && itv != 0) { tcres = type_compat(vt, it); };
        or (vtv != 0 && itv != 0 && tcres != 1) {
            ls_bit64 _hv43 = get_ast_line(p, stmt);
            ls_bit64 _hv44 = get_ast_col(p, stmt);
            ls_bit64 _hv174 = as_lit:"init type mismatch";
            sema_add_error:s,line:_hv43,col:_hv44,msg_ptr:_hv174,msg_len:18;
        };
    };

    ls_bit64 flags = get_ast_flags(p, stmt);
    ls_bit64 is_const = flags & AST_FLAG_VAR_IS_CONST;    /* bit 0 = is_const（VAR_DECL 的 flags） */
    ls_bit64 kind = SYM_VAR;
    or (is_const == 1) { kind = SYM_CONST; };

    // ★ 2026-12-04（对齐 C 版）：插入前做函数体命名唯一性检查。
    //   规则：整个函数体共用一个作用域，形参/局部/常量无论多少层都不许重名，
    //   也不许与全局同名（连山不做遮蔽）。
    //   ⚠️ 连山限制：or 块不能嵌套 → 全用状态变量 + 单层 or。

    // 1) 与全局同名？
    SymTab *stv = s.st;
    ls_bit64_symbol ghit = symtab_lookup_global(stv, name_ptr, name_len);
    ls_bit64 gdot = 0;
    or (ghit < stv.n_syms) {
        ls_bit64 gsn[] = stv.sym_node;
        or (gsn[ghit] != stmt) { gdot = 1; };
    };
    or (gdot == 1) {
        ls_bit64 _hv45 = get_ast_line(p, stmt);
        ls_bit64 _hv46 = get_ast_col(p, stmt);
        ls_bit64 _hv175 = as_lit:"全局、局部变量名有重名";
        sema_add_error:s,line:_hv45,col:_hv46,msg_ptr:_hv175,msg_len:33;
    };

    // 2) 与函数体内已有的名字重名？（形参 / 局部 / 常量）
    ls_bit64_symbol fhit = symtab_lookup_in_func_body(stv, s, name_ptr, name_len, stmt);
    ls_bit64 fdot = 0;
    ls_bit64 fkind = 0;
    or (fhit < stv.n_syms) {
        ls_bit64 fsn[] = stv.sym_node;
        ls_bit64 fk[] = stv.sym_kind;
        or (fsn[fhit] != stmt) { fdot = 1; fkind = fk[fhit]; };
    };

    // 是否数组（看声明类型 AST）
    ls_bit64 is_arr = 0;
    ls_bit64 vtype_is_type = 0;
    or (vtype != 0) {
        or (get_ast_kind(p, vtype) == AST_TYPE) { vtype_is_type = 1; };
    };
    or (vtype_is_type == 1) {
        ls_bit64 ands[] = p.ast_n_dims;
        ls_bit64 asz[] = p.ast_array_size;
        or (ands[vtype] > 0) { is_arr = 1; };
        or (asz[vtype] != 0) { is_arr = 1; };
    };

    or (fdot == 1) {
        or (fkind == SYM_PARAM) {
            ls_bit64 _hv176 = as_lit:"局部变量 '";
            ls_bit64 _hv177 = as_lit:"' 与形参名字相同（无论在那一层，必须保障命名的唯一性）";
            ErrMsg *em1 = make_err_msg:p,prefix_ptr:_hv176,prefix_len:14,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv177,suffix_len:80;
            ls_bit64 em1p = em1.ptr;
            ls_bit64 em1l = em1.len;
            ls_bit64 _hv47 = get_ast_line(p, stmt);
            ls_bit64 _hv48 = get_ast_col(p, stmt);
            sema_add_error:s,line:_hv47,col:_hv48,msg_ptr:em1p,msg_len:em1l;
        }
        or (fkind != SYM_PARAM && is_arr == 1) {
            ls_bit64 _hv49 = get_ast_line(p, stmt);
            ls_bit64 _hv50 = get_ast_col(p, stmt);
            ls_bit64 _hv178 = as_lit:"数组名重名";
            sema_add_error:s,line:_hv49,col:_hv50,msg_ptr:_hv178,msg_len:15;
        }
        or (fkind != SYM_PARAM && is_arr == 0) {
            ls_bit64 _hv179 = as_lit:"函数体内有重名 '";
            ls_bit64 _hv180 = as_lit:"'（无论在那一层，必须保障命名的唯一性）";
            ErrMsg *em2 = make_err_msg:p,prefix_ptr:_hv179,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv180,suffix_len:58;
            ls_bit64 em2p = em2.ptr;
            ls_bit64 em2l = em2.len;
            ls_bit64 _hv51 = get_ast_line(p, stmt);
            ls_bit64 _hv52 = get_ast_col(p, stmt);
            sema_add_error:s,line:_hv51,col:_hv52,msg_ptr:em2p,msg_len:em2l;
        };
    };

    symtab_insert(stv, kind, name_ptr, name_len, stmt, vtype, const_val, has_const);
    return 0;
}



ls_bit64 check_if_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts{
    ls_bit64 then_blk = get_ast_child2(p, stmt);
    or (then_blk != 0) { check_block(s, p, then_blk,fn_ret_ts); };
    ls_bit64 else_blk = get_ast_child3(p, stmt);
    or (else_blk != 0) { check_block(s, p, else_blk,fn_ret_ts); };
    return 0;
}


ls_bit64 check_for_body:(Sema*)s,p:(Parser*)p,stmt:(ls_bit64)stmt,fn_ret_ts:(TypeStr*)fn_ret_ts{
    // ★ 2026-12-04（对齐 C 版 check_for）：loop 也不再新开作用域。
    //   整个函数体一个作用域，循环变量 i 与其它名字同样必须唯一。

    ls_bit64 init = get_ast_child1(p, stmt);
    or (init != 0) {
        or (get_ast_kind(p, init) == AST_VAR_DECL) {
            check_var_decl_local(s, p, init);
        };
    };

    ls_bit64 body = get_ast_child4(p, stmt);
    or (body != 0) { check_block(s, p, body,fn_ret_ts); };

    return 0;
}



open ls_bit64 check_var_decl_s1:(Parser*)p,st:(SymTab*)st,d:(ls_bit64)d{
    ls_bit64 name_ptr = get_ast_name_ptr(p, d);
    ls_bit64_size name_len = get_ast_name_len(p, d);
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
    ls_bit64 kind = SYM_VAR;
    or ((flags & AST_FLAG_VAR_IS_CONST) != 0) { kind = SYM_CONST; };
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
ls_bit64 check_expr_s31:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, id);

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64_size name_len = get_ast_name_len(p, id);
        ls_bit64 line = get_ast_line(p, id);
        ls_bit64 col = get_ast_col(p, id);

        // 内置常量
        ls_bit64 _hv181 = as_lit:"LS_TRUE";
        ls_bit64 _hv182 = as_lit:"LS_FALSE";
        ls_bit64 _hv183 = as_lit:"LS_UNKNOWN";
        or ((str_eq:name_ptr,len:name_len,lit:_hv181,lit_len:7) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv182,lit_len:8) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv183,lit_len:10) == 1) {
            return 0;
        };

        // 查符号
       SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup(tab, name_ptr, name_len);
        or (j >= tab.n_syms)  {
            // 报错：check_ident 未定义 'x'
            ls_bit64 _hv184 = as_lit:"check_ident 未定义 '";
            ls_bit64 _hv185 = as_lit:"'";
            ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv184,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv185,suffix_len:1;
            sema_add_error(s, line, col, msg.ptr, msg.len);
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
TypeStr * check_binary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 lhs_id = get_ast_child1(p, id);
    ls_bit64 rhs_id = get_ast_child2(p, id);
    ls_bit64 op = get_ast_op(p, id);

    TypeStr *lhs = check_expr(s, p, lhs_id);
    TypeStr *rhs = check_expr(s, p, rhs_id);

    or (op == AST_OP_EQ || op == AST_OP_NE || op == AST_OP_LT || op == AST_OP_GT ||
        op == AST_OP_LE || op == AST_OP_GE || op == AST_OP_LAND || op == AST_OP_LOR) {
        ls_bit64 _hv353 = cs_ty_ls_bool();
        return make_type_str:_hv353,len:7,depth:0,is_float:0,is_struct:0;
    };

    ls_bit64 lb = type_bits(lhs);
    ls_bit64 rb = type_bits(rhs);
    or (lb >= rb) { return lhs; };
    return rhs;
}


TypeStr * check_unary_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1(p, id);
    ls_bit64 op = get_ast_op(p, id);
    TypeStr *operand = check_expr(s, p, operand_id);
    or (op == AST_OP_LNOT) {
        ls_bit64 _hv354 = cs_ty_ls_bool();
        return make_type_str:_hv354,len:7,depth:0,is_float:0,is_struct:0;
    };
    return operand;
}


// ============================================================
// S3.4: check_member / check_subscript / check_addr / check_deref
// ============================================================

TypeStr * check_deref_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1(p, id);
    TypeStr *t = check_expr(s, p, operand_id);
    ls_bit64 _hv432 = cs_ty_ls_bit64();
    or (t == 0) { return make_type_str:_hv432,len:8,depth:0,is_float:0,is_struct:0; };
    or (t.depth == 0) {
        // cannot dereference non-pointer
        ls_bit64 _hv53 = get_ast_line(p, id);
        ls_bit64 _hv54 = get_ast_col(p, id);
        ls_bit64 _hv186 = as_lit:"cannot dereference non-pointer";
        sema_add_error:s,line:_hv53,col:_hv54,msg_ptr:_hv186,msg_len:30;
        ls_bit64 _hv356 = cs_ty_ls_bit64();
        return make_type_str:_hv356,len:8,depth:0,is_float:0,is_struct:0;
    };
    return make_type_str:(t.ptr),len:(t.len),depth:(t.depth - 1),is_float:(t.is_float),is_struct:(t.is_struct);
}


ls_bit64 check_addr_stars:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,operand_id:(ls_bit64)operand_id{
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
    ls_bit64_size bn_len = get_ast_name_len(p, base);
    SymTab *btab = s.st;
    ls_bit64_symbol bj = symtab_lookup(btab, bn_ptr, bn_len);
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
    ls_bit64 _hv187 = as_lit:"ls_mem";
    or (gnp != 0 && gnl == 6 && (str_eq:gnp,len:6,lit:_hv187,lit_len:6) == 1) { is_generic = 1; };
    ls_bit64 eff = pd;
    or (is_generic == 1 && pd > 0) { eff = 1; };
    or (eff == 0) { return 0; };
    or (nstars == eff) { return 0; };
    ls_bit64 _hv188 = as_lit:"取指针地址时 `*` 数必须写满：'";
    ls_bit64 _hv189 = as_lit:"' 的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv450 = as_lit:"取指针地址时 `*` 数必须写满：'";
    ls_bit64 _hv362 = ls_strlen(_hv450);
    ls_bit64 _hv451 = as_lit:"' 的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv364 = ls_strlen(_hv451);
    ErrMsg *hm = make_err_msg:p,prefix_ptr:_hv188,prefix_len:_hv362,name_ptr:bn_ptr,name_len:bn_len,suffix_ptr:_hv189,suffix_len:_hv364;
    ls_bit64 _hv55 = get_ast_line(p, id);
    ls_bit64 _hv56 = get_ast_col(p, id);
    ls_bit64 _hv190 = as_lit:"解引用的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv452 = as_lit:"解引用的 `*` 数量与指针级数不符（禁止缺省刻扣）";
    ls_bit64 _hv365 = ls_strlen(_hv452);
    sema_add_error_ex:s,line:_hv55,col:_hv56,msg_ptr:_hv190,msg_len:_hv365,hint_ptr:(hm.ptr),hint_len:(hm.len);
    return 0;
}


TypeStr * check_addr_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 operand_id = get_ast_child1(p, id);
    // 连山铁律：const 出现即全冻结，不许取 const 的地址绕保护
    or (operand_id != 0 && get_ast_kind(p, operand_id) == AST_IDENT) {
        ls_bit64 an_ptr = get_ast_name_ptr(p, operand_id);
        ls_bit64_size an_len = get_ast_name_len(p, operand_id);
        SymTab *atab = s.st;
        ls_bit64_symbol aj = symtab_lookup(atab, an_ptr, an_len);
        or (aj < atab.n_syms) {
            ls_bit64 ak[] = atab.sym_kind;
            or (ak[aj] == SYM_CONST) {
                ls_bit64 _hv191 = as_lit:"不能对 const '";
                ls_bit64 _hv192 = as_lit:"' 取地址（const 声明一律不可改）";
                ErrMsg *m = make_err_msg:p,prefix_ptr:_hv191,prefix_len:17,name_ptr:an_ptr,name_len:an_len,suffix_ptr:_hv192,suffix_len:44;
                ls_bit64 _g2608l = get_ast_line(p, id);
                ls_bit64 _g2608c = get_ast_col(p, id);
                sema_add_error:s,line:_g2608l,col:_g2608c,msg_ptr:(m.ptr),msg_len:(m.len);
                ls_bit64 _hv357 = cs_ty_ls_bit64();
                return make_type_str:_hv357,len:8,depth:0,is_float:0,is_struct:0;
            };
        };
    };
    TypeStr *t = check_expr(s, p, operand_id);
    ls_bit64 _hv433 = cs_ty_ls_bit64();
    or (t == 0) { return make_type_str:_hv433,len:8,depth:0,is_float:0,is_struct:0; };
    // ★ 2026-12-02（对齐 C 严格模式 · 禁止缺省刻扣）：& 后 * 数必须等于变量指针级数
    check_addr_stars(s, p, id, operand_id);
    return make_type_str:(t.ptr),len:(t.len),depth:(t.depth + 1),is_float:(t.is_float),is_struct:(t.is_struct);
}


TypeStr * check_subscript_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 arr_id = get_ast_child1(p, id);
    ls_bit64 idx_id = get_ast_child2(p, id);
    // 检查下标表达式（递归）
    check_expr(s, p, idx_id);

    TypeStr *arr_ts = check_expr(s, p, arr_id);
    ls_bit64 _hv434 = cs_ty_ls_bit64();
    or (arr_ts == 0) { return make_type_str:_hv434,len:8,depth:0,is_float:0,is_struct:0; };
    // S3.4b 简化：数组（depth=0，非指针）返回元素类型（arr_ts 本身）
    or (arr_ts.depth == 0) {
        return make_type_str:(arr_ts.ptr),len:(arr_ts.len),depth:0,is_float:(arr_ts.is_float),is_struct:(arr_ts.is_struct);
    };
    return make_type_str:(arr_ts.ptr),len:(arr_ts.len),depth:(arr_ts.depth - 1),is_float:(arr_ts.is_float),is_struct:(arr_ts.is_struct);
}


TypeStr * check_member_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 base_id = get_ast_child1(p, id);
    or (get_ast_kind(p, base_id) != AST_IDENT) {   // 必须 IDENT
        ls_bit64 _hv57 = get_ast_line(p, id);
        ls_bit64 _hv58 = get_ast_col(p, id);
        ls_bit64 _hv193 = as_lit:"member base must be identifier";
        sema_add_error:s,line:_hv57,col:_hv58,msg_ptr:_hv193,msg_len:31;
        ls_bit64 _hv360 = cs_ty_ls_bit64();
        return make_type_str:_hv360,len:8,depth:0,is_float:0,is_struct:0;
    };

    // 查 base 变量
    ls_bit64 bname_ptr = get_ast_name_ptr(p, base_id);
    ls_bit64_size bname_len = get_ast_name_len(p, base_id);
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup(tab, bname_ptr, bname_len);
    or (j >= tab.n_syms) {
        // 未定义 base（check_expr 也会报，这里简化 return 0）
        ls_bit64 _hv361 = cs_ty_ls_bit64();
        return make_type_str:_hv361,len:8,depth:0,is_float:0,is_struct:0;
    };

    // base 的类型
    ls_bit64 stn[] = tab.sym_type_node;
    ls_bit64 tnode = stn[j];
    TypeStr *base_ts = type_from_ast(p, tab, tnode);
    ls_bit64 _hv435 = cs_ty_ls_bit64();
    or (base_ts == 0) { return make_type_str:_hv435,len:8,depth:0,is_float:0,is_struct:0; };

    // 查 struct 定义（base_ts.is_struct 为真）
    // 但 base 可能是指针（p 是 Point*，p.x 走 (*p).x）
    // 简化：只支持 Point p 实体（is_struct=1, depth=0）
    // 或 Point* p（is_struct=1, depth=1，S3.4 简化只支持实体）
    or (base_ts.is_struct == 0) {
        /* v2.0：跨模块时 sym_type_node 属于另一个 Parser，这里查不出
         *   真实类型。原实现直接报错 → 大量误报。改为宽容放行：
         *   只有当 base 类型能确认「非结构体且非未知」时才报。 */
                                    ls_bit64 _hv194 = as_lit:"ls_bit64";
        ls_bit64 unknown = (base_ts.len == 8 &&
                            (str_eq:(base_ts.ptr),len:8,lit:_hv194,lit_len:8) == 1);
        or (unknown == 0) {
            ls_bit64 _hv59 = get_ast_line(p, id);
            ls_bit64 _hv60 = get_ast_col(p, id);
            ls_bit64 _hv195 = as_lit:"member access on non-struct";
            sema_add_error:s,line:_hv59,col:_hv60,msg_ptr:_hv195,msg_len:27;
        };
        ls_bit64 _hv363 = cs_ty_ls_bit64();
        return make_type_str:_hv363,len:8,depth:0,is_float:0,is_struct:0;
    };

    // 查 struct 类型符号
    ls_bit64_symbol tsym = symtab_lookup_global(tab, base_ts.ptr, base_ts.len);

    ls_bit64 _hv436 = cs_ty_ls_bit64();
    or (tsym >= tab.n_syms) { return make_type_str:_hv436,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 sk[] = tab.sym_kind;
    ls_bit64 _hv437 = cs_ty_ls_bit64();
    or (sk[tsym] != SYM_TYPE) { return make_type_str:_hv437,len:8,depth:0,is_float:0,is_struct:0; };

    // 字段名
    ls_bit64 fname_ptr = get_ast_name_ptr(p, id);
    ls_bit64_size fname_len = get_ast_name_len(p, id);

    // ★ 2026-12-09 跨模块根治：查预计算字段布局表（不碰 AST id）
    ls_bit64 tnf[] = tab.sym_n_fields;
    ls_bit64 nf = tnf[tsym];
    ls_bit64 _hv438 = cs_ty_ls_bit64();
    or (nf == 0) {
        // 无预计算布局：退回旧路径（同模块未预计算的结构体，容错）
        ls_bit64 sn[] = tab.sym_node;
        ls_bit64 struct_node = sn[tsym];
        or (struct_node == 0) { return make_type_str:_hv438,len:8,depth:0,is_float:0,is_struct:0; };
        return check_member_legacy(s, p, tab, struct_node, id, fname_ptr, fname_len);
    };
    ls_bit64 sfb[] = tab.sym_field_base;
    ls_bit64 base = sfb[tsym];
    ls_bit64 fptr[] = tab.field_name_ptr;
    ls_bit64 flen[] = tab.field_name_len;
    ls_bit64 ftp[]  = tab.field_type_ptr;
    ls_bit64 ftl[]  = tab.field_type_len;
    ls_bit64 fdp[]  = tab.field_type_depth;
    ls_bit64 fif[]  = tab.field_type_is_float;
    ls_bit64 fis[]  = tab.field_type_is_struct;
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 k = base + fi;
        or (flen[k] == fname_len) {
            or ((str_eq:(fptr[k]),len:fname_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                return make_type_str:(ftp[k]),len:(ftl[k]),depth:(fdp[k]),is_float:(fif[k]),is_struct:(fis[k]);
            };
        };
        fi = fi + 1;
    };


    // 字段不存在
    ls_bit64 _hv61 = get_ast_line(p, id);
    ls_bit64 _hv62 = get_ast_col(p, id);
    ls_bit64 _hv196 = as_lit:"no such field in struct";
    sema_add_error:s,line:_hv61,col:_hv62,msg_ptr:_hv196,msg_len:23;
    ls_bit64 _hv367 = cs_ty_ls_bit64();
    return make_type_str:_hv367,len:8,depth:0,is_float:0,is_struct:0;
}


// ★ 2026-12-09：旧路径（无预计算布局时容错），同模块结构体 AST 遍历
TypeStr * check_member_legacy:(Sema*)s,p:(Parser*)p,tab:(SymTab*)tab,struct_node:(ls_bit64)struct_node,id:(ls_bit64)id,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 nf = ast_child_count(p, struct_node);
    ls_bit64 fi = 0;
    loop (; fi < nf ; ; ;) {
        ls_bit64 f = ast_child(p, struct_node, fi);
        or (get_ast_kind(p, f) == AST_VAR_DECL) {
            ls_bit64 fn_ptr = get_ast_name_ptr(p, f);
            ls_bit64_size fn_len = get_ast_name_len(p, f);
            or (fn_len == fname_len) {
                or ((str_eq:fn_ptr,len:fn_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                    ls_bit64 ftype = get_ast_child1(p, f);
                    return type_from_ast(p, tab, ftype);
                };
            };
        };
        fi = fi + 1;
    };
    ls_bit64 _hv61 = get_ast_line(p, id);
    ls_bit64 _hv62 = get_ast_col(p, id);
    ls_bit64 _hv196 = as_lit:"no such field in struct";
    sema_add_error:s,line:_hv61,col:_hv62,msg_ptr:_hv196,msg_len:23;
    ls_bit64 _hv367 = cs_ty_ls_bit64();
    return make_type_str:_hv367,len:8,depth:0,is_float:0,is_struct:0;
}



TypeStr * check_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 _hv439 = cs_ty_ls_bit64();
    or (id == 0) { return make_type_str:_hv439,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 cnt = p.ast_count;
    or (id >= cnt) {
        return make_type_str:_hv439,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 k = get_ast_kind(p, id);

    ls_bit64 _hv440 = cs_ty_int_lit();
    or (k == AST_INT_LIT) { return make_type_str:_hv440,len:10,depth:0,is_float:0,is_struct:0; };
    ls_bit64 _hv441 = cs_ty_f64();
    or (k == AST_FLOAT_LIT) { return make_type_str:_hv441,len:19,depth:0,is_float:1,is_struct:0; };
    ls_bit64 _hv442 = cs_ty_ls_bit64();
    or (k == AST_STRING_LIT) { return make_type_str:_hv442,len:8,depth:0,is_float:0,is_struct:0; };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64_size name_len = get_ast_name_len(p, id);

        ls_bit64 _hv197 = as_lit:"LS_TRUE";
        ls_bit64 _hv198 = as_lit:"LS_FALSE";
        ls_bit64 _hv199 = as_lit:"LS_UNKNOWN";
        or ((str_eq:name_ptr,len:name_len,lit:_hv197,lit_len:7) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv198,lit_len:8) == 1 ||
            (str_eq:name_ptr,len:name_len,lit:_hv199,lit_len:10) == 1) {
            ls_bit64 _hv372 = cs_ty_ls_bool();
            return make_type_str:_hv372,len:7,depth:0,is_float:0,is_struct:0;
        };

        SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup(tab, name_ptr, name_len);
        or (j >= tab.n_syms) {
            // 报错（对齐 C 版 check_ident）
            ls_bit64 line = get_ast_line(p, id);
            ls_bit64 col = get_ast_col(p, id);
            ls_bit64 _hv200 = as_lit:"check_ident 未定义 '";
            ls_bit64 _hv201 = as_lit:"'";
            ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv200,prefix_len:23,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv201,suffix_len:1;
            sema_add_error(s, line, col, msg.ptr, msg.len);
            ls_bit64 _hv373 = cs_ty_ls_bit64();
            return make_type_str:_hv373,len:8,depth:0,is_float:0,is_struct:0;
        };

        ls_bit64 stn[] = tab.sym_type_node;
        ls_bit64 type_node = stn[j];
        return type_from_ast(p, tab, type_node);
    };

    or (k == AST_BINARY) { return check_binary_t(s, p, id); };
    or (k == AST_UNARY) { return check_unary_t(s, p, id); };
    or (k == AST_CALL) {
        check_call_t(s, p, id);
        ls_bit64 _hv374 = cs_ty_ls_bit64();
        return make_type_str:_hv374,len:8,depth:0,is_float:0,is_struct:0;
    };
    or (k == AST_CALL_CONTRACT) {
        return check_call_contract_t(s, p, id);
    };
    or (k == AST_MEMBER_ACCESS) { return check_member_t(s, p, id); };
    or (k == AST_ADDR) { return check_addr_t(s, p, id); };
    or (k == AST_DEREF) { return check_deref_t(s, p, id); };
    or (k == AST_ARRAY_SUBSCRIPT) { return check_subscript_t(s, p, id); };
    ls_bit64 _hv375 = cs_ty_ls_bit64();
    return make_type_str:_hv375,len:8,depth:0,is_float:0,is_struct:0;
}


// ============================================================
// S3.2: check_assign
// ============================================================
ls_bit64 check_assign_s32:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 lhs_id = get_ast_child1(p, id);
    ls_bit64 rhs_id = get_ast_child2(p, id);
    ls_bit64 op = get_ast_op(p, id);

    // a[i] = ...：连山铁律，const 数组元素不可改
    or (get_ast_kind(p, lhs_id) == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 abase = get_ast_child1(p, lhs_id);
        or (abase != 0 && get_ast_kind(p, abase) == AST_IDENT) {
            ls_bit64 cn_ptr = get_ast_name_ptr(p, abase);
            ls_bit64_size cn_len = get_ast_name_len(p, abase);
            SymTab *ctab = s.st;
            ls_bit64_symbol cj = symtab_lookup(ctab, cn_ptr, cn_len);
            or (cj < ctab.n_syms) {
                ls_bit64 ck[] = ctab.sym_kind;
                or (ck[cj] == SYM_CONST) {
                    ls_bit64 _hv202 = as_lit:"不能修改 const '";
                    ls_bit64 _hv203 = as_lit:"'（const 数组的元素不可改）";
                    ErrMsg *m2 = make_err_msg:p,prefix_ptr:_hv202,prefix_len:20,name_ptr:cn_ptr,name_len:cn_len,suffix_ptr:_hv203,suffix_len:37;
                    ls_bit64 _hv461 = get_ast_line(p, id);
                    ls_bit64 _hv462 = get_ast_col(p, id);
                    sema_add_error:s,line:_hv461,col:_hv462,msg_ptr:(m2.ptr),msg_len:(m2.len);
                };
            };
        };
    };

    or (get_ast_kind(p, lhs_id) == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, lhs_id);
        ls_bit64_size name_len = get_ast_name_len(p, lhs_id);
        SymTab *tab = s.st;
        ls_bit64_symbol j = symtab_lookup(tab, name_ptr, name_len);
        or (j < tab.n_syms) {
            ls_bit64 sk[] = tab.sym_kind;

            // const
            or (sk[j] == SYM_CONST) {
                ls_bit64 _hv204 = as_lit:"不能修改 const '";
                ls_bit64 _hv205 = as_lit:"'（const 声明的变量、数组、指针一律不可改）";
                ls_bit64 _hv453 = as_lit:"不能修改 const '";
                ls_bit64 _hv366 = ls_strlen(_hv453);
                ls_bit64 _hv454 = as_lit:"'（const 声明的变量、数组、指针一律不可改）";
                ls_bit64 _hv368 = ls_strlen(_hv454);
                ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv204,prefix_len:_hv366,name_ptr:name_ptr,name_len:name_len,suffix_ptr:_hv205,suffix_len:_hv368;
                ls_bit64 _hv463 = get_ast_line(p, id);
                ls_bit64 _hv464 = get_ast_col(p, id);
                sema_add_error:s,line:_hv463,col:_hv464,msg_ptr:(msg.ptr),msg_len:(msg.len);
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
                    // 不能给形参 'a' 赋值（T 不是指针，形参只能读；需要可写请改成指针形参 T *a）
                    ls_bit64 tptr = get_ast_name_ptr(p, tnode);
                    ls_bit64 tlen = get_ast_name_len(p, tnode);
                    ls_bit64 _hv455 = as_lit:"不能给形参 '";
                    ls_bit64 _hv456 = as_lit:"' 赋值（";
                    ls_bit64 _hv457 = as_lit:" 不是指针，形参只能读；需要可写请改成指针形参 ";
                    ls_bit64 _hv458 = as_lit:"）";
                    ls_bit64_size pre_len = ls_strlen(_hv455);
                    ls_bit64_size mid_len = ls_strlen(_hv456);
                    ls_bit64_size mid2_len = ls_strlen(_hv457);
                    ls_bit64_size star_len = 2;   /* " *" */
                    ls_bit64_size suf_len = ls_strlen(_hv458);
                    ls_bit64 total = pre_len + name_len + mid_len + tlen + mid2_len + tlen + star_len + name_len + suf_len;
                    ls_mem *buf = ls_alloc(total + 1);
                    ls_bit64 bp = buf;
                    // ★ 用逐段推进的偏移变量（避免长链 bp+a+b+c 在自举 codegen 下被误编译）
                    ls_bit64 off = 0;
                    put_str(bp + off, "不能给形参 '", pre_len);
                    off = off + pre_len;
                    ls_memcpy(bp + off, name_ptr, name_len);
                    off = off + name_len;
                    put_str(bp + off, "' 赋值（", mid_len);
                    off = off + mid_len;
                    ls_memcpy(bp + off, tptr, tlen);
                    off = off + tlen;
                    put_str(bp + off, " 不是指针，形参只能读；需要可写请改成指针形参 ", mid2_len);
                    off = off + mid2_len;
                    ls_memcpy(bp + off, tptr, tlen);
                    off = off + tlen;
                    put_str(bp + off, " *", star_len);
                    off = off + star_len;
                    ls_memcpy(bp + off, name_ptr, name_len);
                    off = off + name_len;
                    put_str(bp + off, "）", suf_len);
                    ls_bit64 _hv465 = get_ast_line(p, id);
                    ls_bit64 _hv466 = get_ast_col(p, id);
                    sema_add_error:s,line:_hv465,col:_hv466,msg_ptr:bp,msg_len:total;
                };
            };
        };
    };

    // 纯 = 做类型匹配
    or (op == AST_OP_ASSIGN) {
        TypeStr *lt = check_expr(s, p, lhs_id);
        TypeStr *rt = check_expr(s, p, rhs_id);
        ls_bit64 ltv = lt;
        ls_bit64 rtv = rt;
        or (ltv != 0 && rtv != 0 && type_compat(lt, rt) != 1) {
            ls_bit64 pre_len2 = 29;
            ls_bit64 mid_len2 = 3;
            ls_bit64 total2 = pre_len2 + lt.len + mid_len2 + rt.len;
            ls_mem *buf2 = ls_alloc(total2 + 1);
            ls_bit64 bp2 = buf2;
            put_str(bp2, "type mismatch in assignment: ", pre_len2);
            ls_memcpy(bp2 + pre_len2, lt.ptr, lt.len);
            put_str(bp2 + pre_len2 + lt.len, " = ", mid_len2);
            ls_memcpy(bp2 + pre_len2 + lt.len + mid_len2, rt.ptr, rt.len);
            ls_bit64 _hv467 = get_ast_line(p, id);
            ls_bit64 _hv468 = get_ast_col(p, id);
            sema_add_error:s,line:_hv467,col:_hv468,msg_ptr:bp2,msg_len:total2;
        };
    };

    return 0;
}


// ============================================================
// S3.3: 常量折叠求值
// 返回 1 = 成功求值，*out_val 有值；0 = 无法求值（有变量）
// ============================================================
ls_bit64 eval_const_expr:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id,ctx:(EvalCtx*)ctx,out_val:(ls_bit64*)out_val{
    or (id == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, id);

    or (k == AST_INT_LIT) {
        out_val[0] = get_ast_int(p, id);
        return 1;
    };

    or (k == AST_IDENT) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, id);
        ls_bit64_size name_len = get_ast_name_len(p, id);
        ls_bit64 pnames[] = ctx.param_names;
        ls_bit64 plens[]  = ctx.param_name_lens;
        ls_bit64 pvals[]  = ctx.param_const_vals;
        ls_bit64 np = ctx.n_params;
        ls_bit64 i = 0;
        loop (; i < np ; ; ;) {
            or (plens[i] == name_len) {
                or ((str_eq:(pnames[i]),len:name_len,lit:name_ptr,lit_len:name_len) == 1) {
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
        ls_bit64 op2 = get_ast_op(p, id);
        ls_bit64 l = 0;
        ls_bit64 r = 0;
        or (eval_const_expr(s, p, lhs_id, ctx, &l) != 1) { return 0; };
        or (eval_const_expr(s, p, rhs_id, ctx, &r) != 1) { return 0; };
        or (op2 == AST_OP_ADD)  { out_val[0] = l + r; return 1; };
        or (op2 == AST_OP_SUB)  { out_val[0] = l - r; return 1; };
        or (op2 == AST_OP_MUL)  { out_val[0] = l * r; return 1; };
        or (op2 == AST_OP_DIV)  { or (r == 0) { return 0; }; out_val[0] = l / r; return 1; };
        or (op2 == AST_OP_MOD)  { or (r == 0) { return 0; }; out_val[0] = l % r; return 1; };
        or (op2 == AST_OP_AND)  { out_val[0] = l & r; return 1; };
        or (op2 == AST_OP_OR)  { out_val[0] = l | r; return 1; };
        or (op2 == AST_OP_XOR)  { out_val[0] = l ^ r; return 1; };
        or (op2 == AST_OP_SHL) { out_val[0] = l << r; return 1; };
        or (op2 == AST_OP_SHR) { out_val[0] = l >> r; return 1; };
        or (op2 == AST_OP_LAND) { or (l != 0 && r != 0) { out_val[0] = 1; } or (l == 0 || r == 0) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LOR) { or (l != 0 || r != 0) { out_val[0] = 1; } or (l == 0 && r == 0) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_EQ) { or (l == r) { out_val[0] = 1; } or (l != r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_NE) { or (l != r) { out_val[0] = 1; } or (l == r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LT) { or (l < r)  { out_val[0] = 1; } or (l >= r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_GT) { or (l > r)  { out_val[0] = 1; } or (l <= r) { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_LE) { or (l <= r) { out_val[0] = 1; } or (l > r)  { out_val[0] = 0; }; return 1; };
        or (op2 == AST_OP_GE) { or (l >= r) { out_val[0] = 1; } or (l < r)  { out_val[0] = 0; }; return 1; };
        return 0;
    };

    return 0;
}


// ============================================================
// S3.3: check_call —— 函数调用检查 + 契约常量折叠
// ============================================================
// v3.0：谓词形态 A 判定（六种比较）
ls_bit64 contract_cmp_op:(ls_bit64)op{
    or (op == AST_OP_EQ) { return 1; };
    or (op == AST_OP_NE) { return 1; };
    or (op == AST_OP_LT) { return 1; };
    or (op == AST_OP_GT) { return 1; };
    or (op == AST_OP_LE) { return 1; };
    or (op == AST_OP_GE) { return 1; };
    return 0;
}


// v3.0：形态 B 判定 —— cond 是否为「返回 ls_bool 且恰一实参」的函数调用
//   合法时把传参节点写入 out_val[0]
ls_bit64 contract_pred_call:(Sema*)s,p:(Parser*)p,cond:(ls_bit64)cond,out_val:(ls_bit64*)out_val{
    or (get_ast_kind(p, cond) != AST_CALL) { return 0; };
    ls_bit64 callee = get_ast_child1(p, cond);
    or (get_ast_kind(p, callee) != AST_IDENT) { return 0; };

    ls_bit64 np = get_ast_name_ptr(p, callee);
    ls_bit64 nl = get_ast_name_len(p, callee);
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup(tab, np, nl);
    or (!(j < tab.n_syms)) { return 0; };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) { return 0; };

    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (!(fn_node != 0 && get_ast_kind(p, fn_node) == AST_FUNC_DECL)) { return 0; };

    // 返回类型必须 ls_bool
    ls_bit64 rt = get_ast_child3(p, fn_node);
    or (!(rt != 0 && get_ast_kind(p, rt) == AST_TYPE)) { return 0; };
    ls_bit64 rp = get_ast_name_ptr(p, rt);
    ls_bit64 rl = get_ast_name_len(p, rt);
    ls_bit64 _hv206 = as_lit:"ls_bool";
    or ((str_eq:rp,len:rl,lit:_hv206,lit_len:7) != 1) { return 0; };

    // 实参必须恰一个
    ls_bit64 n_args = ast_child_count(p, cond);
    or (n_args != 1) { return 0; };

    out_val[0] = ast_child(p, cond, 0);
    return 1;
}


// v3.0：@fun(cond) 调用点契约检查
TypeStr * check_call_contract_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 callee = get_ast_child1(p, id);
    or (get_ast_kind(p, callee) != AST_IDENT) {
        ls_bit64 _hv63 = get_ast_line(p, id);
        ls_bit64 _hv64 = get_ast_col(p, id);
        ls_bit64 _hv207 = as_lit:"@ 后必须是函数名";
        sema_add_error:s,line:_hv63,col:_hv64,msg_ptr:_hv207,msg_len:23;
        ls_bit64 _hv376 = cs_ty_ls_bit64();
        return make_type_str:_hv376,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee);
    ls_bit64_size fname_len = get_ast_name_len(p, callee);

    // 步骤 1：函数必须存在
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        ls_bit64 _hv208 = as_lit:"undefined function '";
        ls_bit64 _hv209 = as_lit:"'";
        ErrMsg *em = make_err_msg:p,prefix_ptr:_hv208,prefix_len:20,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv209,suffix_len:1;
        ls_bit64 _hv469 = get_ast_line(p, id);
        ls_bit64 _hv470 = get_ast_col(p, id);
        sema_add_error:s,line:_hv469,col:_hv470,msg_ptr:(em.ptr),msg_len:(em.len);
        ls_bit64 _hv377 = cs_ty_ls_bit64();
        return make_type_str:_hv377,len:8,depth:0,is_float:0,is_struct:0;
    };
    ls_bit64 sk[] = tab.sym_kind;
    ls_bit64 _hv443 = cs_ty_ls_bit64();
    or (sk[j] != SYM_FUNC) { return make_type_str:_hv443,len:8,depth:0,is_float:0,is_struct:0; };

    // 步骤 2/3/4：逐传参
    ls_bit64 args_blk = get_ast_child2(p, id);
    ls_bit64 _hv444 = cs_ty_ls_bit64();
    or (args_blk == 0) { return make_type_str:_hv444,len:8,depth:0,is_float:0,is_struct:0; };
    ls_bit64 n_args = get_ast_int(p, id);
    ls_bit64 ai = 0;
    loop (; ai < n_args ; ; ;) {
        ls_bit64 arg = ast_child(p, args_blk, ai);
        or (arg != 0) {
            // 步骤 3：符号检查（所有传参都做）
            check_expr_s31(s, p, arg);

            ls_bit64 has_expr = arg_has_expr:p,arg_id:arg;
            or (has_expr == 1) {
                // 步骤 2：形态校验（只对有表达式的传参）
                //   形态 A：最外层二元比较（传参 = 左操作数）
                //   形态 B：单实参 ls_bool 返回函数调用（传参 = 唯一实参）
                ls_bit64 ak = get_ast_kind(p, arg);
                ls_bit64 is_cmp = 0;
                ls_bit64 _cop = get_ast_op(p, arg);
                or (ak == AST_BINARY) { is_cmp = contract_cmp_op(_cop); };
                ls_bit64 *pred_arg = ls_alloc(8);
                ls_bit64 is_pred = 0;
                or (ak == AST_CALL) { is_pred = contract_pred_call(s, p, arg, pred_arg); };
                ls_bit64 form_ok = is_cmp + is_pred;
                or (form_ok == 0) {
                    ls_bit64 _hv65 = get_ast_line(p, arg);
                    ls_bit64 _hv66 = get_ast_col(p, arg);
                    ls_bit64 _hv210 = as_lit:"函数协议的传参表达式形态不合法：只允许单一比较或布尔返回函数调用";
                    ls_bit64 _hv211 = as_lit:"正确写法 @funA(x != 0, b)；复合条件请拆成单一判断";
                    sema_add_error_ex:s,line:_hv65,col:_hv66,msg_ptr:_hv210,msg_len:96,hint_ptr:_hv211,hint_len:65;
                };
                or (form_ok != 0) {
                    // 步骤 4：编译期常量裁决（仅形态 A 可折叠）
                    or (is_cmp == 1) {
                        EvalCtx *ctxbuf = ls_alloc(64);
                        ls_bit64 *vbuf = ls_alloc(8);
                        ls_bit64 folded = eval_const_expr(s, p, arg, ctxbuf, vbuf);
                        or (folded == 1) {
                            // vv 直接用 vbuf
                            or (vbuf[0] == 0) {
                                ls_bit64 _hv212 = as_lit:"函数协议违反：调用 '";
                                ls_bit64 _hv213 = as_lit:"' 时传参条件编译期求值为假";
                                ErrMsg *em2 = make_err_msg:p,prefix_ptr:_hv212,prefix_len:29,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv213,suffix_len:38;
                                ls_bit64 _hv471 = get_ast_line(p, arg);
                                ls_bit64 _hv472 = get_ast_col(p, arg);
                                sema_add_error:s,line:_hv471,col:_hv472,msg_ptr:(em2.ptr),msg_len:(em2.len);
                            };
                        };
                    };
                };
            };
        };
        ai = ai + 1;
    };


    ls_bit64 _hv380 = cs_ty_ls_bit64();
    return make_type_str:_hv380,len:8,depth:0,is_float:0,is_struct:0;
}


// 实参 (ls_mem*)强转 → 放行(返回1)
ls_bool mem_arg_cast_ok:(Parser*)p,arg_id:(ls_bit64)arg_id{
    ls_bit64 ct = get_ast_child1(p, arg_id);
    or (ct == 0) { return LS_FALSE; };
    or (get_ast_kind(p, ct) != AST_TYPE) { return LS_FALSE; };
    ls_bit64 cnp = get_ast_name_ptr(p, ct);
    ls_bit64 cnl = get_ast_name_len(p, ct);
    ls_bit64 _hv214 = as_lit:"ls_mem";
    or (cnp != 0 && cnl == 6 && (str_eq:cnp,len:6,lit:_hv214,lit_len:6) == 1) { return LS_TRUE; };
    return LS_FALSE;
}

// 实参是返回 ls_mem* 的调用 → 放行(返回1)
ls_bool mem_arg_call_ok:(Sema*)s,p:(Parser*)p,arg_id:(ls_bit64)arg_id{
    ls_bit64 ci = get_ast_child1(p, arg_id);
    or (ci == 0) { return LS_FALSE; };
    or (get_ast_kind(p, ci) != AST_IDENT) { return LS_FALSE; };
    ls_bit64 cnp2 = get_ast_name_ptr(p, ci);
    ls_bit64 cnl2 = get_ast_name_len(p, ci);
    SymTab *ctab = s.st;
    ls_bit64_symbol cj = symtab_lookup(ctab, cnp2, cnl2);
    or (cj >= ctab.n_syms) { return LS_FALSE; };
    ls_bit64 cn[] = ctab.sym_node;
    ls_bit64 cfnode = cn[cj];
    or (cfnode == 0) { return LS_FALSE; };
    or (get_ast_kind(p, cfnode) != AST_FUNC_DECL) { return LS_FALSE; };
    ls_bit64 crt = get_ast_child3(p, cfnode);
    or (crt == 0) { return LS_FALSE; };
    or (get_ast_kind(p, crt) != AST_TYPE) { return LS_FALSE; };
    ls_bit64 rnp = get_ast_name_ptr(p, crt);
    ls_bit64 rnl = get_ast_name_len(p, crt);
    ls_bit64 rflags = get_ast_flags(p, crt);
    ls_bit64 rdepth = (rflags & AST_FLAG_TYPE_PTR_DEPTH_MASK);
    ls_bit64 _hv215 = as_lit:"ls_mem";
    or (rnp != 0 && rnl == 6 && (str_eq:rnp,len:6,lit:_hv215,lit_len:6) == 1 && rdepth > 0) { return LS_TRUE; };
    return LS_FALSE;
}

// ★ 2026-12-02（对齐 C check_mem_param_arg）：形参类型是 ls_mem*（具名、depth>0）时，
//   实参必须是 ls_mem* / 空指针 0 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用，
//   否则报错（不能靠实参反推形参类型）。返回 1 = 已报错。


ls_bit64 mem_param_arg_check:(Sema*)s,p:(Parser*)p,param_ts:(TypeStr*)param_ts,arg_id:(ls_bit64)arg_id,arg_ts:(TypeStr*)arg_ts,idx:(ls_bit64)idx,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    // 形参必须是 ls_mem 且指针
    or (param_ts.len != 6) { return 0; };
    ls_bit64 _hv216 = as_lit:"ls_mem";
    or ((str_eq:(param_ts.ptr),len:6,lit:_hv216,lit_len:6) == 0) { return 0; };
    or (param_ts.depth == 0) { return 0; };
    // 实参已是 ls_mem* → 放行
    ls_bit64 _hv217 = as_lit:"ls_mem";
    or (arg_ts.len == 6 && (str_eq:(arg_ts.ptr),len:6,lit:_hv217,lit_len:6) == 1 && arg_ts.depth > 0) { return 0; };
    // 实参是 0 空指针 / 字符串字面量 / (ls_mem*)强转 / 返回 ls_mem* 的调用 → 放行
    ls_bit64 ak = get_ast_kind(p, arg_id);
    or (ak == AST_INT_LIT) { return 0; };
    or (ak == AST_STRING_LIT) { return 0; };
    // 实参是 (ls_mem*)强转 → 放行
    or (ak == AST_CAST) {
        return mem_arg_cast_ok(p, arg_id);
    };
    // 实参是返回 ls_mem* 的调用 → 放行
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
    ls_bit64 _hv67 = get_ast_line(p, arg_id);
    ls_bit64 _hv68 = get_ast_col(p, arg_id);
    sema_add_error(s, _hv67, _hv68, fp, off);
    return 1;
}

ls_bit64 check_call_t:(Sema*)s,p:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 callee_id = get_ast_child1(p, id);
    or (get_ast_kind(p, callee_id) != AST_IDENT) {   // 必须是 IDENT
        return 0;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee_id);
    ls_bit64_size fname_len = get_ast_name_len(p, callee_id);
    ls_bit64 _hv218 = as_lit:"ls_printf";
    or ((str_eq:fname_ptr,len:fname_len,lit:_hv218,lit_len:9) == 1) {
        return 0;
    };
    // 查 FUNC 符号
    SymTab *tab = s.st;
    ls_bit64_symbol j = symtab_lookup(tab, fname_ptr, fname_len);
    or (j >= tab.n_syms) {
        // 未定义函数
        // 消息：undefined function 'xxx'
        ls_bit64 _hv219 = as_lit:"undefined function '";
        ls_bit64 _hv220 = as_lit:"'";
        ErrMsg *msg = make_err_msg:p,prefix_ptr:_hv219,prefix_len:20,name_ptr:fname_ptr,name_len:fname_len,suffix_ptr:_hv220,suffix_len:1;
        ls_bit64 _hv473 = get_ast_line(p, id);
        ls_bit64 _hv474 = get_ast_col(p, id);
        sema_add_error:s,line:_hv473,col:_hv474,msg_ptr:(msg.ptr),msg_len:(msg.len);
        return 0;
    };

    ls_bit64 sk[] = tab.sym_kind;
    or (sk[j] != SYM_FUNC) {
        // 简化：不报错（C 版会报 undefined function 或类型错）
        return 0;
    };

    // 拿 FUNC AST 节点
    ls_bit64 sn[] = tab.sym_node;
    ls_bit64 fn_node = sn[j];
    or (fn_node == 0) { return 0; };

    // 参数个数
    ls_bit64 n_args = ast_child_count(p, id);
    // 被调函数参数个数：优先用符号表里注册时存好的（跨模块安全），
    // 否则退回用本地 AST 数（同模块时两者一致）。
    ls_bit64 cnt_params = 0;
    ls_bit64 spc3[] = tab.sym_param_count;
    or (j < tab.n_syms) {
        cnt_params = spc3[j];
    };


    or (n_args != cnt_params) {
        // 参数个数不匹配
        ls_bit64 _hv69 = get_ast_line(p, id);
        ls_bit64 _hv70 = get_ast_col(p, id);
        ls_bit64 _hv221 = as_lit:"function argument count mismatch";
        sema_add_error:s,line:_hv69,col:_hv70,msg_ptr:_hv221,msg_len:34;
        return 0;
    };

    // S4: 参数类型检查
    // ★ 跨模块守卫：fn_node 来自定义它的 Parser，若 != 当前 p，则 AST id 空间错位，
    //   不能用当前 p 走 ast_child_count/ast_child（会越界崩溃）。
    //   判定：在当前 p 里该节点的名字若与 callee 名不一致（或越界），即跨模块 → 跳过逐参检查
    //   （参数个数已由 sym_param_count 校验，与 C 版行为对齐：C 存真指针无所谓）。
    ls_bit64 n_fn_params = 0;
    or (fn_node < p.ast_count) {
        ls_bit64 fnn_p = get_ast_name_ptr(p, fn_node);
        ls_bit64 fnn_l = get_ast_name_len(p, fn_node);
        or (fnn_l == fname_len && (str_eq:fnn_p,len:fnn_l,lit:fname_ptr,lit_len:fname_len) == 1) {
            n_fn_params = ast_child_count(p, fn_node);
        };
    };
    ls_bit64 ipt = 0;
    ls_bit64 iat = 0;
    loop (; ipt < n_fn_params && iat < n_args ; ; ;) {
        ls_bit64 c_2 = ast_child(p, fn_node, ipt);
        or (get_ast_kind(p, c_2) == AST_PARAM) {
            ls_bit64 ptype_node = get_ast_child1(p, c_2);
            TypeStr *param_ts = type_from_ast(p, tab, ptype_node);

            ls_bit64 arg_node = ast_child(p, id, iat);
            TypeStr *arg_ts = check_expr(s, p, arg_node);

            ls_bit64 pttv = get_ast_kind(p, arg_node);
            ls_bit64 ptv = param_ts;
            ls_bit64 atv = arg_ts;
            // ★ 2026-12-11（阶段2，对齐自举版 check_call_t 枚举规则）：
            //   枚举相关传参按底层宽度严格匹配（专项函数 enum_call_arg_check）。
            ls_bit64 enum_handled = enum_call_arg_check:s,p:p,param_ts:param_ts,arg_node:arg_node;
            or (enum_handled == 0 && ptv != 0 && atv != 0 && type_compat(param_ts, arg_ts) != 1) {
                ls_bit64 _hv71 = get_ast_line(p, arg_node);
                ls_bit64 _hv72 = get_ast_col(p, arg_node);
                ls_bit64 _hv222 = as_lit:"argument type mismatch in call";
                sema_add_error:s,line:_hv71,col:_hv72,msg_ptr:_hv222,msg_len:30;
            };
            or (ptv != 0 && atv != 0) {
                mem_param_arg_check:s,p:p,param_ts:param_ts,arg_id:arg_node,arg_ts:arg_ts,idx:iat,fname_ptr:fname_ptr,fname_len:fname_len;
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
        ls_bit64 c_3 = ast_child(p, fn_node, ipa);
        or (get_ast_kind(p, c_3) == AST_PARAM) {
            ls_bit64 pn_ptr = get_ast_name_ptr(p, c_3);
            ls_bit64_size pn_len = get_ast_name_len(p, c_3);
            param_names[ia]  = pn_ptr;
            param_name_lens[ia] = pn_len;

            ls_bit64 arg_node_2 = ast_child(p, id, ia);
            ls_bit64 arg_kind = get_ast_kind(p, arg_node_2);
            or (arg_kind == AST_INT_LIT) {
                arg_vals[ia] = 1;
                arg_consts[ia] = get_ast_int(p, arg_node_2);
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

    // ★ 跨模块守卫：frs/frc/req_* 均按 fn_node（可能来自别的 Parser）索引，跨模块越界。
    //   仅当 fn_node 属于当前 p（本地函数）才做 @guard 常量折叠。
    ls_bit64 fn_is_local = 0;
    or (fn_node < p.ast_count) {
        ls_bit64 lnn_p = get_ast_name_ptr(p, fn_node);
        ls_bit64 lnn_l = get_ast_name_len(p, fn_node);
        or (lnn_l == fname_len && (str_eq:lnn_p,len:lnn_l,lit:fname_ptr,lit_len:fname_len) == 1) {
            fn_is_local = 1;
        };
    };

    // 对每个 @guard（is_pre=1）做常量折叠
    ls_bit64 start = 0;
    ls_bit64 cnt = 0;
    ls_bit64 *rcp = ls_alloc(8);
    ls_bit64 *rip = ls_alloc(8);
    ls_bit64 *rmp = ls_alloc(8);
    ls_bit64 *rml = ls_alloc(8);
    ls_bit64 *rit = ls_alloc(8);
    or (fn_is_local == 1) {
        ls_bit64 frs[] = p.func_req_start;
        ls_bit64 frc[] = p.func_req_count;
        start = frs[fn_node];
        cnt = frc[fn_node];
        rcp = p.req_cond;
        rip = p.req_is_pre;
        rmp = p.req_msg_ptr;
        rml = p.req_msg_len;
        rit = p.req_is_type_form;
    };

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
                    // 消息 = "@EnterMust 违反：调用 '" + fname + "' 时条件不满足"
                    ls_bit64 p1 = 28;   // "@EnterMust 违反：调用 '"
                    ls_bit64 p2 = 20;   // "' 时条件不满足"
                    ls_bit64 total = p1 + fname_len + p2;
                    ls_mem *buf = ls_alloc(total + 1);
                    ls_bit64 bp = buf;
                    put_str(bp, "@EnterMust 违反：调用 '", p1);
                    ls_memcpy(bp + p1, fname_ptr, fname_len);
                    put_str(bp + p1 + fname_len, "' 时条件不满足", p2);
                    // hint = 两段拼：固定前段 + fname + 固定后段
                    ls_bit64 h1 = 84;   // "被调函数声明了 @EnterMust，调用点的实参违反了契约。\n调用点："
                    ls_bit64 h2 = 22;   // "(...)\n正确写法：\n"
                    ls_bit64 h3 = 22;   // "  or (条件满足) { "
                    ls_bit64 h4 = 41;   // "(...); }\n  or (1) { 处理非法实参 };"
                    ls_bit64 hlen = h1 + fname_len + h2 + h3 + fname_len + h4;
                    ls_mem *hb = ls_alloc(hlen + 1);
                    ls_bit64 hp = hb;
                    put_str(hp, "被调函数声明了 @EnterMust，调用点的实参违反了契约。\n调用点：", h1);
                    ls_memcpy(hp + h1, fname_ptr, fname_len);
                    put_str(hp + h1 + fname_len, "(...)\n正确写法：\n", h2);
                    put_str(hp + h1 + fname_len + h2, "  or (条件满足) { ", h3);
                    ls_memcpy(hp + h1 + fname_len + h2 + h3, fname_ptr, fname_len);
                    put_str(hp + h1 + fname_len + h2 + h3 + fname_len,
                              "(...); }\n  or (1) { 处理非法实参 };", h4);
                    ls_bit64 _hv475 = get_ast_line(p, id);
                    ls_bit64 _hv476 = get_ast_col(p, id);
                    sema_add_error_ex:s,line:_hv475,col:_hv476,msg_ptr:bp,msg_len:total,hint_ptr:hp,hint_len:hlen;
                };
            };
        };
        gi = gi + 1;
    };




    return 0;
}



open ls_bit64 check_module:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
    symtab_push_scope(s.st);   // scope 0 = 全局

    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = get_ast_kind(p, d);
        or (kd == AST_STRUCT_DECL) { check_struct_decl(s, p, s.st, d); };
        or (kd == AST_ENUM_DECL) { check_enum_decl(p, s.st, d); };
        or (kd == AST_TYPEDEF_DECL) { check_typedef_decl(p, s.st, d); };
        or (kd == AST_FUNC_DECL) {
            check_func_decl_s1(p, s.st, d);
            check_func_body(s, p, d);
        };
        or (kd == AST_VAR_DECL)  { check_var_decl_s1(p, s.st, d); };
        i = i + 1;
    };


    symtab_pop_scope(s.st);
    return 0;
}


// ============================================================
// S1: dump_sema —— 对齐 C 版 ls_symtab_dump
//   === Symbol Table ===
//   scope depth=N n_symbols=M
//     [i] KIND       name  depth=N
// ============================================================
ls_bit64 dump_sema:(Parser*)p,st:(SymTab*)st{
    ls_emit_print_str("=== Symbol Table ===\n");

    // 数 scope 0 的符号
    ls_bit64 n_in_scope0 = 0;
    ls_bit64 j = 0;
    ls_bit64 ss[] = st.sym_scope;
    loop (; j < st.n_syms ; ; ;) {
        or (ss[j] == 0) { n_in_scope0 = n_in_scope0 + 1; };
        j = j + 1;
    };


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
            ls_bit64 kn = kind_name(k);
            ls_bit64 knl = kind_name_len(k);
            ls_print_str(kn, knl);
            // ⚠️ 必须 ls_bit64_symbol：ls_bit64 无符号，-1 会变成 2^64-1 → 死循环
            ls_bit64_symbol pad = 10 - knl;
            or (pad < 0) { pad = 0; };
            ls_bit64 pi = 0;
            loop (; pi < pad ; ;) { ls_emit_print_str(" "); pi = pi + 1; };
            ls_emit_print_str(" ");

            ls_bit64 snp[] = st.sym_name_ptr;
            ls_bit64 snl[] = st.sym_name_len;
            ls_bit64 nlen = snl[j];
            ls_print_str(snp[j], nlen);
            // ⚠️ 必须 ls_bit64_symbol（同上）
            ls_bit64_symbol n_pad = 6 - nlen;
            or (n_pad < 0) { n_pad = 0; };
            ls_bit64 np_i = 0;
            loop (; np_i < n_pad ; ;) { ls_emit_print_str(" "); np_i = np_i + 1; };
            ls_emit_print_str(" depth=");
            ls_print_int(0);
            ls_print_ln();

            local_i = local_i + 1;
        };
        j = j + 1;
    };

    return 0;
}


// ============================================================
// ★ 2026-12-08 架构A：词法分析委托 lexer_ls（同 parser 桥接）
// ============================================================
open ls_bit64 sema_tokenize:(Parser *)p{
    Lexer *lx = ls_alloc:256;
    lx.src       = p.src;
    lx.src_len   = p.src_len;
    lx.pos       = 0;
    lx.line      = 1;
    lx.col       = 1;
    lx.tok_kind    = p.tok_kind;
    lx.tok_offset  = p.tok_offset;
    lx.tok_line    = p.tok_line;
    lx.tok_col     = p.tok_col;
    lx.tok_int     = p.tok_int;
    lx.tok_str_ptr = p.tok_str_ptr;
    lx.tok_str_len = p.tok_str_len;
    lx.tok_count   = 0;
    lx.tok_cap     = p.tok_cap;
    lx.status      = 0;

    tokenize:lx;

    p.tok_kind    = lx.tok_kind;
    p.tok_offset  = lx.tok_offset;
    p.tok_line    = lx.tok_line;
    p.tok_col     = lx.tok_col;
    p.tok_int     = lx.tok_int;
    p.tok_str_ptr = lx.tok_str_ptr;
    p.tok_str_len = lx.tok_str_len;
    p.tok_count   = lx.tok_count;
    p.tok_cap     = lx.tok_cap;
    p.status      = lx.status;
    p.err_line    = lx.err_line;
    p.err_col     = lx.err_col;
    p.err_msg_ptr = lx.err_msg_ptr;
    p.err_msg_len = lx.err_msg_len;
    return 0;
}



// ============================================================
// AST getter
// ============================================================

ls_bit64 get_ast_line:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_line;
    return a[id];
}

ls_bit64 get_ast_col:(Parser*)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_col;
    return a[id];
}


// 绑定式调用 f:实参,标签:实参（新式标签调用）
// 算术/比较/位运算符 token（对齐 C tok_is_arith_op）
ls_bit64 sema_tok_is_arith:(ls_bit64)k{
    or (k == TOK_PLUS) { return 1; };
    or (k == TOK_MINUS) { return 1; };
    or (k == TOK_STAR) { return 1; };
    or (k == TOK_SLASH) { return 1; };
    or (k == TOK_PERCENT) { return 1; };
    or (k == TOK_EQ) { return 1; };
    or (k == TOK_NE) { return 1; };
    or (k == TOK_LT) { return 1; };
    or (k == TOK_GT) { return 1; };
    or (k == TOK_LE) { return 1; };
    or (k == TOK_GE) { return 1; };
    or (k == TOK_AMP) { return 1; };
    or (k == TOK_PIPE) { return 1; };
    or (k == TOK_CARET) { return 1; };
    or (k == TOK_SHL) { return 1; };
    or (k == TOK_SHR) { return 1; };
    return 0;
}

// ============================================================
// sema CLI 入口（2026-12-08 误删后找回，sema_tokenize→parser_tokenize）
// ============================================================
open ls_bit64 sema_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init(16777216);   // 16MB

    // v2.0（2026-11-11）：扫描契约开关，与 C 侧 main.c 对齐
    //   --strict-contract / --no-strict-contract
    //   --no-contract      （阶段1 检查关，阶段2/3 不受影响）
    // 注意：选项可能在 path 之前或之后，所以先全扫一遍，再取第一个非选项当 path。
    ls_bit64 path = 0;
    ls_bit64 ai = 1;
    loop (; ai < argc ; ai = ai + 1;) {
        ls_bit64 a = ls_argv_at(argv, ai);
        ls_bit64 al = ls_strlen(a);
        ls_bit64 _hv291 = as_lit:"--strict-contract";
        or ((str_eq:a,len:al,lit:_hv291,lit_len:17) == 1) { g_contract_strict = 1; };
        ls_bit64 _hv292 = as_lit:"--no-strict-contract";
        or ((str_eq:a,len:al,lit:_hv292,lit_len:20) == 1) { g_contract_strict = 0; };
        ls_bit64 _hv293 = as_lit:"--no-contract";
        or ((str_eq:a,len:al,lit:_hv293,lit_len:13) == 1) { g_contract_check = 0; };
        ls_bit64 _hv294 = as_lit:"--contract";
        or ((str_eq:a,len:al,lit:_hv294,lit_len:10) == 1) { g_contract_check = 1; };
        or (path == 0 && al > 0 && ls_char_at(a, 0) != 45) { path = a; };
    };

    or (path == 0) { path = ls_argv_at(argv, 1); };
    ls_bit64_size path_len = ls_strlen(path);

    Loader *l = loader_new();
    collect_modules(l, path, path_len);   // 模块先加载（依赖在前、入口在后）

    // S0：只 parse + 每个模块建空 SymTab + 空 dump
    // S1：在 parse 之后加 check_module
    SymTab *st = symtab_new();
    Sema *s = sema_new(st);

    ls_bit64 i = 0;
    loop (; i < l.n_mods ; ; ;) {
        ls_bit64 mp[] = l.mod_paths;
        ls_bit64 ml[] = l.mod_path_lens;
        ls_bit64 path_i = mp[i];
        ls_bit64 path_len_i = ml[i];

        ls_bit64_symbol fd = ls_open(path_i, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 0;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        parser_tokenize(p);
        ls_bit64 ast_id = parse_module(p);

        or (p.status != 0) {
            // 对齐 C 版：parse error: path:line:col: msg
            ls_emit_print_str("parse error: ");
            ls_print_str(path_i, path_len_i);
            ls_emit_print_str(":");
            ls_print_int(p.err_line);
            ls_emit_print_str(":");
            ls_print_int(p.err_col);
            ls_emit_print_str(": ");
            ls_print_str(p.err_msg_ptr, p.err_msg_len);
            ls_print_ln();
            or (p.err_hint_len > 0) {
                ls_print_str(p.err_hint_ptr, p.err_hint_len);
                ls_print_ln();
            };
            return 0;
        };

        check_module(s, p, ast_id);
        or (s.n_errors > 0) {
            // 打错误
            ls_bit64 ei = 0;
            loop (; ei < s.n_errors ; ; ;) {
                ls_print_str(path_i, path_len_i);
                ls_emit_print_str(":");
                ls_bit64 el[]  = s.err_line;
                ls_bit64 ec[]  = s.err_col;
                ls_bit64 emp[] = s.err_msg_ptr;
                ls_bit64 eml[] = s.err_msg_len;
                ls_print_int(el[ei]);
                ls_emit_print_str(":");
                ls_print_int(ec[ei]);
                ls_emit_print_str(": error: ");
                ls_print_str(emp[ei], eml[ei]);
                ls_print_ln();
                // v3.1：带「正确写法」hint
                ls_bit64 ehp[] = s.err_hint_ptr;
                ls_bit64 ehl[] = s.err_hint_len;
                or (ehl[ei] > 0) {
                    ls_print_str(ehp[ei], ehl[ei]);
                    ls_print_ln();
                };
                ei = ei + 1;
            };


            // 不再 dump_sema，直接退出
            return 1;
        } or (1) {
            ls_emit_print_str("=== SEMA: ");
            ls_bit64 pk = 0;
            loop (; pk < path_len_i ; ; ;) {
                ls_print_str(path_i + pk, 1);
                pk = pk + 1;
            };

            ls_emit_print_str(" ===\n");
            dump_sema(p, st);
        };

        i = i + 1;
    };




    return 0;
}

// ============================================================
// 跨模块两遍检查（从 main.ls 迁入，2026-12-08）
// ============================================================
open ls_bit64 check_module_decls:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 d = ast_child(p, ast_id, i);
        ls_bit64 kd = get_ast_kind(p, d);
        or (kd == AST_STRUCT_DECL) { check_struct_decl(s, p, s.st, d); };
        or (kd == AST_ENUM_DECL) { check_enum_decl(p, s.st, d); };
        or (kd == AST_TYPEDEF_DECL) { check_typedef_decl(p, s.st, d); };
        or (kd == AST_FUNC_DECL) { check_func_decl_s1(p, s.st, d); };
        or (kd == AST_VAR_DECL)  { check_var_decl_s1(p, s.st, d); };
        i = i + 1;
    };
    return 0;
}

open ls_bit64 check_module_bodies:(Sema*)s,p:(Parser*)p,ast_id:(ls_bit64)ast_id{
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
// ===== 合并区块：源文件 ir.ls =====
// ============================================================
// ============================================================
// ir.ls —— 自举编译器第 4 层：中间表示（IR）
//   把语义检查后的 AST 构建成 IR（SoA 池：IrModuleSoA / IrFuncSoA /
//   IrInstSoA / IrBuilder），并提供 IR 指令的 dump。
//   - 5 个生命周期函数：ir_builder_new / ir_module_create /
//     ir_func_create / inst_ensure_cap / func_ensure_cap
//   - build_* 把各类 AST 节点翻译为 IR 指令
// ============================================================


ls_bit64 g_fsnap[1];

// ============================================================
// 全局 const 表（跨模块 open const 共享）
//   dump 多模块时，各模块独立 symtab；main 引用 import 模块的
//   open const 时在当前 symtab 查不到 → 兜底查此表。
//   名字复制到稳定池（各模块 Parser 缓冲区不同，不能存原指针）。
// ============================================================
ls_bit64 g_gc_pool = 0;       // 字节池地址（ls_alloc(65536)），按字节存名字
ls_bit64 g_gc_off[512];       // 每个 const 名字在池中的起始偏移
ls_bit64 g_gc_len[512];       // 名字长度
ls_bit64 g_gc_val[512];       // const 值
ls_bit64 g_gc_n = 0;          // 已收集数量
ls_bit64 g_gc_pool_used = 0;  // 池已用字节

// 全局结构体类型名表（跨模块）：用于判定「结构体指针变量」→ 不进 alias（对齐 C scope_push_pointer）
ls_bit64 g_st_pool = 0;
ls_bit64 g_st_off[512];
ls_bit64 g_st_len[512];
ls_bit64 g_st_n = 0;
ls_bit64 g_st_pool_used = 0;

// ★ 2026-12-09 跨模块：sema.ls 的 struct_compute_layout 前向声明（IR 的 SymTab 也需要预计算）
ls_bit64 struct_compute_layout:(SymTab*)st,p:(Parser*)p,d:(ls_bit64)d,sidx:(ls_bit64)sidx;

// ============================================================
// 自举过渡期错误哨兵
//
// 连山没有 NULL，0 是合法值，不能当错误返回：
// - 用 0 当哨兵 → 合法值 0 和错误返回 0 撞车，且写进缓冲区后
//   在 8 字节对齐处呈现为 "0/" 残留（S6.x 期大量踩坑）
// - 用 0 - 1 当哨兵 → ls_bit64 无符号，`x < 0` 恒假，
//   build_expr 的数百条错误返回路径全部静默失效（S9.5 归档）
//
// 现方案：全 1 位模式当哨兵。src1/src2/dst 槽位「无」用 IR_SLOT_NONE。
// 合法值域（vreg 0..1023 / 各种索引）远小于它，不会撞车。
//
// ★ 优化 #3（2026-12-10）：原笼统的 BUILD_ERR 已按语义拆分——槽位空语义改为
//   IR_SLOT_NONE；build_* 失败仍走 0 - 1（见各 build 函数）。BUILD_ERR 常量删除。
// ============================================================
const ls_bit64 IR_SLOT_NONE = 0xFFFFFFFFFFFFFFFF;

// ===== IR 构建状态位（原在 main.ls，C1 收敛：定义放 ir 层，driver 只读取）=====
open bitSort ls_bit64 IbStatus {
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
    IB_ERR_BUILD_STRING_LIT   = 32768,      /* = 1 << 15 */
    IB_ERR_BUILD_LOOKUP       = 65536       /* = 1 << 16 ★ 符号解析失败 ≠ 取址失败 */
}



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
}

// ============================================================
// IrFuncSoA（每函数一行）
// 语义照 C 版 IrFunc：
//   next_vreg   = 下一个可用 vreg（0..1023）
//   next_label  = 下一个可用 label
//   head / tail = 首/末条 inst 索引（0 = 无）
//   n_contracts = 契约数
//   func_sig_hash = FNV-1a 64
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
    ls_bit64 *vreg_sizes_start;      // 每函数指向 65536 字节块（8192 * 8，对齐 C 版 IR_VREG_CAP=8192）
    ls_bit64 *vreg_is_float_start;   // 每函数指向 65536 字节块（8192 * 8）
    ls_bit64 *vreg_is_unsigned_start; // 每函数指向 65536 字节块（8192 * 8，S8.10）
    ls_bit64 *contracts_start;       // 每函数指向 2048 字节块（32 * 64）
    ls_bit64 *is_ctor;               // 模块构造器（open ls_void f 零参）
    ls_bit64 n_funcs;
    ls_bit64 cap_funcs;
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
// IrBuilder（池管理器；S5.1.1 只做生命周期 + 扩容）
//
// 额外槽位（S5.2 才用，S5.1.1 只清零）：
//   st                     = SymTab（S5.2 填）
//   current_func           = 当前 func 索引（0xFFFF = 无）
//   current_func_node      = 当前 FUNC AST id（0 = 无）
//   current_label          = 当前标签（备用）
//   or_chain_end_label     = 最内层 or 链结束标签（0xFFFF = 无）
//   or_chain_next_label    = 当前 or 分支的 next label（stop_or 用）
//   loop_end_label         = for 的结束标签（loopStop 用）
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
    ls_bit64 *var_struct_block; // struct 实体变量的数据块首 vreg（-1=无；实参按值传时 ADDR 它，对齐 C）
    ls_bit64 *var_is_pointer;   // 1 = 指针变量（T* 或 T[]）
    ls_bit64 *var_is_param;     // 1 = 形参（C: 形参进 alias，局部指针不进）
    ls_bit64 *var_n_dims;       // 数组维度数（0 = 非数组）
    ls_bit64 *var_dims_start;   // 每变量一块 64 字节（8 维 × 8）
    ls_bit64 *var_is_dynarr;    // 1 = 动态数组 T arr[]（地址不进 alias）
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

    // ★ 2026-12-03（对齐 C VarScope.alias_vregs）：变量本身的 vreg 白名单
    ls_bit64 *alias_vregs;      // 8192 * 8（对齐 C VarScope.alias_vregs）
    ls_bit64 alias_n;
    // ★ 2026-12-03（对齐 C VarScope.alias_n）：scope 出栈时 alias 截断回起点
    ls_bit64 *alias_scope_start;
    ls_bit64 n_alias_scopes;
    ls_bit64 cap_alias_scopes;

    // ★ 2026-12-08：模块级变量（全局）表（从 codegen 去重时迁来，GLOBAL 机制归 IR 层）
    //   IR_GLOBAL 表示「取全局变量地址」，codegen 发 lea __ls_g_<name>(%rip)，.bss 留槽位
    ls_bit64 *gvar_name_ptr;
    ls_bit64 *gvar_name_len;
    ls_bit64 *gvar_sym_len;     // "__ls_g_" + name 的长度
    ls_bit64 *gvar_is_float;
    ls_bit64 *gvar_is_ptr;
    ls_bit64 *gvar_bytes;       // 该全局变量在 .bss 占多少字节（数组=元素数×8；标量=8）
    ls_bit64 n_gvars;
    ls_bit64 cap_gvars;
}

// ============================================================
// Token SoA getter
// ============================================================

ls_bit64 var_ensure_cap:(IrBuilder*)ib{
    or (ib.n_vars < ib.cap_vars) { return 0; };
    ls_bit64 new_cap = ib.cap_vars * 2;
    or (new_cap == 0) { new_cap = 16; };
    ls_bit64 old_bytes = ib.cap_vars * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.var_name_ptr   = ir_grow_arr(ib.var_name_ptr,   old_bytes, new_bytes);
    ib.var_name_len   = ir_grow_arr(ib.var_name_len,   old_bytes, new_bytes);
    ib.var_vreg       = ir_grow_arr(ib.var_vreg,       old_bytes, new_bytes);
    ib.var_struct_sym = ir_grow_arr(ib.var_struct_sym, old_bytes, new_bytes);
    ib.var_struct_block = ir_grow_arr(ib.var_struct_block, old_bytes, new_bytes);
    ib.var_is_pointer = ir_grow_arr(ib.var_is_pointer, old_bytes, new_bytes);
    ib.var_is_param   = ir_grow_arr(ib.var_is_param,   old_bytes, new_bytes);
    ib.var_n_dims     = ir_grow_arr(ib.var_n_dims,     old_bytes, new_bytes);
    ib.var_dims_start = ir_grow_arr(ib.var_dims_start, old_bytes, new_bytes);
    ib.var_is_dynarr  = ir_grow_arr(ib.var_is_dynarr,  old_bytes, new_bytes);
    ib.cap_vars = new_cap;
    return 0;
}

ls_bit64 scope_ensure_cap_ib:(IrBuilder*)ib{
    or (ib.n_scopes < ib.cap_scopes) { return 0; };
    ls_bit64 new_cap = ib.cap_scopes * 2;
    or (new_cap == 0) { new_cap = 8; };
    ls_bit64 old_bytes = ib.cap_scopes * 8;
    ls_bit64 new_bytes = new_cap * 8;
    ib.scope_var_start = ir_grow_arr(ib.scope_var_start, old_bytes, new_bytes);
    ib.scope_var_end   = ir_grow_arr(ib.scope_var_end,   old_bytes, new_bytes);
    ib.cap_scopes = new_cap;
    return 0;
}

ls_bit64 scope_push:(IrBuilder*)ib{
    scope_ensure_cap_ib(ib);
    ls_bit64 idx = ib.n_scopes;
    ls_bit64 *ss[] = ib.scope_var_start;
    ls_bit64 *se[] = ib.scope_var_end;
    ss[idx] = ib.n_vars;
    se[idx] = ib.n_vars;
    ib.n_scopes = idx + 1;
    // alias 起点入栈
    or (ib.n_alias_scopes < ib.cap_alias_scopes) {
        ls_bit64 *asst = ib.alias_scope_start;
        asst[ib.n_alias_scopes] = ib.alias_n;
        ib.n_alias_scopes = ib.n_alias_scopes + 1;
    };
    return 0;
}

ls_bit64 scope_pop:(IrBuilder*)ib{
    or (ib.n_scopes == 0) { return 0; };
    ls_bit64 idx = ib.n_scopes - 1;
    ls_bit64 *se[] = ib.scope_var_end;
    se[idx] = ib.n_vars;
    ib.n_scopes = ib.n_scopes - 1;
    // 不做 alias 截断（连山版 scope 链与 C 的 VarScope 链不等价，
    //   截断会误删外层变量；用 var_is_alias 全表扫代替，见下方说明）
    return 0;
}

//长期修法：S5.4 之后单独立项修 src/codegen/codegen_x86_64.c 的 6+ 参数栈传，修好后可以恢复 var_insert 8 参数。现在先用 var_set_* 绕过。
ls_bit64 var_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,vreg:(ls_bit64)vreg,is_pointer:(ls_bit64)is_pointer{
    var_ensure_cap(ib);
    ls_bit64 idx = ib.n_vars;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vsb[] = ib.var_struct_block;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *vpm[] = ib.var_is_param;
    ls_bit64 *vda[] = ib.var_is_dynarr;
    vnp[idx] = name_ptr;
    vnl[idx] = name_len;
    vvr[idx] = vreg;
    vss[idx] = 0;
    vsb[idx] = (ls_bit64)-1;
    vip[idx] = is_pointer;
    vnd[idx] = 0;
    vds[idx] = 0;
    vpm[idx] = 0;
    vda[idx] = 0;
    ib.n_vars = idx + 1;
    // ★ 2026-12-03（对齐 C scope_push 里的 scope_alias_vreg）：变量 vreg 入白名单
    // ⚠️ 连山坑（2026-12-03 实测）：`ib.alias_vregs[ib.alias_n] = v` 这种
    //   「结构体字段数组 + 下标」会写坏结构体本身。必须先取到局部指针变量。
    // ★ 2026-12-03：变量 vreg 永久留在 var_vreg 表里（见 var_is_alias 的全表扫说明）

    return idx;
}
// 补充结构体信息（S5.3：build_var_decl 结构体分支用）
ls_bit64 var_set_struct:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,struct_sym:(ls_bit64)struct_sym{
    or (var_idx < 0 || var_idx >= ib.n_vars) { return 0; };
    ls_bit64 *vss[] = ib.var_struct_sym;
    vss[var_idx] = struct_sym + 1;
    return 0;
}
// 补充数组信息（S5.3：build_var_decl 数组分支用）
// n_dims：维度数（1-8）
// dims_ptr：各维大小的块地址（ls_alloc(64) 的 8 个 ls_bit64）
ls_bit64 var_set_array:(IrBuilder*)ib,var_idx:(ls_bit64)var_idx,n_dims:(ls_bit64)n_dims,dims_ptr:(ls_bit64)dims_ptr{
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


/* 插局部变量，返回 vreg
ls_bit64 var_insert__:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,vreg:(ls_bit64)vreg,struct_sym:(ls_bit64)struct_sym,is_pointer:(ls_bit64)is_pointer,n_dims:(ls_bit64)n_dims,dims_ptr:(ls_bit64)dims_ptr{
    var_ensure_cap(ib);
    ls_bit64 idx = ib.n_vars;
    ls_bit64 *vnp[] = ib.var_name_ptr;
    ls_bit64 *vnl[] = ib.var_name_len;
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;

    vnp[idx] = name_ptr;
    vnl[idx] = name_len;
    vvr[idx] = vreg;
    vss[idx] = struct_sym;
    vip[idx] = is_pointer;
    vnd[idx] = n_dims;

    or (n_dims > 0 && dims_ptr != 0) {
        ls_mem *blk = ls_alloc(64);
        ls_bit64 *bp[] = blk;
        ls_bit64 *dp[] = dims_ptr;
        ls_bit64 k = 0;
        loop (; k < 8 ; ; ;) {
            ls_bit64 val = 0;
            or (k < n_dims) { val = dp[k]; };
            bp[k] = val;
            k = k + 1;
        }
        vds[idx] = blk;
    };
    or (n_dims == 0 || dims_ptr == 0) {
        vds[idx] = 0;
    };

    ib.n_vars = idx + 1;
    return vreg;
}
*/

// ★ 2026-12-10 (C2)：所有「索引/下标或哨兵」查询的返回谓词。
//   返回类型改回 ls_bit64（C2 铁律：禁 ls_bit64_symbol 接收索引或哨兵），
//   哨兵一律用显式常量 VAR_NOT_FOUND（全 1 位 = 0xFFFF...FF），判空用 `== VAR_NOT_FOUND`。
//   禁再写 `< 0` / `>= 0`（无符号恒假/恒真）。
const ls_bit64 VAR_NOT_FOUND = 0xFFFFFFFFFFFFFFFF;

// 查局部变量（从内层到外层），返回 vreg；未找到返回 VAR_NOT_FOUND
ls_bit64 var_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = ib.n_vars;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 *ss[] = ib.scope_var_start;
            ls_bit64 *se[] = ib.scope_var_end;
            
            // or (j >= ss[d] && j < se[d]) {
            or (j >= ss[d] && j < ib.n_vars) {//临时测试
                ls_bit64 *vnl[] = ib.var_name_len;
                or (vnl[j] == name_len) {
                    ls_bit64 *vnp[] = ib.var_name_ptr;
                    or (str_eq(vnp[j], name_len, name_ptr, name_len) == 1) {
                        ls_bit64 *vvr[] = ib.var_vreg;
                        return vvr[j];
                    };
                };
            };
        };
    };
    return VAR_NOT_FOUND;
}

// 查局部变量的完整信息（返回 var 索引，未找到返回 VAR_NOT_FOUND）
ls_bit64 var_lookup_idx:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 d = ib.n_scopes;
    loop (; d > 0 ; ; ;) {
        d = d - 1;
        ls_bit64 j = ib.n_vars;
        loop (; j > 0 ; ; ;) {
            j = j - 1;
            ls_bit64 *ss[] = ib.scope_var_start;
            or (j >= ss[d] && j < ib.n_vars) {
                ls_bit64 *vnl[] = ib.var_name_len;
                or (vnl[j] == name_len) {
                    ls_bit64 *vnp[] = ib.var_name_ptr;
                    or (str_eq(vnp[j], name_len, name_ptr, name_len) == 1) {
                        return j;
                    };
                };
            };
        };
    };
    return VAR_NOT_FOUND;
}

// ============================================================
// ★ 2026-12-10 (L1)：负值/越界防御。
//   old_bytes / new_bytes 都是长度（ls_bit64 无符号语义），这里用 ls_bit64_size
//   做有符号比较，挡住「负数当字节数传给 ls_memcpy → 超大 unsigned → 越界复制」。
//   规则：new_bytes < 0 → 返回旧块（不分配）；old_bytes < 0 → 整段视为空；拷贝量取 min(old,new)。
ls_mem * ir_grow_arr:(ls_bit64*)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_bit64 ov = old;
    ls_bit64_size nb = new_bytes;
    ls_bit64_size ob = old_bytes;
    or (nb < 0) { return old; };          // 非法新长度：不扩容，保旧块
    ls_mem *np = ls_alloc(new_bytes);
    ls_bit64 npv = np;
    or (ov != 0 && ob > 0) {
        ls_bit64 _d = npv;
        ls_bit64 _s = ov;
        ls_bit64 _n = old_bytes;
        or (ob > nb) { _n = new_bytes; }; // 拷贝量不得超过新块容量
        ls_memcpy(_d, _s, _n);
    };
    return np;
}

ls_bit64 inst_ensure_cap:(IrBuilder*)ib{
    IrInstSoA *is = ib.insts;
    or (is.n_insts + 1 < is.cap_insts) { return 0; };
    ls_bit64 new_cap = is.cap_insts * 2;
    ls_bit64 old_bytes = is.cap_insts * 8;
    ls_bit64 new_bytes = new_cap * 8;

    is.op        = ir_grow_arr(is.op,        old_bytes, new_bytes);
    is.dst       = ir_grow_arr(is.dst,       old_bytes, new_bytes);
    is.src1      = ir_grow_arr(is.src1,      old_bytes, new_bytes);
    is.src2      = ir_grow_arr(is.src2,      old_bytes, new_bytes);
    is.imm       = ir_grow_arr(is.imm,       old_bytes, new_bytes);
    is.label_ptr = ir_grow_arr(is.label_ptr, old_bytes, new_bytes);
    is.label_len = ir_grow_arr(is.label_len, old_bytes, new_bytes);
    is.next      = ir_grow_arr(is.next,      old_bytes, new_bytes);
    is.cap_insts = new_cap;
    return 0;
}

// 扩容：IrFunc SoA（ir_func_create 内部调用）
ls_bit64 func_ensure_cap:(IrBuilder*)ib{
    IrFuncSoA *fs = ib.funcs;
    or (fs.n_funcs < fs.cap_funcs) { return 0; };
    ls_bit64 new_cap = fs.cap_funcs * 2;
    ls_bit64 old_bytes = fs.cap_funcs * 8;
    ls_bit64 new_bytes = new_cap * 8;

    fs.name_ptr             = ir_grow_arr(fs.name_ptr,             old_bytes, new_bytes);
    fs.name_len             = ir_grow_arr(fs.name_len,             old_bytes, new_bytes);
    fs.n_params             = ir_grow_arr(fs.n_params,             old_bytes, new_bytes);
    fs.n_locals             = ir_grow_arr(fs.n_locals,             old_bytes, new_bytes);
    fs.next_vreg            = ir_grow_arr(fs.next_vreg,            old_bytes, new_bytes);
    fs.next_label           = ir_grow_arr(fs.next_label,           old_bytes, new_bytes);
    fs.head                 = ir_grow_arr(fs.head,                 old_bytes, new_bytes);
    fs.tail                 = ir_grow_arr(fs.tail,                 old_bytes, new_bytes);
    fs.n_contracts          = ir_grow_arr(fs.n_contracts,          old_bytes, new_bytes);
    fs.func_sig_hash        = ir_grow_arr(fs.func_sig_hash,        old_bytes, new_bytes);
    fs.vreg_sizes_start     = ir_grow_arr(fs.vreg_sizes_start,     old_bytes, new_bytes);
    fs.vreg_is_float_start  = ir_grow_arr(fs.vreg_is_float_start,  old_bytes, new_bytes);
    fs.vreg_is_unsigned_start = ir_grow_arr(fs.vreg_is_unsigned_start, old_bytes, new_bytes);
    fs.contracts_start      = ir_grow_arr(fs.contracts_start,      old_bytes, new_bytes);
    fs.is_ctor              = ir_grow_arr(fs.is_ctor,              old_bytes, new_bytes);
    fs.cap_funcs = new_cap;
    return 0;
}









// 创建 IrBuilder（初始化所有 SoA）
open IrBuilder * ir_builder_new:(ls_bit64)init_cap{
    ls_mem *ibm = ls_alloc(512);
    IrBuilder *ib = ibm;

    // ===== 3 个 SoA =====
    ls_mem *mm = ls_alloc(512);
    ib.modules = mm;
    ls_mem *fm = ls_alloc(512);
    ib.funcs = fm;
    ls_mem *im = ls_alloc(512);
    ib.insts = im;

    // alias vreg 白名单（C 版 VarScope.alias_vregs[SCOPE_ALIAS_CAP]）
    ib.alias_vregs = ls_alloc(8192 * 8);
    ib.alias_n = 0;
    ib.alias_scope_start = ls_alloc(1024 * 8);
    ib.n_alias_scopes = 0;
    ib.cap_alias_scopes = 1024;

    ls_bit64 bytes = init_cap * 8;

    // ===== IrModuleSoA =====
    IrModuleSoA *ms = ib.modules;
    ms.name_ptr     = ls_alloc(bytes);
    ms.name_len     = ls_alloc(bytes);
    ms.funcs_start  = ls_alloc(bytes);
    ms.funcs_count  = ls_alloc(bytes);
    ms.n_modules    = 0;
    ms.cap_modules  = init_cap;

    // ===== IrFuncSoA =====
    IrFuncSoA *fs = ib.funcs;
    fs.name_ptr             = ls_alloc(bytes);
    fs.name_len             = ls_alloc(bytes);
    fs.n_params             = ls_alloc(bytes);
    fs.n_locals             = ls_alloc(bytes);
    fs.next_vreg            = ls_alloc(bytes);
    fs.next_label           = ls_alloc(bytes);
    fs.head                 = ls_alloc(bytes);
    fs.tail                 = ls_alloc(bytes);
    fs.n_contracts          = ls_alloc(bytes);
    fs.func_sig_hash        = ls_alloc(bytes);
    fs.vreg_sizes_start     = ls_alloc(bytes);
    fs.vreg_is_float_start  = ls_alloc(bytes);
    fs.vreg_is_unsigned_start = ls_alloc(bytes);
    fs.contracts_start      = ls_alloc(bytes);
    fs.is_ctor              = ls_alloc(bytes);
    fs.n_funcs              = 0;
    fs.cap_funcs            = init_cap;

    // ===== IrInstSoA =====
    // 注意：n_insts 从 0 起，但 inst 索引从 1 起用，所以 cap 要 +1
    IrInstSoA *is = ib.insts;
    ls_bit64 icap = init_cap + 1;
    ls_bit64 ibytes = icap * 8;
    is.op        = ls_alloc(ibytes);
    is.dst       = ls_alloc(ibytes);
    is.src1      = ls_alloc(ibytes);
    is.src2      = ls_alloc(ibytes);
    is.imm       = ls_alloc(ibytes);
    is.label_ptr = ls_alloc(ibytes);
    is.label_len = ls_alloc(ibytes);
    is.next      = ls_alloc(ibytes);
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
    ib.var_struct_block = 0;
    ib.var_is_pointer = 0;
    ib.var_is_param = 0;
    ib.var_n_dims = 0;
    ib.var_dims_start = 0;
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

    // ★ 2026-12-08：模块级变量（全局）表初始化
    ls_bit64 gcap = init_cap;
    or (gcap < 16) { gcap = 16; };
    ls_bit64 gbytes = gcap * 8;
    ib.gvar_name_ptr = ls_alloc(gbytes);
    ib.gvar_name_len = ls_alloc(gbytes);
    ib.gvar_sym_len  = ls_alloc(gbytes);
    ib.gvar_is_float = ls_alloc(gbytes);
    ib.gvar_is_ptr   = ls_alloc(gbytes);
    ib.gvar_bytes    = ls_alloc(gbytes);
    ib.n_gvars       = 0;
    ib.cap_gvars     = gcap;

    return ib;
}

// ============================================================
// ★ 2026-12-08：模块级变量（全局）支持（从 codegen 去重时迁入 IR 层）
//   IR_GLOBAL 表示「取全局变量地址」，codegen 发 lea sym(%rip)，.bss 留槽位。
// ============================================================

// 生成汇编符号名：__ls_g_<name>，返回长度（同时把名字写进 out_ptr）
open ls_bit64 gvar_sym_name:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out:(ls_bit64)out{
    ls_bit64 pfx = as_lit("__ls_g_");
    ls_memcpy(out, pfx, 7);
    ls_memcpy(out + 7, name_ptr, name_len);
    return 7 + name_len;
}

// 注册一个模块级变量，返回全局表索引；已存在则复用
open ls_bit64 gvar_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_float:(ls_bit64)is_float,is_ptr:(ls_bit64)is_ptr,bytes:(ls_bit64)bytes{
    ls_bit64 *gnp[]  = ib.gvar_name_ptr;
    ls_bit64 *gnl[]  = ib.gvar_name_len;
    ls_bit64 *gsl[]  = ib.gvar_sym_len;
    ls_bit64 *gif[]  = ib.gvar_is_float;
    ls_bit64 *gip[]  = ib.gvar_is_ptr;
    ls_bit64 *gby[]  = ib.gvar_bytes;

    // 已存在就直接复用（前向声明 / 重复扫描）
    ls_bit64 j = 0;
    loop (; j < ib.n_gvars ; ; ;) {
        or (gnl[j] == name_len) {
            or (str_eq(gnp[j], name_len, name_ptr, name_len) == 1) {
                // 已登记：取更大的字节数（前向声明可能先记 8，真实数组声明覆盖）
                or (bytes > gby[j]) { gby[j] = bytes; };
                return j;
            };
        };
        j = j + 1;
    };

    or (ib.n_gvars >= ib.cap_gvars) { return 0 - 1; };
    ls_bit64 gid = ib.n_gvars;
    gnp[gid] = name_ptr;
    gnl[gid] = name_len;
    gsl[gid] = 7 + name_len;      // "__ls_g_" + name
    gif[gid] = is_float;
    gip[gid] = is_ptr;
    gby[gid] = bytes;             // .bss 占字节数（已存在分支不覆盖，避免前向声明误设 8）
    ib.n_gvars = gid + 1;
    return gid;
}

// 查找模块级变量，返回全局表索引；找不到返回 VAR_NOT_FOUND
open ls_bit64 gvar_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64 *gnp[] = ib.gvar_name_ptr;
    ls_bit64 *gnl[] = ib.gvar_name_len;
    ls_bit64 j = 0;
    loop (; j < ib.n_gvars ; ; ;) {
        or (gnl[j] == name_len) {
            or (str_eq(gnp[j], name_len, name_ptr, name_len) == 1) { return j; };
        };
        j = j + 1;
    };
    return VAR_NOT_FOUND;
}

// 发射 IR_GLOBAL（dst = &全局变量符号），label_ptr/len 放汇编符号名 "__ls_g_<name>"
open ls_bit64 ls_ir_emit_global:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,lbl_ptr:(ls_bit64)lbl_ptr,lbl_len:(ls_bit64)lbl_len{
    // IR_GLOBAL = 47（与 C 版 ir.h 对齐）
    ls_bit64 idx = ls_ir_emit(ib, fid, 47);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *lp_arr[] = is.label_ptr;
    ls_bit64 *ll_arr[] = is.label_len;
    dst_arr[idx] = dst;
    lp_arr[idx] = lbl_ptr;
    ll_arr[idx] = lbl_len;
    return idx;
}

// 创建 IrModule（返回 module 索引）
// 创建 IrModule（返回 module 索引）
ls_bit64 ir_module_create:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    IrModuleSoA *ms = ib.modules;
    or (ms.n_modules >= ms.cap_modules) {
        // S5.1.1 只 1 个模块，不扩容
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
//   vreg_sizes 块 65536 字节全 0（8192 slots）
//   vreg_is_float 块 65536 字节全 0
//   contracts 块 2048 字节全 0
ls_bit64 ir_func_create:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,n_params:(ls_bit64)n_params{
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
    ls_bit64 *fnc[]   = fs.contracts_start;
    ls_bit64 *fnct[]  = fs.is_ctor;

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
    fnct[fid] = 0;

    // vreg_sizes 块（8192 * 8 = 65536），全 0（对齐 C 版 IR_VREG_CAP=8192）
    ls_mem *vs = ls_alloc(65536);
    ls_bit64 *vsp[] = vs;
    ls_bit64 i = 0;
    loop (; i < 8192 ; ; ;) {
        vsp[i] = 0;
        i = i + 1;
    };
    fnvs[fid] = vs;

    // vreg_is_float 块（65536），全 0
    ls_mem *vf = ls_alloc(65536);
    ls_bit64 *vfp[] = vf;
    i = 0;
    loop (; i < 8192 ; ; ;) {
        vfp[i] = 0;
        i = i + 1;
    };
    fnvf[fid] = vf;

    // vreg_is_unsigned 块（65536），全 0（S8.10）
    ls_mem *vu = ls_alloc(65536);
    ls_bit64 *vup[] = vu;
    i = 0;
    loop (; i < 8192 ; ; ;) {
        vup[i] = 0;
        i = i + 1;
    };
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    fnuu[fid] = vu;

    // contracts 块（32 * 64 = 2048），全 0
    ls_mem *cn = ls_alloc(2048);
    ls_bit64 *cnp[] = cn;
    i = 0;
    loop (; i < 256 ; ; ;) {       // 2048 / 8 = 256
        cnp[i] = 0;
        i = i + 1;
    };
    fnc[fid] = cn;

    fs.n_funcs = fid + 1;
    return fid;
}

// ============================================================
// S5.1.4: 把 func 加入模块（照 C 版 ls_ir_module_add_func）
// 语义：mfc[mid]++；func 索引隐式连续（funcs_start[mid] 起）
// ============================================================
ls_bit64 ls_ir_module_add_func:(IrBuilder*)ib,mid:(ls_bit64)mid,fid:(ls_bit64)fid{
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mfc[] = ms.funcs_count;
    mfc[mid] = mfc[mid] + 1;
    return 0;
}

// ============================================================
// 初始化
// ============================================================
ls_bit64 ls_ir_inst_new:(IrBuilder*)ib{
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
    op[idx]        = 0;       // 0
    dst[idx]       = IR_SLOT_NONE;   // 无 dst（哨兵，非 -1）
    src1[idx]      = IR_SLOT_NONE;
    src2[idx]      = IR_SLOT_NONE;
    imm[idx]       = 0;
    label_ptr[idx] = 0;
    label_len[idx] = 0;
    next[idx]      = 0;

    return idx;
}

// 内部：把 inst 挂到 fn.head/tail（照 C 版 append_inst）
ls_bit64 ir_append_inst:(IrBuilder*)ib,fid:(ls_bit64)fid,inst_idx:(ls_bit64)inst_idx{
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
    or (fnh[fid] != 0 && fnt[fid] != inst_idx) {
        ls_bit64 old_tail = fnt[fid];
        next[old_tail] = inst_idx;
        fnt[fid] = inst_idx;
    };
    return inst_idx;
}

// 发射一条指令（照 C 版 ls_ir_emit）
ls_bit64 ls_ir_emit:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op{
    ls_bit64 idx = ls_ir_inst_new(ib);
    IrInstSoA *is = ib.insts;
    ls_bit64 *op_arr[] = is.op;
    op_arr[idx] = op;
    return ir_append_inst(ib, fid, idx);
}

// 发射无操作数指令（照 C 版 ls_ir_emit_simple）
ls_bit64 ls_ir_emit_simple:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op{
    return ls_ir_emit(ib, fid, op);
}

// 发射一元指令（照 C 版 ls_ir_emit_unary）
ls_bit64 ls_ir_emit_unary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit(ib, fid, op);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射二元指令（照 C 版 ls_ir_emit_binary）
ls_bit64 ls_ir_emit_binary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1,src2:(ls_bit64)src2{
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
ls_bit64 ls_ir_emit_float_binary:(IrBuilder*)ib,fid:(ls_bit64)fid,op:(ls_bit64)op,dst:(ls_bit64)dst,src1:(ls_bit64)src1,src2:(ls_bit64)src2{
    return ls_ir_emit_binary(ib, fid, op, dst, src1, src2);
}

// 发射浮点复制（照 C 版 ls_ir_emit_float_mov）
ls_bit64 ls_ir_emit_float_mov:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit(ib, fid, 11);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射浮点常量（照 C 版 ls_ir_emit_float_const）
// 文本存 label_ptr/len，codegen 用 strtod 转 double
ls_bit64 ls_ir_emit_float_const:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,text_ptr:(ls_bit64)text_ptr,text_len:(ls_bit64)text_len{
    ls_bit64 idx = ls_ir_emit(ib, fid, 11);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    src1_arr[idx]      = IR_SLOT_NONE;
    label_ptr_arr[idx] = text_ptr;
    label_len_arr[idx] = text_len;
    return idx;
}

// 发射浮点转整数（照 C 版 ls_ir_emit_float_to_int）
ls_bit64 ls_ir_emit_float_to_int:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit(ib, fid, 16);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射立即数加法（照 C 版 ls_ir_emit_add_imm）
ls_bit64 ls_ir_emit_add_imm:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,imm_val:(ls_bit64)imm_val{
    ls_bit64 idx = ls_ir_emit(ib, fid, 5);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = IR_SLOT_NONE;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射 load（照 C 版 ls_ir_emit_load）
ls_bit64 ls_ir_emit_load:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,addr:(ls_bit64)addr{
    ls_bit64 idx = ls_ir_emit(ib, fid, 2);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = addr;
    return idx;
}

// 发射 store（照 C 版 ls_ir_emit_store）
ls_bit64 ls_ir_emit_store:(IrBuilder*)ib,fid:(ls_bit64)fid,addr:(ls_bit64)addr,val:(ls_bit64)val{
    ls_bit64 idx = ls_ir_emit(ib, fid, 3);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = addr;
    src1_arr[idx] = val;
    return idx;
}

// 发射取地址（照 C 版 ls_ir_emit_addr）
ls_bit64 ls_ir_emit_addr:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit(ib, fid, 4);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    return idx;
}

// 发射整块拷贝（照 C 版 ls_ir_emit_copy_n）：*dst <- *src1，共 bytes 字节
//   src2 语义同 C：1=src1 块内直接放值；2=形参槽（可能块首地址/值块，codegen 查表）；
//                  3=src1 是普通 8 字节值槽，拷其内容
ls_bit64 ls_ir_emit_copy_n:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,bytes:(ls_bit64)bytes{
    ls_bit64 idx = ls_ir_emit(ib, fid, 54);
    or (idx == 0) { return 0; };
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *src2_arr[] = is.src2;
    ls_bit64 *imm_arr[] = is.imm;
    // struct 实体形参拷贝：src1 是形参槽（装块首地址）→ src2=2（对齐 C §6.1）
    dst_arr[idx] = dst;
    src1_arr[idx] = src1;
    src2_arr[idx] = 2;
    imm_arr[idx] = bytes;
    return idx;
}

// 发射立即数移动（照 C 版 ls_ir_emit_mov_imm）
ls_bit64 ls_ir_emit_mov_imm:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,imm_val:(ls_bit64)imm_val{
    ls_bit64 idx = ls_ir_emit(ib, fid, 1);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[] = is.dst;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    dst_arr[idx] = dst;
    src1_arr[idx] = IR_SLOT_NONE;
    imm_arr[idx] = imm_val;
    return idx;
}

// 发射寄存器移动（照 C 版 ls_ir_emit_mov）
// TRUNC：按宽度截断/扩展。imm=宽度字节, src2=有符号(1)还是零扩展(0)
ls_bit64 ls_ir_emit_trunc:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1,width:(ls_bit64)width,is_signed:(ls_bit64)is_signed{
    ls_bit64 idx = ls_ir_emit(ib, fid, 49);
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

ls_bit64 ls_ir_emit_mov:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,src1:(ls_bit64)src1{
    ls_bit64 idx = ls_ir_emit(ib, fid, 1);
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
ls_bit64 ls_ir_emit_label:(IrBuilder*)ib,fid:(ls_bit64)fid,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit(ib, fid, 35);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射跳转（照 C 版 ls_ir_emit_jump）
ls_bit64 ls_ir_emit_jump:(IrBuilder*)ib,fid:(ls_bit64)fid,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit(ib, fid, 36);
    IrInstSoA *is = ib.insts;
    ls_bit64 *imm_arr[] = is.imm;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(cond)（照 C 版 ls_ir_emit_jump_if）
ls_bit64 ls_ir_emit_jump_if:(IrBuilder*)ib,fid:(ls_bit64)fid,cond:(ls_bit64)cond,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit(ib, fid, 37);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射条件跳转 if(!cond)（照 C 版 ls_ir_emit_jump_if_not）
ls_bit64 ls_ir_emit_jump_if_not:(IrBuilder*)ib,fid:(ls_bit64)fid,cond:(ls_bit64)cond,label:(ls_bit64)label{
    ls_bit64 idx = ls_ir_emit(ib, fid, 38);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = cond;
    imm_arr[idx] = label;
    return idx;
}

// 发射参数（照 C 版 ls_ir_emit_param）
ls_bit64 ls_ir_emit_param:(IrBuilder*)ib,fid:(ls_bit64)fid,idx_param:(ls_bit64)idx_param,src:(ls_bit64)src{
    ls_bit64 idx = ls_ir_emit(ib, fid, 39);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    ls_bit64 *imm_arr[] = is.imm;
    src1_arr[idx] = src;
    imm_arr[idx] = idx_param;
    return idx;
}

// 发射调用（照 C 版 ls_ir_emit_call）
ls_bit64 ls_ir_emit_call:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 idx = ls_ir_emit(ib, fid, 40);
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

// v3.0：发射调用点契约守卫（照 C 版 ls_ir_emit_contract_check）
//   cond_v = 谓词求值结果 vreg（0 = 违反）
//   arg_v  = 传参 vreg
//   fname  = 被调函数名
//   cond_hash = 谓词文本 hash（诊断用）
ls_bit64 ls_ir_emit_contract_check:(IrBuilder*)ib,fid:(ls_bit64)fid,cond_v:(ls_bit64)cond_v,arg_v:(ls_bit64)arg_v,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,cond_hash:(ls_bit64)cond_hash{
    ls_bit64 idx = ls_ir_emit(ib, fid, 50);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[]      = is.src1;
    ls_bit64 *src2_arr[]      = is.src2;
    ls_bit64 *imm_arr[]       = is.imm;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    src1_arr[idx]      = cond_v;
    src2_arr[idx]      = arg_v;
    imm_arr[idx]       = cond_hash;
    label_ptr_arr[idx] = fname_ptr;
    label_len_arr[idx] = fname_len;
    return idx;
}

// v3.0：发射协议打印（--protocol-print）
//   src      = 传参值 vreg
//   fname    = 被调函数名
//   arg_idx  = 传参序号（第几个，从 0 起）
ls_bit64 ls_ir_emit_protocol_print:(IrBuilder*)ib,fid:(ls_bit64)fid,src:(ls_bit64)src,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len,arg_idx:(ls_bit64)arg_idx{
    ls_bit64 idx = ls_ir_emit(ib, fid, 51);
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

// 发射返回（照 C 版 ls_ir_emit_ret）
// src = -1 表示 void
ls_bit64 ls_ir_emit_ret:(IrBuilder*)ib,fid:(ls_bit64)fid,src:(ls_bit64)src{
    ls_bit64 idx = ls_ir_emit(ib, fid, 41);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[idx] = src;
    return idx;
}

// 发射字符串常量（照 C 版 ls_ir_emit_str）
// 文本存 label_ptr/len，转义由调用方处理
ls_bit64 ls_ir_emit_str:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,str_ptr:(ls_bit64)str_ptr,str_len:(ls_bit64)str_len{
    ls_bit64 idx = ls_ir_emit(ib, fid, 42);
    IrInstSoA *is = ib.insts;
    ls_bit64 *dst_arr[]       = is.dst;
    ls_bit64 *label_ptr_arr[] = is.label_ptr;
    ls_bit64 *label_len_arr[] = is.label_len;
    dst_arr[idx]       = dst;
    label_ptr_arr[idx] = str_ptr;
    label_len_arr[idx] = str_len;
    return idx;
}

// 分配 vreg（照 C 版 ls_ir_new_vreg）
ls_bit64 ls_ir_new_vreg:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[]  = fs.next_vreg;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;

    ls_bit64 v = fnv[fid];
    fnv[fid] = v + 1;

    or (v < 8192) {
        ls_bit64 *vs[] = fnvs[fid];
        vs[v] = 8;
    };
    return v;
}

// 分配 label（照 C 版 ls_ir_new_label）
ls_bit64 ls_ir_new_label:(IrBuilder*)ib,fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnlb[] = fs.next_label;
    ls_bit64 v = fnlb[fid];
    fnlb[fid] = v + 1;
    return v;
}

// 设置 vreg 大小（照 C 版 ls_ir_set_vreg_size）
ls_bit64 ls_ir_set_vreg_size:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg,size:(ls_bit64)size{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    ls_bit64 *vs[] = fnvs[fid];
    vs[vreg] = size;
    return 0;
}

// ============================================================
// S5.2: build_expr 系列
// ============================================================

ls_bit64_symbol build_expr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_binary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_unary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_call:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;


// 整数常量：MOV v, imm
ls_bit64_symbol build_int_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_bit64 imm = get_ast_int(p, ast_id);
    ls_ir_emit_mov_imm(ib, ib.current_func, v, imm);
    return v;
}

// 全局 const 表：登记一个 open const（名字复制进池）
ls_bit64 gc_add:(Parser*)p,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,val:(ls_bit64)val{
    or (g_gc_n >= 512) { return 0; };
    or (name_len > 256) { return 0; };
    or (g_gc_pool == 0) { g_gc_pool = ls_alloc(65536); };
    // 去重：同名已存在则覆盖值
    ls_bit64 i = 0;
    loop (; i < g_gc_n ; ; ;) {
        or (g_gc_len[i] == name_len && str_eq(g_gc_pool + g_gc_off[i], name_len, name_ptr, name_len) == 1) {
            g_gc_val[i] = val;
            return 1;
        };
        i = i + 1;
    };
    ls_bit64 off = g_gc_pool_used;
    ls_memcpy(g_gc_pool + off, name_ptr, name_len);
    g_gc_off[g_gc_n] = off;
    g_gc_len[g_gc_n] = name_len;
    g_gc_val[g_gc_n] = val;
    g_gc_pool_used = off + name_len;
    g_gc_n = g_gc_n + 1;
    return 1;
}

// 全局 const 表：查找，返回 1 并写 out_val；找不到返回 0
ls_bit64 gc_lookup:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out_val:(ls_bit64*)out_val{
    ls_bit64 i = 0;
    loop (; i < g_gc_n ; ; ;) {
        or (g_gc_len[i] == name_len && str_eq(g_gc_pool + g_gc_off[i], name_len, name_ptr, name_len) == 1) {
            out_val[0] = g_gc_val[i];
            return 1;
        };
        i = i + 1;
    };
    return 0;
}

// 标识符
ls_bit64_symbol build_ident:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64_size name_len = get_ast_name_len(p, ast_id);

    // 内置常量
    ls_bit64 _lt = as_lit("LS_TRUE");
    or (str_eq(name_ptr, name_len, _lt, 7) == 1) {
        ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, v, 1);
        return v;
    };
    ls_bit64 _lt2 = as_lit("LS_FALSE");
    or (str_eq(name_ptr, name_len, _lt2, 8) == 1) {
        ls_bit64 vd6372 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, vd6372, 0);
        return vd6372;
    };
    ls_bit64 _lt3 = as_lit("LS_UNKNOWN");
    or (str_eq(name_ptr, name_len, _lt3, 10) == 1) {
        ls_bit64 vd6378 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, vd6378, 0 - 1);
        return vd6378;
    };

    // 先查局部变量（var_map）
    // ⚠️ 必须 ls_bit64_symbol：找不到返回 -1，无符号下 v >= 0 恒真
    ls_bit64 vd6385 = var_lookup(ib, name_ptr, name_len);
    or (vd6385 != VAR_NOT_FOUND) { return vd6385; };

    // 再查 SymTab（模块级 const / enum 值）
    SymTab *st = ib.st;
    or (st != 0) {
        ls_bit64_symbol j = symtab_lookup_global(st, name_ptr, name_len);
        or (j < st.n_syms) {
            ls_bit64 *sk[]  = st.sym_kind;
            ls_bit64 *scv[] = st.sym_const_val;
            ls_bit64 *shc[] = st.sym_has_const;
            or (sk[j] == 5 && shc[j] == 1) {
                ls_bit64 dv = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, dv, scv[j]);
                return dv;
            };
        };
    };

    // 兜底：查全局 const 表（跨模块 open const）
    ls_mem *gco = ls_alloc(8);
    ls_bit64 *gv[] = gco;
    or (gc_lookup(name_ptr, name_len, gv) == 1) {
        ls_bit64 dv2 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, dv2, gv[0]);
        return dv2;
    };

    // ★ 2026-12-08：再查模块级变量（全局）→ IR_GLOBAL 取地址 + 按需 LOAD
    //   浮点全局变量必须走浮点路径，否则 protocol 那批用例全跪。
    ls_bit64 gid = gvar_lookup(ib, name_ptr, name_len);
    or (gid != VAR_NOT_FOUND) {
        ls_bit64 *gsl[] = ib.gvar_sym_len;
        ls_bit64 *gif[] = ib.gvar_is_float;
        ls_bit64_size sym_len = gsl[gid];
        ls_bit64 symb = ls_alloc(sym_len + 1);
        ls_bit64 sl2 = gvar_sym_name(name_ptr, name_len, symb);
        ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_global(ib, ib.current_func, addr_v, symb, sl2);
        ls_bit64 val_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_load(ib, ib.current_func, val_v, addr_v);
        or (gif[gid] == 1) { vreg_set_float(ib, ib.current_func, val_v); };
        return val_v;
    };

    // ★ 符号解析失败（局部/全局/常量都查不到）→ LOOKUP 专用码
    ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
    return 0 - 1;
}

// 浮点常量：MOV_F v, "text"
ls_bit64_symbol build_float_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 slen = get_ast_name_len(p, ast_id);
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_float_const(ib, ib.current_func, v, sptr, slen);
    vreg_set_float(ib, ib.current_func, v);
    return v;
}

// 字符串常量：STR v, "text"
ls_bit64_symbol build_string_lit:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 sptr = get_ast_name_ptr(p, ast_id);
    ls_bit64 slen = get_ast_name_len(p, ast_id);
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_str(ib, ib.current_func, v, sptr, slen);
    return v;
}

// 二元表达式
// ★ 对齐 C snapshot_value_scope：变量本身的 vreg 先 MOV 到临时 vreg 再返回
//   C 版用 VarScope 链上的 alias 白名单；连山版 IrBuilder 没有 scope 链，
//   改为查「局部/全局变量绑定表」——变量 vreg 恒在表里，且 vreg 编号只增不复用，
//   所以「查得到 = 是变量本身」是安全的超集近似（临时 vreg 不会进表）。
// ★ 2026-12-03：C 版用 VarScope.alias_vregs 精确白名单，出 scope 即移除。
//   连山版 scope 链（n_scopes/scope_var_start）与 C 的 VarScope 链结构不等价，
//   照搬截断会误删外层变量的 alias（实测 011_nested_for 全程 alias_n 被压到 0）。
//   因而改为「扫全部 var_vreg」：vreg 编号只增不复用，临时 vreg 永不进表，
//   所以「查得到 = 是变量本身」是安全超集（比误删外层变量更接近 C 行为）。
ls_bit64 var_is_alias:(IrBuilder*)ib,v:(ls_bit64)v{
    or (v < 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < ib.n_vars ; ; ;) {
        ls_bit64 *vv[] = ib.var_vreg;
        or (vv[i] == v) {
            // ★ 2026-12-03（对齐 C）：C 里「局部指针变量声明」走独立分支 return，
            //   不进 scope_alias_vreg（取比较/二元值前不快照）；但「指针形参」在
            //   param 循环里 scope_alias_vreg 登记，要快照。故：指针 且 非形参 → 不算 alias。
            ls_bit64 *vip[] = ib.var_is_pointer;
            or (vip[i] == 2) { return 0; };   // 本模块结构体指针：不进 alias（对齐 C）
            ls_bit64 *vda3[] = ib.var_is_dynarr;
            or (vda3[i] == 1) { return 0; };  // 动态数组：地址不进 alias
            return 1;
        };
        i = i + 1;
    };
    return 0;
}

// 全局结构体名表：收集
ls_bit64 st_add:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (g_st_n >= 512) { return 0; };
    or (name_len > 256) { return 0; };
    or (g_st_pool == 0) { g_st_pool = ls_alloc(65536); };
    ls_bit64 i = 0;
    loop (; i < g_st_n ; ; ;) {
        or (g_st_len[i] == name_len && str_eq(g_st_pool + g_st_off[i], name_len, name_ptr, name_len) == 1) {
            return 1;
        };
        i = i + 1;
    };
    ls_bit64 off = g_st_pool_used;
    ls_memcpy(g_st_pool + off, name_ptr, name_len);
    g_st_off[g_st_n] = off;
    g_st_len[g_st_n] = name_len;
    g_st_pool_used = off + name_len;
    g_st_n = g_st_n + 1;
    return 1;
}
ls_bit64 st_has:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    or (g_st_pool == 0) { return 0; };
    ls_bit64 i = 0;
    loop (; i < g_st_n ; ; ;) {
        or (g_st_len[i] == name_len && str_eq(g_st_pool + g_st_off[i], name_len, name_ptr, name_len) == 1) {
            return 1;
        };
        i = i + 1;
    };
    return 0;
}

ls_bit64 snapshot_value:(IrBuilder*)ib,v:(ls_bit64)v{
    // ⚠️ 连山版：t 必须在最前面声明（or 分支里声明，后面分支看不到）
    ls_bit64 t = 0;
    or (var_is_alias(ib, v) == 0) { t = v; };
    or (var_is_alias(ib, v) == 1) {
        t = ls_ir_new_vreg(ib, ib.current_func);
        or (t >= 0) {
            ls_ir_emit_mov(ib, ib.current_func, t, v);
            or (vreg_get_float(ib, ib.current_func, v) == 1) {
                vreg_set_float(ib, ib.current_func, t);
            };
        };
    };
    return t;
}

// ============================================================
// 逻辑与/或 短路求值（从 C 版 ir_builder.c build_logical 移植）
//   is_and=1: a && b  a假短路→0
//   is_and=0: a || b  a真短路→1
// ============================================================
ls_bit64_symbol build_logical:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,is_and:(ls_bit64)is_and{
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1(p, ast_id);
    ls_bit64 rhs_id = get_ast_child2(p, ast_id);

    ls_bit64_symbol lhs = build_expr(ib, lhs_id);
    or (lhs < 0) { return 0 - 1; };

    ls_bit64 label_short = ls_ir_new_label(ib, ib.current_func);
    ls_bit64 label_end = ls_ir_new_label(ib, ib.current_func);
    ls_bit64 result = ls_ir_new_vreg(ib, ib.current_func);

    or (is_and == 1) {
        ls_ir_emit_jump_if_not(ib, ib.current_func, lhs, label_short);
    };
    or (is_and != 1) {
        ls_ir_emit_jump_if(ib, ib.current_func, lhs, label_short);
    };

    ls_bit64_symbol rhs = build_expr(ib, rhs_id);
    or (rhs < 0) { return 0 - 1; };

    or (is_and == 1) {
        ls_ir_emit_jump_if_not(ib, ib.current_func, rhs, label_short);
        ls_ir_emit_mov_imm(ib, ib.current_func, result, 1);
    };
    or (is_and != 1) {
        ls_ir_emit_jump_if(ib, ib.current_func, rhs, label_short);
        ls_ir_emit_mov_imm(ib, ib.current_func, result, 0);
    };

    ls_ir_emit_jump(ib, ib.current_func, label_end);

    ls_ir_emit_label(ib, ib.current_func, label_short);
    or (is_and == 1) {
        ls_ir_emit_mov_imm(ib, ib.current_func, result, 0);
    };
    or (is_and != 1) {
        ls_ir_emit_mov_imm(ib, ib.current_func, result, 1);
    };

    ls_ir_emit_label(ib, ib.current_func, label_end);
    return result;
}


ls_bit64_symbol build_binary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1(p, ast_id);
    ls_bit64 rhs_id = get_ast_child2(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);
    // 逻辑与/或：短路求值（对齐 C build_logical）
    or (op == 13) { return build_logical(ib, ast_id, 1); };
    or (op == 14) { return build_logical(ib, ast_id, 0); };

    ls_bit64_symbol lhs = build_expr(ib, lhs_id);
    or (lhs < 0) { return 0 - 1; };
    ls_bit64_symbol rhs = build_expr(ib, rhs_id);
    or (rhs < 0) { return 0 - 1; };

    // ★ 2026-12-03（对齐 C snapshot_value_scope）：lhs/rhs 若是「变量本身」的
    //   vreg，必须先 MOV 快照成值。否则 `x < 5` 会被后续语句改 x 污染；
    //   且 C 版 IR 就在此处多一条 MOV（ir_ls-diff 少 1 个 vreg 的直接原因）。
    // lhs 不参与「目标」写回，rhs 才参与。
    // 目标变量是在 build_assign 里按 var_lookup 取（C 的 lookitup_assign）。
    lhs = snapshot_value(ib, lhs);
    rhs = snapshot_value(ib, rhs);

    // ★ 判断是否浮点
    ls_bit64 lhs_f = vreg_get_float(ib, ib.current_func, lhs);
    ls_bit64 rhs_f = vreg_get_float(ib, ib.current_func, rhs);
    ls_bit64 is_float = 0;
    or (lhs_f == 1 || rhs_f == 1) { is_float = 1; };
    ls_bit64 is_cmp = 0;

    ls_bit64 irop = 0;
    or (is_float == 1) {
        or (op == 1) { irop = 12; };
        or (op == 2) { irop = 13; };
        or (op == 3) { irop = 14; };
        or (op == 4) { irop = 15; };
        or (op == 16)  { irop = 17; is_cmp = 1; };
        or (op == 17)  { irop = 18; is_cmp = 1; };
        or (op == 18)  { irop = 19; is_cmp = 1; };
        or (op == 19)  { irop = 20; is_cmp = 1; };
        or (op == 20)  { irop = 21; is_cmp = 1; };
        or (op == 21)  { irop = 22; is_cmp = 1; };
    };
    or (is_float == 0) {
        or (op == 1) { irop = 5; };
        or (op == 2) { irop = 6; };
        or (op == 3) { irop = 7; };
        or (op == 4) { irop = 8; };
        or (op == 5) { irop = 9; };
        or (op == 7) { irop = 23; };
        or (op == 8)  { irop = 24; };
        or (op == 9) { irop = 25; };
        or (op == 11) { irop = 27; };
        or (op == 12) { irop = 28; };
        or (op == 16)  { irop = 29; };
        or (op == 17)  { irop = 30; };
        or (op == 18)  { irop = 31; };
        or (op == 19)  { irop = 32; };
        or (op == 20)  { irop = 33; };
        or (op == 21)  { irop = 34; };
    };
    or (irop == 0) {
        ib.status = ib.status | IB_ERR_BUILD_BINARY;
        return 0 - 1;
    };

    // ★ 浮点运算里若有整数操作数，先 I2F 提升（照 C 版）
    //   否则 codegen 把整数位模式直接塞进 xmm，算出垃圾值
    or (is_float == 1) {
        or (lhs_f == 0) {
            ls_bit64 t = ls_ir_new_vreg(ib, ib.current_func);
            vreg_set_float(ib, ib.current_func, t);
            ls_ir_emit_unary(ib, ib.current_func, 48, t, lhs);
            lhs = t;
        };
        or (rhs_f == 0) {
            ls_bit64 t2 = ls_ir_new_vreg(ib, ib.current_func);
            vreg_set_float(ib, ib.current_func, t2);
            ls_ir_emit_unary(ib, ib.current_func, 48, t2, rhs);
            rhs = t2;
        };
    };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    or (is_float == 1 && is_cmp == 0) {
        vreg_set_float(ib, ib.current_func, dst);   // 浮点结果
    };
    // S8.10：整数结果无符号标记 = 左操作数无符号则无符号
    //   / % < > <= >= 都按左操作数的符号性决定（比较结果本身是 0/1，不影响）
    or (is_float == 0) {
        ls_bit64 lu = vreg_get_unsigned(ib, ib.current_func, lhs);
        or (lu == 1) {
            vreg_set_unsigned(ib, ib.current_func, dst, 1);
        };
    };
    ls_ir_emit_binary(ib, ib.current_func, irop, dst, lhs, rhs);
    return dst;
}


// 一元表达式
ls_bit64_symbol build_unary:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);

    ls_bit64_symbol src = build_expr(ib, operand_id);
    or (src < 0) { return 0 - 1; };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    or (op == 6) {
        ls_ir_emit_unary(ib, ib.current_func, 10, dst, src);
        vreg_set_unsigned(ib, ib.current_func, dst, 0);   // -x 结果按有符号处理
        return dst;
    };
    or (op == 10) {
        ls_ir_emit_unary(ib, ib.current_func, 26, dst, src);
        return dst;
    };
    or (op == 15) {
        ls_bit64 zero = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, zero, 0);
        ls_ir_emit_binary(ib, ib.current_func, 29, dst, src, zero);
        return dst;
    };
    ib.status = ib.status | IB_ERR_BUILD_UNARY;
    return 0 - 1;
}

// 取地址：ADDR v, v_src
ls_bit64_symbol build_addr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    // &*p ⇔ &p（对齐 C 版：对解引用操作数取其变量槽地址）
    or (operand_id != 0 && get_ast_kind(p, operand_id) == 21) {
        ls_bit64 inner = get_ast_child1(p, operand_id);
        or (inner != 0 && get_ast_kind(p, inner) == 26) {
            ls_bit64 iname_ptr = get_ast_name_ptr(p, inner);
            ls_bit64_size iname_len = get_ast_name_len(p, inner);
            ls_bit64 islot = var_lookup(ib, iname_ptr, iname_len);
            or (islot == VAR_NOT_FOUND) {
                ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
                return 0 - 1;
            };
            ls_bit64 iaddr = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_addr(ib, ib.current_func, iaddr, islot);
            return iaddr;
        };
        return build_expr(ib, inner);
    };
    // S5.2 简化：只支持 &x（x 是 IDENT）
    or (get_ast_kind(p, operand_id) != 26) {
        ib.status = ib.status | IB_ERR_BUILD_ADDR;
        return 0 - 1;
    };
    ls_bit64 name_ptr = get_ast_name_ptr(p, operand_id);
    ls_bit64_size name_len = get_ast_name_len(p, operand_id);
    ls_bit64 src = var_lookup(ib, name_ptr, name_len);
    or (src == VAR_NOT_FOUND) {
        ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
        return 0 - 1;
    };
    // 结构体实体变量：其 vreg 本身就是块首地址，&e 用 MOV 复制该地址（对齐 C 版）
    ls_bit64 sidx = var_lookup_idx(ib, name_ptr, name_len);
    or (sidx != VAR_NOT_FOUND) {
        ls_bit64 *bss[] = ib.var_struct_sym;
        or (bss[sidx] != 0) {
            ls_bit64 sdst = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_mov(ib, ib.current_func, sdst, src);
            return sdst;
        };
    };
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_addr(ib, ib.current_func, dst, src);
    return dst;
}

// 解引用：LOAD v, v_src
ls_bit64_symbol build_deref:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 operand_id = get_ast_child1(p, ast_id);
    ls_bit64_symbol src = build_expr(ib, operand_id);
    or (src < 0) { return 0 - 1; };
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, src);
    return dst;
}

// 前置声明（build_expr 里会调）
ls_bit64_symbol build_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_subscript:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only;
ls_bit64_symbol build_subscript_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only;


ls_bit64_symbol build_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 base_id = get_ast_child1(p, ast_id);
    // 1. base 不是 IDENT
    or (base_id == 0 || get_ast_kind(p, base_id) != 26) {
        ib.status = ib.status | IB_ERR_BUILD_MEMBER;
        return 0 - 1;
    };
    ls_bit64 base_name_ptr = get_ast_name_ptr(p, base_id);
    ls_bit64_size base_name_len = get_ast_name_len(p, base_id);

    // 2. var_lookup_idx 失败
    ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
    or (vidx == VAR_NOT_FOUND) {
        ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
        return 0 - 1;
    };

    // 3. struct_sym_raw == 0
    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 struct_sym_raw = vss[vidx];
    or (struct_sym_raw == 0) {
        ib.status = ib.status | IB_ERR_BUILD_MEMBER;
        return 0 - 1;
    };
    ls_bit64 struct_sym = struct_sym_raw - 1;




    // 4. 查字段偏移
    SymTab *st = ib.st;
    ls_bit64 fname_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64_size fname_len = get_ast_name_len(p, ast_id);
    ls_bit64 offset = 0;
    ls_bit64 found = 0;

    // ★ 2026-12-09 跨模块：优先用预计算字段布局表（s_ast 可能来自别的 Parser，不可用 get_ast_kind）
    ls_bit64 *tnf[] = st.sym_n_fields;
    ls_bit64 n_fields_pre = tnf[struct_sym];
    or (n_fields_pre > 0) {
        ls_bit64 *sfb[] = st.sym_field_base;
        ls_bit64 base = sfb[struct_sym];
        ls_bit64 *fptr[] = st.field_name_ptr;
        ls_bit64 *flen[] = st.field_name_len;
        ls_bit64 *foff[] = st.field_offset;
        ls_bit64 fi = 0;
        loop (; fi < n_fields_pre ; ; ;) {
            ls_bit64 k = base + fi;
            or (flen[k] == fname_len) {
                or ((str_eq:(fptr[k]),len:fname_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                    offset = foff[k];
                    found = 1;
                };
            };
            fi = fi + 1;
        };
    } or (1) {
        // 回退旧路径：同 Parser 的 struct AST 遍历（无预计算布局时容错）
        ls_bit64 *sn[] = st.sym_node;
        ls_bit64 s_ast = sn[struct_sym];
        or (s_ast != 0 && get_ast_kind(p, s_ast) == 16) {
            ls_bit64 n_fields_lg = ast_child_count(p, s_ast);
            ls_bit64 filg = 0;
            loop (; filg < n_fields_lg ; ; ;) {
                ls_bit64 fld = ast_child(p, s_ast, filg);
                or (get_ast_kind(p, fld) == 4) {
                    ls_bit64 fl_ptr = get_ast_name_ptr(p, fld);
                    ls_bit64_size fl_len = get_ast_name_len(p, fld);
                    or (fl_len == fname_len && str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) {
                        found = 1;
                    };
                    or (found == 0) { offset = offset + 8; };
                };
                filg = filg + 1;
                or (found == 1) { filg = n_fields_lg; };
            };
        };
    };

    // 5. found == 0
    or (found == 0) {
        ib.status = ib.status | IB_ERR_BUILD_MEMBER;
        return 0 - 1;
    };

    // addr = base + offset
    ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_add_imm(ib, ib.current_func, addr_v, base_vreg, offset);

    // dst = LOAD(addr)
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, addr_v);
    return dst;
}


// ★ 2026-12-03（数组守护 A-10，对齐 C ir_builder.c:1454 emit_bounds_check）：
//   定长数组 T arr[N] 的每次下标访问，在取地址前插入：
//       if (i >= dim) { ls_print_int_fd(2, i); ls_print_str_fd(2, "\n"); abort(); }
//   静态能判的（字面量/常量）已由 sema 拦下，这里兜变量下标。dim <= 0 跳过。
ls_bit64 emit_bounds_check:(IrBuilder*)ib,idx_v:(ls_bit64)idx_v,dim:(ls_bit64)dim{
    or (idx_v < 0) { return 0; };
    or (dim <= 0) { return 0; };
    ls_bit64 fid = ib.current_func;

    ls_bit64 dim_v = ls_ir_new_vreg(ib, fid);
    ls_ir_emit_mov_imm(ib, fid, dim_v, dim);
    ls_bit64 cond = ls_ir_new_vreg(ib, fid);
    ls_ir_emit_binary(ib, fid, 31, cond, idx_v, dim_v);

    ls_bit64 lab_ok  = ls_ir_new_label(ib, fid);
    ls_bit64 lab_bad = ls_ir_new_label(ib, fid);
    ls_ir_emit_jump_if(ib, fid, cond, lab_ok);
    ls_ir_emit_label(ib, fid, lab_bad);

    // 越界：打 stderr + 下标值 + 换行，再 abort
    ls_bit64 fd_v = ls_ir_new_vreg(ib, fid);
    ls_ir_emit_mov_imm(ib, fid, fd_v, 2);
    ls_ir_emit_param(ib, fid, 0, fd_v);
    ls_ir_emit_param(ib, fid, 1, idx_v);
    ls_bit64 _sls6304 = as_lit("ls_print_int_fd");
    ls_ir_emit_call(ib,fid,0 - 1, _sls6304,15);

    ls_bit64 nl_v = ls_ir_new_vreg(ib, fid);
    ls_bit64 _sls6307 = as_lit("\n");
    ls_ir_emit_str(ib,fid,nl_v, _sls6307,1);
    ls_ir_emit_param(ib, fid, 0, fd_v);
    ls_ir_emit_param(ib, fid, 1, nl_v);
    ls_bit64 one_v = ls_ir_new_vreg(ib, fid);
    ls_ir_emit_mov_imm(ib, fid, one_v, 1);
    ls_ir_emit_param(ib, fid, 2, one_v);
    ls_bit64 _sls6313 = as_lit("ls_print_str_fd");
    ls_ir_emit_call(ib,fid,0 - 1, _sls6313,15);

    ls_bit64 _sls6315 = as_lit("abort");
    ls_ir_emit_call(ib,fid,0 - 1, _sls6315,5);
    ls_ir_emit_label(ib, fid, lab_ok);
    return 0;
}

// 数组下标：arr[i]（arr 是数组，base 是 AST_IDENT）
// 生成：addr = base + i*8; dst = LOAD(addr)
// 结构体字段数组下标：p.field[i][j]...
// 照 C 版 ir_builder.c 情况 A 翻译
ls_bit64_symbol build_subscript_member:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only{
    Parser *p = ib.p;

    // 收集下标（最外层在前）
    ls_mem *sp = ls_alloc(64);
    ls_bit64 stack[] = sp;
    ls_bit64 cnt = 0;
    ls_bit64 probe = ast_id;
    loop (; ; ; ;) {
        cnt = cnt + 1;
        or (cnt > 8) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
        stack[8 - cnt] = get_ast_child2(p, probe);
        ls_bit64 c1 = get_ast_child1(p, probe);
        or (get_ast_kind(p, c1) == 22) { probe = c1; };
        or (get_ast_kind(p, c1) != 22) { loopStop; };
    };
    ls_bit64 t = 0;
    loop (; t < cnt ; ; ;) {
        stack[t] = stack[8 - cnt + t];
        t = t + 1;
    };

    // 最内层必须是 MEMBER_ACCESS，且 base 是 IDENT
    ls_bit64 ma = get_ast_child1(p, probe);
    or (get_ast_kind(p, ma) != 19) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
    ls_bit64 ma_base = get_ast_child1(p, ma);
    or (ma_base == 0 || get_ast_kind(p, ma_base) != 26) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };

    // 找到结构体变量
    ls_bit64 base_ptr = get_ast_name_ptr(p, ma_base);
    ls_bit64_size base_len = get_ast_name_len(p, ma_base);
    ls_bit64 vidx = var_lookup_idx(ib, base_ptr, base_len);
    or (vidx == VAR_NOT_FOUND) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vss[] = ib.var_struct_sym;
    ls_bit64 mb_vreg = vvr[vidx];
    ls_bit64 struct_sym_raw = vss[vidx];
    or (struct_sym_raw == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
    ls_bit64 struct_sym = struct_sym_raw - 1;

    // 字段偏移 + 维度信息：遍历 struct AST（SymTab 里没有字段表，与 build_member 一致）
    SymTab *st = ib.st;
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    or (s_ast == 0 || get_ast_kind(p, s_ast) != 16) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };

    ls_bit64 field_ptr = get_ast_name_ptr(p, ma);
    ls_bit64_size field_len = get_ast_name_len(p, ma);

    // 维度块（8 个 ls_bit64），从 AST 的 array_dims 拷出来
    ls_mem *dp = ls_alloc(64);
    ls_bit64 dims[] = dp;
    ls_bit64 fi = 0;
    loop (; fi < 8 ; ; ;) {
        dims[fi] = 0;
        fi = fi + 1;
    };

    ls_bit64 offset = 0;
    ls_bit64 found = 0;
    ls_bit64 n_dims = 0;
    ls_bit64 n_fields = ast_child_count(p, s_ast);
    fi = 0;
    loop (; fi < n_fields ; ; ;) {
        ls_bit64 fld = ast_child(p, s_ast, fi);
        or (get_ast_kind(p, fld) == 4) {
            ls_bit64 fl_ptr = get_ast_name_ptr(p, fld);
            ls_bit64_size fl_len = get_ast_name_len(p, fld);
            or (str_eq(fl_ptr, fl_len, field_ptr, field_len) == 1) {
                found = 1;
                // 数组维度存在字段的 type 节点（child1）上，不是字段本身
                ls_bit64 ftype = get_ast_child1(p, fld);
                ls_bit64 ndim_src = fld;
                or (ftype != 0) { ndim_src = ftype; };
                n_dims = ast_get_n_dims(p, ndim_src);
                ls_bit64 d = 0;
                loop (; d < n_dims ; ; ;) {
                    dims[d] = ast_get_array_dim(p, ndim_src, d);
                    d = d + 1;
                };
            };
            or (found == 0) { offset = offset + 8; };
        };
        fi = fi + 1;
    };
    or (found == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };
    or (n_dims == 0) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
    or (cnt != n_dims) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };

    // ⚠️ 必须 ls_bit64_symbol：-1 是「未初始化」哨兵，无符号下 < 0 恒假
    ls_bit64_symbol total_off = 0 - 1;
    ls_bit64 k = 0;
    loop (; k < cnt ; ; ;) {
        ls_bit64_symbol idx_v = build_expr(ib, stack[k]);
        or (idx_v < 0) { return 0 - 1; };

        ls_bit64 stride = 8;
        ls_bit64 m = k + 1;
        loop (; m < cnt ; ; ;) {
            stride = stride * dims[m];
            m = m + 1;
        };
        ls_bit64 sv = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, sv, stride);
        ls_bit64 part = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 7, part, idx_v, sv);
        or (total_off < 0) {
            total_off = part;
        } or (1) {
            ls_bit64 nt = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, 5, nt, total_off, part);
            total_off = nt;
        };
        k = k + 1;
    };
    or (total_off < 0) {
        total_off = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, total_off, 0);
    };

    ls_bit64 base_addr = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_add_imm(ib, ib.current_func, base_addr, mb_vreg, offset);
    ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, 5, addr_v, base_addr, total_off);
    or (addr_only == 1) { return addr_v; };
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, addr_v);
    return dst;
}

ls_bit64_symbol build_subscript:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,addr_only:(ls_bit64)addr_only{
    Parser *p = ib.p;
    ls_bit64 arr_id = get_ast_child1(p, ast_id);
    ls_bit64 idx_id = get_ast_child2(p, ast_id);
    or (arr_id == 0) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };
    // 允许：IDENT（数组名）或 MEMBER_ACCESS（结构体字段数组）或嵌套 SUBSCRIPT（多维）
    ls_bit64 arr_kind = get_ast_kind(p, arr_id);
    or (arr_kind != 26) {
        or (arr_kind == 19) { return build_subscript_member(ib, ast_id, 0); };
        // 多维数组：剥到最内层 ident 作数组名
        or (arr_kind == 22) {
            ls_bit64 probe2 = arr_id;
            loop (; ; ; ;) {
                ls_bit64 pc1 = get_ast_child1(p, probe2);
                or (get_ast_kind(p, pc1) == 22) { probe2 = pc1; };
                or (get_ast_kind(p, pc1) != 22) { loopStop; };
            };
            arr_id = get_ast_child1(p, probe2);
            arr_kind = get_ast_kind(p, arr_id);
            // 最内层是结构体字段 → 交给 subscript_member（支持多维字段）
            or (arr_kind == 19) { return build_subscript_member(ib, ast_id, addr_only); };
        };
        or (arr_kind != 26) {
            ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
            return 0 - 1;
        };
    };
    ls_bit64 arr_name_ptr = get_ast_name_ptr(p, arr_id);
    ls_bit64_size arr_name_len = get_ast_name_len(p, arr_id);

    ls_bit64 vidx = var_lookup_idx(ib, arr_name_ptr, arr_name_len);
    or (vidx == VAR_NOT_FOUND) {
        // ★ 2026-12-09：模块级全局数组下标（g_gc_off[i] 等）——局部表里没有，
        //   回退查 gvar：拿全局地址 GLOBAL_addr，按 idx*8 取元素。多级下标暂只取一维。
        ls_bit64 gaid = gvar_lookup(ib, arr_name_ptr, arr_name_len);
        or (gaid != VAR_NOT_FOUND) {
            ls_bit64 *gsl2[] = ib.gvar_sym_len;
            ls_bit64 sym_len2 = gsl2[gaid];
            ls_bit64 symb2 = ls_alloc(sym_len2 + 1);
            ls_bit64 sl3 = gvar_sym_name(arr_name_ptr, arr_name_len, symb2);
            ls_bit64 gbase = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_global(ib, ib.current_func, gbase, symb2, sl3);
            // 只支持单下标；多维取最外层
            ls_bit64_symbol gidx_v = build_expr(ib, idx_id);
            or (gidx_v < 0) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };
            ls_bit64 ges8 = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_mov_imm(ib, ib.current_func, ges8, 8);
            ls_bit64 goff_v = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, 7, goff_v, gidx_v, ges8);
            ls_bit64 gaddr_v = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, 5, gaddr_v, gbase, goff_v);
            or (addr_only == 1) { return gaddr_v; };
            ls_bit64 gdst = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_load(ib, ib.current_func, gdst, gaddr_v);
            return gdst;
        };
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    ls_bit64 *vvr[] = ib.var_vreg;
    ls_bit64 *vnd[] = ib.var_n_dims;
    ls_bit64 *vds[] = ib.var_dims_start;
    ls_bit64 *vip[] = ib.var_is_pointer;
    ls_bit64 base_vreg = vvr[vidx];
    ls_bit64 n_dims = vnd[vidx];
    ls_bit64 is_ptr_v = vip[vidx];

    // ===== 指针 / 动态数组下标：T *p / T arr[]（n_dims == 0）=====
    // 语义照 C 版「情况 C」：地址 = base + idx * elem_size，元素大小 8
    or (is_ptr_v == 1 && n_dims == 0) {
        // 顺序照 C 版：先算下标，再生成 elem_size 常量
        ls_bit64_symbol idx_v = build_expr(ib, idx_id);
        or (idx_v < 0) { ib.status = ib.status | IB_ERR_BUILD_LOOKUP; return 0 - 1; };
        ls_bit64 es8 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, es8, 8);
        ls_bit64 off_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 7, off_v, idx_v, es8);
        ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 5, addr_v, base_vreg, off_v);
        ls_bit64 dst_p = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_load(ib, ib.current_func, dst_p, addr_v);
        return dst_p;
    };

    or (n_dims == 0) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    // 收集下标：SUB(SUB(m,1),2) 结构，最外层在最外面。
    // stack[0] = 最外层下标（m[1]），与 C 版 indices[0] 对应。
    ls_mem *sp = ls_alloc(64);
    ls_bit64 stack[] = sp;
    ls_bit64 cnt = 0;
    ls_bit64 probe = ast_id;
    loop (; ; ; ;) {
        // stack 从高到低填，最后整体是「由外到内」
        cnt = cnt + 1;
        or (cnt > 8) { ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT; return 0 - 1; };
        stack[8 - cnt] = get_ast_child2(p, probe);
        ls_bit64 c1 = get_ast_child1(p, probe);
        or (get_ast_kind(p, c1) == 22) { probe = c1; };
        or (get_ast_kind(p, c1) != 22) { loopStop; };
    };
    // stack 里有效元素从 index 8-cnt 开始，挪到前面
    ls_bit64 t = 0;
    loop (; t < cnt ; ; ;) {
        stack[t] = stack[8 - cnt + t];
        t = t + 1;
    };

    or (cnt != n_dims) {
        ib.status = ib.status | IB_ERR_BUILD_SUBSCRIPT;
        return 0 - 1;
    };

    // 逐个维度累加偏移：stride = 8 * prod(dims[k+1..n_dims-1])
    // stack[0] 是最外层下标（m[1]），与 C 版 indices[0] 一致
    // ⚠️ 必须 ls_bit64_symbol：-1 是「未初始化」哨兵，无符号下 < 0 恒假
    ls_bit64_symbol total_off = 0 - 1;
    ls_bit64 k = 0;
    loop (; k < cnt ; ; ;) {
        ls_bit64_symbol idx_vd6983 = build_expr(ib, stack[k]);
        or (idx_vd6983 < 0) { return 0 - 1; };

        ls_bit64 stride = 8;
        ls_bit64 m = k + 1;
        loop (; m < cnt ; ; ;) {
            // 注意：不能写 vds[vidx][m]（自举下 imul(0,..) 退化），也不能靠
            // ast_load_at —— 这里直接用形参接块地址再下标，最稳。
            ls_bit64 blk = vds[vidx];
            ls_bit64 *ba[] = blk;
            stride = stride * ba[m];
            m = m + 1;
        };

        // ★ A-10 运行期越界检查：dim = 当前维大小 dims[k]
        //   写路径（addr_only==1）不插检查（对齐 C：写走 build_ptr_chain_addr 无 bounds）
        ls_bit64 bk0 = vds[vidx];
        ls_bit64 *ba0[] = bk0;
        or (addr_only == 0) { emit_bounds_check(ib, idx_vd6983, ba0[k]); };

        ls_bit64 stride_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, stride_v, stride);
        ls_bit64 part = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 7, part, idx_vd6983, stride_v);

        or (total_off < 0) {
            total_off = part;
        } or (1) {
            ls_bit64 nt = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, 5, nt, total_off, part);
            total_off = nt;
        };
        k = k + 1;
    };

    or (total_off < 0) {
        total_off = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, total_off, 0);
    };

    ls_bit64 addr_vd7022 = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_binary(ib, ib.current_func, 5, addr_vd7022, base_vreg, total_off);

    or (addr_only == 1) { return addr_vd7022; };
    // dst = LOAD(addr)
    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_load(ib, ib.current_func, dst, addr_vd7022);
    return dst;
}


// ============================================================
// 显式强转 (T)expr —— 对齐 C 的 (int64_t)x
//
// 语义（与 C 一致）：
//   同位宽  → 按位重解释，只改 unsigned 标记
//   宽→窄   → 截断（movzbq/movzwq/movl 或 movsbq/movswq/movslq）
//   窄→宽   → 零扩展（无符号）或符号扩展（有符号）
// ============================================================
ls_bit64_symbol build_cast:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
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
    // DEBUG-OFF: ls_emit_print_str("[CAST] tlen="); ls_print_int(tlen);
    // DEBUG-OFF: ls_emit_print_str(" width="); ls_print_int(width);
    // DEBUG-OFF: ls_emit_print_str(" isptr="); ls_print_int(is_ptr);
    // DEBUG-OFF: ls_print_ln();

    ls_bit64 tgt_un = type_name_is_unsigned(tptr, tlen);

    // 窄类型：截断/扩展
    or (width > 0 && width < 8) {
        ls_bit64 is_signed = 1;
        or (tgt_un == 1) { is_signed = 0; };
        ls_ir_emit_trunc(ib, ib.current_func, dst, dst, width, is_signed);
    };

    return dst;
}

// ============================================================
// sizeof(T) —— 2026-11-17 新增，与 C 侧 / 生产侧一致
// 只支持 sizeof(类型)；解析期产 AST_SIZE_OF，这里算成常量立即数。
// ============================================================

ls_bit64 type_sizeof_ls:(IrBuilder*)ib,type_node:(ls_bit64)type_node,depth_guard:(ls_bit64)depth_guard;

// 结构体大小：字段求和（与 struct 偏移算法一致：每字段 8 字节对齐）
ls_bit64 sizeof_struct:(IrBuilder*)ib,struct_sym:(ls_bit64)struct_sym,depth_guard:(ls_bit64)depth_guard{
    or (depth_guard > 16) { return 0; };
    SymTab *st = ib.st;
    or (st == 0) { return 0; };
    // ★ 2026-12-09 跨模块：优先用预计算字段数（s_ast AST id 可能来自别的 Parser）
    ls_bit64 *tnf[] = st.sym_n_fields;
    ls_bit64 nf_pre = tnf[struct_sym];
    or (nf_pre > 0) {
        ls_bit64 totalp = nf_pre * 8;
        or (totalp == 0) { totalp = 8; };
        return totalp;
    };
    ls_bit64 *sn[] = st.sym_node;
    ls_bit64 s_ast = sn[struct_sym];
    or (s_ast == 0) { return 0; };
    Parser *p = ib.p;
    or (get_ast_kind(p, s_ast) != 16) { return 0; };
    ls_bit64 n_fields = ast_child_count(p, s_ast);
    ls_bit64 total = 0;
    ls_bit64 fi = 0;
    loop (; fi < n_fields ; ; ;) {
        ls_bit64 fld = ast_child(p, s_ast, fi);
        or (get_ast_kind(p, fld) == 4) {
            total = total + 8;
        };
        fi = fi + 1;
    };
    or (total == 0) { total = 8; };
    return total;
}

ls_bit64 type_sizeof_ls:(IrBuilder*)ib,type_node:(ls_bit64)type_node,depth_guard:(ls_bit64)depth_guard{
    or (depth_guard > 16) { return 0; };
    or (type_node == 0) { return 0; };
    Parser *p = ib.p;
    or (get_ast_kind(p, type_node) != 29) { return 0; };

    // 1. 指针：一律 8
    ls_bit64 flags = get_ast_flags(p, type_node);
    ls_bit64 ptr_depth = flags & 15;
    or (ptr_depth > 0) { return 8; };

    // 2. 动态数组：编译期不知道
    ls_bit64 array_size = ast_get_array_size(p, type_node);
    or (array_size == 0 - 1) { return 0; };

    // 3. 元素大小
    ls_bit64 nm = get_ast_name_ptr(p, type_node);
    ls_bit64 nl = get_ast_name_len(p, type_node);
    ls_bit64 elem = type_name_width(nm, nl);

    // 3a. void
    ls_bit64 _lt = as_lit("ls_void");
    or (elem == 0 && str_eq(nm, nl, _lt, 7) == 1) { return 0; };
    ls_bit64 _lt2 = as_lit("void");
    or (elem == 0 && str_eq(nm, nl, _lt, 4) == 1) { return 0; };

    // 3b. 浮点
    ls_bit64 _lt3 = as_lit("ls_bit1_bit8_bit23");
    or (elem == 0 && str_eq(nm, nl, _lt, 18) == 1){ elem = 2; };
    ls_bit64 _lt4 = as_lit("ls_bit1_bit11_bit52");
    or (elem == 0 && str_eq(nm, nl, _lt, 19) == 1){ elem = 4; };
    ls_bit64 _lt5 = as_lit("ls_bit64_bit64");
    or (elem == 0 && str_eq(nm, nl, _lt, 14) == 1)    { elem = 8; };

    // 3c. 结构体 / 类型别名
    ls_bit64 _stv = ib.st;
    or (elem == 0 && _stv != 0) {
        SymTab *st = ib.st;
        ls_bit64_symbol sj = symtab_lookup_global(st, nm, nl);
        or (sj < st.n_syms) {
            ls_bit64 *sk[] = st.sym_kind;
            or (sk[sj] == 4) {
                ls_bit64 *sn2[] = st.sym_node;
                ls_bit64 snode = sn2[sj];
                or (snode != 0) {
                    ls_bit64 snk = get_ast_kind(p, snode);
                    or (snk == 16) {
                        elem = sizeof_struct(ib, sj, depth_guard + 1);
                    };
                    or (snk == 18) {
                        ls_bit64 base = get_ast_child1(p, snode);
                        elem = type_sizeof_ls(ib, base, depth_guard + 1);
                    };
                };
            };
        };
    };

    or (elem == 0) { return 0; };

    // 4. 数组乘上去
    or (array_size > 0) { return elem * array_size; };
    return elem;
}

ls_bit64_symbol build_sizeof:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 ttype = get_ast_child1(p, ast_id);
    ls_bit64 sz = type_sizeof_ls(ib, ttype, 0);
    or (sz == 0) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
        return 0 - 1;
    };
    ls_bit64 v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, v, sz);
    return v;
}


// 表达式分发
ls_bit64_symbol build_expr:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *p = ib.p;
    or (ast_id >= p.ast_count) { return 0 - 1; };
    ls_bit64 kind = get_ast_kind(p, ast_id);

    or (kind == 27)   { return build_int_lit(ib, ast_id); };
    or (kind == 26)     { return build_ident(ib, ast_id); };
    or (kind == 28) { return build_float_lit(ib, ast_id); };
    or (kind == 30){ return build_string_lit(ib, ast_id); };
    or (kind == 23)    { return build_binary(ib, ast_id); };
    or (kind == 24)     { return build_unary(ib, ast_id); };
    or (kind == 33)      { return build_cast(ib, ast_id); };
    or (kind == 37)   { return build_sizeof(ib, ast_id); };
    or (kind == 20)      { return build_addr(ib, ast_id); };
    or (kind == 21)     { return build_deref(ib, ast_id); };
    or (kind == 19)  { return build_member(ib, ast_id); };
    or (kind == 22){ return build_subscript(ib, ast_id, 0); };
    or (kind == 25) { return build_call(ib, ast_id); };

    // 未知表达式 kind（理论上不可达）
    ib.status = ib.status | IB_ERR_BUILD_STMT;
    return 0 - 1;
}

// ============================================================
// S5.3 第三批 3.1: build_ls_printf（编译期格式化）
// 照 C 版 ir_builder.c 逐行翻译
// ============================================================

ls_bit64_symbol build_ls_printf:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;

    // 参数个数
    ls_bit64 n_args = ast_child_count(p, ast_id);
    or (n_args < 1) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };

    // 第 1 个参数必须是字符串字面量
    ls_bit64 fmt_id = ast_child(p, ast_id, 0);
    or (get_ast_kind(p, fmt_id) != 30) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };

    ls_bit64 fmt_ptr = get_ast_name_ptr(p, fmt_id);
    ls_bit64_size fmt_len = get_ast_name_len(p, fmt_id);
    or (fmt_ptr == 0) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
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
                ls_bit64_size seg_len = i - seg_start;
                ls_bit64 str_v = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_str(ib, ib.current_func, str_v, fmt_ptr + seg_start, seg_len);

                ls_ir_emit_param(ib, ib.current_func, 0, str_v);
                ls_bit64 len_v = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, len_v, seg_len);
                ls_ir_emit_param(ib, ib.current_func, 1, len_v);

                ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);
                ls_bit64 _sls6808 = as_lit("ls_print_str");
                ls_ir_emit_call(ib,ib.current_func,dst, _sls6808,12);
            };

            // 解析描述符
            i = i + 1;
            or (i >= fmt_len) { i = fmt_len; loopStop; };
            ls_bit64 c2 = ls_char_at(fmt_ptr, i);
            or (c2 == 37) {   // '%%'
                ls_bit64 str_vd7263 = ls_ir_new_vreg(ib, ib.current_func);
                ls_bit64 _sls6817 = as_lit("%");
                ls_ir_emit_str(ib,ib.current_func,str_vd7263, _sls6817,1);
                ls_ir_emit_param(ib, ib.current_func, 0, str_vd7263);
                ls_bit64 len_vd7267 = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov_imm(ib, ib.current_func, len_vd7267, 1);
                ls_ir_emit_param(ib, ib.current_func, 1, len_vd7267);
                ls_bit64 dstd7270 = ls_ir_new_vreg(ib, ib.current_func);
                ls_bit64 _sls6823 = as_lit("ls_print_str");
                ls_ir_emit_call(ib,ib.current_func,dstd7270, _sls6823,12);
                i = i + 1;
                seg_start = i;
            };
            or (c2 != 37) {
                or (c2 == 100) {   // 'd'
                    // ls_print_int
                    or (arg_idx >= n_args) {
                        ib.status = ib.status | IB_ERR_BUILD_CALL;
                        return 0 - 1;
                    };
                    ls_bit64 arg_id = ast_child(p, ast_id, arg_idx);
                    ls_bit64_symbol arg_v = build_expr(ib, arg_id);
                    or (arg_v < 0) { return 0 - 1; };
                    ls_ir_emit_param(ib, ib.current_func, 0, arg_v);
                    ls_bit64 dstd7287 = ls_ir_new_vreg(ib, ib.current_func);
                    ls_bit64 _sls6839 = as_lit("ls_print_int");
                    ls_ir_emit_call(ib,ib.current_func,dstd7287, _sls6839,12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 == 120) {   // 'x'
                    // ls_print_hex
                    or (arg_idx >= n_args) {
                        ib.status = ib.status | IB_ERR_BUILD_CALL;
                        return 0 - 1;
                    };
                    ls_bit64 arg_idd7300 = ast_child(p, ast_id, arg_idx);
                    ls_bit64_symbol arg_vd7301 = build_expr(ib, arg_idd7300);
                    or (arg_vd7301 < 0) { return 0 - 1; };
                    ls_ir_emit_param(ib, ib.current_func, 0, arg_vd7301);
                    ls_bit64 dstd7304 = ls_ir_new_vreg(ib, ib.current_func);
                    ls_bit64 _sls6855 = as_lit("ls_print_hex");
                    ls_ir_emit_call(ib,ib.current_func,dstd7304, _sls6855,12);
                    arg_idx = arg_idx + 1;
                    i = i + 1;
                    seg_start = i;
                };
                or (c2 != 100 && c2 != 120) {
                    // 不支持的描述符（%s 暂不支持）
                    ib.status = ib.status | IB_ERR_BUILD_CALL;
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
        ls_bit64 seg_lend7325 = i - seg_start;
        ls_bit64 str_vd7326 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_str(ib, ib.current_func, str_vd7326, fmt_ptr + seg_start, seg_lend7325);
        ls_ir_emit_param(ib, ib.current_func, 0, str_vd7326);
        ls_bit64 len_vd7329 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, len_vd7329, seg_lend7325);
        ls_ir_emit_param(ib, ib.current_func, 1, len_vd7329);
        ls_bit64 dstd7332 = ls_ir_new_vreg(ib, ib.current_func);
        ls_bit64 _sls6882 = as_lit("ls_print_str");
        ls_ir_emit_call(ib,ib.current_func,dstd7332, _sls6882,12);
    };

    return 0;
}



// ============================================================
// S5.3 第一批：build_call（最简版，无 ls_printf）
// 顺序照 C 版 ir_builder.c：先全部求值，再统一 emit PARAM
// ============================================================
ls_bit64_symbol build_call:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 callee_id = get_ast_child1(p, ast_id);
    or (callee_id == 0 || get_ast_kind(p, callee_id) != 26) {
        ib.status = ib.status | IB_ERR_BUILD_CALL;
        return 0 - 1;
    };
    ls_bit64 fname_ptr = get_ast_name_ptr(p, callee_id);
    ls_bit64_size fname_len = get_ast_name_len(p, callee_id);

    // S5.3 第三批 3.1: ls_printf 走 build_ls_printf
    ls_bit64 _lt = as_lit("ls_printf");
    or (fname_len == 9 && str_eq(fname_ptr, fname_len, _lt, 9) == 1) {
        return build_ls_printf(ib, ast_id);
    };

    ls_bit64 n_args = ast_child_count(p, ast_id);
    or (n_args > 64) { n_args = 64; };

    // 1. 先全部求值到 args_m
    ls_mem *args_m = ls_alloc(64 * 8);
    ls_mem *flt_m = ls_alloc(64 * 8);
    ls_bit64 *args[] = args_m;
    ls_bit64 *flt[] = flt_m;
    ls_bit64 i = 0;
    loop (; i < n_args ; ; ;) {
        ls_bit64 arg_id = ast_child(p, ast_id, i);
        ls_bit64_symbol arg_v = build_expr(ib, arg_id);
        or (arg_v < 0) { return 0 - 1; };
        // ★ struct 实体实参按值传：对齐 C，传「数据块首地址」= ADDR 数据块 vreg
        //   （build_expr 返回的是 holder，值虽等价，但 C 是 ADDR v_block，要逐字节对齐）
        ls_bit64 is_struct_arg = 0;
        or (get_ast_kind(p, arg_id) == 26) {
            ls_bit64 sabp = get_ast_name_ptr(p, arg_id);
            ls_bit64 sabl = get_ast_name_len(p, arg_id);
            ls_bit64 sav = var_lookup_idx(ib, sabp, sabl);
            or (sav != VAR_NOT_FOUND) {
                ls_bit64 *vsb4[] = ib.var_struct_block;
                ls_bit64 sablk = vsb4[sav];
                or (sablk != 0 - 1) {
                    ls_bit64 sadd = ls_ir_new_vreg(ib, ib.current_func);
                    ls_ir_emit_addr(ib, ib.current_func, sadd, sablk);
                    arg_v = sadd;
                    is_struct_arg = 1;   // ADDR 结果是新值，不需快照
                };
            };
        };
        // ★ 2026-12-03（对齐 C build_call:3353）：实参是变量本身 → 先 MOV 快照成值，
        //   防后续 PARAM / 其它实参求值改写变量 vreg。
        or (g_fsnap[0] == 0 && is_struct_arg == 0) {
            or (var_is_alias(ib, arg_v) == 1) {
                ls_bit64 at = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_mov(ib, ib.current_func, at, arg_v);
                or (vreg_get_float(ib, ib.current_func, arg_v) == 1) {
                    vreg_set_float(ib, ib.current_func, at);
                };
                arg_v = at;
            };
        };
        args[i] = arg_v;
        flt[i] = vreg_get_float(ib, ib.current_func, arg_v);
        i = i + 1;
    };

    // 2. 再统一 emit PARAM
    //   ★ force 模式（return f(...)）：对齐 C emit_call_params_ex(snapshot=1)，
    //     每个实参「先 MOV 快照再 PARAM」，与普通模式（求值内已快照）不同。
    ls_bit64_size int_count = 0;
    ls_bit64_size float_count = 0;
    i = 0;
    loop (; i < n_args ; ; ;) {
        // struct 实体实参已在上方 ADDR（新值），快照模式也不再重复 MOV（对齐 C）
        ls_bit64 arg_is_struct = 0;
        or (i < n_args) {
            ls_bit64 aid2 = ast_child(p, ast_id, i);
            or (get_ast_kind(p, aid2) == 26) {
                ls_bit64 ap2 = get_ast_name_ptr(p, aid2);
                ls_bit64 al2 = get_ast_name_len(p, aid2);
                ls_bit64 savi = var_lookup_idx(ib, ap2, al2);
                or (savi != VAR_NOT_FOUND) {
                    ls_bit64 *vsb5[] = ib.var_struct_block;
                    or (vsb5[savi] != 0 - 1) { arg_is_struct = 1; };
                };
            };
        };
        or (g_fsnap[0] == 1 && arg_is_struct == 0) {
            ls_bit64 av2 = args[i];
            ls_bit64 atd7401 = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_mov(ib, ib.current_func, atd7401, av2);
            or (vreg_get_float(ib, ib.current_func, av2) == 1) {
                vreg_set_float(ib, ib.current_func, atd7401);
            };
            args[i] = atd7401;
            flt[i] = vreg_get_float(ib, ib.current_func, atd7401);
        };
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
    or (g_fsnap[0] == 1) { g_fsnap[0] = 0; };

    ls_bit64 dst = ls_ir_new_vreg(ib, ib.current_func);

    // ★ 查函数返回类型，标记 dst 是否浮点（照 C 版）
    //   否则 `ls_bit1_bit11_bit52 x = add_f(...)` 会用 MOV 而不是 MOV_F
    SymTab *cst = ib.st;
    or (cst != 0) {
        ls_bit64_symbol fsym = symtab_lookup_global(cst, fname_ptr, fname_len);
        or (fsym < cst.n_syms) {
            ls_bit64 *fsn[] = cst.sym_node;
            ls_bit64 fnnode = fsn[fsym];
            or (fnnode != 0 && get_ast_kind(p, fnnode) == 3) {
                ls_bit64 rt = get_ast_child3(p, fnnode);
                or (rt != 0 && get_ast_kind(p, rt) == 29) {
                    ls_bit64 rtp = get_ast_name_ptr(p, rt);
                    ls_bit64 rtl = get_ast_name_len(p, rt);
                    ls_bit64 _lt1 = as_lit("ls_bit1_bit8_bit23");
                    ls_bit64 _lt2 = as_lit("ls_bit1_bit11_bit52");
                    ls_bit64 _lt3 = as_lit("ls_bit64_bit64");
                    ls_bit64 _isflt = 0;
                    or (str_eq(rtp, rtl, _lt1, 18) == 1) { _isflt = 1; };
                    or (str_eq(rtp, rtl, _lt2, 19) == 1) { _isflt = 1; };
                    or (str_eq(rtp, rtl, _lt3, 14) == 1) { _isflt = 1; };
                    or (_isflt == 1) {
                        vreg_set_float(ib, ib.current_func, dst);
                    };
                };
            };
        };
    };

    ls_ir_emit_call(ib, ib.current_func, dst, fname_ptr, fname_len);
    return dst;
}



// ============================================================
// S5.2: build_stmt 系列
// ============================================================

ls_bit64_symbol build_stmt:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_block:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_var_decl:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_assign:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
// ★ 2026-12-08：gvar（模块级变量）前向声明
ls_bit64 gvar_sym_name:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,out:(ls_bit64)out;
ls_bit64 gvar_insert:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_float:(ls_bit64)is_float,is_ptr:(ls_bit64)is_ptr;
ls_bit64 gvar_lookup:(IrBuilder*)ib,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len;
ls_bit64 ls_ir_emit_global:(IrBuilder*)ib,fid:(ls_bit64)fid,dst:(ls_bit64)dst,lbl_ptr:(ls_bit64)lbl_ptr,lbl_len:(ls_bit64)lbl_len;
ls_bit64_symbol build_return:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_if:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_for:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_or_chain:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64_symbol build_or_chain_switch:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
ls_bit64 ir_sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v;
ls_bit64_symbol build_func:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;
open ls_bit64_symbol build_module:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id;

// 块
ls_bit64_symbol build_block:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    scope_push(ib);
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 st = ast_child(p, ast_id, i);
        build_stmt(ib, st);
        i = i + 1;
    };
    scope_pop(ib);
    return 0;
}
ls_bit64 vreg_set_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    ls_bit64 *vf[] = fnvf[fid];
    vf[vreg] = 1;
    return 0;
}

ls_bit64 vreg_get_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnvf[] = fs.vreg_is_float_start;
    ls_bit64 *vf[] = fnvf[fid];
    return vf[vreg];
}
// S8.10：无符号标记（局部变量 / 字面量）
ls_bit64 vreg_set_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg,v:(ls_bit64)v{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    ls_bit64 *vu[] = fnuu[fid];
    vu[vreg] = v;
    return 0;
}

ls_bit64 vreg_get_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnuu[] = fs.vreg_is_unsigned_start;
    ls_bit64 *vu[] = fnuu[fid];
    return vu[vreg];
}

// 类型名 → 位宽（字节）：1/2/4/8。非整数类型返回 0。
// 与 docs/grammar.md §4.1 的 ls_bitN 命名规则一致。
ls_bit64 type_name_width:(ls_bit64)tp,tl:(ls_bit64)tl{
    or (tl <= 0) { return 0; };
    ls_bit64 _lt = as_lit("ls_bit8");
    or (str_eq(tp, tl, _lt, 7) == 1)         { return 1; };
    ls_bit64 _lt2 = as_lit("ls_bit8_symbol");
    or (str_eq(tp, tl, _lt2, 14) == 1) { return 1; };
    ls_bit64 _ltb = as_lit("ls_bool");
    or (str_eq(tp, tl, _ltb, 7) == 1) { return 1; };
    ls_bit64 _lt3 = as_lit("ls_bit16");
    or (str_eq(tp, tl, _lt3, 8) == 1)        { return 2; };
    ls_bit64 _lt4 = as_lit("ls_bit16_symbol");
    or (str_eq(tp, tl, _lt4, 15) == 1){ return 2; };
    ls_bit64 _lt5 = as_lit("ls_bit32");
    or (str_eq(tp, tl, _lt5, 8) == 1)        { return 4; };
    ls_bit64 _lt6 = as_lit("ls_bit32_symbol");
    or (str_eq(tp, tl, _lt6, 15) == 1){ return 4; };
    ls_bit64 _lt7 = as_lit("ls_bit64");
    or (str_eq(tp, tl, _lt7, 8) == 1)        { return 8; };
    ls_bit64 _lt8 = as_lit("ls_bit64_symbol");
    or (str_eq(tp, tl, _lt8, 15) == 1){ return 8; };
    ls_bit64 _lt9 = as_lit("ls_bit64_uint");
    or (str_eq(tp, tl, _lt9, 13) == 1)  { return 8; };
    ls_bit64 _lt10 = as_lit("ls_bit64_uintptr");
    or (str_eq(tp, tl, _lt10, 16) == 1){ return 8; };
    ls_bit64 _lt11 = as_lit("ls_bit64_size");
    or (str_eq(tp, tl, _lt11, 13) == 1)  { return 8; };
    ls_bit64 _lt12 = as_lit("ls_uint64");
    or (str_eq(tp, tl, _lt12, 9) == 1)       { return 8; };
    return 0;
}

// 类型名 → 是否有符号（与 C 端 src/ir/ir_builder.c 的 type_name_is_unsigned 严格对齐）
//
// 连山命名规则（docs/grammar.md §4.1）：
//   ls_bitN         无符号整数  ≡ C 的 uintN_t
//   ls_bitN_symbol  有符号整数  ≡ C 的 intN_t
//   浮点 / ls_bool  不参与整数无符号语义
//
// ⚠️ 不能简化为「名字含 uint」——那样 ls_bit64 完全不会被认出来，
//    % / >> 比较会退回有符号，与 C 的 uint64_t 不一致。
ls_bit64 type_name_is_unsigned:(ls_bit64)tp,tl:(ls_bit64)tl{
    or (tl <= 0) { return 0; };

    // 1. 有符号优先排除：名字里带 _symbol
    ls_bit64 i = 0;
    loop (; i + 7 <= tl ; ; ;) {
        ls_bit64 _symlit = as_lit("_symbol");
        or (str_eq(tp + i, 7, _symlit, 7) == 1) { return 0; };
        i = i + 1;
    };

    // 2. 浮点不算无符号整数
    ls_bit64 _lt = as_lit("ls_bit1_bit8_bit23");
    or (str_eq(tp, tl, _lt, 18) == 1)  { return 0; };
    ls_bit64 _lt2 = as_lit("ls_bit1_bit11_bit52");
    or (str_eq(tp, tl, _lt2, 19) == 1) { return 0; };
    ls_bit64 _lt3 = as_lit("ls_bit64_bit64");
    or (str_eq(tp, tl, _lt3, 14) == 1)    { return 0; };

    // 3. 无符号整数白名单
    ls_bit64 _lt4 = as_lit("ls_bit8");
    or (str_eq(tp, tl, _lt4, 7)  == 1) { return 1; };
    ls_bit64 _lt5 = as_lit("ls_bit16");
    or (str_eq(tp, tl, _lt5, 8) == 1) { return 1; };
    ls_bit64 _lt6 = as_lit("ls_bit32");
    or (str_eq(tp, tl, _lt6, 8) == 1) { return 1; };
    ls_bit64 _lt7 = as_lit("ls_bit64");
    or (str_eq(tp, tl, _lt7, 8) == 1) { return 1; };

    ls_bit64 _lt8 = as_lit("ls_bit64_uint");
    or (str_eq(tp, tl, _lt8, 13)    == 1) { return 1; };
    ls_bit64 _lt9 = as_lit("ls_bit64_uintptr");
    or (str_eq(tp, tl, _lt9, 16) == 1) { return 1; };
    ls_bit64 _lt10 = as_lit("ls_bit64_size");
    or (str_eq(tp, tl, _lt10, 13)    == 1) { return 1; };
    ls_bit64 _lt11 = as_lit("ls_uint64");
    or (str_eq(tp, tl, _lt11, 9)         == 1) { return 1; };

    // 4. ls_bool 是三值逻辑，比较/逻辑结果，不做无符号算术
    ls_bit64 _lt12 = as_lit("ls_bool");
    or (str_eq(tp, tl, _lt12, 7) == 1) { return 0; };

    return 0;
}
// 变量声明
ls_bit64_symbol build_var_decl:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64_size name_len = get_ast_name_len(p, ast_id);
    ls_bit64 vtype = get_ast_child1(p, ast_id);
    ls_bit64 init  = get_ast_child2(p, ast_id);

    ls_bit64 n_dims = 0;
    ls_bit64 is_ptr = 0;
    // ⚠️ 必须 ls_bit64_symbol：动态数组 array_size = -1（哨兵），
    //    无符号下会变成 2^64-1 → 进入清零点循环 = 死循环
    ls_bit64_symbol array_size = 0;

    or (vtype != 0 && get_ast_kind(p, vtype) == 29) {
        n_dims = ast_get_n_dims(p, vtype);
        array_size = ast_get_array_size(p, vtype);
        ls_bit64 flags = get_ast_flags(p, vtype);
        or ((flags & 15) > 0) { is_ptr = 1; };
        // 动态数组 T arr[]：array_size == -1（哨兵），语义等同指针
        or (array_size == 0 - 1) { is_ptr = 1; };
    };


    // ===== 动态数组 T arr[]：语义等同 T *arr =====
    // 照 C 版：先清零，再有 init 就赋值
    or (array_size == 0 - 1) {
        ls_bit64 dvreg = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, dvreg, 0);
        or (init != 0) {
            ls_bit64_symbol dsrc = build_expr(ib, init);
            or (dsrc >= 0) {
                ls_ir_emit_mov(ib, ib.current_func, dvreg, dsrc);
            };
        };
        ls_bit64 dvidx = var_insert(ib, name_ptr, name_len, dvreg, 1);
        ls_bit64 *vda2[] = ib.var_is_dynarr;
        vda2[dvidx] = 1;   // 动态数组：地址不进 alias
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
        ls_mem *dblk = ls_alloc(64);
        ls_bit64 *dblk_arr[] = dblk;
        ls_bit64 di = 0;
        loop (; di < 8 ; ; ;) {
            ls_bit64 val = 0;
            or (di < n_dims) { val = ast_get_array_dim(p, vtype, di); };
            dblk_arr[di] = val;
            di = di + 1;
        };

        // var_insert 返回 var_idx，再 var_set_array 补充维度
        ls_bit64 vidx = var_insert(ib, name_ptr, name_len, vreg_ptr, 0);
        ls_bit64 _dblkv = dblk;
        var_set_array(ib, vidx, n_dims, _dblkv);

        return 0;
    };

    // 结构体变量：分配数据块 + ADDR
    ls_bit64 is_struct = 0;
    ls_bit64 struct_sym = 0;
    or (vtype != 0 && get_ast_kind(p, vtype) == 29) {
        ls_bit64 tname_ptr = get_ast_name_ptr(p, vtype);
        ls_bit64_size tname_len = get_ast_name_len(p, vtype);
        or (1) {
            SymTab *st = ib.st;
            or (st != 0) {
                ls_bit64_symbol sj = symtab_lookup_global(st, tname_ptr, tname_len);
                or (sj < st.n_syms) {
                    ls_bit64 *sk[] = st.sym_kind;
                    or (sk[sj] == 4) {
                        // ★ 2026-12-09 跨模块：优先看预计算字段布局（跨 Parser AST id 无效）
                        ls_bit64 *tnf[] = st.sym_n_fields;
                        or (tnf[sj] > 0) {
                            is_struct = 1;
                            struct_sym = sj;
                        } or (1) {
                            ls_bit64 *sn[] = st.sym_node;
                            ls_bit64 snode = sn[sj];
                            or (snode != 0 && get_ast_kind(p, snode) == 16) {
                                is_struct = 1;
                                struct_sym = sj;
                            };
                        };
                    };
                };
            };
        };
    };

    or (is_struct == 1 && is_ptr == 0) {
        // 结构体实体：分配数据块 + ADDR
        ls_bit64 vreg_blockd7708 = ls_ir_new_vreg(ib, ib.current_func);
        // ★ 2026-12-11：先取结构体总大小再分配（对齐 C 版 ir_builder.c:5155 struct_size）
        SymTab *sst = ib.st;
        ls_bit64 ssz = 0;
        or (sst != 0) {
            ls_bit64 *sssz[] = sst.sym_struct_size;
            ssz = sssz[struct_sym];
        };
        or (ssz <= 0) { ssz = 8; };
        ls_ir_set_vreg_size(ib, ib.current_func, vreg_blockd7708, ssz);
        ls_bit64 vreg_ptrd7709 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_addr(ib, ib.current_func, vreg_ptrd7709, vreg_blockd7708);

        ls_bit64 vidxd7712 = var_insert(ib, name_ptr, name_len, vreg_ptrd7709, 0);
        var_set_struct(ib, vidxd7712, struct_sym);
        ls_bit64 *vsb2[] = ib.var_struct_block;
        vsb2[vidxd7712] = vreg_blockd7708;   // 记数据块 vreg（实参按值传时 ADDR 它）
        return 0;
    };

    // 判断类型是否浮点
    ls_bool is_float = LS_FALSE;
    or (vtype != 0 && get_ast_kind(p, vtype) == 29) {
        ls_bit64 tname_ptrd7720 = get_ast_name_ptr(p, vtype);
        ls_bit64 tname_lend7721 = get_ast_name_len(p, vtype);
        ls_bit64 _lt = as_lit("ls_bit1_bit8_bit23");
        ls_bit64 _lt2 = as_lit("ls_bit1_bit11_bit52");
        ls_bit64 _lt3 = as_lit("ls_bit64_bit64");
        or (str_eq(tname_ptrd7720, tname_lend7721, _lt, 18) == 1 || str_eq(tname_ptrd7720, tname_lend7721, _lt, 19) == 1 || str_eq(tname_ptrd7720, tname_lend7721, _lt, 14) == 1) {
            is_float = LS_TRUE;
        };
    };


    // 普通变量（含指针变量）
    ls_bit64 vreg = ls_ir_new_vreg(ib, ib.current_func);
    or (init != 0) {
        ls_bit64_symbol src = build_expr(ib, init);
        or (src >= 0) {
            // 照 C 版：两边都是浮点才 MOV_F；整数初值给浮点变量用 MOV 按位搬运
            ls_bit64 src_is_float = vreg_get_float(ib, ib.current_func, src);
            or (is_float == 1 && src_is_float == 1) {
                ls_ir_emit_float_mov(ib, ib.current_func, vreg, src);
                vreg_set_float(ib, ib.current_func, vreg);
            };
            or (is_float == 1 && src_is_float == 0) {
                ls_ir_emit_mov(ib, ib.current_func, vreg, src);
                vreg_set_float(ib, ib.current_func, vreg);
            };
            or (is_float == 0 && src_is_float == 1) {
                // 浮点初值给整数变量：必须 F2I
                ls_ir_emit_float_to_int(ib, ib.current_func, vreg, src);
            };
            or (is_float == 0 && src_is_float == 0) {
                ls_ir_emit_mov(ib, ib.current_func, vreg, src);
                or (vreg_get_unsigned(ib, ib.current_func, src) == 1) {
                    vreg_set_unsigned(ib, ib.current_func, vreg, 1);
                };
            };
        };
    };
    or (init == 0) {
        ls_ir_emit_mov_imm(ib, ib.current_func, vreg, 0);
    };

    // 无符号类型标记（按连山类型名规则，且不是指针）
    or (is_float == 0 && is_ptr == 0 && vtype != 0 &&
        get_ast_kind(p, vtype) == 29) {
        ls_bit64 un_ptr = get_ast_name_ptr(p, vtype);
        ls_bit64_size un_len = get_ast_name_len(p, vtype);
        or (type_name_is_unsigned(un_ptr, un_len) == 1) {
            vreg_set_unsigned(ib, ib.current_func, vreg, 1);
        };
    };

    // 窄整数类型（ls_bit8/16/32）按声明宽度截断/扩展（照 C 版）
    or (is_float == 0 && is_ptr == 0 && vtype != 0 &&
        get_ast_kind(p, vtype) == 29) {
        ls_bit64 w_ptr = get_ast_name_ptr(p, vtype);
        ls_bit64_size w_len = get_ast_name_len(p, vtype);
        ls_bit64 dw = type_name_width(w_ptr, w_len);
        or (dw > 0 && dw < 8) {
            ls_bit64 is_uns_w = type_name_is_unsigned(w_ptr, w_len);
            ls_bit64 sign_flag = 1;
            or (is_uns_w == 1) { sign_flag = 0; };
            ls_ir_emit_trunc(ib, ib.current_func, vreg, vreg, dw, sign_flag);
        };
    };

    // ★ 2026-12-03（对齐 C build_var_decl 5320-5344）：结构体指针变量走独立分支
    //   return，不登记 scope_alias_vreg → 不进 alias（比较/二元值前不快照）。
    //   普通指针（ls_mem *p 等外部类型）走普通路径，进 alias。
    //   判定：is_ptr==1 且 类型名在本模块 SymTab 里是 AST_STRUCT_DECL（含 0 字段前向声明）。
    ls_bit64 sp_flag = is_ptr;
    or (is_ptr == 1 && vtype != 0 && get_ast_kind(p, vtype) == 29) {
        ls_bit64 sp_tp = get_ast_name_ptr(p, vtype);
        ls_bit64 sp_tl = get_ast_name_len(p, vtype);
        SymTab *sp_st = ib.st;
        or (sp_st != 0) {
            ls_bit64_symbol sp_j = symtab_lookup_global(sp_st, sp_tp, sp_tl);
            or (sp_j < sp_st.n_syms) {
                ls_bit64 *spk[] = sp_st.sym_kind;
                or (spk[sp_j] == 4) {
                    ls_bit64 *spn[] = sp_st.sym_node;
                    ls_bit64 sp_node = spn[sp_j];
                    or (sp_node != 0 && get_ast_kind(p, sp_node) == 16) {
                        sp_flag = 2;   // 2 = 本模块结构体指针 → 不进 alias
                    };
                };
            };
        };
        // 跨模块结构体指针：本模块 symtab 查不到，查全局结构体名表
        or (sp_flag != 2) {
            or (st_has(sp_tp, sp_tl) == 1) { sp_flag = 2; };
        };
    };

    ls_bit64 sp_vidx = var_insert(ib, name_ptr, name_len, vreg, sp_flag);
    // 结构体指针变量：登记 struct_sym，供 c.field 指针偏移访问
    or (is_struct == 1) { var_set_struct(ib, sp_vidx, struct_sym); };
    return 0;
}

// 赋值
ls_bit64_symbol build_assign:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 lhs_id = get_ast_child1(p, ast_id);
    ls_bit64 rhs_id = get_ast_child2(p, ast_id);
    ls_bit64 op = get_ast_op(p, ast_id);

    ls_bit64_symbol rhs = build_expr(ib, rhs_id);
    or (rhs < 0) { return 0 - 1; };

    or (get_ast_kind(p, lhs_id) == 26) {
        ls_bit64 name_ptr = get_ast_name_ptr(p, lhs_id);
        ls_bit64_size name_len = get_ast_name_len(p, lhs_id);
        ls_bit64 target = var_lookup(ib, name_ptr, name_len);
        or (target != VAR_NOT_FOUND) {
            // 局部变量命中，走下列普通路径（target != VAR_NOT_FOUND）
        };
        or (target == VAR_NOT_FOUND) {
            // ★ 2026-12-08：局部变量找不到 → 再查模块级变量（全局）
            //   全局赋值 = IR_GLOBAL 取地址 + STORE
            ls_bit64 gid = gvar_lookup(ib, name_ptr, name_len);
            or (gid == VAR_NOT_FOUND) {
                ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
                return 0 - 1;
            };
            ls_bit64_size sym_len = 7 + name_len;
            ls_bit64 symb = ls_alloc(sym_len + 1);
            ls_bit64 sl2 = gvar_sym_name(name_ptr, name_len, symb);
            ls_bit64 gaddr_v = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_global(ib, ib.current_func, gaddr_v, symb, sl2);

            // 复合赋值：先 LOAD 再二元再把结果 STORE 回去
            or (op != 22) {
                ls_bit64 irop2 = 0;
                or (op == 23) { irop2 = 5; };
                or (op == 24) { irop2 = 6; };
                or (op == 25) { irop2 = 7; };
                or (op == 26) { irop2 = 8; };
                or (op == 27) { irop2 = 9; };
                ls_bit64 gcur_v = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_load(ib, ib.current_func, gcur_v, gaddr_v);
                ls_bit64 gnewv2 = ls_ir_new_vreg(ib, ib.current_func);
                ls_ir_emit_binary(ib, ib.current_func, irop2, gnewv2, gcur_v, rhs);
                ls_ir_emit_store(ib, ib.current_func, gaddr_v, gnewv2);
                return 0;
            };

            ls_ir_emit_store(ib, ib.current_func, gaddr_v, rhs);
            return 0;
        };

        // 复合赋值
        or (op != 22) {
            ls_bit64 irop = 0;
            or (op == 23) { irop = 5; };
            or (op == 24) { irop = 6; };
            or (op == 25) { irop = 7; };
            or (op == 26) { irop = 8; };
            or (op == 27) { irop = 9; };
            ls_bit64 newv = ls_ir_new_vreg(ib, ib.current_func);
            ls_ir_emit_binary(ib, ib.current_func, irop, newv, target, rhs);
            ls_ir_emit_mov(ib, ib.current_func, target, newv);
            return 0;
        };

        ls_ir_emit_mov(ib, ib.current_func, target, rhs);
        return 0;
    };

        // S5.3 第二批：lhs 是 member / subscript / deref
    or (get_ast_kind(p, lhs_id) == 19) {
        // p.x = rhs：先算 addr，再 STORE
        // 复用 build_member 的"地址计算"逻辑，但这里要地址不是值
        ls_bit64 base_id = get_ast_child1(p, lhs_id);
        or (base_id == 0 || get_ast_kind(p, base_id) != 26) {
            ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
            return 0 - 1;
        };
        ls_bit64 base_name_ptr = get_ast_name_ptr(p, base_id);
        ls_bit64_size base_name_len = get_ast_name_len(p, base_id);
        ls_bit64 vidx = var_lookup_idx(ib, base_name_ptr, base_name_len);
        or (vidx == VAR_NOT_FOUND) {
            ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
            return 0 - 1;
        };


        ls_bit64 *vvr[] = ib.var_vreg;
        ls_bit64 *vss[] = ib.var_struct_sym;
        ls_bit64 base_vreg = vvr[vidx];
        ls_bit64 struct_sym_raw = vss[vidx];
        or (struct_sym_raw == 0) {
            ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
            return 0 - 1;
        };
        ls_bit64 struct_sym = struct_sym_raw - 1;



        // 查字段偏移（★ 2026-12-09 跨模块：优先用预计算字段布局表）
        SymTab *st = ib.st;
        ls_bit64 fname_ptr = get_ast_name_ptr(p, lhs_id);
        ls_bit64_size fname_len = get_ast_name_len(p, lhs_id);
        ls_bit64 offset = 0;
        ls_bit64 found = 0;
        ls_bit64 *tnf[] = st.sym_n_fields;
        ls_bit64 nf_pre = tnf[struct_sym];
        or (nf_pre > 0) {
            ls_bit64 *sfb[] = st.sym_field_base;
            ls_bit64 base = sfb[struct_sym];
            ls_bit64 *fptr[] = st.field_name_ptr;
            ls_bit64 *flen[] = st.field_name_len;
            ls_bit64 *foff[] = st.field_offset;
            ls_bit64 fi = 0;
            loop (; fi < nf_pre ; ; ;) {
                ls_bit64 k = base + fi;
                or (flen[k] == fname_len) {
                    or ((str_eq:(fptr[k]),len:fname_len,lit:fname_ptr,lit_len:fname_len) == 1) {
                        offset = foff[k];
                        found = 1;
                    };
                };
                fi = fi + 1;
            };
        } or (1) {
            ls_bit64 *sn[] = st.sym_node;
            ls_bit64 s_ast = sn[struct_sym];
            ls_bit64 n_fields_lg = ast_child_count(p, s_ast);
            ls_bit64 filg = 0;
            loop (; filg < n_fields_lg ; ; ;) {
                ls_bit64 fld = ast_child(p, s_ast, filg);
                or (get_ast_kind(p, fld) == 4) {
                    ls_bit64 fl_ptr = get_ast_name_ptr(p, fld);
                    ls_bit64_size fl_len = get_ast_name_len(p, fld);
                    or (fl_len == fname_len && str_eq(fl_ptr, fl_len, fname_ptr, fname_len) == 1) {
                        found = 1;
                    };
                    or (found == 0) { offset = offset + 8; };
                };
                filg = filg + 1;
                or (found == 1) { filg = n_fields_lg; };
            };
        };
        or (found == 0) { ib.status = ib.status | IB_ERR_BUILD_MEMBER; return 0 - 1; };

        ls_bit64 addr_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_add_imm(ib, ib.current_func, addr_v, base_vreg, offset);
        ls_ir_emit_store(ib, ib.current_func, addr_v, rhs);
        return 0;
    };

    or (get_ast_kind(p, lhs_id) == 22) {
        // arr[i] = rhs：addr = base + i*8; STORE(addr, rhs)
        ls_bit64 arr_id = get_ast_child1(p, lhs_id);
        ls_bit64 idx_id = get_ast_child2(p, lhs_id);
        // 结构体数组字段：p.coords[i] = rhs —— base 是 MEMBER(19)
        or (arr_id != 0 && get_ast_kind(p, arr_id) == 19) {
            ls_bit64_symbol sm_addr = build_subscript_member(ib, lhs_id, 1);
            or (sm_addr < 0) { return 0 - 1; };
            ls_ir_emit_store(ib, ib.current_func, sm_addr, rhs);
            return 0;
        };
        // 多维数组：m[1][2] = rhs —— base 是 SUBSCRIPT(22)
        or (arr_id != 0 && get_ast_kind(p, arr_id) == 22) {
            // 剥到最内层，判断是普通数组(ident)还是结构体字段(member)
            ls_bit64 inner = arr_id;
            loop (; ; ; ;) {
                ls_bit64 ic1 = get_ast_child1(p, inner);
                or (get_ast_kind(p, ic1) == 22) { inner = ic1; };
                or (get_ast_kind(p, ic1) != 22) { loopStop; };
            };
            ls_bit64 innermost = get_ast_child1(p, inner);
            ls_bit64 ik = get_ast_kind(p, innermost);
            or (ik == 19) {
                // 结构体字段多维数组
                ls_bit64_symbol smd_addr = build_subscript_member(ib, lhs_id, 1);
                or (smd_addr < 0) { return 0 - 1; };
                ls_ir_emit_store(ib, ib.current_func, smd_addr, rhs);
                return 0;
            };
            ls_bit64_symbol md_addr = build_subscript(ib, lhs_id, 1);
            or (md_addr < 0) { return 0 - 1; };
            ls_ir_emit_store(ib, ib.current_func, md_addr, rhs);
            return 0;
        };
        or (arr_id == 0 || get_ast_kind(p, arr_id) != 26) {
            ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
            return 0 - 1;
        };
        ls_bit64 arr_name_ptr = get_ast_name_ptr(p, arr_id);
        ls_bit64_size arr_name_len = get_ast_name_len(p, arr_id);
        ls_bit64 vidxd7916 = var_lookup_idx(ib, arr_name_ptr, arr_name_len);
        or (vidxd7916 == VAR_NOT_FOUND) {
            // ★ 2026-12-09：全局数组赋值 g_gc_off[i] = rhs —— 走 build_subscript(addr_only)
            ls_bit64 gaid2 = gvar_lookup(ib, arr_name_ptr, arr_name_len);
            or (gaid2 != VAR_NOT_FOUND) {
                ls_bit64_symbol ga_addr = build_subscript(ib, lhs_id, 1);
                or (ga_addr == 0 - 1) { return 0 - 1; };
                ls_ir_emit_store(ib, ib.current_func, ga_addr, rhs);
                return 0;
            };
            ib.status = ib.status | IB_ERR_BUILD_LOOKUP;
            return 0 - 1;
        };
        ls_bit64 *vvr2[] = ib.var_vreg;
        ls_bit64 base_vregd7922 = vvr2[vidxd7916];

        ls_bit64_symbol idx_v = build_expr(ib, idx_id);
        or (idx_v < 0) {
            return 0 - 1; 
        };
        ls_bit64 eight = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, eight, 8);
        ls_bit64 off_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 7, off_v, idx_v, eight);
        ls_bit64 addr_vd7932 = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_binary(ib, ib.current_func, 5, addr_vd7932, base_vregd7922, off_v);
        ls_ir_emit_store(ib, ib.current_func, addr_vd7932, rhs);
        return 0;
    };

    or (get_ast_kind(p, lhs_id) == 21) {
        // *p = rhs：ptr = build_expr(operand); STORE(ptr, rhs)
        ls_bit64 operand_id = get_ast_child1(p, lhs_id);
        ls_bit64_symbol ptr_v = build_expr(ib, operand_id);
        or (ptr_v < 0) { return 0 - 1; };
        ls_ir_emit_store(ib, ib.current_func, ptr_v, rhs);
        return 0;
    };

    // 其他 lvalue（member / subscript / deref）S5.2 暂不支持
    ib.status = ib.status | IB_ERR_BUILD_ASSIGN;
    return 0 - 1;
}

// 返回
ls_bit64_symbol build_return:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 expr_id = get_ast_child1(p, ast_id);
    ls_bit64_symbol src = 0 - 1;
    or (expr_id != 0) {
        // ★ 2026-12-03（对齐 C build_return + build_auto_protocol_call）：
        //   return f(...) 且所有实参都无表达式（plain）→ 置 g_fsnap 让 build_call
        //   走「全实参快照」路径（区别于普通调用只快照变量）。
        or (get_ast_kind(p, expr_id) == 25) {
            ls_bit64 allp = 1;
            ls_bit64 ac = ast_child_count(p, expr_id);
            ls_bit64 ai = 0;
            loop (; ai < ac ; ; ;) {
                ls_bit64 a_id = ast_child(p, expr_id, ai);
                or (a_id != 0) {
                    ls_bit64 ak = get_ast_kind(p, a_id);
                    or (ak != 26 && ak != 27 && ak != 28
                        && ak != 30 && ak != 22
                        && ak != 19 && ak != 21
                        && ak != 33 && ak != 20) {
                        allp = 0;
                    };
                };
                ai = ai + 1;
            };
            or (allp == 1) { g_fsnap[0] = 1; };
        };
        src = build_expr(ib, expr_id);
        or (g_fsnap[0] == 1) { g_fsnap[0] = 0; };
    };

    // v2.0 @OutputEnsures 检查
    ls_bit64 fn_node = ib.current_func_node;
    or (fn_node != 0) {
        ls_bit64 frs_ens[] = p.func_req_start;
        ls_bit64 frc_ens[] = p.func_req_count;
        ls_bit64 rcp_ens[] = p.req_cond;
        ls_bit64 rip_ens[] = p.req_is_pre;
        ls_bit64 rit_ens[] = p.req_is_type_form;
        ls_bit64 rnp_ens[] = p.req_name_ptr;
        ls_bit64 rnl_ens[] = p.req_name_len;
        ls_bit64 ens_start = frs_ens[fn_node];
        ls_bit64 ens_cnt = frc_ens[fn_node];

        // 类型声明形态：把 return 表达式写入声明的返回变量
        ls_bit64 ei = 0;
        loop (; ei < ens_cnt ; ; ;) {
            ls_bit64 req_idx = ens_start + ei;
            or (rip_ens[req_idx] == 0 && rit_ens[req_idx] == 1) {
                ls_bit64 dnp = rnp_ens[req_idx];
                ls_bit64 dnl = rnl_ens[req_idx];
                ls_bit64 vi = var_lookup_idx(ib, dnp, dnl);
                /* vi 用 VAR_NOT_FOUND 判空；src 是无符号 vreg，用 != 0-1 判错误哨兵 */
                or (vi != VAR_NOT_FOUND && src != 0 - 1) {
                    ls_bit64 *vvr_ens[] = ib.var_vreg;
                    ls_bit64 dv = vvr_ens[vi];
                    /* 避免自赋值 MOV v = v（C 侧不发射） */
                    or (dv != src) {
                        ls_ir_emit_mov(ib, ib.current_func, dv, src);
                    };
                };
            };
            ei = ei + 1;
        };

        // 条件形态校验
        ei = 0;
        loop (; ei < ens_cnt ; ; ;) {
            ls_bit64 req_idxd8021 = ens_start + ei;
            or (rip_ens[req_idxd8021] == 0 && rit_ens[req_idxd8021] == 0) {
                ls_bit64 cond_ast = rcp_ens[req_idxd8021];
                or (cond_ast != 0) {
                    ls_bit64_symbol cond_v = build_expr(ib, cond_ast);
                    or (cond_v >= 0) {
                        ls_bit64 label_ok = ls_ir_new_label(ib, ib.current_func);
                        ls_ir_emit_jump_if(ib, ib.current_func, cond_v, label_ok);

                        ls_bit64 zero = ls_ir_new_vreg(ib, ib.current_func);
                        ls_ir_emit_mov_imm(ib, ib.current_func, zero, 0);
                        ls_ir_emit_ret(ib, ib.current_func, zero);

                        ls_ir_emit_label(ib, ib.current_func, label_ok);
                    };
                };
            };
            ei = ei + 1;
        };
    };

    ls_ir_emit_ret(ib, ib.current_func, src);
    return 0;
}

// if / else
ls_bit64_symbol build_if:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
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
ls_bit64_symbol build_for:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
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
    ls_bit64 extra_id = get_ast_child5(p, ast_id);   // 第 4 段表达式（Bug 1 修复：原来错取 ast_int）
    ls_bit64 extra_kind = 3;                          // 默认 = 无 extra
    or (extra_id != 0) {
        ls_bit64 ek = get_ast_kind(p, extra_id);
        or (ek == 27) {
            ls_bit64 ev = get_ast_int(p, extra_id);
            or (ev != 0) { extra_kind = 1; };   // 常量真
            or (ev == 0) { extra_kind = 0; };   // 常量假
        };
        or (ek == 26) {
            ls_bit64 en_ptr = get_ast_name_ptr(p, extra_id);
            ls_bit64_size en_len = get_ast_name_len(p, extra_id);
            ls_bit64 _lt = as_lit("LS_TRUE");
            or (str_eq(en_ptr, en_len, _lt, 7) == 1)    { extra_kind = 1; };
            ls_bit64 _lt2 = as_lit("LS_FALSE");
            or (str_eq(en_ptr, en_len, _lt2, 8) == 1)   { extra_kind = 0; };
            ls_bit64 _lt3 = as_lit("LS_UNKNOWN");
            or (str_eq(en_ptr, en_len, _lt3, 10) == 1) { extra_kind = 1; };
            or (extra_kind == 3) { extra_kind = 2; };   // 普通变量，暂不支持
        };
        or (ek != 27 && ek != 26) { extra_kind = 2; };
    };

    // extra_kind == 2：变量 / 其它表达式，暂不支持
    or (extra_kind == 2) {
        ib.status = ib.status | IB_ERR_BUILD_STMT;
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
ls_bit64_symbol build_or_chain:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;

    // S8.11：可分派的链走 switch 态（与 C 版 ir_builder.c 逐项对齐）
    ls_bit64 ch_flags = get_ast_flags(p, ast_id);
    or (ch_flags >= 256) {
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
            // ★ 2026-12-03 对齐 C：条件结果先快照，防后续赋值污染
            cond = snapshot_value(ib, cond);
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

// 十进制整数 → 缓冲区（返回长度）。用于 CASE 的比较常量文本。
ls_bit64 ir_sw_int_to_dec:(ls_bit64)buf,cap:(ls_bit64)cap,v:(ls_bit64)v{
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
ls_bit64_symbol build_or_chain_switch:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 l_end = ls_ir_new_label(ib, ib.current_func);

    ls_bit64 n = ast_child_count(p, ast_id);

    // 全部臂常量相同 → 分派只会选中第 0 臂
    ls_bit64 all_same = 1;
    ls_bit64 b0 = ast_child(p, ast_id, 0);
    ls_bit64 _b0c1 = get_ast_child1(p, b0);
    ls_bit64 c0 = get_ast_child2(p, _b0c1);
    ls_bit64 k0 = get_ast_int(p, c0);
    ls_bit64 i = 1;
    loop (; i < n ; ; ;) {
        ls_bit64 bi = ast_child(p, ast_id, i);
        ls_bit64 _bi1 = get_ast_child1(p, bi);
        ls_bit64 _bi2 = get_ast_child2(p, _bi1);
        ls_bit64 ki = get_ast_int(p, _bi2);
        or (ki != k0) { all_same = 0; i = n; };
        or (ki == k0) { i = i + 1; };
    };
    or (all_same == 1) { n = 1; };

    // 1. 被分派的值
    ls_bit64 b0b = ast_child(p, ast_id, 0);
    ls_bit64 cond0 = get_ast_child1(p, b0b);
    ls_bit64 sel_id = get_ast_child1(p, cond0);
    ls_bit64_symbol sel = build_expr(ib, sel_id);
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
    ls_bit64 sw_idx = ls_ir_emit(ib, ib.current_func, 43);
    IrInstSoA *is = ib.insts;
    ls_bit64 *src1_arr[] = is.src1;
    src1_arr[sw_idx] = sel;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bid8296 = ast_child(p, ast_id, i);
        ls_bit64 _bi1d8297 = get_ast_child1(p, bid8296);
        ls_bit64 _bi2d8298 = get_ast_child2(p, _bi1d8297);
        ls_bit64 kid8299 = get_ast_int(p, _bi2d8298);
        ls_bit64 case_idx = ls_ir_emit(ib, ib.current_func, 44);
        ls_bit64 *imm_arr[] = is.imm;
        ls_bit64 *lp_arr[] = is.label_ptr;
        ls_bit64 *ll_arr[] = is.label_len;
        imm_arr[case_idx] = body_labels[i];
        ls_mem *buf = ls_alloc(32);
        ls_bit64 *bp[] = buf;
        ls_bit64 _bpv = bp;
        ls_bit64 len = ir_sw_int_to_dec(_bpv, 32, kid8299);
        lp_arr[case_idx] = buf;
        ll_arr[case_idx] = len;
        i = i + 1;
    };

    ls_bit64 def_idx = ls_ir_emit(ib, ib.current_func, 45);
    ls_bit64 *imm_arr2[] = is.imm;
    imm_arr2[def_idx] = l_rest;
    ls_ir_emit(ib, ib.current_func, 46);

    // 4. 各臂 body
    ls_bit64 saved_or_end = ib.or_chain_end_label;
    ls_bit64 saved_next = ib.or_chain_next_label;
    ib.or_chain_end_label = l_end;

    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 bid8325 = ast_child(p, ast_id, i);
        ls_bit64 body_id = get_ast_child2(p, bid8325);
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

// 语句分发
// ============================================================
// v3.1 三种契约：IR 构建（对齐 C 侧 ir_builder.c）
// ============================================================

// 单字节读（内存 → 整数）
ls_bit64 ir_ld1:(ls_bit64)p{
    ls_bit64 *b[] = p;
    ls_bit64 v = b[0];
    return v & 255;
}

// 单字节写（整数 → 内存）
ls_bit64 ir_st1:(ls_bit64)p,v:(ls_bit64)v{
    ls_bit64 tmp = v & 255;
    ls_bit64 sp = &tmp;
    ls_bit64 _d = p;
    ls_bit64 _s = sp;
    ls_bit64 _n = 1;
    ls_memcpy(_d, _s, _n);
    return 0;
}

// 谓词文本（诊断用）：返回 (ptr, len)，ptr 指向 ls_alloc 的缓冲
ls_bit64 cond_text_buf:(Parser*)p,n:(ls_bit64)n,out:(ls_bit64)out,cap:(ls_bit64)cap{
    or (n == 0 || cap <= 1) { return 0; };
    ls_bit64 k = get_ast_kind(p, n);

    or (k == 26) {
        ls_bit64 np = get_ast_name_ptr(p, n);
        ls_bit64 l = get_ast_name_len(p, n);
        ls_bit64 i = 0;
        loop (; i < l && i < cap - 1 ; ; ;) {
            ls_bit64 _ch = ir_ld1(np + i);
            ir_st1(out + i, _ch);
            i = i + 1;
        };
        ir_st1(out + i, 0);
        return i;
    };

    or (k == 27) {
        // 十进制（含负号）
        ls_bit64_symbol sv = get_ast_int(p, n);
        ls_bit64 w = 0;
        ls_bit64 neg = 0;
        or (sv < 0) { neg = 1; sv = 0 - sv; };
        ls_bit64 digs = 0;
        ls_bit64 tmp = sv;
        or (tmp == 0) { digs = 1; };
        loop (; tmp > 0 ; ; ;) { digs = digs + 1; tmp = tmp / 10; };
        or (neg == 1) { ir_st1(out + w, 45); w = w + 1; };   /* '-' */
        ls_bit64 d = digs;
        loop (; d > 0 ; ; ;) {
            ls_bit64 pw = 1;
            ls_bit64 e = 1;
            loop (; e < d ; ; ;) { pw = pw * 10; e = e + 1; };
            ir_st1(out + w, 48 + ((sv / pw) % 10));
            w = w + 1;
            d = d - 1;
        };
        ir_st1(out + w, 0);
        return w;
    };

    or (k == 23) {
        ls_bit64 lb = ls_alloc(64);
        ls_bit64 rb = ls_alloc(64);
        ls_bit64 _c1 = get_ast_child1(p, n);
        ls_bit64 ll = cond_text_buf(p, _c1, lb, 64);
        ls_bit64 _c2 = get_ast_child2(p, n);
        ls_bit64 rl = cond_text_buf(p, _c2, rb, 64);

        ls_bit64 op = get_ast_op(p, n);
        ls_bit64 o1 = 63;
        ls_bit64 o2 = 0;
        or (op == 16) { o1 = 61; o2 = 61; };   /* == */
        or (op == 17) { o1 = 33; o2 = 61; };   /* != */
        or (op == 18) { o1 = 60; o2 = 0; };    /* <  */
        or (op == 19) { o1 = 62; o2 = 0; };    /* >  */
        or (op == 20) { o1 = 60; o2 = 61; };   /* <= */
        or (op == 21) { o1 = 62; o2 = 61; };   /* >= */

        ls_bit64 wd8425 = 0;
        ir_st1(out + wd8425, 40); wd8425 = wd8425 + 1;       /* '(' */
        ls_bit64 id8427 = 0;
        loop (; id8427 < ll ; ; ;) { ls_bit64 _ld = ir_ld1(lb + id8427);
        ir_st1(out + wd8425, _ld); wd8425 = wd8425 + 1; id8427 = id8427 + 1; };
        ir_st1(out + wd8425, 32); wd8425 = wd8425 + 1;       /* ' ' */
        ir_st1(out + wd8425, o1); wd8425 = wd8425 + 1;
        or (o2 != 0) { ir_st1(out + wd8425, o2); wd8425 = wd8425 + 1; };
        ir_st1(out + wd8425, 32); wd8425 = wd8425 + 1;
        id8427 = 0;
        loop (; id8427 < rl ; ; ;) { ls_bit64 _ldd8435 = ir_ld1(rb + id8427);
        ir_st1(out + wd8425, _ldd8435); wd8425 = wd8425 + 1; id8427 = id8427 + 1; };
        ir_st1(out + wd8425, 41); wd8425 = wd8425 + 1;       /* ')' */
        ir_st1(out + wd8425, 0);
        return wd8425;
    };

    // 其它：输出 "expr"
    ir_st1(out, 101);
    ir_st1(out + 1, 120);
    ir_st1(out + 2, 112);
    ir_st1(out + 3, 114);
    ir_st1(out + 4, 0);
    return 4;
}

// 返回契约 return @(P);
//   ★ 爸爸 2026-11-11 19:26 定：条件成立返回被检查值（谓词 lhs），不成立返回 0
ls_bit64_symbol build_return_contract_ir:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 cond = get_ast_child1(p, ast_id);
    or (cond == 0) { return 0 - 1; };

    // 谓词文本（守卫失败时的报错消息用）
    ls_bit64 tb = ls_alloc(160);
    ls_bit64 tl = cond_text_buf(p, cond, tb, 160);

    // 1) 先求「成功时返回的值」= 谓词 lhs
    ls_bit64_symbol ret_v = 0 - 1;
    or (get_ast_kind(p, cond) == 23) {
        ls_bit64 _rc1 = get_ast_child1(p, cond);
        ret_v = build_expr(ib, _rc1);
    };
    or (ret_v < 0) {
        ret_v = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, ret_v, 1);
    };

    // 2) 求谓词
    ls_bit64_symbol cond_v = build_expr(ib, cond);
    or (cond_v < 0) { return 0 - 1; };

    // 3) 失败时返回 0（imm = 0 的 vreg）
    ls_bit64 zero_v = ls_ir_new_vreg(ib, ib.current_func);
    ls_ir_emit_mov_imm(ib, ib.current_func, zero_v, 0);
    ls_ir_emit_contract_check(ib, ib.current_func, cond_v, 0, tb, tl, zero_v);

    // 4) 返回
    ls_ir_emit_ret(ib, ib.current_func, ret_v);
    return 0;
}

// 变量契约 T x = @(P)(E);
//   ★ 顺序铁律：alloc → scope_push → 求 E 写回 → 求 P → 守卫（失败 exit(1)）
ls_bit64_symbol build_var_contract_ir:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    Parser *p = ib.p;
    ls_bit64 cond = get_ast_child1(p, ast_id);
    ls_bit64 init = get_ast_child2(p, ast_id);
    or (cond == 0) { return 0 - 1; };

    // 求初始值
    ls_bit64_symbol src = 0 - 1;
    or (init != 0) { src = build_expr(ib, init); };
    or (src < 0) {
        src = ls_ir_new_vreg(ib, ib.current_func);
        ls_ir_emit_mov_imm(ib, ib.current_func, src, 0);
    };

    // 谓词文本
    ls_bit64 tb = ls_alloc(160);
    ls_bit64 tl = cond_text_buf(p, cond, tb, 160);

    // 求谓词（此时变量已在 scope 里）
    ls_bit64_symbol cond_v = build_expr(ib, cond);
    or (cond_v < 0) { return 0 - 1; };

    // 守卫：失败 exit(1)（imm 最高位置 1 = 负数标记，与 codegen 约定一致）
    ls_ir_emit_contract_check(ib, ib.current_func, cond_v, src, tb, tl, 0 - 1);
    return src;
}

ls_bit64_symbol build_stmt:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0; };
    Parser *p = ib.p;
    ls_bit64 kind = get_ast_kind(p, ast_id);

    or (kind == 6)     { return build_block(ib, ast_id); };
    or (kind == 4)  { return build_var_decl(ib, ast_id); };
    or (kind == 12)    { return build_assign(ib, ast_id); };
    or (kind == 7)    { return build_return(ib, ast_id); };
    or (kind == 8)        { return build_if(ib, ast_id); };
    or (kind == 9)       { return build_for(ib, ast_id); };
    or (kind == 10)  { return build_or_chain(ib, ast_id); };
    or (kind == 13) {
        ls_bit64 e = get_ast_child1(p, ast_id);
        or (e != 0 && get_ast_kind(p, e) == 12) {
            return build_assign(ib, e);
        };
        build_expr(ib, e);
        return 0;
    };
    or (kind == 35) { return build_return_contract_ir(ib, ast_id); };
    or (kind == 36) {
        ls_bit64 nm = get_ast_name_ptr(p, ast_id);
        ls_bit64 nl = get_ast_name_len(p, ast_id);
        return build_var_contract_ir(ib, ast_id, nm, nl);
    };
    or (kind == 14) {
        or (ib.loop_end_label >= 0 && ib.loop_end_label < 65535) {
            ls_ir_emit_jump(ib, ib.current_func, ib.loop_end_label);
        };
        return 0;
    };
    or (kind == 15) {
        or (ib.or_chain_next_label >= 0 && ib.or_chain_next_label < 65535) {
            ls_ir_emit_jump(ib, ib.current_func, ib.or_chain_next_label);
        };
        return 0;
    };
    return 0;
}

// 函数
ls_bit64_symbol build_func:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{
    or (ast_id == 0) { return 0 - 1; };
    Parser *_pg = ib.p;
    or (ast_id >= _pg.ast_count) { return 0 - 1; };
    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64_size name_len = get_ast_name_len(p, ast_id);
    ls_bit64 ret_type = get_ast_child3(p, ast_id);
    ls_bit64 body = get_ast_child2(p, ast_id);

    // 函数标志
    ls_bit64 flags = get_ast_flags(p, ast_id);
    or ((flags & 2) != 0) { return 0; };
    or ((flags & 4) != 0) { return 0; };

    ls_bit64 n_params = 0;
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 c = ast_child(p, ast_id, i);
        or (get_ast_kind(p, c) == 5) { n_params = n_params + 1; };
        i = i + 1;
    };

    ls_bit64 fid = ir_func_create(ib, name_ptr, name_len, n_params);
    // ★ 模块构造器：open ls_void f 零参（对齐自举版 ir.ls）
    or ((flags & AST_FLAG_FUNC_IS_OPEN) != 0 && n_params == 0) {
        or (ret_type != 0 && get_ast_kind(p, ret_type) == 29) {
            ls_bit64 ct_np = get_ast_name_ptr(p, ret_type);
            ls_bit64 ct_nl = get_ast_name_len(p, ret_type);
            ls_bit64 _lvo = as_lit("ls_void");
            ls_bit64 feq = str_eq:sp:ct_np,len:7,lit:_lvo,lit_len:7;
            or (ct_nl == 7 && feq == 1) {
                IrFuncSoA *cfs = ib.funcs;
                ls_bit64 *cict[] = cfs.is_ctor;
                cict[fid] = 1;
            };
        };
    };
    ib.current_func = fid;
    ib.current_func_node = ast_id;
    ib.n_vars = 0;   // 每函数重置变量绑定表（对齐 C 每函数独立 VarScope；否则跨函数 vreg 编号碰撞致 var_is_alias 误判）
    // 每个函数独立一份 alias 白名单（对齐 C：alias 挂在 VarScope 上，按函数重建）
    ib.alias_n = 0;
    ib.n_alias_scopes = 0;

    // 函数 scope
    scope_push(ib);

    // 参数插 SymTab + var_map
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 cd8592 = ast_child(p, ast_id, i);
        or (get_ast_kind(p, cd8592) == 5) {
            ls_bit64 pname_ptr = get_ast_name_ptr(p, cd8592);
            ls_bit64_size pname_len = get_ast_name_len(p, cd8592);
            ls_bit64 ptype = get_ast_child1(p, cd8592);
            ls_bit64 pv = ls_ir_new_vreg(ib, fid);
            ls_bit64 p_is_ptr = 0;
            or (ptype != 0 && get_ast_kind(p, ptype) == 29) {
                ls_bit64 pf = get_ast_flags(p, ptype);
                or ((pf & 15) > 0){p_is_ptr = 1;};
                // ★ 浮点参数
                ls_bit64 tn_ptr = get_ast_name_ptr(p, ptype);
                ls_bit64_size tn_len = get_ast_name_len(p, ptype);
                ls_bit64 _lt = as_lit("ls_bit1_bit8_bit23");
                ls_bit64 _lt2 = as_lit("ls_bit1_bit11_bit52");
                ls_bit64 _lt3 = as_lit("ls_bit64_bit64");
                or (str_eq(tn_ptr, tn_len, _lt, 18) == 1 || str_eq(tn_ptr, tn_len, _lt, 19) == 1 || str_eq(tn_ptr, tn_len, _lt, 14) == 1) {
                    vreg_set_float(ib, fid, pv);
                };
            };
            ls_bit64 pidx = var_insert(ib, pname_ptr, pname_len, pv, p_is_ptr);
            ls_bit64 *vpm[] = ib.var_is_param;
            vpm[pidx] = 1;
            // 参数类型若是结构体 → 记 struct_sym（供 build_member 算偏移；对齐 C 版）
            or (ptype != 0 && get_ast_kind(p, ptype) == 29) {
                ls_bit64 psn_ptr = get_ast_name_ptr(p, ptype);
                ls_bit64_size psn_len = get_ast_name_len(p, ptype);
                SymTab *pst = ib.st;
                or (pst != 0) {
                    ls_bit64_symbol psj = symtab_lookup_global(pst, psn_ptr, psn_len);
                    or (psj < pst.n_syms) {
                        ls_bit64 *psk[] = pst.sym_kind;
                        or (psk[psj] == 4) {
                            // ★ 2026-12-09 跨模块：优先用预计算字段布局判定结构体
                            ls_bit64 *ptnf[] = pst.sym_n_fields;
                            ls_bit64 pnf_pre = ptnf[psj];
                            ls_bit64 psn = 0;
                            ls_bit64 is_struct_param = 0;
                            or (pnf_pre > 0) {
                                is_struct_param = 1;
                            } or (1) {
                                ls_bit64 *psnode[] = pst.sym_node;
                                psn = psnode[psj];
                                or (psn != 0 && get_ast_kind(p, psn) == 16) {
                                    is_struct_param = 1;
                                };
                            };
                            or (is_struct_param == 1) {
                                var_set_struct(ib, pidx, psj);
                                // ★ struct 实体形参（非指针）= 值拷贝（对齐 C §4.11）：
                                //   形参 vreg 装的是「调用方传入的结构体块首地址」，
                                //   这里另开 struct_size 字节本地块，函数开头 COPY_N 进来，
                                //   再把变量绑定改成「装本地块首地址的 holder」槽。
                                or (p_is_ptr == 0) {
                                    ls_bit64 ssz = pnf_pre * 8;
                                    or (pnf_pre == 0 && psn != 0) {
                                        ls_bit64 snf = ast_child_count(p, psn);
                                        ls_bit64 sfi = 0;
                                        loop (; sfi < snf ; ; ;) {
                                            ls_bit64 sfld = ast_child(p, psn, sfi);
                                            or (get_ast_kind(p, sfld) == 4) { ssz = ssz + 8; };
                                            sfi = sfi + 1;
                                        };
                                    };
                                    or (ssz > 0) {
                                        ls_bit64 local_block = ls_ir_new_vreg(ib, fid);
                                        ls_ir_set_vreg_size(ib, fid, local_block, ssz);
                                        ls_ir_emit_copy_n(ib, fid, local_block, pv, ssz);
                                        ls_bit64 holder = ls_ir_new_vreg(ib, fid);
                                        ls_ir_emit_addr(ib, fid, holder, local_block);
                                        // 变量绑定改为 holder（存本地块首地址的槽）
                                        ls_bit64 *vvr2[] = ib.var_vreg;
                                        vvr2[pidx] = holder;
                                        ls_bit64 *vsb3[] = ib.var_struct_block;
                                        vsb3[pidx] = local_block;
                                    };
                                };
                            };
                        };
                    };
                };
            };
        };
        i = i + 1;
    };

    // v3.1：不再自动补指针/结构体参数契约（对齐 C 侧：不自动补）



    // v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除，
    // 不再生成入口守卫变量 / 类型声明局部变量。

    // 函数体
    or (body != 0) { build_block(ib, body); };

    // 末尾补 return
    ls_bit64 fn_tail_ptr = 0;
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnt[] = fs.tail;
    fn_tail_ptr = fnt[fid];

    ls_bit64 need_ret = 1;
    or (fn_tail_ptr != 0) {
        IrInstSoA *is = ib.insts;
        ls_bit64 *op_arr[] = is.op;
        or (op_arr[fn_tail_ptr] == 41) { need_ret = 0; };
    };
    or (need_ret == 1) {
        ls_bit64 is_void_ret = 0;
        or (ret_type != 0 && get_ast_kind(p, ret_type) == 29) {
            ls_bit64 tn_ptrd8644 = get_ast_name_ptr(p, ret_type);
            ls_bit64 tn_lend8645 = get_ast_name_len(p, ret_type);
            ls_bit64 _lt4 = as_lit("void");
            or (str_eq(tn_ptrd8644, tn_lend8645, _lt4, 4) == 1) { is_void_ret = 1; };
            ls_bit64 _lt5 = as_lit("ls_void");
            or (str_eq(tn_ptrd8644, tn_lend8645, _lt5, 7) == 1) { is_void_ret = 1; };
        };
        or (is_void_ret == 0) {
            ls_bit64 zero = ls_ir_new_vreg(ib, fid);
            ls_ir_emit_mov_imm(ib, fid, zero, 0);
        };
        ls_ir_emit_ret(ib, fid, 0 - 1);
    };

    scope_pop(ib);
    ib.current_func = 65535;
    ib.current_func_node = 0;
    return 0;
}

// 模块
open ls_bit64_symbol build_module:(IrBuilder*)ib,ast_id:(ls_bit64)ast_id{

    Parser *p = ib.p;
    ls_bit64 name_ptr = get_ast_name_ptr(p, ast_id);
    ls_bit64_size name_len = get_ast_name_len(p, ast_id);

    ls_bit64 mid = ir_module_create(ib, name_ptr, name_len);

    // S5.3: 先扫所有类型声明，插 SymTab（全局 scope）
    symtab_push_scope(ib.st);

    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl = ast_child(p, ast_id, i);
        ls_bit64 dk = get_ast_kind(p, decl);
        or (dk == 16) {
            ls_bit64 dn_ptr = get_ast_name_ptr(p, decl);
            ls_bit64_size dn_len = get_ast_name_len(p, decl);
            ls_bit64 sdx = symtab_insert(ib.st, 4, dn_ptr, dn_len, decl, 0, 0, 0);
            // ★ 2026-12-09 跨模块：IR 的 SymTab 也要预计算字段布局
            struct_compute_layout(ib.st, p, decl, sdx);
        };
        or (dk == 18) {
            ls_bit64 dn_ptrd8687 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_lend8688 = get_ast_name_len(p, decl);
            symtab_insert(ib.st, 4, dn_ptrd8687, dn_lend8688, decl, 0, 0, 0);
        };
        or (dk == 17) {
            ls_bit64 dn_ptrd8692 = get_ast_name_ptr(p, decl);
            ls_bit64 dn_lend8693 = get_ast_name_len(p, decl);
            symtab_insert(ib.st, 4, dn_ptrd8692, dn_lend8693, decl, 0, 0, 0);
        };
        // 函数入表（build_call 查返回类型判断浮点 ABI 需要）
        or (dk == 3) {
            ls_bit64 fn_ptr = get_ast_name_ptr(p, decl);
            ls_bit64_size fn_len = get_ast_name_len(p, decl);
            symtab_insert(ib.st, 3, fn_ptr, fn_len, decl, 0, 0, 0);
        };
        // 模块级 const：折叠成 SYM_CONST，供 build_ident 直接 MOV 立即数
        // （对齐 C 版：sema 填 symtab → build_ident 查 SYM_CONST 折叠）
        or (dk == 4) {
            ls_bit64 cfl = get_ast_flags(p, decl);
            or ((cfl & 1) == 1) {
                ls_bit64 cinit = get_ast_child2(p, decl);
                or (cinit != 0 && get_ast_kind(p, cinit) == 27) {
                    ls_bit64 cv = get_ast_int(p, cinit);
                    ls_bit64 cn_ptr = get_ast_name_ptr(p, decl);
                    ls_bit64_size cn_len = get_ast_name_len(p, decl);
                    symtab_insert(ib.st, 5, cn_ptr, cn_len, decl, 0, cv, 1);
                };
            };
            // ★ 2026-12-08：模块级变量（全局，非 const 或初值非整型字面量）→ gvar 表 + SymTab(VAR)
            //   模块下面直接挂的 VAR_DECL = 全局变量。查类型判断浮点/指针，登记进 gvar。
            ls_bit64 gn_ptr = get_ast_name_ptr(p, decl);
            ls_bit64_size gn_len = get_ast_name_len(p, decl);
            ls_bit64 gtype = get_ast_child1(p, decl);
            ls_bit64 g_is_float = 0;
            ls_bit64 g_is_ptr = 0;
            // 计算该全局变量在 .bss 的字节数：数组=元素数×8，标量/指针=8
            //   ★ 2026-12-11：原 codegen 一律 .zero 8，导致模块级数组只分 8 字节 →
            //     g_gc_off[512] 之类越界写坏邻居全局（BUG2 根因）
            ls_bit64 g_bytes = 8;
            or (gtype != 0 && get_ast_kind(p, gtype) == 29) {
                ls_bit64 gt_ptr = get_ast_name_ptr(p, gtype);
                ls_bit64_size gt_len = get_ast_name_len(p, gtype);
                ls_bit64 _gf1 = as_lit("ls_bit1_bit8_bit23");
                ls_bit64 _gf2 = as_lit("ls_bit1_bit11_bit52");
                or (str_eq(gt_ptr, gt_len, _gf1, 17) == 1 ||
                    str_eq(gt_ptr, gt_len, _gf2, 18) == 1) {
                    g_is_float = 1;
                };
                ls_bit64 gfl = get_ast_flags(p, gtype);
                or ((gfl & 15) > 0) { g_is_ptr = 1; };
                // 数组：ast_get_array_size 给元素数（>0）；动态数组(-1)/非数组(0) 按标量 8
                ls_bit64 g_asz = ast_get_array_size(p, gtype);
                or (g_asz > 0) { g_bytes = g_asz * 8; };
            };
            ls_bit64 g_is_const = 0;
            or ((cfl & 1) == 1) { g_is_const = 1; };
            or (gtype != 0 && get_ast_kind(p, gtype) == 29) {
                ls_bit64 gcf = get_ast_flags(p, gtype);
                or ((gcf & 16) > 0) { g_is_const = 1; };
            };
            ls_bit64 g_init = get_ast_child2(p, decl);
            or (g_is_const == 0 || g_init == 0 || get_ast_kind(p, g_init) != 27) {
                gvar_insert(ib, gn_ptr, gn_len, g_is_float, g_is_ptr, g_bytes);
                symtab_insert(ib.st, 1, gn_ptr, gn_len, decl, 0, 0, 0);
            };
        };
        // 枚举值：每个成员插成 SYM_CONST（对齐 sema 把 enum 成员折叠成字面量）
        or (dk == 17) {
            ls_bit64 nem = ast_child_count(p, decl);
            ls_bit64 emi = 0;
            loop (; emi < nem ; ; ;) {
                ls_bit64 em = ast_child(p, decl, emi);
                ls_bit64 emn_ptr = get_ast_name_ptr(p, em);
                ls_bit64_size emn_len = get_ast_name_len(p, em);
                ls_bit64 emv = get_ast_int(p, em);
                symtab_insert(ib.st, 5, emn_ptr, emn_len, em, 0, emv, 1);
                emi = emi + 1;
            };
        };
        i = i + 1;
    };


    // 再 build_func
    i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decld8709 = ast_child(p, ast_id, i);
        or (get_ast_kind(p, decld8709) == 3) {
            IrFuncSoA *fs_before = ib.funcs;
            ls_bit64 n_before = fs_before.n_funcs;
            build_func(ib, decld8709);

            IrFuncSoA *fs_after = ib.funcs;
            ls_bit64 n_after = fs_after.n_funcs;
            or (n_after > n_before) {
                ls_ir_module_add_func(ib, mid, n_before);
            };
        };
        i = i + 1;
    };

    // ★ 2026-12-09：与开头 symtab_push_scope 对称 pop。
    //   否则每个模块 build 后 cur_depth 累加，后续模块的 enum/const 符号
    //   落到 scope != 0，symtab_lookup_global（只查 scope 0）找不到 →
    //   import 多个模块后 TOK_/AST_ 枚举值跨模块不可见（IB_ERR_BUILD_IDENT）。
    symtab_pop_scope(ib.st);

    return mid;
}

// ============================================================
// S5.1.3: op 名表（43 项，逐项和 C 版 ir.c 的 op_names[] 对齐）
// 连山字符串 = ptr + len，所以拆 ptr / len 两个函数
// ============================================================

ls_bit64 ls_ir_op_name_ptr:(ls_bit64)op{
    or (op == 0)  { return "NOP"; };
    or (op == 1)  { return "MOV"; };
    or (op == 2)  { return "LOAD"; };
    or (op == 3)  { return "STORE"; };
    or (op == 4)  { return "ADDR"; };
    or (op == 5)  { return "ADD"; };
    or (op == 6)  { return "SUB"; };
    or (op == 7)  { return "MUL"; };
    or (op == 8)  { return "DIV"; };
    or (op == 9)  { return "MOD"; };
    or (op == 10) { return "NEG"; };
    or (op == 11) { return "MOV_F"; };
    or (op == 12) { return "ADD_F"; };
    or (op == 13) { return "SUB_F"; };
    or (op == 14) { return "MUL_F"; };
    or (op == 15) { return "DIV_F"; };
    or (op == 16) { return "F2I"; };
    or (op == 17) { return "CMP_EQ_F"; };
    or (op == 18) { return "CMP_NE_F"; };
    or (op == 19) { return "CMP_LT_F"; };
    or (op == 20) { return "CMP_GT_F"; };
    or (op == 21) { return "CMP_LE_F"; };
    or (op == 22) { return "CMP_GE_F"; };
    or (op == 23) { return "AND"; };
    or (op == 24) { return "OR"; };
    or (op == 25) { return "XOR"; };
    or (op == 26) { return "NOT"; };
    or (op == 27) { return "SHL"; };
    or (op == 28) { return "SHR"; };
    or (op == 29) { return "CMP_EQ"; };
    or (op == 30) { return "CMP_NE"; };
    or (op == 31) { return "CMP_LT"; };
    or (op == 32) { return "CMP_GT"; };
    or (op == 33) { return "CMP_LE"; };
    or (op == 34) { return "CMP_GE"; };
    or (op == 35) { return "LABEL"; };
    or (op == 36) { return "JUMP"; };
    or (op == 37) { return "JUMP_IF"; };
    or (op == 38) { return "JUMP_IF_NOT"; };
    or (op == 39) { return "PARAM"; };
    or (op == 40) { return "CALL"; };
    or (op == 41) { return "RET"; };
    or (op == 42) { return "STR"; };
    or (op == 43) { return "SWITCH"; };
    or (op == 44) { return "CASE"; };
    or (op == 45) { return "DEFAULT"; };
    or (op == 46) { return "END_SWITCH"; };
    or (op == 47) { return "GLOBAL"; };
    or (op == 48) { return "I2F"; };
    or (op == 49) { return "TRUNC"; };
    or (op == 50) { return "CONTRACT_CHECK"; };
    or (op == 54) { return "COPY_N"; };
    return "UNKNOWN";
}

ls_bit64_size ls_ir_op_name_len:(ls_bit64)op{
    or (op == 0)  { return 3; };    // NOP
    or (op == 1)  { return 3; };    // MOV
    or (op == 2)  { return 4; };    // LOAD
    or (op == 3)  { return 5; };    // STORE
    or (op == 4)  { return 4; };    // ADDR
    or (op == 5)  { return 3; };    // ADD
    or (op == 6)  { return 3; };    // SUB
    or (op == 7)  { return 3; };    // MUL
    or (op == 8)  { return 3; };    // DIV
    or (op == 9)  { return 3; };    // MOD
    or (op == 10) { return 3; };    // NEG
    or (op == 11) { return 5; };    // MOV_F
    or (op == 12) { return 5; };    // ADD_F
    or (op == 13) { return 5; };    // SUB_F
    or (op == 14) { return 5; };    // MUL_F
    or (op == 15) { return 5; };    // DIV_F
    or (op == 16) { return 3; };    // F2I
    or (op == 17) { return 8; };    // CMP_EQ_F
    or (op == 18) { return 8; };    // CMP_NE_F
    or (op == 19) { return 8; };    // CMP_LT_F
    or (op == 20) { return 8; };    // CMP_GT_F
    or (op == 21) { return 8; };    // CMP_LE_F
    or (op == 22) { return 8; };    // CMP_GE_F
    or (op == 23) { return 3; };    // AND
    or (op == 24) { return 2; };    // OR
    or (op == 25) { return 3; };    // XOR
    or (op == 26) { return 3; };    // NOT
    or (op == 27) { return 3; };    // SHL
    or (op == 28) { return 3; };    // SHR
    or (op == 29) { return 6; };    // CMP_EQ
    or (op == 30) { return 6; };    // CMP_NE
    or (op == 31) { return 6; };    // CMP_LT
    or (op == 32) { return 6; };    // CMP_GT
    or (op == 33) { return 6; };    // CMP_LE
    or (op == 34) { return 6; };    // CMP_GE
    or (op == 35) { return 5; };    // LABEL
    or (op == 36) { return 4; };    // JUMP
    or (op == 37) { return 7; };    // JUMP_IF
    or (op == 38) { return 11; };   // JUMP_IF_NOT
    or (op == 39) { return 5; };    // PARAM
    or (op == 40) { return 4; };    // CALL
    or (op == 41) { return 3; };    // RET
    or (op == 42) { return 3; };    // STR
    or (op == 43) { return 6; };    // SWITCH
    or (op == 44) { return 4; };    // CASE
    or (op == 45) { return 7; };    // DEFAULT
    or (op == 46) { return 10; };   // END_SWITCH
    or (op == 47) { return 6; };    // GLOBAL
    or (op == 48) { return 3; };    // I2F
    or (op == 49) { return 5; };    // TRUNC
    or (op == 50) { return 14; };   // CONTRACT_CHECK
    or (op == 54) { return 6; };    // COPY_N
    return 7;                        // UNKNOWN
}

// 输出 n 个空格（模拟 fprintf("%-12s") 的右填充）
ls_bit64 ls_ir_dump_pad:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_emit_print_str(" ");
        i = i + 1;
    };
    return 0;
}

// 输出整数（含负数，dst/src1/src2 可能是 -1）
ls_bit64 ls_ir_dump_int:(ls_bit64)x{
    or (x < 0) {
        ls_emit_print_str("-");
        ls_print_int(0 - x);
        return 0;
    };
    ls_print_int(x);
    return 0;
}

// 单条指令 dump（照 C 版 ls_ir_inst_dump + 补 default 分支）
ls_bit64 ls_ir_inst_dump:(IrBuilder*)ib,inst_idx:(ls_bit64)inst_idx{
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
    ls_bit64 dst      = dst_arr[inst_idx];
    // ⚠️ src1/src2 判「无」用 == BUILD_ERR（哨兵）；imm 不是哨兵（0 是合法立即数）
    ls_bit64 src1           = src1_arr[inst_idx];
    ls_bit64 src2           = src2_arr[inst_idx];
    // ⚠️ imm 保持 ls_bit64_symbol（不随 dst/src1/src2 改 ls_bit64）：
    // 1. imm 不是哨兵字段（ls_ir_inst_new 里 imm[idx] = 0，不是 BUILD_ERR）
    // 2. imm 存整数立即数，可能为负（MOV v, -1 的 imm = 2^64-1）。
    //    保持有符号，未来修 ls_ir_dump_int 时才能正确显示 -1。
    // 3. 本轮只换哨兵协议（0-1 → BUILD_ERR），不碰 imm 的 dump 显示语义。
    // ⚠️ 陷阱：不要因为 imm 是 ls_bit64_symbol 就写 or (imm < 0)。
    //    imm < 0 会把合法的 MOV v,-1 误判为「无 imm」，必须看 src2。
    ls_bit64_symbol imm  = imm_arr[inst_idx];
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64_size lbl_len  = label_len_arr[inst_idx];

    // "  %-12s"：2 空格 + op 名 + 右填充到 12
    ls_emit_print_str("  ");
    ls_bit64 op_ptr = ls_ir_op_name_ptr(op);
    ls_bit64_size op_len = ls_ir_op_name_len(op);
    ls_print_str(op_ptr, op_len);
    or (op_len < 12) {
        ls_ir_dump_pad(12 - op_len);
    };
    /* 名字 >= 12 字符时补一个空格，避免与后续内容粘连（CONTRACT_CHECK） */
    or (op_len >= 12) {
        ls_ir_dump_pad(1);
    };

    // ===== 按 op dump =====
    or (op == 50) {   // CONTRACT_CHECK：调用点契约守卫
        ls_emit_print_str("v");
        ls_print_int(src2);
        ls_emit_print_str(" if proto ");
        ls_print_str(lbl_ptr, lbl_len);
        ls_emit_print_str("(cond=v");
        ls_print_int(src1);
        ls_emit_print_str(")");
        ls_print_ln();
        return 0;
    };

    or (op == 0) {    // NOP
        ls_emit_print_str("发现空块，连山不推荐没有意义的空块 '{}' ");
    };

    or (op == 1) {    // MOV
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(dst);
            ls_emit_print_str(" = v");
            ls_ir_dump_int(src1);
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(dst);
            ls_emit_print_str(" = ");
            ls_ir_dump_int(imm);
        };
    };

    or (op == 2) {    // LOAD
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = *v");
        ls_ir_dump_int(src1);
    };

    or (op == 3) {    // STORE
        ls_emit_print_str("*v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
    };

    or (op == 4) {    // ADDR
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = &v");
        ls_ir_dump_int(src1);
    };

    or (op == 54) {   // COPY_N：v%d <- v%d (imm bytes, src2=%d)
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" <- v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(" (");
        ls_ir_dump_int(imm);
        ls_emit_print_str(" bytes, src2=");
        ls_ir_dump_int(src2);
        ls_emit_print_str(")");
    };

    or (op == 5) {    // ADD
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        or (src2 != IR_SLOT_NONE) {
            ls_emit_print_str(" = v");
            ls_ir_dump_int(src1);
            ls_emit_print_str(", v");
            ls_ir_dump_int(src2);
        };
        or (src2 == IR_SLOT_NONE) {
            ls_emit_print_str(" = v");
            ls_ir_dump_int(src1);
            ls_emit_print_str(" + ");
            ls_ir_dump_int(imm);
        };
    };

    or (op == 6) {    // SUB
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 7) {    // MUL
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 8) {    // DIV
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 9) {    // MOD
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 10) {   // NEG
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = -v");
        ls_ir_dump_int(src1);
    };

    // ===== 浮点（C 版走 default，S5.1.3 补）=====
    or (op == 11) {   // MOV_F
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(dst);
            ls_emit_print_str(" = v");
            ls_ir_dump_int(src1);
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(dst);
            ls_emit_print_str(" = ");
            ls_print_str(lbl_ptr, lbl_len);
        };
    };

    or (op == 12) {   // ADD_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 13) {   // SUB_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 14) {   // MUL_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 15) {   // DIV_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 16) {   // F2I
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = (int)v");
        ls_ir_dump_int(src1);
    };

    or (op == 17) {   // CMP_EQ_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 18) {   // CMP_NE_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 19) {   // CMP_LT_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 20) {   // CMP_GT_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 21) {   // CMP_LE_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 22) {   // CMP_GE_F
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    // ===== 位运算（C 版走 default，S5.1.3 补）=====
    or (op == 23) {   // AND
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 24) {   // OR
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 25) {   // XOR
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 26) {   // NOT
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = ~v");
        ls_ir_dump_int(src1);
    };

    or (op == 27) {   // SHL
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 28) {   // SHR
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    // ===== 比较 =====
    or (op == 29) {   // CMP_EQ
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 30) {   // CMP_NE
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 31) {   // CMP_LT
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 32) {   // CMP_GT
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 33) {   // CMP_LE
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    or (op == 34) {   // CMP_GE
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", v");
        ls_ir_dump_int(src2);
    };

    // ===== 控制流 =====
    or (op == 35) {   // LABEL
        ls_emit_print_str(".L");
        ls_ir_dump_int(imm);
        ls_emit_print_str(":");
    };

    or (op == 36) {   // JUMP
        ls_emit_print_str(".L");
        ls_ir_dump_int(imm);
    };

    or (op == 37) {   // JUMP_IF
        ls_emit_print_str("v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", .L");
        ls_ir_dump_int(imm);
    };

    or (op == 38) {   // JUMP_IF_NOT
        ls_emit_print_str("!v");
        ls_ir_dump_int(src1);
        ls_emit_print_str(", .L");
        ls_ir_dump_int(imm);
    };

    // ===== 函数 =====
    or (op == 39) {   // PARAM
        ls_emit_print_str("param[");
        ls_ir_dump_int(imm);
        ls_emit_print_str("] = v");
        ls_ir_dump_int(src1);
    };

    or (op == 40) {   // CALL
        or (dst != IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(dst);
            ls_emit_print_str(" = call ");
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str("?");
            };
        };
        or (dst == IR_SLOT_NONE) {
            ls_emit_print_str("call ");
            or (lbl_ptr != 0) {
                ls_print_str(lbl_ptr, lbl_len);
            };
            or (lbl_ptr == 0) {
                ls_emit_print_str("?");
            };
        };
    };

    or (op == 41) {   // RET
        or (src1 != IR_SLOT_NONE) {
            ls_emit_print_str("v");
            ls_ir_dump_int(src1);
        };
        or (src1 == IR_SLOT_NONE) {
            ls_emit_print_str("void");
        };
    };

    // ===== STR（C 版走 default，S5.1.3 补）=====
    or (op == 42) {   // STR
        ls_emit_print_str("v");
        ls_ir_dump_int(dst);
        ls_emit_print_str(" = \"");
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str(lbl_ptr, lbl_len);
        };
        ls_emit_print_str("\"");
    };

    // ===== S8.11 or 链分派 =====
    or (op == 43) {   // SWITCH
        ls_emit_print_str("v");
        ls_ir_dump_int(src1);
    };

    or (op == 44) {   // CASE：label 字段存比较常量，imm 存目标标签号
        ls_emit_print_str("== ");
        or (lbl_ptr != 0 && lbl_len > 0) {
            ls_print_str(lbl_ptr, lbl_len);
        };
        ls_emit_print_str(", .L");
        ls_ir_dump_int(imm);
    };

    or (op == 45) {   // DEFAULT
        ls_emit_print_str(".L");
        ls_ir_dump_int(imm);
    };

    // END_SWITCH：C 版 dump 不打印任何操作数（2026-12-03 对齐）
    or (op == 46) {
        ls_print_ln();
        return 0;
    };

    // 兜底（不该走到；COPY_N=54 已单独处理，排除之）
    or (op > 46 && op != 54) {
        ls_emit_print_str("? (op=");
        ls_ir_dump_int(op);
        ls_emit_print_str(")");
    };

    ls_print_ln();
    return 0;
}

// 单函数 dump（照 C 版 ls_ir_func_dump）
ls_bit64 ls_ir_func_dump:(IrBuilder*)ib,fid:(ls_bit64)fid{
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
    ls_ir_dump_int(fnp2[fid]);
    ls_emit_print_str(", n_vregs=");
    ls_ir_dump_int(fnv[fid]);
    ls_emit_print_str(", n_labels=");
    ls_ir_dump_int(fnlb[fid]);
    ls_emit_print_str(")");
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
open ls_bit64 ls_ir_module_dump:(IrBuilder*)ib,mid:(ls_bit64)mid{
    IrModuleSoA *ms = ib.modules;
    ls_bit64 *mnp[] = ms.name_ptr;
    ls_bit64 *mnl[] = ms.name_len;
    ls_bit64 *mfs[] = ms.funcs_start;
    ls_bit64 *mfc[] = ms.funcs_count;

    // "module NAME (n_funcs=N)\n\n"
    ls_emit_print_str("module ");
    ls_print_str(mnp[mid], mnl[mid]);
    ls_emit_print_str(" (n_funcs=");
    ls_ir_dump_int(mfc[mid]);
    ls_emit_print_str(")");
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
ls_bit64 manual_ir_test:(){
    IrBuilder *ib = ir_builder_new(256);
    ls_bit64 _tmlit = as_lit("test");
    ls_bit64 mid = ir_module_create(ib, _tmlit, 4);
    ls_bit64 _mnlit = as_lit("main");
    ls_bit64 fid = ir_func_create(ib, _mnlit, 4, 0);
    ls_ir_module_add_func(ib, mid, fid);

    ls_bit64 v0 = ls_ir_new_vreg(ib, fid);
    ls_bit64 v1 = ls_ir_new_vreg(ib, fid);
    ls_bit64 v2 = ls_ir_new_vreg(ib, fid);
    ls_bit64 l0 = ls_ir_new_label(ib, fid);
    ls_bit64 l1 = ls_ir_new_label(ib, fid);

    // ===== 43 个 op 全覆盖（按 IrOp 数值 0..42）=====
    // 0  NOP
    ls_ir_emit_simple(ib, fid, 0);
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
    ls_ir_emit_binary(ib, fid, 5, v2, v0, v1);
    // 5  ADD (imm)
    ls_ir_emit_add_imm(ib, fid, v2, v0, 8);
    // 6  SUB
    ls_ir_emit_binary(ib, fid, 6, v2, v0, v1);
    // 7  MUL
    ls_ir_emit_binary(ib, fid, 7, v2, v0, v1);
    // 8  DIV
    ls_ir_emit_binary(ib, fid, 8, v2, v0, v1);
    // 9  MOD
    ls_ir_emit_binary(ib, fid, 9, v2, v0, v1);
    // 10 NEG
    ls_ir_emit_unary(ib, fid, 10, v2, v0);
    // 11 MOV_F (reg)
    ls_ir_emit_float_mov(ib, fid, v2, v0);
    // 11 MOV_F (const)
    ls_bit64 _sls9015 = as_lit("3.14");
    ls_ir_emit_float_const(ib,fid,v2, _sls9015,4);
    // 12 ADD_F
    ls_ir_emit_float_binary(ib, fid, 12, v2, v0, v1);
    // 13 SUB_F
    ls_ir_emit_float_binary(ib, fid, 13, v2, v0, v1);
    // 14 MUL_F
    ls_ir_emit_float_binary(ib, fid, 14, v2, v0, v1);
    // 15 DIV_F
    ls_ir_emit_float_binary(ib, fid, 15, v2, v0, v1);
    // 16 F2I
    ls_ir_emit_float_to_int(ib, fid, v2, v0);
    // 17 CMP_EQ_F
    ls_ir_emit_float_binary(ib, fid, 17, v2, v0, v1);
    // 18 CMP_NE_F
    ls_ir_emit_float_binary(ib, fid, 18, v2, v0, v1);
    // 19 CMP_LT_F
    ls_ir_emit_float_binary(ib, fid, 19, v2, v0, v1);
    // 20 CMP_GT_F
    ls_ir_emit_float_binary(ib, fid, 20, v2, v0, v1);
    // 21 CMP_LE_F
    ls_ir_emit_float_binary(ib, fid, 21, v2, v0, v1);
    // 22 CMP_GE_F
    ls_ir_emit_float_binary(ib, fid, 22, v2, v0, v1);
    // 23 AND
    ls_ir_emit_binary(ib, fid, 23, v2, v0, v1);
    // 24 OR
    ls_ir_emit_binary(ib, fid, 24, v2, v0, v1);
    // 25 XOR
    ls_ir_emit_binary(ib, fid, 25, v2, v0, v1);
    // 26 NOT
    ls_ir_emit_unary(ib, fid, 26, v2, v0);
    // 27 SHL
    ls_ir_emit_binary(ib, fid, 27, v2, v0, v1);
    // 28 SHR
    ls_ir_emit_binary(ib, fid, 28, v2, v0, v1);
    // 29 CMP_EQ
    ls_ir_emit_binary(ib, fid, 29, v2, v0, v1);
    // 30 CMP_NE
    ls_ir_emit_binary(ib, fid, 30, v2, v0, v1);
    // 31 CMP_LT
    ls_ir_emit_binary(ib, fid, 31, v2, v0, v1);
    // 32 CMP_GT
    ls_ir_emit_binary(ib, fid, 32, v2, v0, v1);
    // 33 CMP_LE
    ls_ir_emit_binary(ib, fid, 33, v2, v0, v1);
    // 34 CMP_GE
    ls_ir_emit_binary(ib, fid, 34, v2, v0, v1);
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
    ls_bit64 _sls9073 = as_lit("foo");
    ls_ir_emit_call(ib,fid,v2, _sls9073,3);
    // 41 RET (reg)
    ls_ir_emit_ret(ib, fid, v0);
    // 41 RET (void)
    ls_ir_emit_ret(ib, fid, 0 - 1);
    // 42 STR
    ls_bit64 _sls9079 = as_lit("hello");
    ls_ir_emit_str(ib,fid,v2, _sls9079,5);

    // label l1 也 emit 一下（避免 l1 悬空）
    ls_ir_emit_label(ib, fid, l1);

    ls_ir_module_dump(ib, mid);
    return 0;
}

// ============================================================
// main
// ============================================================
// build_module 前置：把模块级 const 常量表达式折叠成 INT_LIT
//   对齐 sema 的 AST 折叠（C 版 --dump-ir 走 parse→sema→build，
//   sema 把 `open const A = 1 + 2;`、`A = B * 2;` 折成字面量),
//   连山版不跑 sema，故在 build 前就地折叠 decl 的 child2 初值。
//   - 纯字面量：不改（已在 parse 时是 INT_LIT）
//   - 一元 NEG / LNOT
//   - 二元算术 / 位 / 逻辑 / 比较（int 域）
//   - 标识符：查 const 表 gc_lookup
//   任一操作数不可折叠 → 放弃（保留原 AST，行为同未折叠）
// ============================================================
ls_bit64 fold_const_expr:(Parser*)p,node:(ls_bit64)node,ok:(ls_bit64*)ok{
    ok[0] = 0;
    or (node == 0) { return 0; };
    ls_bit64 k = get_ast_kind(p, node);
    // INT_LIT：直接返回
    or (k == 27) { ok[0] = 1; return get_ast_int(p, node); };
    // IDENT：查全局 const 表
    or (k == 26) {
        ls_bit64 np = get_ast_name_ptr(p, node);
        ls_bit64 nl = get_ast_name_len(p, node);
        ls_mem *gco = ls_alloc(8);
        ls_bit64 *gv[] = gco;
        or (gc_lookup(np, nl, gv) == 1) { ok[0] = 1; return gv[0]; };
        return 0;
    };
    // 一元：NEG(6) / LNOT(15)
    or (k == 24) {
        ls_bit64 fe_op = get_ast_op(p, node);
        ls_bit64 c1 = get_ast_child1(p, node);
        ls_mem *cko = ls_alloc(8);
        ls_bit64 *cko2[] = cko;
        ls_bit64 cv = fold_const_expr(p, c1, cko2);
        or (cko2[0] == 0) { return 0; };
        or (fe_op == 6) { ok[0] = 1; return 0 - cv; };
        or (fe_op == 15) { ok[0] = 1; or (cv == 0) { return 1; }; return 0; };
        return 0;
    };
    // 二元
    or (k == 23) {
        ls_bit64 fe_op2 = get_ast_op(p, node);
        ls_bit64 l = get_ast_child1(p, node);
        ls_bit64 r = get_ast_child2(p, node);
        ls_mem *ca = ls_alloc(8);
        ls_bit64 *cao[] = ca;
        ls_bit64 lv = fold_const_expr(p, l, cao);
        or (cao[0] == 0) { return 0; };
        ls_mem *cb = ls_alloc(8);
        ls_bit64 *cbo[] = cb;
        ls_bit64 rv = fold_const_expr(p, r, cbo);
        or (cbo[0] == 0) { return 0; };
        or (fe_op2 == 1)  { ok[0] = 1; return lv + rv; }; // +
        or (fe_op2 == 2)  { ok[0] = 1; return lv - rv; }; // -
        or (fe_op2 == 3)  { ok[0] = 1; return lv * rv; }; // *
        or (fe_op2 == 4)  { or (rv == 0) { return 0; }; ok[0] = 1; return lv / rv; };
        or (fe_op2 == 5)  { or (rv == 0) { return 0; }; ok[0] = 1; return lv % rv; };
        or (fe_op2 == 7)  { ok[0] = 1; return lv & rv; };
        or (fe_op2 == 8)  { ok[0] = 1; return lv | rv; };
        or (fe_op2 == 9)  { ok[0] = 1; return lv ^ rv; };
        or (fe_op2 == 11) { ok[0] = 1; return lv << rv; };
        or (fe_op2 == 12) { ok[0] = 1; return lv >> rv; };
        // 逻辑 / 比较：结果 0/1
        or (fe_op2 == 13) { ok[0] = 1; or (lv != 0 && rv != 0) { return 1; }; return 0; };
        or (fe_op2 == 14) { ok[0] = 1; or (lv != 0 || rv != 0) { return 1; }; return 0; };
        or (fe_op2 == 16) { ok[0] = 1; or (lv == rv) { return 1; }; return 0; };
        or (fe_op2 == 17) { ok[0] = 1; or (lv != rv) { return 1; }; return 0; };
        or (fe_op2 == 18) { ok[0] = 1; or (lv < rv) { return 1; }; return 0; };
        or (fe_op2 == 19) { ok[0] = 1; or (lv > rv) { return 1; }; return 0; };
        or (fe_op2 == 20) { ok[0] = 1; or (lv <= rv) { return 1; }; return 0; };
        or (fe_op2 == 21) { ok[0] = 1; or (lv >= rv) { return 1; }; return 0; };
        return 0;
    };
    return 0;
}

// 对模块 AST 的所有模块级 const 声明就地折叠 + 同步全局 const 表
ls_bit64 fold_module_consts:(Parser*)p,ast_id:(ls_bit64)ast_id{
    ls_bit64 n = ast_child_count(p, ast_id);
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 decl = ast_child(p, ast_id, i);
        or (get_ast_kind(p, decl) == 4) {
            ls_bit64 cfl = get_ast_flags(p, decl);
            or ((cfl & 1) == 1) {
                ls_bit64 initv = get_ast_child2(p, decl);
                or (initv != 0 && get_ast_kind(p, initv) != 27) {
                    ls_mem *cfo = ls_alloc(8);
                    ls_bit64 *cfo2[] = cfo;
                    ls_bit64 cv = fold_const_expr(p, initv, cfo2);
                    or (cfo2[0] == 1) {
                        // 把 decl 的 child2 替换成新的 INT_LIT 节点（同 line/col）
                        ls_bit64 *lnr[] = p.ast_line;
                        ls_bit64 *clr[] = p.ast_col;
                        ls_bit64 ln = lnr[initv];
                        ls_bit64 cl = clr[initv];
                        ls_bit64 lit = ast_new(p, 27, ln, cl);
                        ast_set_int(p, lit, cv);
                        ast_set_child2(p, decl, lit);
                        // 同步全局 const 表（跨模块引用走 gc_lookup）
                        ls_bit64 cn_ptr = get_ast_name_ptr(p, decl);
                        ls_bit64_size cn_len = get_ast_name_len(p, decl);
                        gc_add(p, cn_ptr, cn_len, cv);
                    };
                };
            };
        };
        i = i + 1;
    };
    return 0;
}

// ============================================================
// 复刻 C main.c report_module_error_source：parse error 的源码行 + ^ 指示
ls_bit64 ir_report_parse_err:(ls_bit64)path,path_len:(ls_bit64)path_len,line:(ls_bit64)line,col:(ls_bit64)col,msg:(ls_bit64)msg,msg_len:(ls_bit64)msg_len{
    ls_emit_print_str("parse error: ");
    ls_print_str(path, path_len);
    ls_emit_print_str(":");
    ls_print_int(line);
    ls_emit_print_str(":");
    ls_print_int(col);
    ls_emit_print_str(":");
    ls_emit_print_str(" ");
    ls_print_str(msg, msg_len);
    ls_print_ln();
    ls_bit64_symbol fd = ls_open(path, 0, 0);
    or (fd < 0) { return 0; };
    ls_mem *sm = ls_alloc(65536);
    ls_bit64 smb = sm;
    ls_bit64 sn = ls_read(fd, smb, 65535);
    ls_close(fd);
    or (sn <= 0) { return 0; };
    ls_bit64 cur = 1;
    ls_bit64 st = 0;
    ls_bit64 ii = 0;
    loop (; ii < sn && cur < line ; ; ;) {
        ls_bit64 cc = ls_char_at(smb, ii);
        or (cc == 10) { cur = cur + 1; st = ii + 1; };
        ii = ii + 1;
    };
    or (cur != line) { return 0; };
    ls_bit64 en = st;
    loop (; en < sn ; ; ;) {
        ls_bit64 cc2 = ls_char_at(smb, en);
        or (cc2 == 10) { loopStop; };
        en = en + 1;
    };
    ls_emit_print_str("    ");
    ls_print_str(smb + st, en - st);
    ls_print_ln();
    ls_emit_print_str("    ");
    ls_bit64 kk = 0;
    loop (; kk < col - 1 && st + kk < en ; ; ;) {
        ls_bit64 sc = ls_char_at(smb, st + kk);
        or (sc == 9) { ls_emit_print_str("\t"); };
        or (sc != 9) { ls_emit_print_str(" "); };
        kk = kk + 1;
    };
    ls_emit_print_str("^");
    ls_print_ln();
    return 0;
}

open ls_bit64 ir_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init(67108864);   // 64MB

    ls_bit64 path = ls_argv_at(argv, 1);
    ls_bit64_size path_len = ls_strlen(path);

    // S5.2: --dump-ir <file>
    ls_bit64 _lt = as_lit("--dump-ir");
    or (path_len == 9 && str_eq(path, 9, _lt, 9) == 1) {
        ls_bit64 fpath = ls_argv_at(argv, 2);
        ls_bit64_size fpath_len = ls_strlen(fpath);

        // 用 Loader 加载所有模块
        Loader *l = loader_new();
        g_fsnap[0] = 0;   // 显式清零：模块级数组不保证零初始化，否则 build_call 快照被跳过
        collect_modules(l, fpath, fpath_len);

        // ===== 第一阶段：parse 全部模块 + 收集跨模块 open const =====
        ls_bit64 li = 0;
        loop (; li < l.n_mods ; ; ;) {
            ls_bit64 mp[] = l.mod_paths;
            ls_bit64 ml[] = l.mod_path_lens;
            ls_bit64 mpath = mp[li];
            ls_bit64_size mpath_len = ml[li];

            ls_bit64_symbol fd = ls_open(mpath, 0, 0);
            or (fd < 0) {
                // DEBUG-OFF: ls_emit_print_str("error: cannot open file\n");
                return 1;
            };
            ls_mem *bm = ls_alloc(1048576);
            ls_bit64 buf = bm;
            ls_bit64 n = ls_read(fd, buf, 1048576);
            ls_close(fd);

            Parser *p = parser_new(buf, n, 256);
            sema_tokenize(p);
            ls_bit64 ast_id = parse_module(p);
            or (p.status != 0) {
            ls_bit64 _eml = p.err_msg_len;
                ir_report_parse_err(mpath, mpath_len, p.err_line, p.err_col, p.err_msg_ptr, _eml);
                return 1;
            };

            // 存 Parser + AST
            ls_bit64 ps[] = l.parsers;
            ls_bit64 ma[] = l.mod_asts;
            ps[li] = p;
            ma[li] = ast_id;

            // 折叠模块级 const 常量表达式（对齐 sema 的 AST 折叠，跨模块依赖按加载顺序）
            fold_module_consts(p, ast_id);

            // 收集模块级 open const 到全局表（dk==4 且 flags&1 且 child2 是 INT_LIT）
            ls_bit64 nd = ast_child_count(p, ast_id);
            ls_bit64 di = 0;
            loop (; di < nd ; ; ;) {
                ls_bit64 decl = ast_child(p, ast_id, di);
                or (get_ast_kind(p, decl) == 4) {
                    ls_bit64 dflags = get_ast_flags(p, decl);
                    or ((dflags & 1) == 1) {
                        ls_bit64 initv = get_ast_child2(p, decl);
                        or (initv != 0 && get_ast_kind(p, initv) == 27) {
                            ls_bit64 cn_ptr = get_ast_name_ptr(p, decl);
                            ls_bit64_size cn_len = get_ast_name_len(p, decl);
                            ls_bit64 cnv = get_ast_int(p, initv);
                            gc_add(p, cn_ptr, cn_len, cnv);
                        };
                    };
                };
                // 收集结构体类型名（kind 16）→ 全局表，供判「结构体指针不进 alias」
                or (get_ast_kind(p, decl) == 16) {
                    ls_bit64 sd_ptr = get_ast_name_ptr(p, decl);
                    ls_bit64_size sd_len = get_ast_name_len(p, decl);
                    st_add(sd_ptr, sd_len);
                };
                di = di + 1;
            };

            li = li + 1;
        };

        // ===== 语义检查（对齐 C：--dump-ir 走 parse→sema→build）=====
        SymTab *cst = symtab_new();
        Sema *cs = sema_new(cst);
        ls_bit64 sci = 0;
        loop (; sci < l.n_mods ; ; ;) {
            ls_bit64 sps[] = l.parsers;
            ls_bit64 sma[] = l.mod_asts;
            Parser *sp = sps[sci];
            ls_bit64 sast = sma[sci];
            check_module(cs, sp, sast);
            or (cs.n_errors > 0) {
                ls_bit64 spe[] = l.mod_paths;
                ls_bit64 spl[] = l.mod_path_lens;
                ls_bit64 sepath = spe[sci];
                ls_bit64 seplen = spl[sci];
                ls_bit64 ei = 0;
                loop (; ei < cs.n_errors ; ; ;) {
                    ls_bit64 el[]  = cs.err_line;
                    ls_bit64 ec[]  = cs.err_col;
                    ls_bit64 emp[] = cs.err_msg_ptr;
                    ls_bit64 eml[] = cs.err_msg_len;
                    ir_report_parse_err(sepath, seplen, el[ei], ec[ei], emp[ei], eml[ei]);
                    ei = ei + 1;
                };
                return 1;
            };
            sci = sci + 1;
        };

        // ===== 第二阶段：逐模块 build + dump =====
        li = 0;
        loop (; li < l.n_mods ; ; ;) {
            ls_bit64 ps2[] = l.parsers;
            ls_bit64 ma2[] = l.mod_asts;
            Parser *p2 = ps2[li];
            ls_bit64 ast_id2 = ma2[li];

            // build
            IrBuilder *ib = ir_builder_new(256);
            ib.p = p2;
            SymTab *st = symtab_new();
            ib.st = st;
            ls_bit64_symbol mid = build_module(ib, ast_id2);

            or (ib.status != 0) {
                ls_emit_print_str("error: build IR failed\n");
                return 1;
            };

            ls_ir_module_dump(ib, mid);
            li = li + 1;
        };
        return 0;
    };

    // --emit-asm 分支
    ls_bit64 _lt2 = as_lit("--emit-asm");
    or (path_len == 10 && str_eq(path, 10, _lt2, 10) == 1) {

        ls_bit64 fpathd9752 = ls_argv_at(argv, 2);
        ls_bit64 fpath_lend9753 = ls_strlen(fpathd9752);

        // 读文件
        ls_bit64_symbol fdd9756 = ls_open(fpathd9752, 0, 0);
        // DEBUG-OFF: or (fdd9756 < 0) { ls_emit_print_str("error: cannot open file\n"); return 1; };
        ls_mem *bmd9758 = ls_alloc(1048576);
        ls_bit64 bufd9759 = bmd9758;
        ls_bit64 nd9760 = ls_read(fdd9756, bufd9759, 1048576);
        ls_close(fdd9756);

        // parse
        Parser *pd9764 = parser_new(bufd9759, nd9760, 256);
        tokenize(pd9764);
        ls_bit64 ast_idd9766 = parse_module(pd9764);
        or (pd9764.status != 0) { return 1; };

        // build IR
        IrBuilder *ibd9770 = ir_builder_new(256);
        // REMOVED (was dangling debug field access): ibd9770.pd9764 = pd9764;
        SymTab *std9772 = symtab_new();
        // REMOVED (was dangling debug field access): ibd9770.std9772 = std9772;
        ls_bit64_symbol midd9774 = build_module(ibd9770, ast_idd9766);
        or (ibd9770.status != 0) {
            // DEBUG-OFF: ls_emit_print_str("error: build IR failed\nd9760");
            return 1;
        };

        // S6.1 stub: 输出 .text + 函数名
        // DEBUG-OFF: ls_emit_print_str("    .text\nd9760");
        IrModuleSoA *ms = ibd9770.modules;
        ls_bit64 *mfs[] = ms.funcs_start;
        ls_bit64 *mfc[] = ms.funcs_count;
        ls_bit64 start = mfs[midd9774];
        ls_bit64 cnt = mfc[midd9774];
        IrFuncSoA *fs = ibd9770.funcs;
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 i = 0;
        loop (; i < cnt ; ; ;) {
            ls_bit64 fid = start + i;
            // DEBUG-OFF: ls_emit_print_str("# func ");
            ls_print_str(fnp[fid], fnl[fid]);
            // DEBUG-OFF: ls_emit_print_str("\nd9760");
            i = i + 1;
        };
        return 0;
    };


    // 原有：parse + dump_ast
    Loader *ld9807 = loader_new();
    collect_modules(ld9807, path, path_len);
    parse_and_dump(ld9807);
    return 0;

}


// ============================================================
// ===== 合并区块：源文件 codegen.ls =====
// ============================================================
// ============================================================
// codegen.ls —— 自举编译器第 5 层：代码生成
//   把 IR 翻译为 x86_64 汇编并输出。import 提供类型/解析/IR 的模块
//   （ast_def / util_pure 及各层），不复制别层定义。
// ============================================================

// ============================================================
// 2026-12-08：改为纯 codegen 库，import 提供类型/解析/IR 的模块（与 ir.ls 同思路）
//   去重：删除从 ir_ls/sema_ls/ast_def_ls/lexer_ls 复制的 12 个定义 + 25 个函数
// ============================================================

// ===== 前向声明：IR 层的字段访问/数组扩容/SoA 视图（ir.ls 中定义但非 open）=====
ls_mem * ir_grow_arr:(ls_bit64*)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes;
ls_bit64 vreg_get_float:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg;
ls_bit64 vreg_get_unsigned:(IrBuilder*)ib,fid:(ls_bit64)fid,vreg:(ls_bit64)vreg;


// ===== IrOp 枚举（codegen 需要）；值与 C 版 src/ir/ir.h / ir.ls 一致 =====
bitSort ls_bit64 IrOp {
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
    IR_SWITCH           = 43,
    IR_CASE             = 44,
    IR_DEFAULT          = 45,
    IR_END_SWITCH       = 46,
    IR_GLOBAL           = 47,
    IR_I2F              = 48,
    IR_TRUNC            = 49,
    IR_CONTRACT_CHECK   = 50,
    IR_PROTOCOL_PRINT   = 51,
    IR_F32_TO_F64       = 52,
    IR_F64_TO_F32       = 53,
    IR_COPY_N           = 54,
    IR_EXT_GLOBAL_ADDR  = 55,
    IR_OP_COUNT         = 56
}

// ===== codegen 自身用到的运行时 I/O（baselib 提供；签名显式声明，链接交给 baselib）=====
extern ls_bit64 ls_print_str_fd:(ls_bit64)fd,buf:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_print_int_fd:(ls_bit64)fd,x:(ls_bit64)x;
extern ls_bit64 ls_print_uint:(ls_bit64)x;

// ============================================================
// 输出辅助：cg_puts(cg, s, n) 写 n 字节到 cg.out_fd（<=0 退回 stdout=1）
//   —— 原文件三参调用 `emit(cg, "字面量", n)` 的真实语义（x86 调用约定下
//      多出的 cg 参数被忽略，余下 (ptr,n) 落到 ls_print_str_fd 的默认 fd）。
//   emit 这个名字来自 lexer.ls（4 参），此前被同名遮蔽，去重时改名并补实体。
// ============================================================
ls_bit64 cg_puts:(Codegen *)cg, p:(ls_bit8 *)p, n:(ls_bit64)n{
    ls_bit64 fd = cg.out_fd;
    or (fd <= 0) { fd = 1; };
    ls_bit64 vp = p;
    return ls_print_str_fd(fd, vp, n);
}


// ============================================================
// IrContractType（与 C 版 src/ir/ir.h 逐项对齐）
// ============================================================
bitSort ls_bit64 IrContractType {
    IR_CONTRACT_GUARD       = 0,
    IR_CONTRACT_ENSURE      = 1,
    IR_CONTRACT_CALL        = 2     // v3.0 调用点契约（@fun），.proof type=7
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
    // 2026-12-08 迁移：模块级变量表（GLOBAL 发射用）；原挂在 IrBuilder 上，去重时补到 Codegen
    ls_bit64 *gvar_name_ptr;
    ls_bit64 *gvar_name_len;
    ls_bit64 *gvar_sym_len;
    ls_bit64 *gvar_is_float;
    ls_bit64 *gvar_is_ptr;
    ls_bit64 n_gvars;
    ls_bit64 cap_gvars;
    ls_bit64 st_gvars;
}


open bitGroup StrBuf {
    ls_bit64 ptr;
    ls_bit64 len;
    ls_bit64 cap;
}

ls_bit64 sb_new:(){
    ls_mem *sbm = ls_alloc(32);
    ls_bit64 sb = sbm;
    ls_bit64 *sbp[] = sb;
    sbp[0] = 0;   // ptr
    sbp[1] = 0;   // len
    sbp[2] = 0;   // cap
    return sb;
}

ls_bit64 sb_append:(ls_bit64)sb, ptr:(ls_bit64)ptr, len:(ls_bit64)len{
    ls_bit64 *sbp[] = sb;
    ls_bit64_size old_len = sbp[1];
    ls_bit64_size new_len = old_len + len;
    ls_bit64 cap = sbp[2];
    or (new_len > cap) {
        ls_bit64 new_cap = cap * 2;
        or (new_cap < new_len) { new_cap = new_len + 64; };
        ls_bit64 np = ls_alloc(new_cap);   // ls_bit64
        ls_bit64 np_dp = np;
        or (old_len > 0) {
            ls_memcpy(np_dp, sbp[0], old_len);
        };
        sbp[0] = np;
        sbp[2] = new_cap;
    };
    ls_memcpy(sbp[0] + old_len, ptr, len);
    sbp[1] = new_len;
    return 0;
}

ls_bit64 sb_applit:(ls_bit64)sb, lit:(ls_bit8 *)lit, len:(ls_bit64)len{
    ls_bit64 la = lit;
    return sb_append(sb, la, len);
}

ls_bit64 mc_lit:(ls_bit64)dst, lit:(ls_bit8 *)lit, n:(ls_bit64)n{
    ls_bit64 la = lit;
    return ls_memcpy(dst, la, n);
}
ls_bit64 ast_op_name_ptr:(ls_bit64)op{
    or (op == 1)  { return "+"; };
    or (op == 2)  { return "-"; };
    or (op == 3)  { return "*"; };
    or (op == 4)  { return "/"; };
    or (op == 5)  { return "%"; };
    or (op == 6)  { return "-"; };   // NEG
    or (op == 7)  { return "&"; };
    or (op == 8)  { return "|"; };
    or (op == 9)  { return "^"; };
    or (op == 10) { return "~"; };
    or (op == 11) { return "<<"; };
    or (op == 12) { return ">>"; };
    or (op == 13) { return "&&"; };
    or (op == 14) { return "||"; };
    or (op == 15) { return "!"; };
    or (op == 16) { return "=="; };
    or (op == 17) { return "!="; };
    or (op == 18) { return "<"; };
    or (op == 19) { return ">"; };
    or (op == 20) { return "<="; };
    or (op == 21) { return ">="; };
    or (op == 22) { return "="; };
    or (op == 23) { return "+="; };
    or (op == 24) { return "-="; };
    or (op == 25) { return "*="; };
    or (op == 26) { return "/="; };
    or (op == 27) { return "%="; };
    return "?";
}

// ============================================================
// ast_to_str_buf：AST 转文本（写进 StrBuf）
// ============================================================
ls_bit64 ast_to_str_buf:(Parser *)p, ast_id:(ls_bit64)ast_id, sb:(ls_bit64)sb{
    or (ast_id == 0) { return 0; };
    ls_bit64 sbf = sb;   // ★按值复制：ls_bit64 传参再赋局部会污染形参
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
            ls_bit64 bv0 = buf;
            ls_bit64 tv0 = tmp0;
            ls_memcpy(bv0, tv0, 1);
            nd = 1;
        };
        loop (; sv > 0 ; ; ;) {
            ls_bit64 digit = (sv % 10) + 48;
            ls_bit64 tmp = ls_alloc(8);
            ls_bit64 tp = tmp;
            tp = digit;
            ls_bit64 bv = buf;
            ls_bit64 nv = nd;
            ls_bit64 bv_dp = bv;
            ls_bit64 tmp_sv = tmp;
            ls_memcpy(bv_dp + nv, tmp_sv, 1);   // 逐字节写
            nd = nd + 1;
            sv = sv / 10;
        };
        or (neg == 1) { sb_applit(sbf, "-", 1); };
        ls_bit64 di = nd;
        loop (; di > 0 ; ; ;) {
            di = di - 1;
            ls_bit64 bv2_dp = buf;
            sb_append(sbf, bv2_dp + di, 1);   // 逐字节读
        };
        return 0;
    };

    or (kind == AST_IDENT) {
        ls_bit64 n_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64_size n_len = get_ast_name_len(p, ast_id);
        ls_bit64 n_ptr_pa = n_ptr;
        sb_append(sbf, n_ptr_pa, n_len);
        return 0;
    };

    or (kind == AST_BINARY) {
        sb_applit(sbf, "(", 1);
        ls_bit64 lhs = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, lhs, sbf);
        sb_applit(sbf, " ", 1);
        ls_bit64 op = get_ast_op(p, ast_id);
        ls_bit64 op_ptr = ast_op_name_ptr(op);
        ls_bit64_size op_len = ast_op_name_len(op);
        ls_bit64 op_ptr_pa = op_ptr;
        sb_append(sbf, op_ptr_pa, op_len);
        sb_applit(sbf, " ", 1);
        ls_bit64 rhs = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, rhs, sbf);
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_UNARY) {
        sb_applit(sbf, "(", 1);
        ls_bit64 op_2 = get_ast_op(p, ast_id);
        ls_bit64 op_ptr_2 = ast_op_name_ptr(op_2);
        ls_bit64 op_len_2 = ast_op_name_len(op_2);
        ls_bit64 op_ptr_2_pa = op_ptr_2;
        sb_append(sbf, op_ptr_2_pa, op_len_2);
        ls_bit64 operand = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand, sbf);
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_CALL) {
        ls_bit64 callee = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, callee, sbf);
        sb_applit(sbf, "(", 1);
        ls_bit64 n = ast_child_count(p, ast_id);
        ls_bit64 ai = 0;
        loop (; ai < n ; ; ;) {
            or (ai > 0) { sb_applit(sbf, ", ", 2); };
            ls_bit64 arg = ast_child(p, ast_id, ai);
            ast_to_str_buf(p, arg, sbf);
            ai = ai + 1;
        };
        sb_applit(sbf, ")", 1);
        return 0;
    };

    or (kind == AST_MEMBER_ACCESS) {
        ls_bit64 base = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, base, sbf);
        sb_applit(sbf, ".", 1);
        ls_bit64 f_ptr = get_ast_name_ptr(p, ast_id);
        ls_bit64_size f_len = get_ast_name_len(p, ast_id);
        ls_bit64 f_ptr_pa = f_ptr;
        sb_append(sbf, f_ptr_pa, f_len);
        return 0;
    };

    or (kind == AST_ARRAY_SUBSCRIPT) {
        ls_bit64 arr = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, arr, sbf);
        sb_applit(sbf, "[", 1);
        ls_bit64 idx = get_ast_child2(p, ast_id);
        ast_to_str_buf(p, idx, sbf);
        sb_applit(sbf, "]", 1);
        return 0;
    };

    or (kind == AST_ADDR) {
        sb_applit(sbf, "&", 1);
        ls_bit64 operand_2 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_2, sbf);
        return 0;
    };

    or (kind == AST_DEREF) {
        sb_applit(sbf, "*", 1);
        ls_bit64 operand_3 = get_ast_child1(p, ast_id);
        ast_to_str_buf(p, operand_3, sbf);
        return 0;
    };

    sb_applit(sbf, "<expr>", 6);
    return 0;
}

ls_bit64 ast_op_name_len:(ls_bit64)op{
    or (op == 1)  { return 1; };
    or (op == 2)  { return 1; };
    or (op == 3)  { return 1; };
    or (op == 4)  { return 1; };
    or (op == 5)  { return 1; };
    or (op == 6)  { return 1; };
    or (op == 7)  { return 1; };
    or (op == 8)  { return 1; };
    or (op == 9)  { return 1; };
    or (op == 10) { return 1; };
    or (op == 11) { return 2; };
    or (op == 12) { return 2; };
    or (op == 13) { return 2; };
    or (op == 14) { return 2; };
    or (op == 15) { return 1; };
    or (op == 16) { return 2; };
    or (op == 17) { return 2; };
    or (op == 18) { return 1; };
    or (op == 19) { return 1; };
    or (op == 20) { return 2; };
    or (op == 21) { return 2; };
    or (op == 22) { return 1; };
    or (op == 23) { return 2; };
    or (op == 24) { return 2; };
    or (op == 25) { return 2; };
    or (op == 26) { return 2; };
    or (op == 27) { return 2; };
    return 1;
}
// ============================================================
// S6.2: 寄存器名
// RAX=0, RCX=1, RDX=2, RBX=3, RSP=4, RBP=5, RSI=6, RDI=7
// ============================================================
ls_bit64 lit_pr:(ls_bit64)fd, p:(ls_bit8 *)p, n:(ls_bit64)n{
    ls_bit64 vp = p;
    return ls_print_str_fd(fd, vp, n);
}

ls_bit64 print_reg_name64_fd:(ls_bit64)fd, reg:(ls_bit64)reg{
    or (reg == 0) { lit_pr(fd, "rax", 3); return 0; };
    or (reg == 1) { lit_pr(fd, "rcx", 3); return 0; };
    or (reg == 2) { lit_pr(fd, "rdx", 3); return 0; };
    or (reg == 3) { lit_pr(fd, "rbx", 3); return 0; };
    or (reg == 4) { lit_pr(fd, "rsp", 3); return 0; };
    or (reg == 5) { lit_pr(fd, "rbp", 3); return 0; };
    or (reg == 6) { lit_pr(fd, "rsi", 3); return 0; };
    or (reg == 7) { lit_pr(fd, "rdi", 3); return 0; };
    or (reg == 8) { lit_pr(fd, "r8", 2); return 0; };    // S6.8 新增
    or (reg == 9) { lit_pr(fd, "r9", 2); return 0; };    // S6.8 新增
    return 0;
}


// ============================================================
// S6.2: emit / emit_label / emit_comment
// 注：连山没有 vfprintf，emit 只输出纯文本（调用方拼好格式）

// ------------------------------------------------------------
// emit_str(cg, s): 把以 \0 结尾的字符串写到 cg->out_fd
//   out_fd<=0 时退回 stdout（fd 1），便于 dump 场景复用
// ------------------------------------------------------------
ls_bit64 emit_str:(Codegen *)cg, s_ptr:(ls_bit8 *)s_ptr, n:(ls_bit64)n{
    ls_bit64 vp = s_ptr;
    return ls_print_str_fd(cg.out_fd, vp, n);
}


ls_bit64 emit_label:(Codegen *)cg, label:(ls_bit64)label{
    cg_puts(cg, ".L_", 3);
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    cg_puts(cg, "_", 1);
    ls_print_int_fd(cg.out_fd, label);
    cg_puts(cg, ":\n", 2);
    return 0;
}

// ============================================================
// S8.11：switch 态（or 链分派）——与 C 版 emit_switch_block 逐项对齐
//
// 输入：SWITCH v_x / CASE k,.L / ... / DEFAULT .L / END_SWITCH
// 输出：稠密走跳转表（段内偏移表），稀疏走 cmp+je 直落
// ============================================================

// 十进制字符串（带可选负号）→ 整数。用于把 CASE 标签里的比较常量还原成数值。
ls_bit64 sw_str_to_int:(ls_bit64)p, len:(ls_bit64)len{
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

ls_bit64 emit_switch_block:(Codegen *)cg, ib:(IrBuilder *)ib, sw_idx:(ls_bit64)sw_idx{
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

        cg_puts(cg, "    sub $", 9);
        ls_print_int_fd(cg.out_fd, kmin);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    cmp $", 9);
        ls_print_int_fd(cg.out_fd, span);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    ja .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, label_default);
        cg_puts(cg, "\n", 1);
        cg_puts(cg, "    lea .Ljt_", 13);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, jt_id);
        cg_puts(cg, "(%rip), %rcx\n", 13);
        cg_puts(cg, "    mov (%rcx,%rax,8), %rax\n", 28);
        cg_puts(cg, "    add %rcx, %rax\n", 19);
        cg_puts(cg, "    jmp *%rax\n", 14);

        // 跳转表：段内偏移（.quad 目标 - 表基址），macOS 才不会全零
        cg_puts(cg, ".p2align 3\n", 11);
        cg_puts(cg, ".Ljt_", 5);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, jt_id);
        cg_puts(cg, ":\n", 2);

        ls_bit64 v = kmin;
        loop (; v <= kmax ; ; ;) {
            ls_bit64 target = label_default;
            ls_bit64 j = 0;
            loop (; j < n ; ; ;) {
                or (keys[j] == v) { target = labels[j]; j = n; };
                or (keys[j] != v) { j = j + 1; };
            };
            cg_puts(cg, "    .quad .L_", 13);
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            cg_puts(cg, "_", 1);
            ls_print_int_fd(cg.out_fd, target);
            cg_puts(cg, " - .Ljt_", 8);
            ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
            cg_puts(cg, "_", 1);
            ls_print_int_fd(cg.out_fd, jt_id);
            cg_puts(cg, "\n", 1);
            v = v + 1;
        };
        return cur;
    };

    // 稀疏：cmp + je 直落
    i = 0;
    loop (; i < n ; ; ;) {
        cg_puts(cg, "    cmp $", 9);
        ls_print_int_fd(cg.out_fd, keys[i]);
        cg_puts(cg, ", %rax\n", 7);
        cg_puts(cg, "    je .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, labels[i]);
        cg_puts(cg, "\n", 1);
        i = i + 1;
    };
    cg_puts(cg, "    jmp .L_", 11);
    ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
    cg_puts(cg, "_", 1);
    ls_print_int_fd(cg.out_fd, label_default);
    cg_puts(cg, "\n", 1);

    return cur;
}

ls_bit64 emit_comment:(Codegen *)cg, fmt_ptr:(ls_bit64)fmt_ptr, fmt_len:(ls_bit64)fmt_len{
    or (cg.emit_comments == 0) { return 0; };
    cg_puts(cg, "    # function ", 15);
    ls_print_str_fd(cg.out_fd, fmt_ptr, fmt_len);
    cg_puts(cg, "\n", 1);
    return 0;
}


// ============================================================
// S6.2: load_vreg / store_vreg
// ============================================================
ls_bit64 load_vreg:(Codegen *)cg, dst_reg:(ls_bit64)dst_reg, vreg:(ls_bit64)vreg{
    or (vreg < 0 || vreg >= 8192) {
        cg_puts(cg, "    movq $0, %", 14);
        print_reg_name64_fd(cg.out_fd, dst_reg);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) {
        cg_puts(cg, "    movq $0, %", 14);
        print_reg_name64_fd(cg.out_fd, dst_reg);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    cg_puts(cg, "    mov ", 8);
    ls_print_int_fd(cg.out_fd, off);
    cg_puts(cg, "(%rbp), %", 9);
    print_reg_name64_fd(cg.out_fd, dst_reg);
    cg_puts(cg, "\n", 1);
    return 0;
}

ls_bit64 store_vreg:(Codegen *)cg, vreg:(ls_bit64)vreg, src_reg:(ls_bit64)src_reg{
    or (vreg < 0 || vreg >= 8192) { return 0; };
    ls_bit64 *rs[] = cg.ra_slot;
    ls_bit64 off = rs[vreg];
    or (off == 0) { return 0; };
    cg_puts(cg, "    mov %", 9);
    print_reg_name64_fd(cg.out_fd, src_reg);
    cg_puts(cg, ", ", 2);
    ls_print_int_fd(cg.out_fd, off);
    cg_puts(cg, "(%rbp)\n", 7);
    return 0;
}

// ============================================================
// S6.2: ls_codegen_create / destroy / error / set_error
// ============================================================
open Codegen *ls_codegen_create:(ls_bit64)out_fd, emit_comments:(ls_bit64)emit_comments{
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

    ls_bit64 ra_cap = 8192;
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

ls_bit64 ls_codegen_destroy:(Codegen *)cg{
    // Arena 分配，不 free
    return 0;
}

ls_bit64 ls_codegen_error:(Codegen *)cg{
    // S6.2 简化：返回固定错误
    return 0;
}

ls_bit64 ls_codegen_set_error:(Codegen *)cg, msg_ptr:(ls_bit64)msg_ptr, msg_len:(ls_bit64)msg_len{
    cg.err_msg_ptr = msg_ptr;
    cg.err_msg_len = msg_len;
    return 0;
}



// ============================================================
// S6.3: add_string（照 C 版 add_string）
// 字符串常量表（SoA），返回字符串 id
// ============================================================
ls_bit64 add_string:(Codegen *)cg, val_ptr:(ls_bit64)val_ptr, val_len:(ls_bit64)val_len{
    or (cg.n_strings >= cg.cap_strings) {
        ls_bit64 new_cap = cg.cap_strings * 2;
        or (new_cap == 0) { new_cap = 8; };
        ls_bit64 old_bytes = cg.cap_strings * 8;

        ls_bit64 new_bytes = new_cap * 8;
        cg.str_ptr = ir_grow_arr(cg.str_ptr, old_bytes, new_bytes);
        cg.str_len = ir_grow_arr(cg.str_len, old_bytes, new_bytes);
        cg.cap_strings = new_cap;
    };
    // 拷到 Arena（不 free）
    ls_bit64 copy = ls_alloc(val_len + 1);
    or (val_len > 0) {
        ls_bit64 copy_dp = copy;
        ls_bit64 val_ptr_sv = val_ptr;
        ls_memcpy(copy_dp, val_ptr_sv, val_len);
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
ls_bit64 emit_escaped_ascii:(Codegen *)cg, s_ptr:(ls_bit64)s_ptr, s_len:(ls_bit64)s_len{
    // ★ 2026-12-03 补库点：字面量走 emit_str，需 ls_bit64 视图
    ls_bit64 lit_a = "\"";
    cg_puts(cg, "    .ascii \"", 12);
    ls_bit64 i = 0;
    loop (; i < s_len ; ; ;) {
        ls_bit64 c = ls_char_at(s_ptr, i);
        or (c == 34)  { cg_puts(cg, "\\\"", 2); };
        or (c == 92)  { cg_puts(cg, "\\\\", 2); };
        or (c == 10)  { cg_puts(cg, "\\n", 2); };
        or (c == 9)   { cg_puts(cg, "\\t", 2); };
        or (c == 13)  { cg_puts(cg, "\\r", 2); };
        or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
            ls_print_str_fd(cg.out_fd, s_ptr + i, 1);
        };
        i = i + 1;
    };
    emit_str(cg, "\"\n", 2);
    return 0;
}

// ============================================================
// S6.4: emit_prologue（照 C 版 emit_prologue）
// 函数序言：push rbp; mov rsp, rbp; sub $frame, rsp; 参数搬栈槽
// ============================================================
ls_bit64 emit_prologue:(Codegen *)cg, ib:(IrBuilder *)ib, fid:(ls_bit64)fid{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 *fnv[] = fs.next_vreg;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *fnvs[] = fs.vreg_sizes_start;
    ls_bit64 *vs[] = fnvs[fid];

    // 1. 算 max_vreg + 分配栈槽（按 vreg_sizes 累加）
    ls_bit64 max_vreg = fnv[fid];
    ls_bit64 off = 0;
    ls_bit64 i = 0;
    loop (; i <= max_vreg ; ; ;) {
        ls_bit64 *rs[] = cg.ra_slot;
        ls_bit64 *rz[] = cg.ra_size;
        ls_bit64 sz = vs[i];
        or (sz < 8) { sz = 8; };
        off = off + sz;
        rs[i] = 0 - off;
        rz[i] = sz;
        i = i + 1;
    };
    cg.ra_max_vreg = max_vreg;
    cg.ra_frame_size = (off + 15) / 16 * 16;

    // 2. 输出函数序言
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    .globl _", 12);
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "_", 1);
    ls_print_str_fd(cg.out_fd, fnp[fid], fnl[fid]);
    cg_puts(cg, ":\n", 2);
    cg_puts(cg, "    push %rbp", 13);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    mov %rsp, %rbp", 18);
    cg_puts(cg, "\n", 1);
    cg_puts(cg, "    sub $", 9);
    ls_print_int_fd(cg.out_fd, cg.ra_frame_size);
    cg_puts(cg, ", %rsp", 6);
    cg_puts(cg, "\n", 1);

    // 3. 参数从物理寄存器搬到栈槽
    ls_bit64 *fnp2[] = fs.n_params;
    ls_bit64 np = fnp2[fid];
    // 先数一下整数参数总数（栈参数偏移要用）
    ls_bit64 n_int_total = 0;
    ls_bit64 pj = 0;
    loop (; pj < np ; ; ;) {
        ls_bit64 *fnvf0[] = fs.vreg_is_float_start;
        ls_bit64 *vf0[] = fnvf0[fid];
        or (vf0[pj] == 0) { n_int_total = n_int_total + 1; };
        pj = pj + 1;
    };
    ls_bit64 int_idx = 0;
    ls_bit64 float_idx = 0;
    ls_bit64 pi = 0;
    loop (; pi < np ; ; ;) {
        ls_bit64 *rs2[] = cg.ra_slot;
        ls_bit64 offp = rs2[pi];
        ls_bit64 *fnvf[] = fs.vreg_is_float_start;
        ls_bit64 *vf[] = fnvf[fid];
        ls_bit64 is_float = vf[pi];
        or (is_float == 1) {
            or (float_idx < 8) {
                cg_puts(cg, "    movq %xmm", 13);
                ls_print_int_fd(cg.out_fd, float_idx);
                cg_puts(cg, ", ", 2);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
                float_idx = float_idx + 1;
            };
        };
        or (is_float == 0) {
            or (int_idx < 6) {
                cg_puts(cg, "    mov %", 9);
                or (int_idx == 0) { cg_puts(cg, "rdi", 3); };
                or (int_idx == 1) { cg_puts(cg, "rsi", 3); };
                or (int_idx == 2) { cg_puts(cg, "rdx", 3); };
                or (int_idx == 3) { cg_puts(cg, "rcx", 3); };
                or (int_idx == 4) { cg_puts(cg, "r8", 2); };
                or (int_idx == 5) { cg_puts(cg, "r9", 2); };
                cg_puts(cg, ", ", 2);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
            };
            // 第 7+ 个整数参数：调用方按 param[0..] 顺序 push，
            // 越靠后的参数地址越低。第 6 个（首个栈参数）在 16(%rbp)。
            or (int_idx >= 6) {
                cg_puts(cg, "    mov ", 8);
                ls_print_int_fd(cg.out_fd, 16 + (n_int_total - 1 - int_idx) * 8);
                cg_puts(cg, "(%rbp), %rax\n", 13);
                cg_puts(cg, "    mov %rax, ", 14);
                ls_print_int_fd(cg.out_fd, offp);
                cg_puts(cg, "(%rbp)\n", 7);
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
ls_bit64 emit_epilogue:(Codegen *)cg{
    cg_puts(cg, "    leave\n", 10);
    cg_puts(cg, "    ret", 7);        // 不含 \n
    cg_puts(cg, "\n", 1);                      // 输出 \n
    return 0;
}

// ============================================================
// S6.8: strtod_bits —— 十进制文本 → IEEE 754 double 位模式
//
// 纯整数算法，不依赖 libc strtod（自举版没有 libc）：
//   1. 解析 neg / mant（尾数整数）/ exp10（十进制指数）
//   2. 不变式 value = m * 2^e2，逐步调整得到 m ∈ [2^52, 2^53)
//   3. E = 1023 + e2 + 52
//
// ★ 2026-11-18：原来是「9 个硬编码字面量查表，表外一律返回 0」，
//   任何不在表里的浮点字面量都被编成 0.0 —— 严重缺陷。
//   现替换为与 src/main_ls/main.ls 同源的完整实现，并同步带上：
//     - B 修复：-0 保留符号位
//     - B 修复：次正规数（5e-324 / DBL_MIN 不再归零）
//   仍有已知未修：round-to-nearest（末位可能差 1 ULP）。
// ============================================================
ls_bit64 strtod_bits:(ls_bit64)s_ptr, s_len:(ls_bit64)s_len{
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

    ls_bit64 frac_2 = m - 4503599627370496;
    ls_bit64 bits = (ex << 52) | frac_2;
    or (neg == 1) {
        ls_bit64 sbit = 1;
        sbit = sbit << 63;
        bits = bits | sbit;
    };
    return bits;
}


// S8.10：vreg 是否无符号（当前函数内查表；越界按有符号）

// ============================================================
// S6.5: emit_inst（照 C 版 emit_inst）
// 单条 IR 指令翻译
// ============================================================
ls_bit64 emit_inst:(Codegen *)cg, ib:(IrBuilder *)ib, inst_idx:(ls_bit64)inst_idx{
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
    ls_bit64 dst      = dst_arr[inst_idx];
    ls_bit64 src1     = src1_arr[inst_idx];
    ls_bit64 src2     = src2_arr[inst_idx];
    ls_bit64 imm      = imm_arr[inst_idx];
    ls_bit64 lbl_ptr  = label_ptr_arr[inst_idx];
    ls_bit64_size lbl_len  = label_len_arr[inst_idx];

    // ===== S6.5a: 10 个基础 op =====
    or (op == IR_NOP) {
        cg_puts(cg, "    nop\n", 8);
        return 0;
    };
    or (op == IR_LABEL) {
        emit_label(cg, imm);
        return 0;
    };
    or (op == IR_JUMP) {
        cg_puts(cg, "    jmp .L_", 11);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_JUMP_IF) {
        load_vreg(cg, 0, src1);   // 0 = RAX
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    jne .L_", 11);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_JUMP_IF_NOT) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    je .L_", 10);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, "\n", 1);
        return 0;
    };
    or (op == IR_MOV) {
        // ⚠️ src1 是 ls_bit64（无符号），-1 会变成 0xFFFF...，
        //    "src1 < 0" / "src1 >= 0" 永远判不对！必须用 -1 哨兵显式比较。
        or (src1 != 0 - 1) {
            load_vreg(cg, 0, src1);   // RAX
            store_vreg(cg, dst, 0);
        };
        or (src1 == 0 - 1) {
            // 对齐 C 版：必须用 movq，mov $imm 是 32 位立即数，
            // 负数/大常量会被截断（C 版 codegen_x86_64.c:335 的同一修复）
            cg_puts(cg, "    movq $", 10);
            ls_print_int_fd(cg.out_fd, imm);
            cg_puts(cg, ", %rax\n", 7);
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_CONTRACT_CHECK) {
        // 契约守卫（三种契约共用）
        //   src1 == 0 → stderr 打印 "contract violation: <label>\n" → exit(1)
        //   label 语义（与 C 版 / 生产层统一）：
        //     · 调用点契约 @fun(cond)      → 被调函数名（"fun"）
        //     · 返回契约 return @(cond);   → 谓词原文（"(y != 0)"）
        //     · 变量契约 T x = @(cond)(E); → 谓词原文（"(x > 0)"）
        //   ABI：_ls_print_str_fd(fd, buf, len) → rdi=fd, rsi=buf, rdx=len
        // 组装 "contract violation: <label>\n"
        ls_bit64 msg_cap = 20 + lbl_len + 2;
        ls_bit64 msg_buf = ls_alloc(msg_cap);
        ls_bit64 msg_buf_bv = msg_buf;
        mc_lit(msg_buf_bv, "contract violation: ", 20);
        or (lbl_len > 0) {
            ls_bit64 msg_buf_dp = msg_buf;
            ls_bit64 lbl_ptr_sv = lbl_ptr;
            ls_memcpy(msg_buf_dp + 20, lbl_ptr_sv, lbl_len);
        };
        ls_bit64_size msg_len = 20 + lbl_len;
        // 末尾补换行（用 ls_strcat 思路：手工按字节写）
        ls_bit64 nl_buf = ls_alloc(2);
        ls_bit64 nl_buf_bv = nl_buf;
        mc_lit(nl_buf_bv, "\n", 1);
        ls_bit64 msg_buf_dp_2 = msg_buf;
        ls_bit64 nl_buf_sv = nl_buf;
        ls_memcpy(msg_buf_dp_2 + msg_len, nl_buf_sv, 1);
        msg_len = msg_len + 1;
        ls_bit64 msg_buf_dp_1699 = msg_buf;
        ls_bit64 str_id = add_string(cg, msg_buf_dp_1699, msg_len);
        ls_bit64 cc_id = cg.label_counter;
        cg.label_counter = cc_id + 1;

        load_vreg(cg, 0, src1);
        cg_puts(cg, "    test %rax, %rax\n", 20);
        cg_puts(cg, "    jne .Lccok_", 15);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, cc_id);
        cg_puts(cg, "\n", 1);

        // 消息：contract violation: <label>
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, str_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);     // buf
        cg_puts(cg, "    mov $2, %rdi\n", 17);  // fd = stderr
        // len = 20 + label_len + 1（换行）
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, msg_len);
        cg_puts(cg, ", %rdx\n", 7);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);
        cg_puts(cg, "    mov $1, %rdi\n", 17);
        cg_puts(cg, "    call _ls_exit\n", 18);

        cg_puts(cg, ".Lccok_", 7);
        ls_print_str_fd(cg.out_fd, cg.current_func_ptr, cg.current_func_len);
        cg_puts(cg, "_", 1);
        ls_print_int_fd(cg.out_fd, cc_id);
        cg_puts(cg, ":\n", 2);
        return 0;
    };

    or (op == IR_PROTOCOL_PRINT) {
        // v3.0 协议打印（--protocol-print）
        //   运行期输出 "[proto] <fname>#<idx> = <value>\n" 到 stderr
        // 前缀常量："[proto] " + fname + "#" + idx + " = "
        ls_bit64 pfx_cap = 8 + lbl_len + 32;
        ls_bit64 pfx_buf = ls_alloc(pfx_cap);
        ls_bit64 pfx_buf_bv = pfx_buf;
        mc_lit(pfx_buf_bv, "[proto] ", 8);
        ls_bit64_size pfx_len = 8;
        or (lbl_len > 0) {
            ls_bit64 pfx_buf_dp = pfx_buf;
            ls_bit64 lbl_ptr_sv_2 = lbl_ptr;
            ls_memcpy(pfx_buf_dp + pfx_len, lbl_ptr_sv_2, lbl_len);
            pfx_len = pfx_len + lbl_len;
        };
        ls_bit64 pfx_buf_bv_2 = pfx_buf;
        mc_lit(pfx_buf_bv_2 + pfx_len, "#", 1);
        pfx_len = pfx_len + 1;
        // 序号十进制
        or (imm == 0) {
            ls_bit64 z0 = ls_alloc(1);
            ls_bit64 z0_bv = z0;
            mc_lit(z0_bv, "0", 1);
            ls_bit64 pfx_buf_dp_2 = pfx_buf;
            ls_bit64 z0_sv = z0;
            ls_memcpy(pfx_buf_dp_2 + pfx_len, z0_sv, 1);
            pfx_len = pfx_len + 1;
        };
        or (imm > 0) {
            ls_bit64 digs[24];
            ls_bit64 nd = 0;
            ls_bit64 tv = imm;
            loop (; tv > 0 ; ; ;) {
                digs[nd] = tv - (tv / 10) * 10;
                tv = tv / 10;
                nd = nd + 1;
            };
            ls_bit64 di = 0;
            loop (; di < nd ; ; ;) {
                ls_bit64 chm = ls_alloc(1);
                ls_bit64 chm_bv = chm;
                mc_lit(chm_bv, "0", 1);
                ls_bit64 chp_bv = chm;
                chp_bv = 48 + digs[nd - 1 - di];
                ls_bit64 pfx_buf_dp_3 = pfx_buf;
                ls_bit64 chm_sv = chm;
                ls_memcpy(pfx_buf_dp_3 + pfx_len, chm_sv, 1);
                pfx_len = pfx_len + 1;
                di = di + 1;
            };
        };
        ls_bit64 pfx_buf_bv_2_1774 = pfx_buf;
        mc_lit(pfx_buf_bv_2_1774 + pfx_len, " = ", 3);
        pfx_len = pfx_len + 3;
        ls_bit64 pfx_buf_dp_1776 = pfx_buf;
        ls_bit64 pp_id = add_string(cg, pfx_buf_dp_1776, pfx_len);

        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, pp_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, pfx_len);
        cg_puts(cg, ", %rdx\n", 7);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);

        // 传参值
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    mov %rax, %rsi\n", 19);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    call _ls_print_int_fd\n", 26);

        // 换行
        ls_bit64 nl2m = ls_alloc(2);
        ls_bit64 nl2m_bv = nl2m;
        mc_lit(nl2m_bv, "\n", 1);
        ls_bit64 nl2_id = add_string(cg, nl2m, 1);
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, nl2_id);
        cg_puts(cg, "(%rip), %rsi\n", 13);
        cg_puts(cg, "    mov $2, %rdi\n", 17);
        cg_puts(cg, "    mov $1, %rdx\n", 17);
        cg_puts(cg, "    call _ls_print_str_fd\n", 26);
        return 0;
    };

    or (op == IR_TRUNC) {
        // 显式强转 / 窄类型赋值：按宽度截断并扩展
        //   无符号 → movzbq / movzwq / movl  （零扩展）
        //   有符号 → movsbq / movswq / movslq（符号扩展）
        load_vreg(cg, 0, src1);
        or (imm == 1 && src2 == 1) { cg_puts(cg, "    movsbq %al, %rax\n", 21); };
        or (imm == 1 && src2 != 1) { cg_puts(cg, "    movzbq %al, %rax\n", 21); };
        or (imm == 2 && src2 == 1) { cg_puts(cg, "    movswq %ax, %rax\n", 21); };
        or (imm == 2 && src2 != 1) { cg_puts(cg, "    movzwq %ax, %rax\n", 21); };
        or (imm == 4 && src2 == 1) { cg_puts(cg, "    movslq %eax, %rax\n", 22); };
        or (imm == 4 && src2 != 1) { cg_puts(cg, "    movl %eax, %eax\n", 20); };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_LOAD) {
        load_vreg(cg, 0, src1);
        or (imm == 1) { cg_puts(cg, "    movzbq (%rax), %rax\n", 24); };
        or (imm == 2) { cg_puts(cg, "    movzwq (%rax), %rax\n", 24); };
        or (imm == 4) { cg_puts(cg, "    movl (%rax), %eax\n", 22); };
        or (imm != 1 && imm != 2 && imm != 4) {
            cg_puts(cg, "    mov (%rax), %rax\n", 21);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_STORE) {
        load_vreg(cg, 0, dst);
        load_vreg(cg, 1, src1);
        or (imm == 1) { cg_puts(cg, "    movb %cl, (%rax)\n", 21); };
        or (imm == 2) { cg_puts(cg, "    movw %cx, (%rax)\n", 21); };
        or (imm == 4) { cg_puts(cg, "    movl %ecx, (%rax)\n", 22); };
        or (imm != 1 && imm != 2 && imm != 4) {
            cg_puts(cg, "    mov %rcx, (%rax)\n", 21);
        };
        return 0;
    };
    or (op == IR_ADD) {
        load_vreg(cg, 0, src1);   // RAX
        or (src2 != 0 - 1) {
            load_vreg(cg, 1, src2);   // RCX
            cg_puts(cg, "    add %rcx, %rax\n", 19);
        };
        or (src2 == 0 - 1) {
            cg_puts(cg, "    add $", 9);
            ls_print_int_fd(cg.out_fd, imm);
            cg_puts(cg, ", %rax\n", 7);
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
        cg_puts(cg, "    lea ", 8);
        ls_print_int_fd(cg.out_fd, base);
        cg_puts(cg, "(%rbp), %rax", 12);
        cg_puts(cg, "\n", 1);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_GLOBAL) {
        // ★ 2026-11-19：取全局变量地址 → lea <sym>(%rip), %rax
        //   label_ptr/label_len 里放的是汇编符号名 "__ls_g_<name>"
        cg_puts(cg, "    lea ", 8);
        or (lbl_ptr != 0) { ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len); };
        cg_puts(cg, "(%rip), %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_I2F) {
        // ★ 2026-11-19：整数 → 浮点（cvtsi2sdq）
        //   浮点 vreg 走 xmm 槽（store_vreg 传 xmm 寄存器号 0 + 浮点标记），
        //   这里直接按 C 版做法：cvtsi2sdq → movsd 到 vreg 槽
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    cvtsi2sdq %rax, %xmm0\n", 26);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_SUB) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    sub %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };    or (op == IR_MUL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    imul %rcx, %rax\n", 20);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_RET) {
        or (src1 != 0 - 1) {
            load_vreg(cg, 0, src1);   // RAX
            // 浮点返回值：rax → xmm0
            ls_bit64 is_f = vreg_get_float(ib, cg.current_fn_idx, src1);
            or (is_f == 1) {
                cg_puts(cg, "    movq %rax, %xmm0\n", 21);
            };
        };
        /* ★ 2026-12-21 对齐自举版 codegen.ls（C 版 §7.3/§2.9）：
           ls_void 函数返回时清 rax —— 否则 rax 是最后一条指令的残留值，
           _start 把 `call main` 后的 rax 当 exit code → ls_void main() 退出码是垃圾值 */
        or (src1 == 0 - 1) {
            cg_puts(cg, "    xorq %rax, %rax\n", 20);
        };
        emit_epilogue(cg);
        return 0;
    };

    // ===== S6.5b: DIV / MOD / NEG =====
    // S8.10：左操作数无符号 → xorl %edx（零扩展）+ div；否则 cqo + idiv
    or (op == IR_DIV) {
        load_vreg(cg, 0, src1);   // RAX
        load_vreg(cg, 1, src2);   // RCX
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    xorl %edx, %edx\n", 20);
            cg_puts(cg, "    div %rcx\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    cqo\n", 8);
            cg_puts(cg, "    idiv %rcx\n", 14);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MOD) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    xorl %edx, %edx\n", 20);
            cg_puts(cg, "    div %rcx\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    cqo\n", 8);
            cg_puts(cg, "    idiv %rcx\n", 14);
        };
        store_vreg(cg, dst, 2);   // RDX
        return 0;
    };
    or (op == IR_NEG) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    neg %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: AND / OR / XOR / NOT / SHL / SHR =====
    or (op == IR_AND) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    and %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_OR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    or %rcx, %rax\n", 18);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_XOR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    xor %rcx, %rax\n", 19);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_NOT) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    not %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHL) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    shl %cl, %rax\n", 18);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SHR) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
            cg_puts(cg, "    shr %cl, %rax\n", 18);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
            cg_puts(cg, "    sar %cl, %rax\n", 18);
        };
        store_vreg(cg, dst, 0);
        return 0;
    };

    // ===== S6.5b: 比较（CMP_EQ / CMP_NE / CMP_LT / CMP_GT / CMP_LE / CMP_GE）=====
    or (op == IR_CMP_EQ) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    sete %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setne %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setb %cl\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setl %cl\n", 13);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    seta %cl\n", 13);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setg %cl\n", 13);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setbe %cl\n", 14);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setle %cl\n", 14);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE) {
        load_vreg(cg, 0, src1);
        load_vreg(cg, 1, src2);
        cg_puts(cg, "    cmp %rcx, %rax\n", 19);
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 1) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setae %cl\n", 14);
        };
        or (vreg_get_unsigned(ib, cg.current_fn_idx, src1) == 0) {
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
            cg_puts(cg, "    setge %cl\n", 14);
        };
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    // ===== S6.5b: 函数 =====
    or (op == IR_PARAM) {
        ls_bit64 idx = imm;
        // 判断浮点参数：用 vreg_is_float（C 版靠 inst->label == "f"，自举版靠 vreg_is_float）
        ls_bit64 is_f_2 = vreg_get_float(ib, cg.current_fn_idx, src1);
        or (is_f_2 == 1) {
            // 浮点参数走 xmm0-xmm7
            or (idx < 8) {
                load_vreg(cg, 0, src1);   // RAX
                cg_puts(cg, "    movq %rax, %xmm", 19);
                ls_print_int_fd(cg.out_fd, idx);
                cg_puts(cg, "\n", 1);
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
        // 6+ 栈传参（SysV）：对齐 C 版 emit_inst(IR_PARAM) —— 值装 rax 后 push。
        // 调用方按 idx 递增顺序 push（idx6 先，idx7 后），callee 读 16/24(%rbp)。
        or (idx >= 6) {
            load_vreg(cg, 0, src1);                  // rax = 值
            cg_puts(cg, "    push %rax\n", 14);
        };
        return 0;
    };
    or (op == IR_CALL) {
        cg_puts(cg, "    call _", 10);
        or (lbl_ptr != 0) {
            ls_print_str_fd(cg.out_fd, lbl_ptr, lbl_len);
        };
        cg_puts(cg, "\n", 1);
        or (dst != 0 - 1) {
            // 浮点返回值：xmm0 → rax
            ls_bit64 is_f_3 = vreg_get_float(ib, cg.current_fn_idx, dst);
            or (is_f_3 == 1) {
                cg_puts(cg, "    movq %xmm0, %rax\n", 21);
            };
            store_vreg(cg, dst, 0);
        };
        return 0;
    };

    // ===== S6.8a: 浮点算术 / 比较 =====
        // ===== S6.8a: 浮点算术 / 比较 =====
    or (op == IR_MOV_F) {
        or (lbl_ptr != 0) {
            ls_bit64 bits = strtod_bits(lbl_ptr, lbl_len);
            cg_puts(cg, "    movabs $", 12);            // 12（不是 13）
            ls_print_int_fd(cg.out_fd, bits);
            cg_puts(cg, ", %rax\n", 7);
            store_vreg(cg, dst, 0);
        };
        or (lbl_ptr == 0 && src1 >= 0) {
            load_vreg(cg, 0, src1);
            store_vreg(cg, dst, 0);
        };
        return 0;
    };
    or (op == IR_ADD_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    addsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_SUB_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    subsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_MUL_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    mulsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_DIV_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    divsd %xmm1, %xmm0\n", 23);
        cg_puts(cg, "    movq %xmm0, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_F2I) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        cg_puts(cg, "    cvttsd2si %xmm0, %rax\n", 26);   // 26（不是 25）
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_EQ_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);    // 25（不是 23）
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    sete %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_NE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setne %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LT_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setb %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GT_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    seta %cl\n", 13);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_LE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setbe %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };
    or (op == IR_CMP_GE_F) {
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    movq %rax, %xmm0\n", 21);
        load_vreg(cg, 0, src2);
        cg_puts(cg, "    movq %rax, %xmm1\n", 21);
        cg_puts(cg, "    ucomisd %xmm1, %xmm0\n", 25);
        // ⚠️ setcc 只写 al 低 8 位，必须零扩展；
        // 但不能先 xor（会清掉 cmp 的 ZF），改用 cl + movzbq
        cg_puts(cg, "    setae %cl\n", 14);
        cg_puts(cg, "    movzbq %cl, %rax\n", 21);
        store_vreg(cg, dst, 0);
        return 0;
    };

    or (op == IR_STR) {
        ls_bit64 str_id_2 = add_string(cg, lbl_ptr, lbl_len);
        cg_puts(cg, "    lea .Lstr_", 14);
        ls_print_int_fd(cg.out_fd, str_id_2);
        cg_puts(cg, "(%rip), %rax\n", 13);
        store_vreg(cg, dst, 0);
        return 0;
    };

    // COPY_N（struct 按值拷贝）：*dst 块 <- *src1，共 imm 字节（8 的倍数）。
    // dst 是本地块，块首地址 = ra_slot[dst]（与 IR_ADDR 同算法）；
    // src1 是持有源指针的值槽，先 load 出指针。按 8 字节块循环拷贝。
    or (op == IR_COPY_N) {
        ls_bit64 *cs[] = cg.ra_slot;
        ls_bit64 cdoff = cs[dst];
        cg_puts(cg, "    lea ", 8);
        ls_print_int_fd(cg.out_fd, cdoff);
        cg_puts(cg, "(%rbp), %r10\n", 13);
        load_vreg(cg, 0, src1);
        cg_puts(cg, "    mov $", 9);
        ls_print_int_fd(cg.out_fd, imm);
        cg_puts(cg, ", %rcx\n", 7);
        ls_bit64 cp_id = cg.label_counter;
        cg.label_counter = cp_id + 1;
        cg_puts(cg, ".Lcp_", 5);
        ls_print_int_fd(cg.out_fd, cp_id);
        cg_puts(cg, ":\n", 2);
        cg_puts(cg, "    mov (%rax), %r11\n", 21);
        cg_puts(cg, "    mov %r11, (%r10)\n", 21);
        cg_puts(cg, "    add $8, %rax\n", 17);
        cg_puts(cg, "    add $8, %r10\n", 17);
        cg_puts(cg, "    sub $8, %rcx\n", 17);
        cg_puts(cg, "    jnz .Lcp_", 13);
        ls_print_int_fd(cg.out_fd, cp_id);
        cg_puts(cg, "\n", 1);
        return 0;
    };

    // S8.11：switch 分派区的指令由 emit_switch_block 整段消费，
    // 万一漏到这里（不该发生）也只吞掉，不产生 "# unknown op"
    or (op == IR_SWITCH) { return 0; };
    or (op == IR_CASE) { return 0; };
    or (op == IR_DEFAULT) { return 0; };
    or (op == IR_END_SWITCH) { return 0; };

    // 兜底
    cg_puts(cg, "    # unknown op\n", 17);

    // S6.5b 补其他 33 个 op


    return 0;
}

// ============================================================
// S6.6: ls_codegen_func / ls_codegen_module
// ============================================================
ls_bit64 ls_codegen_func:(Codegen *)cg, ib:(IrBuilder *)ib, fid:(ls_bit64)fid{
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
    // prev 是 IR_JUMP / IR_RET 之后的非 LABEL 指令一律不发射。
    // LABEL 必须照常发射（定义跳转落点），并且要清除「不可达」状态。
    ls_bit64 prev_op = 0 - 1;
    loop (; cur != 0 ; ; ;) {
        /* S8.11：SWITCH 块整段消费，跳到 END_SWITCH 之后 */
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
        ls_bit64 *iop_2[] = is.op;
        tail_op = iop_2[ftl[fid]];
    };
    or (tail_op != IR_RET) {
        cg_puts(cg, "    mov $0, %rax\n", 17);
        cg_puts(cg, "    leave\n", 10);
        cg_puts(cg, "    ret\n", 8);
    };

    return 0;
}

ls_bit64 ls_codegen_module:(Codegen *)cg, ib:(IrBuilder *)ib, mid:(ls_bit64)mid{
    cg_puts(cg, "    .text\n", 10);
    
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
        cg_puts(cg, "\n    .section __TEXT,__cstring,cstring_literals\n", 48);
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            cg_puts(cg, ".Lstr_", 6);
            ls_print_int_fd(cg.out_fd, si);
            cg_puts(cg, ":\n", 2);
            cg_puts(cg, "    .asciz \"", 12);
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { emit_str(cg, "\\\"", 2); };
                or (c == 92)  { cg_puts(cg, "\\\\", 2); };
                or (c == 10)  { cg_puts(cg, "\\n", 2); };
                or (c == 9)   { cg_puts(cg, "\\t", 2); };
                or (c == 13)  { cg_puts(cg, "\\r", 2); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            emit_str(cg, "\"\n", 2);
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
        cg_puts(cg, "\n    .section __TEXT,__proof\n", 29);
        emit_str(cg, "    .ascii \"LSPROOF1\"\n", 22);
        cg_puts(cg, "    .long 1\n", 12);
        // 总契约数
        ls_bit64 total = 0;
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_2 = start + fi2;
            ls_bit64 *fnc2[] = fs.n_contracts;
            total = total + fnc2[fid2_2];
            fi2 = fi2 + 1;
        };
        cg_puts(cg, "    .long ", 10);
        ls_print_int_fd(cg.out_fd, total);
        cg_puts(cg, "\n", 1);
        // 每个契约
        fi2 = 0;
        loop (; fi2 < cnt ; ; ;) {
            ls_bit64 fid2_3 = start + fi2;
            // 契约数
            ls_bit64 *fnc3[] = fs.n_contracts;
            ls_bit64 nc = fnc3[fid2_3];
            // 契约块
            ls_bit64 *fncs[] = fs.contracts_start;
            ls_bit64 cbase = fncs[fid2_3];
            // 函数名
            ls_bit64 fname_ptr = fnp[fid2_3];
            ls_bit64_size fname_len = fnl[fid2_3];
            // 函数签名哈希
            ls_bit64 *fnsh[] = fs.func_sig_hash;
            ls_bit64 fsh = fnsh[fid2_3];
            ls_bit64 ci = 0;
            loop (; ci < nc ; ; ;) {
                // 契约结构：type / cond_text / msg / cond_hash / contract_hash / func_sig_hash
                // 每个契约 8 个 ls_bit64（64 字节）
                ls_bit64 *cb[] = cbase;
                ls_bit64 ctype = cb[ci * 8 + 0];
                ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                ls_bit64_size ccond_len = cb[ci * 8 + 2];
                ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                ls_bit64_size cmsg_len = cb[ci * 8 + 4];
                ls_bit64 ccond_hash = cb[ci * 8 + 5];
                ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                // 函数名
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, fname_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                ls_bit64 fni = 0;
                loop (; fni < fname_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                    fni = fni + 1;
                };
                emit_str(cg, "\"\n", 2);
                // func_sig_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(fsh);
                cg_puts(cg, "\n", 1);
                // contract_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(ccontract_hash);
                cg_puts(cg, "\n", 1);
                // type
                cg_puts(cg, "    .byte ", 10);
                or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };  // guard 5
                or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };  // ensure 6
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                or (ctype == 0) { cg_puts(cg, "guard", 5); };
                or (ctype == 1) { cg_puts(cg, "ensure", 6); };
                emit_str(cg, "\"\n", 2);
                // cond_text
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, ccond_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                ls_bit64 cti = 0;
                loop (; cti < ccond_len ; ; ;) {
                    ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                    cti = cti + 1;
                };
                emit_str(cg, "\"\n", 2);
                // cond_hash
                cg_puts(cg, "    .quad ", 10);
                ls_print_uint(ccond_hash);
                cg_puts(cg, "\n", 1);
                // msg
                cg_puts(cg, "    .short ", 11);
                ls_print_int_fd(cg.out_fd, cmsg_len);
                cg_puts(cg, "\n", 1);
                cg_puts(cg, "    .ascii \"", 12);
                // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                or (cmsg_ptr != 0) {
                    ls_bit64 mi = 0;
                    loop (; mi < cmsg_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                        mi = mi + 1;
                    };
                };
                emit_str(cg, "\"\n", 2);
                ci = ci + 1;
            };
            fi2 = fi2 + 1;
        };
        emit_str(cg, "    .ascii \"LSPROOFE\"\n", 22);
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
open ls_bit64 ls_codegen_all:(Codegen *)cg, ib:(IrBuilder *)ib{
    cg_puts(cg, "    .text\n", 10);

    // ★ 2026-12-08：先在 .bss 里为每个模块级变量留 8 字节槽位
    //   符号名 __ls_g_<name>，IR_GLOBAL 用 lea __ls_g_<name>(%rip) 取地址
    //   gvar 表由 ir.ls 维护（ib.gvar_* / n_gvars），这里只负责发 .bss 段。
    or (ib.n_gvars > 0) {
        cg_puts(cg, "\n    .section __DATA,__lsgdata\n", 31);
        cg_puts(cg, "    .p2align 3\n", 15);
        ls_bit64 *gnp[] = ib.gvar_name_ptr;
        ls_bit64 *gnl[] = ib.gvar_name_len;
        ls_bit64 *gby[] = ib.gvar_bytes;
        ls_bit64 gi = 0;
        loop (; gi < ib.n_gvars ; ; ;) {
            ls_bit64 nm_ptr = gnp[gi];
            ls_bit64_size nm_len = gnl[gi];
            ls_bit64 symb = ls_alloc(nm_len + 8);
            ls_bit64 sl2 = gvar_sym_name(nm_ptr, nm_len, symb);
            cg_puts(cg, "    ", 4);
            ls_print_str_fd(cg.out_fd, symb, sl2);
            cg_puts(cg, ":\n", 2);
            // 按变量真实字节数分配（数组=元素数×8；标量=8）。<8 兜底成 8。
            ls_bit64 gb = gby[gi];
            or (gb < 8) { gb = 8; };
            cg_puts(cg, "    .zero ", 10);
            ls_print_int_fd(cg.out_fd, gb);
            cg_puts(cg, "\n", 1);
            gi = gi + 1;
        };
        // 切回 .text：否则函数体会被汇编进 __bss
        cg_puts(cg, "\n    .text\n", 11);
    };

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

    // ★ 模块构造器表（对齐自举版 codegen.ls）：__DATA,__ls_ctor 哨兵 + 条目
    ls_bit64 *fnict[] = fs.is_ctor;
    ls_bit64 n_ctor = 0;
    ls_bit64 ci0 = 0;
    loop (; ci0 < fs.n_funcs ; ci0 = ci0 + 1 ;0;) {
        or (fnict[ci0] == 1) { n_ctor = n_ctor + 1; };
    };
    ls_bit64 *cnp_a[] = fs.name_ptr;
    ls_bit64 *cnl_a[] = fs.name_len;
    cg_puts(cg, "\n    .section __DATA,__ls_ctor\n", 31);
    cg_puts(cg, "    .p2align 3\n", 15);
    cg_puts(cg, "    .globl __ls_ctor_begin\n", 27);
    cg_puts(cg, "__ls_ctor_begin:\n", 17);
    cg_puts(cg, "    .quad 0\n", 12);
    ls_bit64 ctk = 0;
    loop (; ctk < fs.n_funcs ; ctk = ctk + 1 ;0;) {
        or (fnict[ctk] == 1) {
            cg_puts(cg, "    .quad _", 11);
            ls_bit64 cnp = cnp_a[ctk];
            ls_bit64 cnl = cnl_a[ctk];
            ls_bit64 cj = 0;
            loop (; cj < cnl ; cj = cj + 1 ;0;) {
                ls_print_str_fd(cg.out_fd, cnp + cj, 1);
            };
            cg_puts(cg, "\n", 1);
        };
    };
    cg_puts(cg, "    .globl __ls_ctor_end\n", 25);
    cg_puts(cg, "__ls_ctor_end:\n", 15);
    cg_puts(cg, "    .quad 0\n", 12);
    cg_puts(cg, "\n    .text\n", 11);

    // 2. 字符串常量表（和 ls_codegen_module 一样，但需要收集所有 func 的 str）
    // 注意：字符串常量在 cg.str_* 里，跨函数共享（ls_codegen_func 里 add_string）
    or (cg.n_strings > 0) {
        cg_puts(cg, "\n    .section __TEXT,__cstring,cstring_literals\n", 48);
        ls_bit64 si = 0;
        ls_bit64 *sp[] = cg.str_ptr;
        ls_bit64 *sl[] = cg.str_len;
        loop (; si < cg.n_strings ; ; ;) {
            cg_puts(cg, ".Lstr_", 6);
            ls_print_int_fd(cg.out_fd, si);
            cg_puts(cg, ":\n", 2);
            cg_puts(cg, "    .asciz \"", 12);
            ls_bit64 sj = 0;
            ls_bit64 sptr = sp[si];
            ls_bit64 slen = sl[si];
            loop (; sj < slen ; ; ;) {
                ls_bit64 c = ls_char_at(sptr, sj);
                or (c == 34)  { emit_str(cg, "\\\"", 2); };
                or (c == 92)  { cg_puts(cg, "\\\\", 2); };
                or (c == 10)  { cg_puts(cg, "\\n", 2); };
                or (c == 9)   { cg_puts(cg, "\\t", 2); };
                or (c == 13)  { cg_puts(cg, "\\r", 2); };
                or (c != 34 && c != 92 && c != 10 && c != 9 && c != 13) {
                    ls_print_str_fd(cg.out_fd, sptr + sj, 1);
                };
                sj = sj + 1;
            };
            emit_str(cg, "\"\n", 2);
            si = si + 1;
        };
    };

    // 3. .proof 段（遍历所有 module 的所有 func）
    ls_bit64 has_proof = 0;
    m = 0;
    loop (; m < nm ; ; ;) {
        ls_bit64 start_2 = mfs[m];
        ls_bit64 cnt_2 = mfc[m];
        ls_bit64 fi = 0;
        loop (; fi < cnt_2 ; ; ;) {
            ls_bit64 fid2 = start_2 + fi;
            ls_bit64 *fnc[] = fs.n_contracts;
            or (fnc[fid2] > 0) { has_proof = 1; };
            fi = fi + 1;
        };
        m = m + 1;
    };

    or (has_proof == 1) {
        cg_puts(cg, "\n    .section __TEXT,__proof\n", 29);
        emit_str(cg, "    .ascii \"LSPROOF1\"\n", 22);
        cg_puts(cg, "    .long 1\n", 12);

        // 总契约数
        ls_bit64 total = 0;
        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_3 = mfs[m];
            ls_bit64 cnt_3 = mfc[m];
            ls_bit64 fi_2 = 0;
            loop (; fi_2 < cnt_3 ; ; ;) {
                ls_bit64 fid2_2 = start_3 + fi_2;
                ls_bit64 *fnc2[] = fs.n_contracts;
                total = total + fnc2[fid2_2];
                fi_2 = fi_2 + 1;
            };
            m = m + 1;
        };
        cg_puts(cg, "    .long ", 10);
        ls_print_int_fd(cg.out_fd, total);
        cg_puts(cg, "\n", 1);

        // 每个 func 的每个契约
        ls_bit64 *fnp[] = fs.name_ptr;
        ls_bit64 *fnl[] = fs.name_len;
        ls_bit64 *fnsh[] = fs.func_sig_hash;
        ls_bit64 *fncs[] = fs.contracts_start;

        m = 0;
        loop (; m < nm ; ; ;) {
            ls_bit64 start_4 = mfs[m];
            ls_bit64 cnt_4 = mfc[m];
            ls_bit64 fi2 = 0;
            loop (; fi2 < cnt_4 ; ; ;) {
                ls_bit64 fid2_3 = start_4 + fi2;
                ls_bit64 *fnc3[] = fs.n_contracts;
                ls_bit64 nc = fnc3[fid2_3];
                ls_bit64 cbase = fncs[fid2_3];
                ls_bit64 fname_ptr = fnp[fid2_3];
                ls_bit64_size fname_len = fnl[fid2_3];
                ls_bit64 fsh = fnsh[fid2_3];
                ls_bit64 ci = 0;
                loop (; ci < nc ; ; ;) {
                    ls_bit64 *cb[] = cbase;
                    ls_bit64 ctype = cb[ci * 8 + 0];
                    ls_bit64 ccond_ptr = cb[ci * 8 + 1];
                    ls_bit64_size ccond_len = cb[ci * 8 + 2];
                    ls_bit64 cmsg_ptr = cb[ci * 8 + 3];
                    ls_bit64_size cmsg_len = cb[ci * 8 + 4];
                    ls_bit64 ccond_hash = cb[ci * 8 + 5];
                    ls_bit64 ccontract_hash = cb[ci * 8 + 6];
                    ls_bit64 cfsh = cb[ci * 8 + 7];

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, fname_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    ls_bit64 fni = 0;
                    loop (; fni < fname_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, fname_ptr + fni, 1);
                        fni = fni + 1;
                    };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(cfsh);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(ccontract_hash);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .byte ", 10);
                    or (ctype == 0) { ls_print_int_fd(cg.out_fd, 5); };
                    or (ctype == 1) { ls_print_int_fd(cg.out_fd, 6); };
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    or (ctype == 0) { cg_puts(cg, "guard", 5); };
                    or (ctype == 1) { cg_puts(cg, "ensure", 6); };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, ccond_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    ls_bit64 cti = 0;
                    loop (; cti < ccond_len ; ; ;) {
                        ls_print_str_fd(cg.out_fd, ccond_ptr + cti, 1);
                        cti = cti + 1;
                    };
                    emit_str(cg, "\"\n", 2);

                    cg_puts(cg, "    .quad ", 10);
                    ls_print_uint(ccond_hash);
                    cg_puts(cg, "\n", 1);

                    cg_puts(cg, "    .short ", 11);
                    ls_print_int_fd(cg.out_fd, cmsg_len);
                    cg_puts(cg, "\n", 1);
                    cg_puts(cg, "    .ascii \"", 12);
                    // ⚠️ 特别点 1：cmsg_ptr == 0 时不能 ls_print_str
                    or (cmsg_ptr != 0) {
                        ls_bit64 mi = 0;
                        loop (; mi < cmsg_len ; ; ;) {
                            ls_print_str_fd(cg.out_fd, cmsg_ptr + mi, 1);
                            mi = mi + 1;
                        };
                    };
                    emit_str(cg, "\"\n", 2);

                    ci = ci + 1;
                };
                fi2 = fi2 + 1;
            };
            m = m + 1;
        };
        emit_str(cg, "    .ascii \"LSPROOFE\"\n", 22);
    };

    return 0;
}

// ============================================================
// 单独构建入口（改名 codegen_cli，避免与 main.ls 的 main 撞符号）
// 用法：codegen [--emit-asm] <源文件>  → 汇编打到 stdout
// 单独测试时由 build/ 临时入口调 codegen_cli。
// ============================================================
open ls_bit64 codegen_cli:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init(67108864);   // 64MB
    ls_bit64 a1 = ls_argv_at(argv, 1);
    ls_bit64 fpath = a1;
    ls_bit64 ea = as_lit("--emit-asm");
    or (str_eq(a1, 10, ea, 10) == 1) {
        fpath = ls_argv_at(argv, 2);
    };
    ls_bit64_size fpath_len = ls_strlen(fpath);

    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        sema_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 2; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 3;
        };

        li = li + 1;
    };

    Codegen *cg = ls_codegen_create(1, 1);
    ls_codegen_all(cg, big_ib);
    return 0;
}

// 自举 codegen 入口（与其他层 xxx_run 统一命名）；Makefile 临时 entry 调此函数
open ls_bit64 codegen_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    return codegen_cli:argc,argv:argv;
}


// ============================================================
// ===== 合并区块：源文件 main.ls =====
// ============================================================
// ============================================================
// main.ls —— 自举编译器主程序（驱动入口）
//   import 各层库（lexer/parser/sema/ir/codegen/ast_def 及工具库），
//   解析命令行、按阶段调用各层，汇总为最终可执行编译器。
// ============================================================

// 各层库

// 工具库（纯函数 / TRANSIENT 分配 / PERSISTENT 分配）

// ===== 编译选项（优化 #4：原散装全局 g_ctr_* 收敛为结构体）=====
//   main_compile 已 10 参逼近 11 上限，故把契约开关聚合成单个指针参数传递。
open bitGroup CompileOptions {
    ls_bit64 ctr_chk;
    ls_bit64 ctr_emit;
    ls_bit64 ctr_strict;
}

open CompileOptions * compile_options_new:(ls_bit64)chk, emit:(ls_bit64)emit, strict:(ls_bit64)strict{
    ls_mem *om = ls_alloc(64);
    CompileOptions *o = om;
    o.ctr_chk = chk;
    o.ctr_emit = emit;
    o.ctr_strict = strict;
    return o;
}

// ===== IR 构建状态位（driver 打印失败位用）=====



// ===== 运行时依赖（BaseLibrary / platform lslib 提供）=====
// [dup extern removed] extern ls_mem *ls_alloc(ls_bit64 n);
// [dup extern removed] extern ls_mem *ls_alloc_p(ls_bit64 n);   // PERSISTENT 层（AST/SymTab/IR/Loader）
extern ls_bit64 ls_arena_used:();
// [dup extern removed] extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_memset(ls_bit64 dst, ls_bit64 val, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
// [dup extern removed] arena_ar_reset —— 统一单层 arena，改用 ls_arena_reset（若需要）

// 字符串字面量直传 ls_bit8* 形参（对齐 sema.ls 的 put_str）



extern ls_bit64 ls_fork:();
extern ls_bit64 ls_execve:(ls_bit64)path, argv:(ls_bit64)argv, envp:(ls_bit64)envp;
extern ls_bit64 ls_waitpid:(ls_bit64)pid, status_ptr:(ls_bit64)status_ptr, options:(ls_bit64)options;
extern ls_bit64 ls_exit:(ls_bit64)code;

extern ls_bit64 ls_dup:(ls_bit64)fd;
extern ls_bit64 ls_dup2:(ls_bit64)oldfd, newfd:(ls_bit64)newfd;

// ===== 字面量/字节辅助 =====
// 字符串字面量直传 ls_bit8* 形参

// 把字符串字面量转成 ls_bit64 指针值（解绑「字面量不能直传 ls_bit64 形参」限制）
ls_bit64 lit_ptr:(ls_bit8 *)s{
    ls_bit64 sv = s;
    return sv;
}

// 往 dst 写一个字节（对齐 C 版逐字节写，避免 8 字节 store 越界覆盖）
ls_bit64 emit_byte:(ls_bit64)dst, v:(ls_bit64)v{
    ls_bit64 tmp = ls_alloc(8);
    ls_bit64 *tp[] = tmp;
    tp[0] = v;
    ls_memcpy(dst, tmp, 1);
    return 0;
}
extern ls_bit64 ls_nprint_uint_to:(ls_bit64)fd, x:(ls_bit64)x;

// ===== --dump-tokens 辅助 =====
ls_bit64 tok_kind_str:(ls_bit64)k{
    or (k == TOK_EOF)           { return "EOF"; };
    or (k == TOK_ERROR)         { return "ERROR"; };
    or (k == TOK_IDENT)         { return "IDENT"; };
    or (k == TOK_INT_LIT)       { return "INT_LIT"; };
    or (k == TOK_STRING_LIT)    { return "STRING_LIT"; };
    or (k == TOK_FLOAT_LIT)     { return "FLOAT_LIT"; };
    or (k == TOK_KW_VOID)    { return "ls_void"; };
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

ls_bit64 dump_tokens_all:(Parser *)p{
    ls_bit64 j = 0;
    loop (; j < p.tok_count ; ; ;) {
        ls_bit64 k = get_tok_kind(p, j);
        or (k == TOK_EOF) { loopStop; };
        ls_bit64 _xq637 = get_tok_line(p, j);
        ls_print_int(_xq637);
        ls_emit_print_str(":");
        ls_bit64 _xq639 = get_tok_col(p, j);
        ls_print_int(_xq639);
        ls_emit_print_str(": ");
        ls_bit64 _xq641 = tok_kind_str(k);
        ls_mem *ks = _xq641;
        ls_emit_print_str(ks);
        or (k == TOK_IDENT) {
            ls_bit64 sp = get_tok_str_ptr(p, j);
            ls_bit64 sl = get_tok_str_len(p, j);
            or (sp != 0 && sl > 0) {
                ls_emit_print_str(" '");
                ls_print_str_fd(1, sp, sl);
                ls_emit_print_str("'");
            };
        };
        or (k == TOK_INT_LIT) {
            ls_emit_print_str(" ");
            ls_bit64 _tk_int = get_tok_int(p, j);
            ls_print_int(_tk_int);
        };
        ls_print_ln();
        j = j + 1;
    };
    return 0;
}

// ===== 驱动入口 =====
ls_bit64 main_emit_asm:(ls_bit64)fpath, fpath_len:(ls_bit64)fpath_len{
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        parser_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 1;
        };

        li = li + 1;
    };

    Codegen *cg = ls_codegen_create(0, 1);
    ls_codegen_all(cg, big_ib);
    return 0;
}

// --dump-ir 分支（从原 main 里提取）
ls_bit64 main_dump_ir:(ls_bit64)fpath, fpath_len:(ls_bit64)fpath_len{
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        parser_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        IrBuilder *ib = ir_builder_new(256);
        ib.p = p;
        SymTab *st = symtab_new();
        ib.st = st;
        ls_bit64 mid = build_module(ib, ast_id);

        or (ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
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
ls_bit64 print_err_hint:(ls_bit64)p, n:(ls_bit64)n{
    ls_print_str_fd(2, p, n);
    return 0;
}
ls_bit64 main_compile:(ls_bit64)input, input_len:(ls_bit64)input_len,
                      output:(ls_bit64)output,
                      emit_asm_only:(ls_bit64)emit_asm_only, emit_obj_only:(ls_bit64)emit_obj_only,
                      dump_ast:(ls_bit64)dump_ast, dump_tokens:(ls_bit64)dump_tokens, dump_sema:(ls_bit64)dump_sema,
                      verbose:(ls_bit64)verbose, envp:(ls_bit64)envp, opts:(CompileOptions *)opts{
    // 优化 #4：契约开关经 CompileOptions 结构体传入（原散装全局 g_ctr_* 已删）
    ls_bit64_symbol fd = ls_open(input, 0, 0);
    or (fd < 0) {
        ls_emit_print_str("error: cannot open file: ");
        ls_mem *inp_p = input;
        ls_emit_print_str(inp_p);
        ls_emit_print_str("\n");
        return 1;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    Parser *p = parser_new(buf, n, 256);
    parser_tokenize(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_mem *em_p = p.err_msg_ptr;
        ls_emit_print_str(em_p);
        ls_emit_print_str(" at ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        return 1;
    };
    // S9.2 阶段计时探针（测完保留注释，下次可直接复用）
    // or (emit_asm_only == 2) { return 0; };
    ls_bit64 ast_id = parse_module(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_mem *em_p2 = p.err_msg_ptr;
        ls_emit_print_str(em_p2);
        ls_emit_print_str(" at line ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        or (p.err_hint_ptr != 0) {
            print_err_hint(p.err_hint_ptr, p.err_hint_len);
            ls_emit_print_str("\n");
        };
        return 1;
    };
    // or (emit_asm_only == 3) { return 0; };

    // ===== v2.0 方案 A：语义检查（从 sema.ls 移植）=====
    //   走独立 SymTab（sema 侧不共享 IR 的符号表，避免互相污染）
    // ★ 2026-12-11 BUG2：折叠主模块模块级 const 常量表达式（open const A=1+2 等
    //   非字面量初值 → INT_LIT），对齐 ir_run 路径。必须在 sema/build 之前。
    fold_module_consts(p, ast_id);
    or (dump_tokens == 1) { dump_tokens_all(p); };
    or (dump_ast == 1) {
        ls_emit_print_str("=== AST ===\n");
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
        ls_bit64_size dpath_len = dl[dm];
        or (dpath_len != input_len || str_eq(dpath, dpath_len, input, input_len) == 0) {
            ls_bit64_symbol dfd = ls_open(dpath, 0, 0);
            or (dfd >= 0) {
                ls_mem *dbm = ls_alloc(1048576);
                ls_bit64 dbuf = dbm;
                ls_bit64 dn = ls_read(dfd, dbuf, 1048576);
                ls_close(dfd);
                Parser *dp2 = parser_new(dbuf, dn, 256);
                parser_tokenize(dp2);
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
    sema_set_contract_flags(sema, opts.ctr_chk, opts.ctr_emit);
    sema_set_contract_strict(sema, opts.ctr_strict);
    symtab_push_scope(sst);                    // scope 0 = 全局，跨模块共用

    ls_bit64 smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp[] = ld.mod_paths;
        ls_bit64 *sdl[] = ld.mod_path_lens;
        ls_bit64 spath = sdp[smi];
        ls_bit64 slen = sdl[smi];
        or (slen != input_len || str_eq(spath, slen, input, input_len) == 0) {
            ls_bit64_symbol sfd = ls_open(spath, 0, 0);
            or (sfd >= 0) {
                ls_mem *sbm = ls_alloc(1048576);
                ls_bit64 sbuf = sbm;
                ls_bit64 sn2 = ls_read(sfd, sbuf, 1048576);
                ls_close(sfd);
                Parser *sp = parser_new(sbuf, sn2, 256);
                parser_tokenize(sp);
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
            ls_bit64_symbol sfd2 = ls_open(spath2, 0, 0);
            or (sfd2 >= 0) {
                ls_mem *sbm2 = ls_alloc(1048576);
                ls_bit64 sbuf2 = sbm2;
                ls_bit64 sn3 = ls_read(sfd2, sbuf2, 1048576);
                ls_close(sfd2);
                Parser *sp2 = parser_new(sbuf2, sn3, 256);
                parser_tokenize(sp2);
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
            ls_emit_print_str("error: ");
            ls_print_int(el[ei]);
            ls_emit_print_str(":");
            ls_print_int(ec[ei]);
            ls_emit_print_str(": ");
            ls_bit64 _elen = ls_strlen(emp[ei]);
            ls_print_str(emp[ei], _elen);
            ls_emit_print_str("\n");
            or (ehp[ei] != 0) {
                ls_print_str(ehp[ei], ehl[ei]);
                ls_emit_print_str("\n");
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
        or ((ib.status & IB_ERR_BUILD_LOOKUP) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_LOOKUP\n");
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
        ls_bit64_symbol sfd_x15727 = ls_open(output, 0x601, 420);
        or (sfd_x15727 < 0) {
            ls_emit_print_str("error: cannot create .s\n");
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

    ls_bit64_symbol asm_fd = ls_open(tmp_asm, 0x601, 420);
    or (asm_fd < 0) {
        ls_emit_print_str("error: cannot create .s\n");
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
ls_bit64 run_clang_assemble:(ls_bit64)asm_path, obj_path:(ls_bit64)obj_path, envp:(ls_bit64)envp{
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
        ls_bit64 _ls605 = lit_ptr("/usr/bin/clang");
        ls_execve(_ls605, argv_buf, envp_buf);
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

ls_bit64 run_clang_link:(ls_bit64)obj_path, out_path:(ls_bit64)out_path, envp:(ls_bit64)envp{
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
        ls_bit64 _ls665 = lit_ptr("/usr/bin/clang");
        ls_execve(_ls665, argv_buf, envp_buf);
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
ls_bit64 main:(ls_bit64)argc, argv:(ls_bit64)argv, envp:(ls_bit64)envp{
    ls_arena_init(134217728);


    // 无参数 → usage
    or (argc < 2) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        return 1;
    };

    // 解析参数
    ls_bit64 input = 0;
    ls_bit64_size input_len = 0;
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

    ls_bit64 _tag_o = lit_ptr("-o");
    ls_bit64 _tag_S = lit_ptr("-S");
    ls_bit64 _tag_S2 = lit_ptr("-S2");
    ls_bit64 _tag_S3 = lit_ptr("-S3");
    ls_bit64 _tag_S4 = lit_ptr("-S4");
    ls_bit64 _tag_c = lit_ptr("-c");
    ls_bit64 _tag_v = lit_ptr("-v");
    ls_bit64 _tag_h = lit_ptr("-h");
    ls_bit64 _tag_help = lit_ptr("--help");
    ls_bit64 _tag_dump_ast = lit_ptr("--dump-ast");
    ls_bit64 _tag_dump_sema = lit_ptr("--dump-sema");
    ls_bit64 _tag_contract = lit_ptr("--contract");
    ls_bit64 _tag_no_contract = lit_ptr("--no-contract");
    ls_bit64 _tag_contract_bin = lit_ptr("--contract-bin");
    ls_bit64 _tag_no_contract_bin = lit_ptr("--no-contract-bin");
    ls_bit64 _tag_protocol_print = lit_ptr("--protocol-print");
    ls_bit64 _tag_no_protocol_print = lit_ptr("--no-protocol-print");
    ls_bit64 _tag_strict_contract = lit_ptr("--strict-contract");
    ls_bit64 _tag_dump_tokens = lit_ptr("--dump-tokens");
    ls_bit64 _tag_emit_asm = lit_ptr("--emit-asm");
    ls_bit64 _tag_dump_ir = lit_ptr("--dump-ir");
    ls_bit64 i = 1;
    loop (; i < argc ; ; ;) {
        ls_bit64 arg = ls_argv_at(argv, i);
        ls_bit64_size arg_len = ls_strlen(arg);

        // -o <file>
        or (arg_len == 2 && str_eq(arg, 2, _tag_o, 2) == 1) {
            i = i + 1;
            or (i < argc) { output = ls_argv_at(argv, i);            
            };
        };
        or (arg_len == 2 && str_eq(arg, 2, _tag_S, 2) == 1) { emit_asm_only = 1; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S2, 3) == 1) { emit_asm_only = 2; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S3, 3) == 1) { emit_asm_only = 3; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S4, 3) == 1) { emit_asm_only = 4; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_c, 2) == 1) { emit_obj_only = 1; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_v, 2) == 1) { verbose = 1; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_h, 2) == 1) { help = 1; };
        or (arg_len == 6 && str_eq(arg, 6, _tag_help, 6) == 1) { help = 1; };
        or (arg_len == 10 && str_eq(arg, 10, _tag_dump_ast, 10) == 1) { do_dump_ast = 1; };
        or (arg_len == 11 && str_eq(arg, 11, _tag_dump_sema, 11) == 1) { do_dump_sema = 1; };
        // v2.0 契约开关（2026-11-11）
        or (arg_len == 10 && str_eq(arg, 10, _tag_contract, 10) == 1) {
            check_contract = 1;
            emit_contract = 1;
        };
        or (arg_len == 13 && str_eq(arg, 13, _tag_no_contract, 13) == 1) { check_contract = 0; };
        or (arg_len == 14 && str_eq(arg, 14, _tag_contract_bin, 14) == 1) { emit_contract = 1; };
        or (arg_len == 17 && str_eq(arg, 17, _tag_no_contract_bin, 17) == 1) { emit_contract = 0; };
        or (arg_len == 16 && str_eq(arg, 16, _tag_protocol_print, 16) == 1) { ir_set_protocol_print(1); };
        or (arg_len == 19 && str_eq(arg, 19, _tag_no_protocol_print, 19) == 1) { ir_set_protocol_print(0); };
        or (arg_len == 17 && str_eq(arg, 17, _tag_strict_contract, 17) == 1) { strict_contract = 1; };
        or (arg_len == 13 && str_eq(arg, 13, _tag_dump_tokens, 13) == 1) { dump_tokens = 1; };

        // --emit-asm / --dump-ir 需要参数
        or (arg_len == 10 && str_eq(arg, 10, _tag_emit_asm, 10) == 1) {
            emit_asm_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };
        or (arg_len == 9 && str_eq(arg, 9, _tag_dump_ir, 9) == 1) {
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

    // 优化 #4：把解析出的契约开关写进 CompileOptions（main_compile 读它）
    ls_bit64 _co_emit = 0;
    or (check_contract != 0 && emit_contract != 0) { _co_emit = 1; };
    ls_bit64 _co_strict = 0;
    or (strict_contract != 0) { _co_strict = 1; };
    CompileOptions *co = compile_options_new(check_contract, _co_emit, _co_strict);

    or (help == 1) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        ls_emit_print_str("       [--contract|--no-contract] [--contract-bin|--no-contract-bin]\n");
        return 0;
    };

    or (emit_asm_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            return 1;
        };
        ls_bit64 _flen = ls_strlen(fpath_opt);
        return main_emit_asm(fpath_opt, _flen);
    };
    or (dump_ir_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            return 1;
        };
        ls_bit64 _flen2 = ls_strlen(fpath_opt);
        return main_dump_ir(fpath_opt, _flen2);
    };

    or (input == 0) {
        ls_emit_print_str("error: no input file\n");
        return 1;
    };

    // -S 时 output 就是 .s 路径（默认 "a.out"，与 C 版一致）
    ls_bit64 rc = main_compile(input, input_len, output, emit_asm_only, emit_obj_only,
                        do_dump_ast, dump_tokens, do_dump_sema, verbose, envp, co);
    return rc;
}
