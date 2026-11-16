# runtime/mem.s
#
# 无名语言目标程序内存操作（macOS x86_64）

    .text

# ------------------------------------------------------------
# _ls_memcpy(dst, src, n)
#   rdi = dst, rsi = src, rdx = n
#   返回 rax = dst
# ------------------------------------------------------------
    .globl _ls_memcpy
_ls_memcpy:
    mov %rdi, %rax
    test %rdx, %rdx
    jz .L_memcpy_done
.L_memcpy_loop:
    movb (%rsi), %cl
    movb %cl, (%rdi)
    inc %rsi
    inc %rdi
    dec %rdx
    jnz .L_memcpy_loop
.L_memcpy_done:
    ret

# ------------------------------------------------------------
# _ls_memset(dst, c, n)
#   rdi = dst, rsi = c, rdx = n
#   返回 rax = dst
# ------------------------------------------------------------
    .globl _ls_memset
_ls_memset:
    mov %rdi, %rax
    test %rdx, %rdx
    jz .L_memset_done
.L_memset_loop:
    movb %sil, (%rdi)
    inc %rdi
    dec %rdx
    jnz .L_memset_loop
.L_memset_done:
    ret