#include <stdlib.h>
#include <stdio.h>

int main(){
    unsigned char  a = 7; unsigned char  *p1 = &a; p1[0] = 8;
    short b = 7; short *p2 = &b; p2[0] = 9;
    int c = 7; int *p3 = &c; p3[0] = 10;
    long long d = 7; long long *p4 = &d; p4[0] = 11;
    return a + b + c + d;  // 38
}
