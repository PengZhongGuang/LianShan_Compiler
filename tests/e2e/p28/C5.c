#include "c_pre.c"
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 const ls_bit8 b = 7;
 ptr *q = (ptr *)&b;
 ls_print_int((unsigned long)q[0]);
 return 0; }
