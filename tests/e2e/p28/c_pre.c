#include <stdio.h>
#include <stdlib.h>
typedef unsigned long ls_bit64;
typedef unsigned int  ls_bit32;
typedef unsigned char ls_bit8;
typedef void ls_mem;
typedef ls_bit64 ptr;
static void ls_print_int(unsigned long x){ printf("%lu\n", x); }
static void *ls_alloc(unsigned long n){ return calloc(1,n); }
