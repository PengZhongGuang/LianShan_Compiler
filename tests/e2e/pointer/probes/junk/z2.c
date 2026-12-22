#include <stdio.h>
void g(short *c[]){ short *cc = c[0]; printf("%d\n", cc[0]); }
int main(){ short c0=3; short *c[1]; c[0]=&c0; g(c); printf("%d\n", c0); return 0; }
