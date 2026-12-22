#include "c_pre.c"

int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
 ls_bit64 **p2 = &*p; ls_bit64 ***p3 = **&p2; ls_print_int(1);
 return 0; }
