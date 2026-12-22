#include <stdio.h>
struct buf { long len; unsigned char a; };
int main(){ struct buf b; b.len=9; b.a=1; struct buf *bb=&b; short *p16=(short*)bb; printf("%d\n", p16[0]); return 0; }
