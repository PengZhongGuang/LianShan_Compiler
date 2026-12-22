#include "c_pre.c"
static ls_bit8 *mkptr(ls_bit8 *x){ return x; }
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3;
 ls_bit8 *q = mkptr(&a);
 ls_print_int((unsigned long)*q);
 return 0; }
