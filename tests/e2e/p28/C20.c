#include "c_pre.c"
static ptr *fn2(void){ static ptr v = 0; return &v; }
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ptr *(*fp)() = fn2;
 ls_print_int((unsigned long)(fp()!=0));
 return 0; }
