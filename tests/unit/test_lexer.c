#include "test.h"
#include "../../src/lexer/lexer.h"
#include <string.h>

LS_TEST(empty) {
    Lexer* lx = ls_lexer_create("", 0, "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_EOF);
    ls_lexer_destroy(lx);
}

LS_TEST(int_lit) {
    const char* src = "42";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_INT_LIT);
    LS_ASSERT_EQ(t.int_val, 42);
    ls_lexer_destroy(lx);
}

LS_TEST(ident) {
    const char* src = "hello";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_IDENT);
    LS_ASSERT_EQ(t.len, 5);
    ls_lexer_destroy(lx);
}

LS_TEST(keyword_module) {
    const char* src = "module";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_KW_MODULE);
    ls_lexer_destroy(lx);
}

LS_TEST(keyword_fn_is_ident) {
    /* fn 不是关键字，是标识符 */
    const char* src = "fn";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_IDENT);
    ls_lexer_destroy(lx);
}

LS_TEST(operators) {
    const char* src = "+ - * / %";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t;
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_PLUS);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_MINUS);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_STAR);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_SLASH);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_PERCENT);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_EOF);
    ls_lexer_destroy(lx);
}

LS_TEST(string_lit) {
    const char* src = "\"hello\"";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t = ls_lexer_next(lx);
    LS_ASSERT_EQ(t.kind, TOK_STRING_LIT);
    LS_ASSERT_STR_EQ(t.str_val, "hello");
    if (t.str_val) free(t.str_val);
    ls_lexer_destroy(lx);
}

LS_TEST(comment) {
    const char* src = "42 // comment\n43";
    Lexer* lx = ls_lexer_create(src, (int)strlen(src), "test");
    Token t;
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_INT_LIT); LS_ASSERT_EQ(t.int_val, 42);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_INT_LIT); LS_ASSERT_EQ(t.int_val, 43);
    t = ls_lexer_next(lx); LS_ASSERT_EQ(t.kind, TOK_EOF);
    ls_lexer_destroy(lx);
}

int main(void) {
    printf("=== test_lexer ===\n");
    LS_RUN(empty);
    LS_RUN(int_lit);
    LS_RUN(ident);
    LS_RUN(keyword_module);
    LS_RUN(keyword_fn_is_ident);
    LS_RUN(operators);
    LS_RUN(string_lit);
    LS_RUN(comment);
    LS_TEST_SUMMARY();
}