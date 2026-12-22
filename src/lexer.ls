// ============================================================
// lexer.ls —— 自举编译器第 1 层：词法分析
//   读取源文件并扫描出 token，每个 token 含 kind / offset / line / col。
//   覆盖块注释、行注释、全关键字、全运算符、字符串、数字、浮点。
//   含文件 IO（ls_open / ls_read / ls_close）与 Arena 分配。
//   open 导出可复用 API，上层（parser 等）通过 import lexer 使用，
//   不依赖本模块内部实现细节。
// ============================================================
module lexer;

// ============================================================
// TokenKind（与 C 版 src/lexer/token.h 逐项对齐，显式赋值）
// ============================================================
open bitSort TokenKind {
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

    /* ★ 2026-12-14（伪函数·后汇编分支）：反引号包裹的原样汇编文本 `...` */
    TOK_ASM             = 73,

    TOK_KIND_COUNT      = 74    /* 哨兵：TokenKind 总数（C 侧=74，见 2026-12-14 伪函数 TOK_ASM） */
}

// ===== 运行时依赖 =====
extern ls_bit64 ls_print_str:(ls_bit64)buf,len:(ls_bit64)len;
extern ls_bit64 ls_emit_print_str:(ls_bit8*)s_ptr;
extern ls_bit64 ls_print_ln:();
extern ls_bit64 ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_char_at:(ls_bit64)s,i:(ls_bit64)i;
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
    or (k == TOK_ASM)           { return "`asm`"; }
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
    or (k == TOK_ASM)           { ls_emit_print_str:"`asm`"; return 0; };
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
    ls_print_ln:;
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
    }
    or (n == 4) {                                  /* 4 字符：open / else / loop */
        or ((is_kw_open:src,s:s) == LS_TRUE) { return TOK_KW_OPEN; };
        or ((is_kw_else:src,s:s) == LS_TRUE) { return TOK_KW_ELSE; };
        or ((is_kw_loop:src,s:s) == LS_TRUE) { return TOK_KW_FOR; };
    }
    or (n == 5) {                                  /* 5 字符：const */
        or ((is_kw_const:src,s:s) == LS_TRUE) { return TOK_KW_CONST; };
    }
    or (n == 6) {                                  /* 6 字符：module / return / extern / ls_mem / import */
        or ((is_kw_module:src,s:s) == LS_TRUE) { return TOK_KW_MODULE; };
        or ((is_kw_orNext:src,s:s) == LS_TRUE) { return TOK_KW_OR_NEXT; };
        or ((is_kw_return:src,s:s) == LS_TRUE) { return TOK_KW_RETURN; };
        or ((is_kw_extern:src,s:s) == LS_TRUE) { return TOK_KW_EXTERN; };
        or ((is_kw_ls_mem:src,s:s) == LS_TRUE) { return TOK_KW_LS_MEM; };
        or ((is_kw_import:src,s:s) == LS_TRUE) { return TOK_KW_IMPORT; };
    }
    or (n == 7) {                                  /* 7 字符：bitSort / ls_void */
        or ((is_kw_bitSort:src,s:s) == LS_TRUE) { return TOK_KW_ENUM; };
        or ((is_kw_ls_void:src,s:s) == LS_TRUE) { return TOK_KW_VOID; };
    }
    or (n == 8) {                                  /* 8 字符：bitGroup / loopStop / sizeByte */
        or ((is_kw_bitGroup:src,s:s) == LS_TRUE) { return TOK_KW_STRUCT; };
        or ((is_kw_loopStop:src,s:s) == LS_TRUE) { return TOK_KW_BREAK; };
        or ((is_kw_sizeByte:src,s:s) == LS_TRUE) { return TOK_KW_SIZEOF; };
    }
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
        ls_emit_print_str:"打开文件失败\n";
        return 1;
    } or (1) {
        ls_bit64 cap = 8388608;   // 8MB
        ls_bit64 buf = ls_alloc:cap;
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
                    emit:k,offset:tok_off,line:tok_line,col:tok_col;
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
                            emit:TOK_INT_LIT,offset:tok_off,line:tok_line,col:tok_col;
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
                            emit:TOK_STRING_LIT,offset:tok_off,line:tok_line,col:tok_col;
                        } or (1) {
                            or (c_cur == 96) {                       /* '`' ：反引号汇编串（★ 2026-12-14 伪函数·后汇编） */
                                pos = pos + 1;
                                col = col + 1;
                                loop (; pos < src_len ; ; ;) {
                                    ls_bit64 cbt = ls_char_at:src,i:pos;
                                    or (cbt == 96) { loopStop; };   /* '`' */
                                    or (cbt == 10) { line = line + 1; col = 1; } or (1) { col = col + 1; };
                                    pos = pos + 1;
                                };
                                pos = pos + 1;
                                col = col + 1;
                                emit:TOK_ASM,offset:tok_off,line:tok_line,col:tok_col;
                            };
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

    or (c == 40){ lexer_push_token:p,kind:TOK_LPAREN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }   /* '(' */ or (c == 41){ lexer_push_token:p,kind:TOK_RPAREN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };   /* ')' */
    or (c == 123){ lexer_push_token:p,kind:TOK_LBRACE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }   /* '{' */
    or (c == 125){ lexer_push_token:p,kind:TOK_RBRACE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }   /* '}' */
    or (c == 91){ lexer_push_token:p,kind:TOK_LBRACKET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; } /* '[' */
    or (c == 93){ lexer_push_token:p,kind:TOK_RBRACKET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; } /* ']' */
    or (c == 59){ lexer_push_token:p,kind:TOK_SEMI,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }     /* ';' */
    or (c == 44){ lexer_push_token:p,kind:TOK_COMMA,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }    /* ',' */
    or (c == 46){ lexer_push_token:p,kind:TOK_DOT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; };     /* '.' */
    or (c == 58){ lexer_push_token:p,kind:TOK_COLON,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }    /* ':' */
    or (c == 64){ lexer_push_token:p,kind:TOK_AT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }      /* '@' */
    or (c == 43){                                                                                                        /* '+' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_PLUS_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        or (c2 == 43){ lexer_push_token:p,kind:TOK_INC,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };         /* '++' */
        lexer_push_token:p,kind:TOK_PLUS,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 42){                                                                                                        /* '*' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_STAR_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        lexer_push_token:p,kind:TOK_STAR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 47){                                                                                                        /* '/' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_SLASH_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        lexer_push_token:p,kind:TOK_SLASH,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 37){                                                                                                        /* '%' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_PERCENT_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; }; /* '=' */
        lexer_push_token:p,kind:TOK_PERCENT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 94){ lexer_push_token:p,kind:TOK_CARET,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }     /* '^' */
    or (c == 126){ lexer_push_token:p,kind:TOK_TILDE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0; }     /* '~' */
    or (c == 45){                                                                                                         /* '-' */
        or (c2 == 62){ lexer_push_token:p,kind:TOK_ARROW,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };         /* '>' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_MINUS_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };  /* '=' */
        or (c2 == 45){ lexer_push_token:p,kind:TOK_DEC,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '--' */
        lexer_push_token:p,kind:TOK_MINUS,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 61){                                                                                                         /* '=' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_EQ,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        lexer_push_token:p,kind:TOK_ASSIGN,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 33){                                                                                                         /* '!' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_NE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        lexer_push_token:p,kind:TOK_NOT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 60){                                                                                                         /* '<' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_LE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 60){ lexer_push_token:p,kind:TOK_SHL,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '<' */
        lexer_push_token:p,kind:TOK_LT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 62){                                                                                                         /* '>' */
        or (c2 == 61){ lexer_push_token:p,kind:TOK_GE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };            /* '=' */
        or (c2 == 62){ lexer_push_token:p,kind:TOK_SHR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '>' */
        lexer_push_token:p,kind:TOK_GT,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 38){                                                                                                         /* '&' */
        or (c2 == 38){ lexer_push_token:p,kind:TOK_AND,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '&' */
        lexer_push_token:p,kind:TOK_AMP,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    }
    or (c == 124){                                                                                                        /* '|' */
        or (c2 == 124){ lexer_push_token:p,kind:TOK_OR,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 2; p.col = p.col + 2; return 0; };           /* '|' */
        lexer_push_token:p,kind:TOK_PIPE,offset:start,line:sline,col:scol,int_val:0; p.pos = p.pos + 1; p.col = p.col + 1; return 0;
    };

    lexer_set_error:p,line:sline,col:scol,msg_ptr:"意外的字符",msg_len:15;
    p.pos = p.pos + 1;
    p.col = p.col + 1;
    return 0;
}

open ls_bit64 scan_asm:(Lexer *)p{
    // ★ 2026-12-14（伪函数·后汇编分支）：反引号 `...` 包裹的原样汇编文本。
    //   从当前反引号开始，收到下一个反引号为止；之间任何字节原样收成一个
    //   TOK_ASM token（str_ptr=内容起点，str_len=长度）。遇未闭合 → 报错。
    ls_bit64 start = p.pos;
    ls_bit64 sline = p.line;
    ls_bit64 scol = p.col;
    p.pos = p.pos + 1;   // 跳过开反引号
    p.col = p.col + 1;
    ls_bit64 body_start = p.pos;
    loop (; p.pos < p.src_len ; ; ;){
        ls_bit64 c = ls_char_at:(p.src),i:(p.pos);
        or (c == 96){ loopStop; };
        or (c == 10){ p.line = p.line + 1; p.col = 1; };
        or (c != 10){ p.col = p.col + 1; };
        p.pos = p.pos + 1;
    };
    or (p.pos >= p.src_len){
        lexer_set_error:p,line:sline,col:scol,msg_ptr:"汇编串（反引号）未闭合",msg_len:39;
        return 0;
    };
    ls_bit64 body_len = p.pos - body_start;
    p.pos = p.pos + 1;   // 吃掉闭反引号
    p.col = p.col + 1;
    lexer_push_token:p,kind:TOK_ASM,offset:start,line:sline,col:scol,int_val:0;
    lexer_set_token_str:p,idx:(p.tok_count - 1),str_ptr:(p.src + body_start),str_len:body_len;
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
        or (c == 96){ scan_asm:p; };               /* '`' 反引号汇编串（★ 2026-12-14 伪函数·后汇编） */
        or ((is_alpha:c) == LS_FALSE && (is_digit:c) == LS_FALSE && c != 34 && c != 96){ scan_operator:p; };
    };
    return 0;
}
