#include <stdio.h>
int main(){
    short a = 1;
    short *p2 = (short*)a;
    short **p8 = (short**)p2;
    printf("%p\n", (void*)p8[0]);   // 读地址 0x1 → 崩
    return 0;
}
