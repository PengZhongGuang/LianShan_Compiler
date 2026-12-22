#include "c_pre.c"
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3;
 ls_bit8 *p = &a;
 ls_bit8 **p2 = &p;
 ls_bit8 ***p3 = &p2;
 ls_print_int((unsigned long)***p3);
 return 0; }
