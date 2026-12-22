#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>




uint32_t *f2(){ uint32_t *q = malloc(4); q[0]=3; return q; }
int main(){
 
 uint32_t *(*fp)() = f2;
 return 0; }

