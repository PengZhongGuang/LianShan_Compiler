#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **pp = &p;
    int ***ppp = &pp;
    ***ppp = 66;
    return a;              // 66
}
