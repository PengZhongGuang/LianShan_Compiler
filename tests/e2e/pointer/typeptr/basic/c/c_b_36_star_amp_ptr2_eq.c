#include <stdio.h>
#include <stdint.h>



int main(){
 
 uint8_t  a = 3;
 uint32_t c = 11;
 uint32_t *p = (uint32_t*)(void*)&a;
 uint32_t **q2 = &p; uint32_t **s = *&q2; **s = 44; printf("%lld\n", (long long)(a));
 return 0; }

