# runtime/args.s
#
# 无名语言目标程序命令行参数访问（macOS x86_64）

    .text

# ------------------------------------------------------------
# _ls_argv_at(argv, i)
#   rdi = argv (char**)
#   rsi = i
#   返回 rax = argv[i]（char*）
# ------------------------------------------------------------
    .globl _ls_argv_at
_ls_argv_at:
    mov (%rdi, %rsi, 8), %rax
    ret