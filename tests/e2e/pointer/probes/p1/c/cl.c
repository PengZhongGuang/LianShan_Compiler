#include <stdio.h>
int main(){
    short a = 1;
    short *p = &a;      // ok
    short *p2 = a;      // 警告
    short *p3 = &p2;    // 类型不匹配 short** → short*
    short *p4 = p2;     // ok
    short *p5 = *p2;    // 解引用 garbage 地址 → 崩
    short **p6 = *p2;   // 类型不匹配小级别
    short **p7 = &p2;   // ok，正确用法
    short **p8 = p2;    // 警告 short* → short**
    printf("%p %p %p %p %p %p %p %p\n",(void*)p,(void*)p2,(void*)p3,(void*)p4,(void*)p5,(void*)p6,(void*)p7,(void*)p8);
    return 0;
}
