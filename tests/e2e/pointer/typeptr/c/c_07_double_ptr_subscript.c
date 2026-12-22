#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **pp = &p;
    return pp[0][0];       // 期望 45
}
