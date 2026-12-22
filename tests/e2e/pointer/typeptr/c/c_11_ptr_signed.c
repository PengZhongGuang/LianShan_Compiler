#include <stdlib.h>
#include <stdio.h>

int main(){
    int s = -5;
    int *p = &s;
    p[0] = -7;
    return 0 - s;          // 7
}
