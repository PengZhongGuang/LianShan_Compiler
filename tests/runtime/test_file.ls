// tests/runtime/test_file.ls
// 目的：ls_open / ls_read / ls_close（C 版 runtime/file.s）
//       与连山版 src/runtime_ls/file.ls（rt_open/rt_read/rt_close）行为对照
// 用法：bash tests/runtime/run_diff.sh file
// 期望：两侧输出逐字节一致
//
// ⚠️ 文件路径固定用 /tmp/runtime_ls_file.txt，两侧读同一个文件。

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);

// C 侧运行时：run_diff.sh 会把 rt_open 等换回 ls_open 等
extern ls_bit64 rt_open(ls_bit64 path, ls_bit64 flags, ls_bit64 mode);
extern ls_bit64 rt_read(ls_bit64 fd, ls_bit64 buf, ls_bit64 len);
extern ls_bit64 rt_close(ls_bit64 fd);

ls_bit64 nl(){
    ls_print_str("\n", 1);
    return 0;
}

ls_bit64 sgn(ls_bit64 x){
    or (x > 0) { return 1; };
    or (x < 0) { return -1; };
    return 0;
}

ls_bit64 main(){
    ls_arena_init(65536);

    // 打开不存在的文件 → 负数
    ls_bit64 bad = rt_open("/tmp/runtime_ls_no_such_file", 0, 0);
    ls_print_int(sgn(bad));
    nl();

    // 打开 /tmp/runtime_ls_file.txt（O_RDONLY = 0）
    ls_bit64 fd = rt_open("/tmp/runtime_ls_file.txt", 0, 0);
    ls_bit64 fdok = 1;
    or (fd < 0) { fdok = 0; };
    ls_print_int(fdok);
    nl();

    // 读 64 字节
    ls_bit64 buf = ls_alloc(128);
    ls_bit64 n = rt_read(fd, buf, 64);
    ls_print_int(n);
    nl();
    ls_print_str(buf, n);
    nl();

    // 再读一次 → 0（EOF）
    ls_print_int(rt_read(fd, buf, 64));
    nl();

    // 关闭：0 成功
    ls_print_int(rt_close(fd));
    nl();

    // 关闭非法 fd → 负数
    ls_print_int(sgn(rt_close(fd)));
    nl();

    // 读非法 fd → 负数
    ls_print_int(sgn(rt_read(fd, buf, 8)));
    nl();
    return 0;
}
