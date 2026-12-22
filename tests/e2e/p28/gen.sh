#!/bin/bash
cd /tmp/t28
w() { # $1=num $2=body  $3=extra_decls
cat > L$1.ls <<EOF
module P;
extern ls_void ls_print_int(ls_bit64 x);
extern ls_bit64 ls_arena_init(ls_bit64 s);
extern ls_mem *ls_alloc(ls_bit64 s);
$3
ls_bit32 main(){
 ls_arena_init(1048576);
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
$2
 return 0; }
EOF
cat > C$1.c <<EOF
#include "c_pre.c"
$3
int main(){ setvbuf(stdout,NULL,_IONBF,0);
 ls_bit8 a = 3; const ls_bit8 b = 7; const ls_bit8 c = 11;
 ls_bit8 *p = &a;
$2
 return 0; }
EOF
}
w 1  ' ptr *q; ls_print_int(0);'
w 2  ' ptr *q = a; ls_print_int((ls_bit64)(size_t)q);'
w 3  ' ptr *q = &a; ls_print_int((ls_bit64)*q);'
w 4  ' ptr *q = b; ls_print_int((ls_bit64)(size_t)q);'
w 5  ' ptr *q = &b; ls_print_int((ls_bit64)*q);'
w 6  ' ptr *q = (ptr)"char"; ls_print_int((ls_bit64)(size_t)q);'
w 7  ' ptr *q = (ptr)7; ls_print_int((ls_bit64)(size_t)q);'
w 8  ' ptr *q = (ptr)(b - a); ls_print_int((ls_bit64)(size_t)q);'
w 11 ' ptr *p1 = *p; ls_print_int((ls_bit64)(size_t)p1);'
w 12 ' ptr *p1 = &p; ls_print_int((ls_bit64)(size_t)p1);'
w 13 ' ptr *p1 = &*p; ls_print_int((ls_bit64)*p1);'
w 14 ' const ptr *cp = (const ptr *)c; ls_print_int((ls_bit64)(size_t)cp);'
w 15 ' ls_bit8 *s = "char"; ls_print_int(s[0]);'
w 16 ' ls_bit8 *s = "char"; ls_print_int(s[1]);'
w 17 ' ls_bit8 *s = "char"; ls_print_int(s[4]);'
w 18 ' ls_bit8 *s = "char"; ls_print_int(s[0]+s[1]);'
w 21 ' ptr **p2 = &*p; ls_print_int((ls_bit64)**p2);'
w 24 ' ptr **p2 = &p; ls_print_int((ls_bit64)(size_t)p2);'
w 25 ' ptr **p2 = &*p; ptr ***p3 = &p2; ls_print_int((ls_bit64)(size_t)p3);'
w 26 ' ptr **p2 = &*p; ptr **s2 = *&p2; ls_print_int((ls_bit64)(size_t)s2);'
w 27 ' ptr **p2 = &*p; ptr ***p3 = &*p2; ls_print_int((ls_bit64)(size_t)p3);'
w 28 ' ptr **p2 = &*p; ptr ***p3 = **&p2; ls_print_int((ls_bit64)(size_t)p3);'
ls L*.ls | wc -l
w 9  ' ls_bit8 *q = mkptr(&a); ls_print_int((ls_bit64)*q);' 'extern ls_bit8 *mkptr(ls_bit8 *x);'
w 10 ' ptr *p1 = p; ls_print_int((ls_bit64)(size_t)p1);'
w 19 ' ptr (*fp)(ptr) = fn1; ls_print_int((ls_bit64)fp(p));' 'extern ptr fn1(ptr x);'
w 20 ' ptr *(*fp)() = fn2; ls_print_int((ls_bit64)(size_t)fp());' 'extern ptr *fn2();'
w 22 ' ptr **p2 = &*p; ptr ***p3 = &**p2; ls_print_int((ls_bit64)***p3);'
w 23 ' ptr **p2 = &*p; ptr ***p3 = &**p2; ptr ****p4 = &***p3; ls_print_int((ls_bit64)****p4);'
ls L*.ls | wc -l
