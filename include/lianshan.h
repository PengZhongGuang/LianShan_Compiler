/* include/lianshan.h
 *
 * 连山编译器对外 API（LianShan Compiler Public API）
 *
 * 本文件是连山编译器与外部世界（命令行、测试、将来自举）的唯一接口。
 * 内部模块（lexer/parser/sema/ir/codegen）不在此暴露。
 *
 * 设计原则：
 *   1. 所有类型以 ls_ 前缀
 *   2. 所有函数以 ls_ 前缀
 *   3. 不依赖 libc 头文件
 *   4. 单头文件可独立编译
 *   5. 为将来自举预留结构
 *
 * 版本：v0.1（MVP）
 */

#ifndef LIANSHAN_H
#define LIANSHAN_H

/* ============================================================
 * 一、基础类型
 * ============================================================ */

typedef unsigned char       ls_bit8;
typedef signed char         ls_bit8_symbol;
typedef unsigned short      ls_bit16;
typedef signed short        ls_bit16_symbol;
typedef unsigned int        ls_bit32;
typedef signed int          ls_bit32_symbol;
typedef unsigned long       ls_bit64;
typedef signed long         ls_bit64_symbol;

typedef unsigned long       ls_bit64_size;
typedef signed long         ls_bit64_symbol_size;
typedef signed long         ls_bit64_symbol_ptrdiff;

typedef unsigned long       ls_bit64_uintptr;
typedef signed long         ls_bit64_symbol_intptr;




/* 三值逻辑 */
typedef enum {
    LS_FALSE   = 0,
    LS_TRUE    = 1,
    LS_UNKNOWN = -1
} ls_bool;

/* 编译器返回码 */
typedef enum {
    LS_OK              = 0,
    LS_ERR_LEX         = 1,
    LS_ERR_PARSE       = 2,
    LS_ERR_SEMA        = 3,
    LS_ERR_IR          = 4,
    LS_ERR_CODEGEN     = 5,
    LS_ERR_MODULE      = 6,
    LS_ERR_IO          = 7,
    LS_ERR_INTERNAL    = 8,
    LS_ERR_ARGS        = 9
} ls_status;

/* ============================================================
 * 二、编译器句柄
 * ============================================================ */

/* 编译器实例（不透明句柄） */
typedef struct ls_compiler ls_compiler;

/* 编译选项 */
typedef struct {
    const char* input_path;    /* 输入 .ls 文件路径 */
    const char* output_path;   /* 输出可执行文件路径，NULL 表示 a.out */
    const char* asm_path;      /* 输出汇编路径，NULL 表示不输出 */
    ls_bool     emit_asm;      /* 是否只生成汇编 */
    ls_bool     emit_obj;      /* 是否只生成目标文件 */
    ls_bool     verbose;       /* 详细输出 */
    ls_bool     dump_ast;      /* 打印 AST */
    ls_bool     dump_ir;       /* 打印 IR */
    const char* module_dir;    /* 模块搜索目录，NULL 表示输入文件所在目录 */
} ls_options;

/* ============================================================
 * 三、生命周期
 * ============================================================ */

/* 创建编译器实例。失败返回 NULL。 */
ls_compiler* ls_compiler_create(const ls_options* opts);

/* 销毁编译器实例。 */
void ls_compiler_destroy(ls_compiler* c);

/* ============================================================
 * 四、编译驱动
 * ============================================================ */

/* 编译单个文件。返回 ls_status。 */
ls_status ls_compile(ls_compiler* c);

/* 只做词法分析，返回 0 表示成功。 */
ls_status ls_lex_only(ls_compiler* c);

/* 只做语法分析，返回 0 表示成功。 */
ls_status ls_parse_only(ls_compiler* c);

/* 只做语义分析，返回 0 表示成功。 */
ls_status ls_sema_only(ls_compiler* c);

/* 只生成 IR，返回 0 表示成功。 */
ls_status ls_ir_only(ls_compiler* c);

/* 只生成汇编，返回 0 表示成功。 */
ls_status ls_codegen_only(ls_compiler* c);

/* ============================================================
 * 五、错误报告
 * ============================================================ */

/* 错误回调。line/col 从 1 开始，filename 可为 NULL。 */
typedef void (*ls_error_fn)(
    void*       userdata,
    const char* filename,
    int         line,
    int         col,
    const char* message
);

/* 设置错误回调。NULL 表示用默认（打印到 stderr）。 */
void ls_set_error_handler(ls_compiler* c, ls_error_fn fn, void* userdata);

/* ============================================================
 * 六、版本信息
 * ============================================================ */

/* 编译器版本字符串，如 "0.1.0"。 */
const char* ls_version(void);

/* 编译目标三元组，如 "x86_64-linux-gnu"。 */
const char* ls_target(void);

/* ============================================================
 * 七、工具函数（供将来自举用）
 * ============================================================ */

/* 内存分配（MVP 阶段用 libc，后期替换为连山 Arena）。 */
void* ls_alloc(ls_bit64_size n);
void* ls_realloc(void* p, ls_bit64_size n);
void  ls_free(void* p);

/* 字符串长度。 */
ls_bit64_size ls_strlen(const char* s);

/* 字符串比较。 */
ls_bit32_symbol ls_strcmp(const char* a, const char* b);

/* 字符串复制。返回新分配的内存。 */
char* ls_strdup(const char* s);

/* ============================================================
 * 八、状态码转字符串
 * ============================================================ */

const char* ls_status_str(ls_status s);

#endif /* LIANSHAN_H */