#include "c_pre.c"
static ptr fn1(ptr x){ return x+1; }
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ptr (*fp)(ptr) = fn1;
 ls_print_int((unsigned long)fp(5));
 return 0; }
