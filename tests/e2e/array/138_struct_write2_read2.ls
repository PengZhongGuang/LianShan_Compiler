// tests/e2e/138_struct_write2_read2.ls
module main;

bitGroup Point {
    ls_bit64 coords[3];
}

ls_bit64 main:(){
    Point p;
    p.coords[0] = 10;
    p.coords[1] = 20;
    return p.coords[0] + p.coords[1];
}