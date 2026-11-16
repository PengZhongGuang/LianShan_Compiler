# runtime/syscall.s
#
# 无名语言目标程序系统调用封装（macOS x86_64）
#
# macOS 系统调用号 = 0x2000000 + N
#   read  = 0x2000003
#   write = 0x2000004
#   exit  = 0x2000001
#
# 设计说明：
#   除固定三个入口外，额外提供 _ls_syscall3(nr, a1, a2, a3) 通用入口。
#   这样 file.ls / process.ls 里的「用哪个系统调用号、参数怎么排」这一层
#   语义完全由无名语言代码决定（见 src/runtime_ls/file.ls），
#   本文件里只剩下一条 `syscall` 指令无法自举的部分。

    .text

# ------------------------------------------------------------
# _ls_sys_exit(code)
#   rdi = exit code
# ------------------------------------------------------------
    .globl _ls_sys_exit
_ls_sys_exit:
    mov $0x2000001, %rax    # sys_exit
    syscall
1:
    jmp 1b

# ------------------------------------------------------------
# _ls_sys_write(fd, buf, len)
# ------------------------------------------------------------
    .globl _ls_sys_write
_ls_sys_write:
    mov $0x2000004, %rax    # sys_write
    syscall
    ret

# ------------------------------------------------------------
# _ls_sys_read(fd, buf, len)
# ------------------------------------------------------------
    .globl _ls_sys_read
_ls_sys_read:
    mov $0x2000003, %rax    # sys_read
    syscall
    ret

# ------------------------------------------------------------
# _ls_syscall3(nr, a1, a2, a3)
#   rdi = nr, rsi = a1, rdx = a2, rcx = a3
#   返回 rax
#
#   通用 syscall 入口：调用方（无名语言版 runtime）自己决定 nr 与参数，
#   本文件只负责把参数摆到 BSD syscall ABI 要求的位置（rdi/rsi/rdx/r10）。
# ------------------------------------------------------------
    .globl _ls_syscall3
_ls_syscall3:
    mov %rdi, %rax          # rax = syscall 号
    mov %rsi, %rdi          # rdi = a1
    mov %rdx, %rsi          # rsi = a2
    mov %rcx, %rdx          # rdx = a3
    syscall
    ret
