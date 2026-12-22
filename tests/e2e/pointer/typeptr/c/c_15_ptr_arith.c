#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 0;
    int *p = &a;
    p = p + 1;             // 现不按元素宽度缩放（+1 字节）
    return 0;
}
