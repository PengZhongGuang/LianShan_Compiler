#include "c_pre.c"

int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
 ptr *p1 = p; ls_print_int((ls_bit64)(size_t)p1);
 return 0; }
