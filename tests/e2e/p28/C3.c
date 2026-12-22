#include "c_pre.c"
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3;
 ptr *q = (ptr *)&a;
 ls_print_int((unsigned long)q[0]);
 return 0; }
