#include <stdio.h>
int main(){
    short a = 1;
    short *p = &a;
    short *p2 = a;      // a=1 → p2 = (short*)1
    short *p3 = &p2;    // 类型不匹配，值 = &p2
    short *p4 = p2;     // = (short*)1
    short **p7 = &p2;
    short **p8 = p2;    // = (short**)1
    printf("a=%d\n", a);
    printf("p  -> %ld\n", (long)p);
    printf("p2 -> %ld\n", (long)p2);
    printf("p3 -> %ld\n", (long)p3);
    printf("p4 -> %ld\n", (long)p4);
    printf("p7 -> %ld  (*p7)->%ld\n", (long)p7, (long)*p7);
    printf("p8 -> %ld\n", (long)p8);
    return 0;
}
