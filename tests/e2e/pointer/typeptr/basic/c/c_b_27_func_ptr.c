#include <stdlib.h>
#include <stdio.h>
#include <stdint.h>




uint32_t f3(uint32_t x){ return x; }
int main(){
 
 uint32_t (*fp)(uint32_t) = f3;
 return 0; }

