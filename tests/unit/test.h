#ifndef LS_TEST_H
#define LS_TEST_H

#include <stdio.h>
#include <stdlib.h>

static int ls_test__pass = 0;
static int ls_test__fail = 0;

#define LS_TEST(name) \
    static void test_##name(void)

#define LS_RUN(name) \
    do { \
        printf("  RUN  %s\n", #name); \
        test_##name(); \
    } while (0)

#define LS_ASSERT(cond) \
    do { \
        if (cond) { \
            ls_test__pass++; \
        } else { \
            ls_test__fail++; \
            fprintf(stderr, "  FAIL %s:%d: %s\n", \
                    __FILE__, __LINE__, #cond); \
        } \
    } while (0)

#define LS_ASSERT_EQ(a, b) \
    do { \
        long long _a = (long long)(a); \
        long long _b = (long long)(b); \
        if (_a == _b) { \
            ls_test__pass++; \
        } else { \
            ls_test__fail++; \
            fprintf(stderr, "  FAIL %s:%d: %s == %s (%lld != %lld)\n", \
                    __FILE__, __LINE__, #a, #b, _a, _b); \
        } \
    } while (0)

#define LS_ASSERT_STR_EQ(a, b) \
    do { \
        const char* _a = (a); \
        const char* _b = (b); \
        if (_a && _b && strcmp(_a, _b) == 0) { \
            ls_test__pass++; \
        } else { \
            ls_test__fail++; \
            fprintf(stderr, "  FAIL %s:%d: \"%s\" != \"%s\"\n", \
                    __FILE__, __LINE__, _a ? _a : "(null)", _b ? _b : "(null)"); \
        } \
    } while (0)

#define LS_TEST_SUMMARY() \
    do { \
        printf("\n=== 结果 ===\n"); \
        printf("通过: %d\n", ls_test__pass); \
        printf("失败: %d\n", ls_test__fail); \
        return ls_test__fail > 0 ? 1 : 0; \
    } while (0)

#endif /* LS_TEST_H */