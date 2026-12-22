#!/bin/bash
cd /tmp/t28
# 连山版：只用 ls_print_int / 下标，不做任何强转打印
wl() {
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
}
# C 版：可以强转打印地址
wc2() {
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
pairs() { wl "$1" "$2" "$3"; wc2 "$1" "$2" "$3"; }

pairs 1  ' ls_bit64 *q; ls_print_int(0);' ''
pairs 2  ' ls_bit64 *q = a; ls_print_int(1);' ''
pairs 3  ' ls_bit64 *q = &a; ls_print_int(q[0]);' ''
pairs 4  ' ls_bit64 *q = b; ls_print_int(1);' ''
pairs 5  ' ls_bit64 *q = &b; ls_print_int(q[0]);' ''
pairs 6  ' ls_bit8 *q = "char"; ls_print_int(q[0]);' ''
pairs 7  ' ls_bit64 *q = 7; ls_print_int(1);' ''
pairs 8  ' ls_bit64 *q = (b - a); ls_print_int(1);' ''
pairs 11 ' ls_bit64 *p1 = *p; ls_print_int(1);' ''
pairs 12 ' ls_bit64 *p1 = &p; ls_print_int(1);' ''
pairs 13 ' ls_bit64 *p1 = &*p; ls_print_int(p1[0]);' ''
pairs 14 ' const ls_bit64 *cp = c; ls_print_int(1);' ''
pairs 15 ' ls_bit8 *s = "char"; ls_print_int(s[0]);' ''
pairs 16 ' ls_bit8 *s = "char"; ls_print_int(s[1]);' ''
pairs 17 ' ls_bit8 *s = "char"; ls_print_int(s[4]);' ''
pairs 18 ' ls_bit8 *s = "char"; ls_print_int(s[0]+s[1]);' ''
pairs 21 ' ls_bit64 **p2 = &*p; ls_print_int(**p2);' ''
pairs 22 ' ls_bit64 **p2 = &*p; ls_bit64 ***p3 = &**p2; ls_print_int(***p3);' ''
pairs 23 ' ls_bit64 **p2 = &*p; ls_bit64 ***p3 = &**p2; ls_bit64 ****p4 = &***p3; ls_print_int(****p4);' ''
pairs 24 ' ls_bit64 **p2 = &p; ls_print_int(1);' ''
pairs 25 ' ls_bit64 **p2 = &*p; ls_bit64 ***p3 = &p2; ls_print_int(1);' ''
pairs 26 ' ls_bit64 **p2 = &*p; ls_bit64 **s2 = *&p2; ls_print_int(1);' ''
pairs 27 ' ls_bit64 **p2 = &*p; ls_bit64 ***p3 = &*p2; ls_print_int(1);' ''
pairs 28 ' ls_bit64 **p2 = &*p; ls_bit64 ***p3 = **&p2; ls_print_int(1);' ''
echo done
