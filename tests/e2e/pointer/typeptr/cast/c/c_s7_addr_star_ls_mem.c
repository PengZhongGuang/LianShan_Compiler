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
 ptr32 *q = &*m;
 q[0] = 0x01020304; q[1] = 5;
 printf("q[0]=%u q[1]=%u\n", q[0], q[1]);
 return 0; }
