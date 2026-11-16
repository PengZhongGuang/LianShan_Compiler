# runtime/print.s
#
# 无名语言目标程序输出封装（macOS x86_64）

    .text

# ------------------------------------------------------------
# _ls_print_str(buf, len)
#   rdi = buf, rsi = len
# ------------------------------------------------------------
    .globl _ls_print_str
_ls_print_str:
    mov %rsi, %rdx
    mov %rdi, %rsi
    mov $1, %rdi
    mov $0x2000004, %rax
    syscall
    ret

# ------------------------------------------------------------
# _ls_print_str_fd(fd, buf, len)
#   rdi = fd, rsi = buf, rdx = len
#   与 _ls_print_str 相同，但显式指定 fd
#   （绕开 dup2 在无 crt 的 _start 程序上的平台怪癖）
# ------------------------------------------------------------
    .globl _ls_print_str_fd
_ls_print_str_fd:
    mov $0x2000004, %rax
    syscall
    ret

# ------------------------------------------------------------
# _ls_print_int_fd(fd, x)
#   rdi = fd, rsi = x (signed int64)
# ------------------------------------------------------------
    .globl _ls_print_int_fd
_ls_print_int_fd:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $32, %rsp

    mov %rdi, %r12           # r12 = fd
    mov %rsi, %rax           # rax = x

    xor %r8, %r8
    test %rax, %rax
    jns .L_intfd_pos
    mov $1, %r8
    neg %rax

.L_intfd_pos:
    lea -2(%rbp), %rsi
    mov %rsi, %rcx

    test %rax, %rax
    jnz .L_intfd_loop
    dec %rsi
    movb $48, (%rsi)
    jmp .L_intfd_sign

.L_intfd_loop:
    xor %rdx, %rdx
    mov $10, %rbx
    div %rbx
    add $48, %dl
    dec %rsi
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_intfd_loop

.L_intfd_sign:
    test %r8, %r8
    jz .L_intfd_write
    dec %rsi
    movb $45, (%rsi)

.L_intfd_write:
    mov %rcx, %rdx
    sub %rsi, %rdx
    mov %r12, %rdi
    mov $0x2000004, %rax
    syscall

    add $32, %rsp
    pop %r12
    pop %rbx
    leave
    ret

# ------------------------------------------------------------
# _ls_nprint_uint_to(fd, x)
#   rdi = fd, rsi = x (unsigned 64)
#   返回写入字节数（与无名语言版 ls_nprint_uint_to 语义一致）
# ------------------------------------------------------------
    .globl _ls_nprint_uint_to
_ls_nprint_uint_to:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $32, %rsp

    mov %rdi, %r12           # r12 = fd
    mov %rsi, %rax           # rax = x (unsigned)

    lea -2(%rbp), %rsi
    mov %rsi, %rcx

    test %rax, %rax
    jnz .L_npu_loop
    dec %rsi
    movb $48, (%rsi)
    jmp .L_npu_write

.L_npu_loop:
    xor %rdx, %rdx
    mov $10, %rbx
    div %rbx                 # 无符号除法
    add $48, %dl
    dec %rsi
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_npu_loop

.L_npu_write:
    mov %rcx, %rdx
    sub %rsi, %rdx           # rdx = 字节数
    push %rdx
    mov %r12, %rdi
    mov $0x2000004, %rax
    syscall
    pop %rax                 # 返回字节数

    add $32, %rsp
    pop %r12
    pop %rbx
    leave
    ret

# ------------------------------------------------------------
# _ls_print_ln()
# ------------------------------------------------------------
    .globl _ls_print_ln
_ls_print_ln:
    lea .L_newline(%rip), %rsi
    mov $1, %rdx
    mov $1, %rdi
    mov $0x2000004, %rax
    syscall
    ret

# ------------------------------------------------------------
# _ls_print_int(x)
#   rdi = x (signed int64)
# ------------------------------------------------------------
    .globl _ls_print_int
_ls_print_int:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    movq $0, -8(%rbp)
    movq $0, -16(%rbp)
    movq $0, -24(%rbp)
    movq $0, -32(%rbp)

    mov %rdi, %rax

    xor %r8, %r8
    test %rax, %rax
    jns .L_int_pos
    mov $1, %r8
    neg %rax

.L_int_pos:
    lea -2(%rbp), %rsi
    mov %rsi, %rcx

    test %rax, %rax
    jnz .L_int_loop
    dec %rsi
    movb $'0', (%rsi)
    jmp .L_int_sign

.L_int_loop:
    mov $10, %r9
.L_int_digit:
    xor %rdx, %rdx
    div %r9
    add $'0', %dl
    dec %rsi
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_int_digit

.L_int_sign:
    test %r8, %r8
    jz .L_int_write
    dec %rsi
    movb $'-', (%rsi)

.L_int_write:
    mov %rcx, %rdx
    sub %rsi, %rdx
    mov $1, %rdi
    mov $0x2000004, %rax
    syscall

    leave
    ret


# ------------------------------------------------------------
# _ls_print_uint(x)
#   rdi = x (unsigned int64)
#   无符号版 ls_print_int
# ------------------------------------------------------------
    .globl _ls_print_uint
_ls_print_uint:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    movq $0, -8(%rbp)
    movq $0, -16(%rbp)
    movq $0, -24(%rbp)
    movq $0, -32(%rbp)

    mov %rdi, %rax

    lea -1(%rbp), %rsi
    mov %rsi, %rcx

    test %rax, %rax
    jnz .L_uint_loop
    dec %rsi
    movb $'0', (%rsi)
    jmp .L_uint_write

.L_uint_loop:
    mov $10, %r9
.L_uint_digit:
    xor %rdx, %rdx
    div %r9
    add $'0', %dl
    dec %rsi
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_uint_digit

.L_uint_write:
    mov %rcx, %rdx
    sub %rsi, %rdx
    mov $1, %rdi
    mov $0x2000004, %rax
    syscall

    leave
    ret



# ------------------------------------------------------------
# _ls_print_hex(x)
#   rdi = x (unsigned int64)
# ------------------------------------------------------------
    .globl _ls_print_hex
_ls_print_hex:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp

    mov %rdi, %rax

    lea -1(%rbp), %rsi
    mov %rsi, %rcx

    test %rax, %rax
    jnz .L_hex_loop
    dec %rsi
    movb $'0', (%rsi)
    jmp .L_hex_prefix

.L_hex_loop:
    lea .L_hex_digits(%rip), %r10
.L_hex_digit:
    mov %rax, %rdx
    and $0xF, %rdx
    movzbl (%r10, %rdx), %edx
    dec %rsi
    movb %dl, (%rsi)
    shr $4, %rax
    test %rax, %rax
    jnz .L_hex_digit

.L_hex_prefix:
    dec %rsi
    movb $'x', (%rsi)
    dec %rsi
    movb $'0', (%rsi)

    mov %rcx, %rdx
    sub %rsi, %rdx
    mov $1, %rdi
    mov $0x2000004, %rax
    syscall

    leave
    ret

# ------------------------------------------------------------
# _ls_print_fixed(x, scale)
#   rdi = x (signed fixed-point)
#   rsi = scale (digits after decimal point)
# ------------------------------------------------------------
    .globl _ls_print_fixed
_ls_print_fixed:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    sub $64, %rsp

    mov %rdi, %rbx
    mov %rsi, %r12

    # 计算 10^scale
    mov $1, %r13
    mov %r12, %rcx
    test %rcx, %rcx
    jz .L_fixed_pow_done
.L_fixed_pow:
    imul $10, %r13
    dec %rcx
    jnz .L_fixed_pow
.L_fixed_pow_done:

    # 处理符号
    xor %r8, %r8
    test %rbx, %rbx
    jns .L_fixed_pos
    mov $1, %r8
    neg %rbx
.L_fixed_pos:

    # 整数部分和小数部分
    mov %rbx, %rax
    xor %rdx, %rdx
    div %r13
    mov %rax, %r9
    mov %rdx, %r10

    mov %r9, -8(%rbp)
    mov %r10, -16(%rbp)
    mov %r8, -24(%rbp)

    # 输出符号
    test %r8, %r8
    jz .L_fixed_int
    mov $1, %rdi
    lea .L_minus(%rip), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

.L_fixed_int:
    mov -8(%rbp), %rdi
    call _ls_print_int

    test %r12, %r12
    jz .L_fixed_done

    mov $1, %rdi
    lea .L_dot(%rip), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    mov -16(%rbp), %r10

    mov %r13, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    mov %rax, %r11


.L_fixed_frac:
    test %r11, %r11
    jz .L_fixed_done

    mov %r10, %rax
    xor %rdx, %rdx
    div %r11
    mov %rdx, %r10
    add $'0', %al

    mov %al, -32(%rbp)

    # 保存 r11 到栈（syscall 会破坏 r11）
    mov %r11, -40(%rbp)

    mov $1, %rdi
    lea -32(%rbp), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    # 恢复 r11
    mov -40(%rbp), %r11

    mov %r11, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    mov %rax, %r11

    jmp .L_fixed_frac


.L_fixed_done:
    add $64, %rsp
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

# ------------------------------------------------------------
# _ls_print_float(x)
#   rdi = x（double 的 64 位位模式）
# ------------------------------------------------------------
    .globl _ls_print_float
_ls_print_float:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $32, %rsp

    mov %rdi, %rbx           # rbx = x 位模式

    /* 转 double 到 xmm0 */
    movq %rbx, %xmm0

    /* 检查符号 */
    xor %r8, %r8
    /* 符号位：最高位 */
    test %rbx, %rbx
    jns .L_float_pos
    mov $1, %r8
    /* 取绝对值 */
    btc $63, %rbx
    movq %rbx, %xmm0
.L_float_pos:

    /* 整数部分：cvttsd2si */
    mov %r8, -8(%rbp)        # 符号
    cvttsd2si %xmm0, %r12    # r12 = 整数部分

    /* 如果符号，输出 "-" 后再取绝对值 */
    mov %r12, %rax
    test %r8, %r8
    jz .L_float_int_pos
    neg %rax
.L_float_int_pos:
    /* 输出整数部分 */
    mov %rax, %rdi
    call _ls_print_int

    /* 小数部分：(x - int(x)) * 1000 */
    cvtsi2sd %r12, %xmm1
    subsd %xmm1, %xmm0       # xmm0 = x - int(x)
    mov $1000, %rax
    cvtsi2sd %rax, %xmm1
    mulsd %xmm1, %xmm0       # xmm0 = 小数 * 1000

    /* 取整数：frac_int */
    cvttsd2si %xmm0, %r12    # r12 = frac_int（0-999）

    /* 输出 "." */
    mov $1, %rdi
    lea .L_dot(%rip), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    /* 输出 3 位小数（补零） */
    mov $100, %r13
    mov %r12, %rax

.L_float_digit:
    xor %rdx, %rdx
    div %r13
    add $'0', %al
    mov %al, -32(%rbp)
    mov %rdx, %r12

    mov $1, %rdi
    lea -32(%rbp), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    mov %r13, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    mov %rax, %r13
    test %r13, %r13
    jnz .L_float_digit

    add $32, %rsp
    pop %r12
    pop %rbx
    leave
    ret



# ============================================================
# 只读数据段
# ============================================================
    .section __TEXT,__cstring,cstring_literals
.L_newline:
    .asciz "\n"
.L_hex_digits:
    .asciz "0123456789abcdef"
.L_minus:
    .asciz "-"
.L_dot:
    .asciz "."
