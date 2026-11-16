# runtime/file.s
#
# 无名语言目标程序文件 IO 封装（macOS x86_64）
#
# macOS 系统调用号：
#   open  = 0x2000005
#   read  = 0x2000003
#   close = 0x2000006

    .text

# ------------------------------------------------------------
# _ls_open(path, flags, mode)
#   rdi = path (char*)
#   rsi = flags
#   rdx = mode
#   返回 rax = fd（< 0 表示失败）
# ------------------------------------------------------------
    .globl _ls_open
_ls_open:
    mov $0x2000005, %rax    # sys_open
    syscall
    ret

# ------------------------------------------------------------
# _ls_read(fd, buf, len)
#   rdi = fd
#   rsi = buf
#   rdx = len
#   返回 rax = 实际读取字节数
# ------------------------------------------------------------
    .globl _ls_read
_ls_read:
    mov $0x2000003, %rax    # sys_read
    syscall
    ret

# ------------------------------------------------------------
# _ls_close(fd)
#   rdi = fd
# ------------------------------------------------------------
    .globl _ls_close
_ls_close:
    mov $0x2000006, %rax    # sys_close
    syscall
    ret