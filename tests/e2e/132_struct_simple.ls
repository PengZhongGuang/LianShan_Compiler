// tests/e2e/132_struct_simple.ls
module main;

bitGroup Point {
    ls_bit64 x;
}

ls_bit64 main:(){
    Point p;
    p.x = 10;
    return p.x;
}