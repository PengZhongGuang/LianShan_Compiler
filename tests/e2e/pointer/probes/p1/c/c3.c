#include <stdio.h>
int main(){
    short a = 1;
    short *p2 = (short*)a;   // (short*)1
    short *p3 = (short*)&p2; // 指向 p2 的内容（即 (short*)1）
    printf("%ld\n", (long)p3[0]);   // 读 p2 的前 2 字节 = 1
    return 0;
}
