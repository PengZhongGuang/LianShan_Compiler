#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int *q = *&p;     // 恒等于 p
    return q[0];           // 45
}
