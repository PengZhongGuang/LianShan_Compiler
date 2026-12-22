#include <stdlib.h>
#include <stdio.h>

long long ga = 45;
long long *gp = &ga;
int main(){
    return gp[0];          // 期望 45，实测垃圾地址→崩
}
