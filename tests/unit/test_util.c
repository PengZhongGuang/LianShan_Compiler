#include "test.h"
#include "../../src/util/strbuf.h"
#include "../../src/util/arena.h"
#include <string.h>

LS_TEST(strbuf_basic) {
    StrBuf sb;
    ls_strbuf_init(&sb);
    ls_strbuf_append(&sb, "hello");
    LS_ASSERT_STR_EQ(ls_strbuf_data(&sb), "hello");
    LS_ASSERT_EQ(ls_strbuf_len(&sb), 5);
    ls_strbuf_free(&sb);
}

LS_TEST(strbuf_appendf) {
    StrBuf sb;
    ls_strbuf_init(&sb);
    ls_strbuf_appendf(&sb, "x=%d", 42);
    LS_ASSERT_STR_EQ(ls_strbuf_data(&sb), "x=42");
    ls_strbuf_free(&sb);
}

LS_TEST(arena_basic) {
    ls_arena* a = ls_arena_create(4096);
    LS_ASSERT(a != NULL);
    void* p1 = ls_arena_alloc(a, LS_REGION_PERSISTENT, 16);
    LS_ASSERT(p1 != NULL);
    void* p2 = ls_arena_alloc(a, LS_REGION_PERSISTENT, 16);
    LS_ASSERT(p2 != NULL);
    LS_ASSERT(p1 != p2);
    ls_arena_destroy(a);
}

LS_TEST(arena_strdup) {
    ls_arena* a = ls_arena_create(4096);
    char* s = ls_arena_strdup(a, LS_REGION_PERSISTENT, "hello");
    LS_ASSERT_STR_EQ(s, "hello");
    ls_arena_destroy(a);
}

int main(void) {
    printf("=== test_util ===\n");
    LS_RUN(strbuf_basic);
    LS_RUN(strbuf_appendf);
    LS_RUN(arena_basic);
    LS_RUN(arena_strdup);
    LS_TEST_SUMMARY();
}