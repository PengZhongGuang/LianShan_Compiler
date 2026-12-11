// KNOWN_ISSUE 未定义类型应报错(C版有,生产版漏) // 期望编译失败：error
module t;
ls_bit64 main(){ NoSuchStruct s; return 0; }
