#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>




uint32_t *retptr(){ uint32_t *q = malloc(4); q[0] = 3; return q; }
int main(){
 
 uint32_t *p = (void*)(retptr());
 printf("%lld\n", (long long)(p[0]));
 return 0; }

