// 测试：or 链无 loopStop，命中后继续（独立 if 语义）

module main;

ls_bit64 main:(){
    ls_bit64 x = 2;
    ls_bit64 result = 0;
    or (x >= 1) { result = result + 1; }
    or (x == 2) { result = result + 10; };
    or (x == 3) { result = result + 100; }
    return result;
}