#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;      // 取址
    *p = 50;               // 解引用写
    int v = p[0];     // 经指针读
    return v;              // 50
}
