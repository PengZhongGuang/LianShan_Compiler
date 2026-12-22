#include "c_pre.c"

int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
 ls_bit64 *p1 = &*p; ls_print_int(p1[0]);
 return 0; }
