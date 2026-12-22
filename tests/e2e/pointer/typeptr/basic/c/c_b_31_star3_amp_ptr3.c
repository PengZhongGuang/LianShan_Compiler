#include <stdio.h>
#include <stdint.h>



int main(){
 
 uint8_t  a = 3;
 uint32_t c = 11;
 uint32_t *p = (uint32_t*)(void*)&a;
 uint32_t **q2 = &p; uint32_t ***q3 = &q2; uint32_t ****q4 = ***&q3; ****q4 = 55; printf("%lld\n", (long long)(a));
 return 0; }

