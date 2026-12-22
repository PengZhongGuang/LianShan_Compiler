#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    const int *cp = &a;
    return cp[0];          // 45，数据不可改
}
