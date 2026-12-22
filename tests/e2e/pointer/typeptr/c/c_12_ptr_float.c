#include <stdlib.h>
#include <stdio.h>


int main(){
    double d = 1.5;
    double *pd = &d;
    printf("%lld\n", (long long)(1));       // 用一句 int 打印避免与浮点输出纠结
    pd[0] = 2.5;           // 现崩 139
    return 0;
}
