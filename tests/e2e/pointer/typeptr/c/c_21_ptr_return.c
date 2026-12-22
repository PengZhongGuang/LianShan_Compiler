#include <stdlib.h>
#include <stdio.h>


int *mk(){ int *p = malloc(4); p[0] = 21; return p; }
int main(){
    int *q = mk();
    return q[0];           // 21
}
