// src/runtime_ls/process.ls
// 无名语言版 runtime：进程管理薄封装（S8.8）
//
// 对应 C 版 runtime/process.s。分两类：
//
//   1) dup / dup2 —— 纯 syscall，号码提到无名语言版：
//        rt_dup   → ls_syscall3(0x200005D, fd, 0, 0)
//        rt_dup2  → ls_syscall3(0x200005F, oldfd, newfd, 0)
//
//   2) fork / execve / waitpid / exit —— 转发到 libSystem
//        .s 版是 `jmp _fork` 之类的一句跳板，本质是 ABI 适配，
//        无名语言版写成普通函数调用（tail-call 语义由 .s 的 jmp 保证不变）。
//        这几个仍依赖宿主 libSystem，符号仍是 rt_ 原名进链接空间。
//
// 设计原则保持：用户态只调 ls_* API，不知道底层是 syscall 还是 libSystem。

module process_ls;

// 通用 syscall 入口（.s 提供）
extern ls_bit64 ls_syscall3(ls_bit64 nr, ls_bit64 a1, ls_bit64 a2, ls_bit64 a3);

// libSystem 符号（.s 里 jmp 过去）
extern ls_bit64 ls_proc_fork();
extern ls_bit64 ls_proc_execve(ls_bit64 path, ls_bit64 argv, ls_bit64 envp);
extern ls_bit64 ls_proc_waitpid(ls_bit64 pid, ls_bit64 status_ptr);
extern ls_bit64 ls_proc_exit(ls_bit64 code);

// ------------------------------------------------------------
// rt_dup(fd) → 新 fd
// ------------------------------------------------------------
ls_bit64 rt_dup(ls_bit64 fd){
    return ls_syscall3(0x200005D, fd, 0, 0);
}

// ------------------------------------------------------------
// rt_dup2(oldfd, newfd) → newfd
// ------------------------------------------------------------
ls_bit64 rt_dup2(ls_bit64 oldfd, ls_bit64 newfd){
    return ls_syscall3(0x200005F, oldfd, newfd, 0);
}

// ------------------------------------------------------------
// rt_fork() → 0（子）/ >0（父，子 pid）/ <0（错误）
// ------------------------------------------------------------
ls_bit64 rt_fork(){
    return ls_proc_fork();
}

// ------------------------------------------------------------
// rt_waitpid(pid, status_ptr) → 子进程 pid / <0
// ------------------------------------------------------------
ls_bit64 rt_waitpid(ls_bit64 pid, ls_bit64 status_ptr){
    return ls_proc_waitpid(pid, status_ptr);
}

// ------------------------------------------------------------
// rt_exit(code) — 不返回
// ------------------------------------------------------------
ls_bit64 rt_exit(ls_bit64 code){
    return ls_proc_exit(code);
}
