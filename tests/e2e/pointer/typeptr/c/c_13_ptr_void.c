#include <stdlib.h>
#include <stdio.h>

int main(){
    long long a = 45;
    long long *p = &a;
    void *m = p;         // T* → void *
    long long *q = m;       // void * → T*
    return q[0];           // 45
}
