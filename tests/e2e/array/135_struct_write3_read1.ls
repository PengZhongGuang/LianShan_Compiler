// tests/e2e/135_struct_write3_read1.ls
module main;

bitGroup Point {
    ls_bit64 coords[3];
}

ls_bit64 main:(){
    Point p;
    p.coords[0] = 10;
    p.coords[1] = 20;
    p.coords[2] = 30;
    return p.coords[2];
}