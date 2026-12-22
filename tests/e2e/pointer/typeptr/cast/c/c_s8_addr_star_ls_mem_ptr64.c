#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
typedef uint64_t ls_bit64; typedef uint32_t ls_bit32;
typedef uint64_t ls_bit64_uintptr;
typedef ls_bit64_uintptr ptr64;
typedef ls_bit32 ptr32;
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 uint32_t a = 11; uint64_t b = 13;
 uint64_t *p = (uint64_t*)&a;
 uint64_t *m = (uint64_t*)malloc(1024);
 ls_bit64 *q = &*m;
 q[0] = 77;
 printf("q[0]=%llu\n", (unsigned long long)q[0]);
 return 0; }
