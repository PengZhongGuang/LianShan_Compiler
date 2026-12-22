#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>




int main(){
 
 uint8_t  a = 3;
 const uint16_t b = 7;
 uint32_t c = 11;
 uint64_t d = 13;
 const uint32_t *cp = (void*)(c); printf("%lld\n", (long long)(cp[0]));
 return 0; }

