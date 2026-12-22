#include <stdio.h>
struct buf { long len; unsigned char a; };
int main(){ struct buf b; b.len=300; b.a=7; long w=b.len; unsigned char n=b.len; printf("%ld %d\n", w, n); return 0; }
