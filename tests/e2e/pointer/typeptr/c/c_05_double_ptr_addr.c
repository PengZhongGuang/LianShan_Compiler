#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **pp = &p;
    **pp = 77;             // 经两级写回 a
    return a;              // 77
}
