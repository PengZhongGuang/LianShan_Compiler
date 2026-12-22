// tests/e2e/1001_ptr_addr.ls
// 期望退出码：42
module main;

ls_bit64 main:(){
    ls_bit64 x = 10;
    ls_bit64 *p = &x;         // p 指向 x
    ls_bit64 **pp = &*p;      // pp 指向 p（T**），第二铁律：&p 禁止
    **pp = 42;                // 通过 pp 改 x
    return x;                 // 42
}