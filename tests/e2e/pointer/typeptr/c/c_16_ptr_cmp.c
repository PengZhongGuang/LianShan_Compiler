#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 1;
    int *p = &a;
    int *q = &a;
    if (p == q) { return 1; }
    return 0;
}
