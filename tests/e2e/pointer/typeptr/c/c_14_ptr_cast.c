#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    short *q = (short *)p;
    return q[0];           // 45（小端低 16 位）
}
