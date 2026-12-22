#include "c_pre.c"
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3;
 ls_bit8 *p = &a;
 ptr **p2 = (ptr **)&p;
 ls_print_int((unsigned long)**p2);
 return 0; }
