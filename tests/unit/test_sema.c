#include "test.h"
#include "../../src/parser/parser.h"
#include "../../src/parser/ast.h"
#include "../../src/sema/sema.h"
#include "../../src/lexer/lexer.h"
#include <string.h>

static int check(const char* src) {
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Parser* p = ls_parser_create(lx);
    AstNode* ast = ls_parser_parse_module(p);
    ls_parser_destroy(p);
    ls_lexer_destroy(lx);
    if (!ast) return -1;

    Sema* s = ls_sema_create();
    ls_sema_check(s, ast, NULL, 0);
    int n_err = ls_sema_error_count(s);
    ls_sema_destroy(s);
    ls_ast_destroy(ast);
    return n_err;
}

LS_TEST(valid_module) {
    const char* src = "module main;\nls_bit32 main:(){\nreturn 42;\n}\n";
    LS_ASSERT_EQ(check(src), 0);
}

LS_TEST(undefined_ident) {
    const char* src = "module main;\nls_bit32 main:(){\nreturn x;\n}\n";
    LS_ASSERT(check(src) > 0);
}

LS_TEST(redefinition) {
    const char* src = "module main;\nls_bit64 f:(){ return 1; }\nls_bit64 f:(){ return 2; }\n";
    LS_ASSERT(check(src) > 0);
}

/* ★ 2026-12-04：缺兜底 return 时，错误必须定位到那条 or 链（`or` 关键字行），
 *   而不是飘到函数签名行 / 函数尾 `}`。 */
LS_TEST(missing_return_points_at_or) {
    const char* src =
        "module main;\n"                 /* 1 */
        "ls_bit64 f:(ls_bit64)x{\n"      /* 2 */
        "    ls_bit64 s = 0;\n"          /* 3 */
        "    or (x == 1) {\n"            /* 4 */
        "        return 1;\n"
        "    };\n"
        "}\n";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Parser* p = ls_parser_create(lx);
    AstNode* ast = ls_parser_parse_module(p);
    ls_parser_destroy(p);
    ls_lexer_destroy(lx);
    LS_ASSERT(ast != NULL);

    Sema* s = ls_sema_create();
    ls_sema_check(s, ast, NULL, 0);
    LS_ASSERT(ls_sema_error_count(s) > 0);
    /* 必须报在第 4 行（or 链），不是第 2 行（签名）或第 7 行（函数尾 `}`） */
    LS_ASSERT_EQ(ls_sema_error_line_at(s, 0), 4);
    ls_sema_destroy(s);
    ls_ast_destroy(ast);
}

int main(void) {
    printf("=== test_sema ===\n");
    LS_RUN(valid_module);
    LS_RUN(undefined_ident);
    LS_RUN(redefinition);
    LS_RUN(missing_return_points_at_or);
    LS_TEST_SUMMARY();
}