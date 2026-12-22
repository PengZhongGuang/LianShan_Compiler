#include "test.h"
#include "../../src/parser/parser.h"
#include "../../src/parser/ast.h"
#include "../../src/lexer/lexer.h"
#include <string.h>

static AstNode* parse(const char* src) {
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Parser* p = ls_parser_create(lx);
    AstNode* ast = ls_parser_parse_module(p);
    ls_parser_destroy(p);
    ls_lexer_destroy(lx);
    return ast;
}

LS_TEST(module_only) {
    AstNode* ast = parse("module main;");
    LS_ASSERT(ast != NULL);
    LS_ASSERT_EQ(ast->kind, AST_MODULE);
    LS_ASSERT_STR_EQ(ast->u.module.name, "main");
    ls_ast_destroy(ast);
}

LS_TEST(simple_func) {
    /* 改：fn add → ls_bit64 add */
    const char* src = "module main;\nls_bit64 add:(ls_bit64)a,(ls_bit64)b{\nreturn a + b;\n}\n";
    AstNode* ast = parse(src);
    LS_ASSERT(ast != NULL);
    LS_ASSERT_EQ(ast->u.module.n_decls, 1);
    AstNode* fn = ast->u.module.decls[0];
    LS_ASSERT_EQ(fn->kind, AST_FUNC_DECL);
    LS_ASSERT_STR_EQ(fn->u.func.name, "add");
    LS_ASSERT_EQ(fn->u.func.n_params, 2);
    ls_ast_destroy(ast);
}

LS_TEST(open_func) {
    /* 改：open_func → open_func，open → open，is_open → is_open */
    const char* src = "module main;\nopen ls_bit32 main:(){\nreturn 42;\n}\n";
    AstNode* ast = parse(src);
    LS_ASSERT(ast != NULL);
    AstNode* fn = ast->u.module.decls[0];
    LS_ASSERT_EQ(fn->u.func.is_open, LS_TRUE);
    ls_ast_destroy(ast);
}

LS_TEST(extern_func) {
    /* 改：extern fn puts → extern ls_bit64 puts */
    const char* src = "module main;\nextern ls_bit64 puts:(ls_bit64)s;\n";
    AstNode* ast = parse(src);
    LS_ASSERT(ast != NULL);
    AstNode* fn = ast->u.module.decls[0];
    LS_ASSERT_EQ(fn->kind, AST_FUNC_DECL);
    LS_ASSERT_EQ(fn->u.func.is_extern, LS_TRUE);
    ls_ast_destroy(ast);
}

LS_TEST(call_point_contract) {
    /* 旧 '@' 协议已于 2026-11-29 废弃，新写法 ENSURE: / REQUIRE:。
     * 这里只验「能解析出带契约的函数」。 */
    const char* src =
        "module main;\n"
        "ENSURE:(x >= 0) ls_bit64 f:(ls_bit64)x{ return x; }\n"
        "ls_bit64 g:(){ return f:1; }\n";
    AstNode* ast = parse(src);
    LS_ASSERT(ast != NULL);
    LS_ASSERT_EQ(ast->u.module.n_decls, 2);
    AstNode* fn = ast->u.module.decls[0];
    LS_ASSERT_EQ(fn->kind, AST_FUNC_DECL);
    LS_ASSERT_STR_EQ(fn->u.func.name, "f");
    LS_ASSERT_EQ(fn->u.func.n_params, 1);
    ls_ast_destroy(ast);
}

/* ★ 2026-12-06：规则反转 —— loop 语句必须以 ';' 结尾。
 *   `loop (...) { ... };` → 合法；`loop (...) { ... }`（缺 ';'）→ 解析失败，
 *   错误定位到循环体 '}' 之后（第 6 行），不能漂移到后面。 */
LS_TEST(loop_with_trailing_semi) {
    const char* src =
        "module main;\n"
        "ls_bit64 main:(){\n"
        "    ls_bit64 s = 0;\n"
        "    loop (; s < 3; s = s + 1; ;) {\n"
        "        s = s + 1;\n"
        "    };\n"
        "    return s;\n"
        "}\n";
    AstNode* ast = parse(src);
    LS_ASSERT(ast != NULL);
    ls_ast_destroy(ast);
}

/* 缺 ';' → 必须报错，定位到循环体开头行（第 4 行，即 'loop (...) {'） */
LS_TEST(loop_missing_trailing_semi) {
    const char* src =
        "module main;\n"
        "ls_bit64 main:(){\n"
        "    ls_bit64 s = 0;\n"
        "    loop (; s < 3; s = s + 1; ;) {\n"
        "        s = s + 1;\n"
        "    }\n"
        "    return s;\n"
        "}\n";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Parser* p = ls_parser_create(lx);
    AstNode* ast = ls_parser_parse_module(p);
    LS_ASSERT(ast == NULL);
    LS_ASSERT(ls_parser_error(p) != NULL);
    LS_ASSERT_EQ(ls_parser_error_line(p), 4);
    LS_ASSERT(strstr(ls_parser_error(p), "loop") != NULL);
    ls_parser_destroy(p);
    ls_lexer_destroy(lx);
}

int main(void) {
    printf("=== test_parser ===\n");
    LS_RUN(module_only);
    LS_RUN(simple_func);
    LS_RUN(open_func);       /* 改：open_func → open_func */
    LS_RUN(extern_func);
    LS_RUN(call_point_contract);
    LS_RUN(loop_with_trailing_semi);
    LS_RUN(loop_missing_trailing_semi);
    LS_TEST_SUMMARY();
}