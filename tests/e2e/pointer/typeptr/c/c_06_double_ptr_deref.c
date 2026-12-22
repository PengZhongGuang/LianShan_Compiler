#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **pp = &p;
    int *q = *pp;
    return q[0];           // 期望 45
}
