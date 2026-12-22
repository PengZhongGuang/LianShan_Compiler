#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>




int main(){
 
 uint8_t  a = 3;
 const uint16_t b = 7;
 uint32_t c = 11;
 uint64_t d = 13;
 uint8_t *s = (uint8_t*)"char"; printf("%lld\n", (long long)(s[0] + s[1]));
 return 0; }

