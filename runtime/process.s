# runtime/process.s
#
# 无名语言目标程序进程管理
#
# 平台差异：
#   - macOS（当前）：链 libSystem，用 BSD 的 fork/execve/waitpid
#     ⚠️ 这是"宿主适配器"，不是最终目标
#   - 裸机 / 自托管内核（未来）：用裸机 syscall / 内核服务
#     API 不变（ls_fork / ls_execve / ls_waitpid / ls_exit），实现可换
#
# 设计原则：
#   - 用户态代码只调 ls_* API，不知道底层是 libSystem 还是 syscall
#   - 移植到裸机时，只需重写本文件，main_ls.ls / 用户程序一行不改

# ------------------------------------------------------------
# _ls_fork()
#   返回 rax = 0（子进程）/ >0（父进程，子进程 pid）/ <0（错误）
#
# macOS：调 libSystem 的 fork（它会正确把子进程 rax 设为 0）
# ------------------------------------------------------------
    .globl _ls_fork
_ls_fork:
    jmp _fork

# ------------------------------------------------------------
# _ls_execve(path, argv, envp)
#   成功不返回；失败返回 -1
#
# macOS：调 libSystem 的 execve
# ------------------------------------------------------------
    .globl _ls_execve
_ls_execve:
    jmp _execve

# ------------------------------------------------------------
# _ls_waitpid(pid, status_ptr)
#   返回 rax = 子进程 pid / <0 错误
#
# macOS：调 libSystem 的 waitpid
# ------------------------------------------------------------
    .globl _ls_waitpid
_ls_waitpid:
    xor %rdx, %rdx
    jmp _waitpid

# ------------------------------------------------------------
# _ls_exit(code)
#   不返回
#
# macOS：调 libSystem 的 _exit
# ------------------------------------------------------------
    .globl _ls_exit
_ls_exit:
    jmp _exit

# ------------------------------------------------------------
# _ls_dup(fd)
# macOS：直接 syscall（不依赖 libSystem，否则 -nostdlib 链接失败）
# ------------------------------------------------------------
    .globl _ls_dup
_ls_dup:
    mov $0x200005D, %rax    # sys_dup (macOS)
    syscall
    ret

# ------------------------------------------------------------
# _ls_dup2(oldfd, newfd)
# macOS：直接 syscall（不依赖 libSystem，否则 -nostdlib 链接失败）
# ------------------------------------------------------------
    .globl _ls_dup2
_ls_dup2:
    mov $0x200005F, %rax    # sys_dup2 (macOS)
    syscall
    ret

# ------------------------------------------------------------
# libSystem 跳板（供无名语言版 process.ls 调用）
#   fork / execve / waitpid / exit 本体在 libSystem，这里只做转发，
#   让无名语言版可以「正常函数调用」而不是内联 jmp。
# ------------------------------------------------------------
    .globl _ls_proc_fork
_ls_proc_fork:
    jmp _fork

    .globl _ls_proc_execve
_ls_proc_execve:
    jmp _execve

    .globl _ls_proc_waitpid
_ls_proc_waitpid:
    xor %rdx, %rdx
    jmp _waitpid

    .globl _ls_proc_exit
_ls_proc_exit:
    jmp _exit
