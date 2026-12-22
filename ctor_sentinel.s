# ctor_sentinel.s —— 构造器段哨兵（2026-12-16）
#
# 为什么需要：
#   平台库 libls_platform.lslib 的 _start 会遍历 __ls_ctor 段（__ls_ctor_begin..
#   __ls_ctor_end），并在 main 之前调用其中的每一项。这两个边界符号是**链接期**
#   由主可执行文件提供的（dylib 只引用，不定义 —— 因为 exe 与 dylib 各有一套
#   __ls_ctor 段，dylib 的边界管不到 exe 的条目）。
#   自举版 codegen 现在总是发射这两个标签 + 条目；
#   但「根编译器 GCC_ls_bin」还不认识这个约定，它编出来的 .s 里没有这两个标签。
#   所以用 GCC_ls_bin 编中间代编译器时，得在链接行里补这个哨兵文件兜底。
#   等 5 级自举走完，codegen 自己就会发射，这份只用于前两级。
    .section __DATA,__ls_ctor
    .p2align 3
    .globl __ls_ctor_begin
__ls_ctor_begin:
    .quad 0
    .globl __ls_ctor_end
__ls_ctor_end:
    .quad 0
    .subsections_via_symbols
