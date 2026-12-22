#include <stdlib.h>
#include <stdio.h>

void set(int *x){ x[0] = 33; }
void clear(int **x){ **x = 44; }
int main(){
    int a = 0;
    int *p = &a;
    set(p);
    clear(&p);
    return a;              // 44
}
