#include <stdlib.h>
#include <stdio.h>

int main(){
    int a = 45;
    int *p = &a;
    int **pp = &p;
    int ***ppp = &pp;
    int ****pppp = &ppp;
    int *****z = &pppp;
    *****z = 55;
    return a;              // 55
}
