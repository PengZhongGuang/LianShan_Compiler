# runtime/string.s
#
# 无名语言目标程序字符串操作（macOS x86_64）

    .text

# ------------------------------------------------------------
# _ls_strlen(s)
#   rdi = s
#   返回 rax = 长度
# ------------------------------------------------------------
    .globl _ls_strlen
_ls_strlen:
    xor %rax, %rax
.L_strlen_loop:
    cmpb $0, (%rdi, %rax)
    je .L_strlen_done
    inc %rax
    jmp .L_strlen_loop
.L_strlen_done:
    ret

# ------------------------------------------------------------
# _ls_strcmp(a, b)
#   rdi = a, rsi = b
#   返回 rax = 0 / 负数 / 正数
# ------------------------------------------------------------
    .globl _ls_strcmp
_ls_strcmp:
.L_strcmp_loop:
    movzbq (%rdi), %rax
    movzbq (%rsi), %rcx
    cmp %rcx, %rax
    jne .L_strcmp_diff
    test %rax, %rax
    jz .L_strcmp_equal
    inc %rdi
    inc %rsi
    jmp .L_strcmp_loop
.L_strcmp_diff:
    sub %rcx, %rax
    ret
.L_strcmp_equal:
    xor %rax, %rax
    ret

# ------------------------------------------------------------
# _ls_strncmp(a, b, n)
#   rdi = a, rsi = b, rdx = n
# ------------------------------------------------------------
    .globl _ls_strncmp
_ls_strncmp:
    test %rdx, %rdx
    jz .L_strncmp_equal
.L_strncmp_loop:
    movzbq (%rdi), %rax
    movzbq (%rsi), %rcx
    cmp %rcx, %rax
    jne .L_strncmp_diff
    test %rax, %rax
    jz .L_strncmp_equal
    inc %rdi
    inc %rsi
    dec %rdx
    jnz .L_strncmp_loop
.L_strncmp_equal:
    xor %rax, %rax
    ret
.L_strncmp_diff:
    sub %rcx, %rax
    ret

# ------------------------------------------------------------
# _ls_char_at(s, i)
#   rdi = s, rsi = i
#   返回 rax = s[i]
# ------------------------------------------------------------
    .globl _ls_char_at
_ls_char_at:
    movzbq (%rdi, %rsi), %rax
    ret

# ------------------------------------------------------------
# _ls_strcpy(dst, src)
#   rdi = dst, rsi = src
#   返回 rax = dst
# ------------------------------------------------------------
    .globl _ls_strcpy
_ls_strcpy:
    mov %rdi, %rax
.L_strcpy_loop:
    movb (%rsi), %cl
    movb %cl, (%rdi)
    test %cl, %cl
    jz .L_strcpy_done
    inc %rsi
    inc %rdi
    jmp .L_strcpy_loop
.L_strcpy_done:
    ret

# ------------------------------------------------------------
# _ls_strncpy(dst, src, n)
#   rdi = dst, rsi = src, rdx = n
#   返回 rax = dst
# ------------------------------------------------------------
    .globl _ls_strncpy
_ls_strncpy:
    mov %rdi, %rax
    test %rdx, %rdx
    jz .L_strncpy_done
.L_strncpy_loop:
    movb (%rsi), %cl
    movb %cl, (%rdi)
    test %cl, %cl
    jz .L_strncpy_done
    inc %rsi
    inc %rdi
    dec %rdx
    jnz .L_strncpy_loop
.L_strncpy_done:
    ret

# ------------------------------------------------------------
# _ls_strcat(a, b)
#   rdi = a, rsi = b
#   返回 rax = 新字符串（Arena 分配）
# ------------------------------------------------------------
    .globl _ls_strcat
_ls_strcat:
    push %rbp
    mov %rsp, %rbp
    push %rbx                # rbp - 8
    push %r12                # rbp - 16
    push %r13                # rbp - 24
    sub $32, %rsp            # 局部变量：rbp - 32 到 rbp - 64

    mov %rdi, %rbx
    mov %rsi, %r12

    mov %rbx, %rdi
    call _ls_strlen
    mov %rax, %r13           # r13 = len_a

    mov %r12, %rdi
    call _ls_strlen
    # rax = len_b

    add %r13, %rax
    inc %rax
    mov %rax, -32(%rbp)      # total

    mov %rax, %rdi
    call _ls_alloc
    test %rax, %rax
    jz .L_strcat_done
    mov %rax, -40(%rbp)      # p

    mov %rax, %rdi
    mov %rbx, %rsi
    call _ls_strcpy

    mov -40(%rbp), %rdi
    add %r13, %rdi
    mov %r12, %rsi
    call _ls_strcpy

    mov -40(%rbp), %rax

.L_strcat_done:
    add $32, %rsp
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret



# ------------------------------------------------------------
# _ls_emit_print_str(s)
#   rdi = s（以 \0 结尾的字符串）
#   内部调 ls_strlen + ls_print_str
#   等价 C 版 fputs(s, stdout)（不含 \n）
#
# 用途：编译器 emit 阶段的字符串输出，避免手数长度
#   - ls_print_str("...", N)  →  ls_emit_print_str("...")
#   - 名字够长，便于 S8 时批量替换（grep / sed 不误伤）
# ------------------------------------------------------------
    .globl _ls_emit_print_str
_ls_emit_print_str:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    sub $8, %rsp

    mov %rdi, %rbx           # rbx = s
    call _ls_strlen          # rax = len
    mov %rax, %rsi           # rsi = len
    mov %rbx, %rdi           # rdi = s
    call _ls_print_str

    add $8, %rsp
    pop %rbx
    leave
    ret