# runtime/mem.s
#
# 连山目标程序内存操作（macOS x86_64）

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

# ============================================================
# 数组 header（定 2026-11-30）
#   header 32 字节，紧贴数据区 ptr 之前。返回给用户的 ptr = base + 32。
#   base+0   (ptr-32): magic   = 0x4C5341525248554C ("LSARRHUL")
#   base+8   (ptr-24): total_bytes（数据区字节数，不含 header）
#   base+16  (ptr-16): length（元素个数）
#   base+24  (ptr-8) : reserved = 0
#   注意：magic 字段用立即数 mov，避免依赖 .rodata。
# ============================================================

# ------------------------------------------------------------
# _ls_array_alloc(rdi = 数据区字节数 total_bytes)
#   返回 rax = 数据区指针（= base + 32），header 已填好。
#   length 字段先填 0，由调用方用 _ls_array_set_len 回填。
# ------------------------------------------------------------
    .globl _ls_array_alloc
_ls_array_alloc:
    push %rbp
    mov %rsp, %rbp
    push %rdi                     # 保存 total_bytes
    # 分配 total_bytes + 32
    lea 32(%rdi), %rdi
    call _ls_alloc                # rax = base
    test %rax, %rax
    jz .L_arr_alloc_done          # 分配失败：返回 0
    mov %rax, %rcx                # rcx = base
    # magic = 0x4C5341525248554C
    movabs $0x4C5341525248554C, %rdx
    mov %rdx, 0(%rcx)
    # total_bytes
    pop %rdi                      # rdi = total_bytes
    push %rdi
    mov %rdi, 8(%rcx)
    # length = 0
    movq $0, 16(%rcx)
    # reserved = 0
    movq $0, 24(%rcx)
    # 返回 base + 32
    lea 32(%rcx), %rax
.L_arr_alloc_done:
    add $8, %rsp                  # 丢掉 push 的 rdi
    leave
    ret

# ------------------------------------------------------------
# _ls_array_len(rdi = ptr)  读 length（ptr-16）
# ------------------------------------------------------------
    .globl _ls_array_len
_ls_array_len:
    mov -16(%rdi), %rax
    ret

# ------------------------------------------------------------
# _ls_array_bytes(rdi = ptr)  读 total_bytes（ptr-24）
# ------------------------------------------------------------
    .globl _ls_array_bytes
_ls_array_bytes:
    mov -24(%rdi), %rax
    ret

# ------------------------------------------------------------
# _ls_array_set_len(rdi = ptr, rsi = length)  回填 length（ptr-16）
# ------------------------------------------------------------
    .globl _ls_array_set_len
_ls_array_set_len:
    mov %rsi, -16(%rdi)
    ret

# ------------------------------------------------------------
# _ls_array_magic_ok(rdi = ptr)  校验 magic（ptr-32）
#   返回 rax = 1 合法 / 0 不合法（ptr 为 0 也返回 0）
# ------------------------------------------------------------
    .globl _ls_array_magic_ok
_ls_array_magic_ok:
    test %rdi, %rdi
    jz .L_arr_magic_bad
    mov -32(%rdi), %rax           # 读 magic
    movabs $0x4C5341525248554C, %rcx
    cmp %rcx, %rax
    sete %al
    movzbq %al, %rax
    ret
.L_arr_magic_bad:
    xor %rax, %rax
    ret