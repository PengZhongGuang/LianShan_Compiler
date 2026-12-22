#include <stdlib.h>
#include <stdio.h>


int main(){
    int *buf = malloc(16);
    buf[0] = 45; buf[2] = 7;
    int *p = buf;
    p = p + 2;
    return p[0];           // 期望 7
}
