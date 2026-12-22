#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **p1 = &p;
    int **p2 = &p;
    if (p1 == p2) { return 1; }
    return 0;
}
