// tests/runtime/test_process.ls
// 目的：ls_dup / ls_dup2 / ls_fork / ls_waitpid（C 版 runtime/process.s）
//       与连山版 src/runtime_ls/process.ls 行为对照
// 用法：bash tests/runtime/run_diff.sh process
// 期望：两侧输出逐字节一致
//
// ⚠️ 只测「可确定」的部分：
//   - dup / dup2 返回值的符号与相对关系（具体 fd 号两侧可能不同，不比数值）
//   - fork 之后子进程的返回值是 0
//   - waitpid 能拿到子进程 pid
//   不测 execve（会替换进程映像，无法继续对照）。

module main;

extern ls_bit64 ls_alloc(ls_bit64 n);
extern ls_bit64 ls_arena_init(ls_bit64 n);
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_str(ls_bit64 p, ls_bit64 n);
extern ls_bit64 ls_open(ls_bit64 path, ls_bit64 flags, ls_bit64 mode);
extern ls_bit64 ls_close(ls_bit64 fd);

// C 侧运行时：run_diff.sh 会把 rt_proc_* 换回 ls_* 实现
extern ls_bit64 rt_dup(ls_bit64 fd);
extern ls_bit64 rt_dup2(ls_bit64 oldfd, ls_bit64 newfd);
extern ls_bit64 rt_fork();
extern ls_bit64 rt_waitpid(ls_bit64 pid, ls_bit64 status_ptr);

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

    // ---- dup：新 fd 与旧 fd 不同，且都有效 ----
    ls_bit64 fd = ls_open("/tmp/runtime_ls_file.txt", 0, 0);
    ls_print_int(sgn(fd + 1));
    nl();

    ls_bit64 d1 = rt_dup(fd);
    ls_print_int(sgn(d1 + 1));
    ls_print_int(sgn(d1 - fd));
    nl();

    // ---- dup2：指定目标 fd，返回目标本身 ----
    ls_bit64 d2 = rt_dup2(fd, 20);
    ls_print_int(d2);
    nl();

    ls_close(d2);
    ls_close(d1);
    ls_close(fd);

    // ---- dup 非法 fd → 负数 ----
    ls_print_int(sgn(rt_dup(-1)));
    nl();

    // ---- fork + waitpid ----
    ls_bit64 pid = rt_fork();
    or (pid == 0) {
        // 子进程：直接退出
        return 0;
    };
    ls_print_int(sgn(pid));
    nl();

    ls_bit64 status = ls_alloc(16);
    ls_bit64 got = rt_waitpid(pid, status);
    ls_print_int(sgn(got - pid));
    nl();
    return 0;
}
