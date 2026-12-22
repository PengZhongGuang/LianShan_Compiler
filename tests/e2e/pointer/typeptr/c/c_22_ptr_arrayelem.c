#include <stdlib.h>
#include <stdio.h>

int main(){
    int x = 7; int y = 8;
    int *t[2];
    t[0] = &x;
    t[1] = &y;
    return t[0][0] + t[1][0];  // 15
}
