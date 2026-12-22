# runtime/print.s
#
# 连山目标程序输出封装（macOS x86_64）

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
    /* ★ 2026-11-28：长度基准 %rcx 必须在这里就给好。
     *   ① 必须早于所有分支（旧代码放在 .L_intfd_pos 里，负数分支
     *      `jns` 不跳 → 直接跳过那条 lea → %rcx 是垃圾值）。
     *   ② 必须早于任何 dec %rsi（否则长度 = end - (end-k) 少算 k 位）。
     *   症状：`--protocol-print` 打出 "[proto] funA#0 = \005"（丢了 '5'）。 */
    lea -2(%rbp), %rcx       # rcx = 数字缓冲区终点
    mov %rcx, %rsi

    /* ★ 修复 2026-12-13：负数一律用简单 `neg`（普通负数正确、不溢出）。
     *   INT64_MIN 是唯一特例（neg 回绕仍是它自己）→ 直接输出其字面量。
     *   旧代码用 `-(x+1)` + 前导位进位 scheme，对所有负数都多算了
     *   10^(位数-1)（-3144→-4143、-100→-109），导致 codegen 用它
     *   输出栈槽偏移时 emit 出 +999 的越界槽 —— 自举栈溢出根因。 */
    xor %r8, %r8             # r8 = 是否负数
    test %rax, %rax
    jns .L_intfd_pos
    mov $1, %r8
    movabs $0x8000000000000000, %r11
    cmp %r11, %rax
    je .L_intfd_intmin
    neg %rax                 # rax = |x|（普通负数）

.L_intfd_pos:
    test %rax, %rax
    jnz .L_intfd_loop
    dec %rsi
    movb $48, (%rsi)
    jmp .L_intfd_sign

.L_intfd_loop:
    mov $10, %rbx
.L_intfd_digit:
    xor %rdx, %rdx
    div %rbx
    add $48, %dl             # ★ 必须先转字符：旧代码在 movb 之后才 add，
    dec %rsi                 #   存进缓冲区的是原始数字 0..9（\004\002 就是这么来的）
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_intfd_digit
    jmp .L_intfd_sign

    /* INT64_MIN：|x| = 9223372036854775808，直接写死数字串 */
.L_intfd_intmin:
    lea .L_intmin_digits(%rip), %r10
    mov $19, %rax
.L_intfd_intmin_copy:
    dec %rax
    movzbl (%r10,%rax,1), %edx
    dec %rsi
    movb %dl, (%rsi)
    test %rax, %rax
    jnz .L_intfd_intmin_copy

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
#   返回写入字节数（与连山版 ls_nprint_uint_to 语义一致）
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

    lea -2(%rbp), %rcx          # rcx = 数字缓冲终点（长度基准，必须最早取）
    mov %rcx, %rsi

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

    /* ★ 2026-11-28：长度基准 %rcx 必须早于负数分支（否则 jns 跳过 lea）。 */
    lea -2(%rbp), %rcx
    mov %rcx, %rsi

    xor %r8, %r8
    test %rax, %rax
    jns .L_int_pos
    mov $1, %r8
    neg %rax

.L_int_pos:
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

    lea -1(%rbp), %rcx          # rcx = 数字缓冲终点（长度基准，必须最早取）
    mov %rcx, %rsi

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

    lea -1(%rbp), %rcx          # rcx = 数字缓冲终点（长度基准，必须最早取）
    mov %rcx, %rsi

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
#   xmm0 = x（double）
#   ★ 2026-11-25（§9.8 / §11.3）修：原来这里假设参数在 %rdi，
#     但 codegen 对浮点形参一律走 SysV 的 xmm 寄存器（见
#     emit_prologue 里 `movq %%xmm%d` 的取值），实参根本没进 rdi。
#     于是 rbx 拿到的是残留的整数指针，位模式恒定 → 恒打印 0.011。
#     改为从 xmm0 取位模式。
# ------------------------------------------------------------
    .globl _ls_print_float
_ls_print_float:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $32, %rsp

    movq %xmm0, %rbx         # rbx = x 位模式（来自 xmm0）

    /* 符号 */
    xor %r8, %r8
    test %rbx, %rbx
    jns .L_pf_abs
    mov $1, %r8
    btc $63, %rbx            # 取绝对值
.L_pf_abs:
    movq %rbx, %xmm0         # xmm0 = |x|
    mov %r8, -40(%rbp)        # 保存符号

    /* 整数部分 */
    cvttsd2si %xmm0, %r12    # r12 = int(|x|)

    /* 小数部分四舍五入到千分位（先算，为了处理进位） */
    cvtsi2sd %r12, %xmm1
    subsd %xmm1, %xmm0       # xmm0 = frac
    mov $1000, %rax
    cvtsi2sd %rax, %xmm1
    mulsd %xmm1, %xmm0       # frac * 1000
    mov $0x3fe0000000000000, %rax   /* 0.5 */
    movq %rax, %xmm1
    addsd %xmm1, %xmm0
    cvttsd2si %xmm0, %r13    # r13 = frac_int（0-1000）

    /* 进位：满 1000 → 整数 +1、小数归零 */
    cmp $1000, %r13
    jne .L_frac_no_roundup
    xor %r13, %r13
    inc %r12
.L_frac_no_roundup:

    /* 输出符号 */
    cmpq $0, -40(%rbp)
    je .L_no_minus
    mov $1, %rdi
    lea .L_minus(%rip), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall
.L_no_minus:

    /* 输出整数部分 */
    mov %r12, %rdi
    call _ls_print_int

    /* 输出 "." + 3 位小数（补零） */
    mov $1, %rdi
    lea .L_dot(%rip), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    mov $100, %r12
    mov %r13, %r14
.L_float_digit:
    mov %r14, %rax
    xor %rdx, %rdx
    div %r12
    add $'0', %al
    mov %al, -48(%rbp)
    mov %rdx, %r14           # ★ 余数必须先存进 r14：
                             #   syscall 会把 %rdx 当返回值/errno 覆盖掉

    mov $1, %rdi
    lea -48(%rbp), %rsi
    mov $1, %rdx
    mov $0x2000004, %rax
    syscall

    mov %r12, %rax
    xor %rdx, %rdx
    mov $10, %rcx
    div %rcx
    mov %rax, %r12
    test %r12, %r12
    jnz .L_float_digit

    add $32, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret



# ============================================================
# 只读数据段
# ============================================================
    .section __TEXT,__cstring,cstring_literals
.L_intmin_digits:
    .asciz "9223372036854775808"
.L_newline:
    .asciz "\n"
.L_hex_digits:
    .asciz "0123456789abcdef"
.L_minus:
    .asciz "-"
.L_dot:
    .asciz "."
