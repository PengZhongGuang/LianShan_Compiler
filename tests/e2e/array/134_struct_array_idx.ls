// tests/e2e/134_struct_array_idx.ls
module main;

bitGroup Point {
    ls_bit64 coords[3];
}

ls_bit64 main:(){
    Point p;
    p.coords[1] = 20;
    return p.coords[1];
}