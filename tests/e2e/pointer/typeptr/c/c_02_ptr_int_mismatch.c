#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = 5;       // 整数当地址
    return p[0];           // 现崩 139
}
