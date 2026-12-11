// src/runtime_ls/file.ls
// 无名语言版 runtime：文件 IO 薄封装（S8.7）
//
// 对应 C 版 runtime/file.s 的 ls_open / ls_read / ls_close。
//
// ⚠️ 重要：**本文件把 syscall 号「提」到了无名语言代码里**
//   无名语言语言没有内联汇编 / syscall 语法，所以这里改成：
//     - syscall 号仍然是**常量参数**，由 syscall.s 里的通用入口执行
//     - 新增通用入口 ls_syscall3(nr, a1, a2, a3)（见 runtime/syscall.s）
//   这样 file 的「语义」（用哪个号码、参数怎么排）完全由无名语言版决定，
//   剩下 .s 里只有一句 `syscall` —— 比原来更接近自举。
//
// 替换关系（run_diff.sh / run_e2e.sh 会重命名）：
//   rt_open  → 不改名（rt_ 原名进链接空间）；
//              C 版 file.o 仍保留（提供 ls_open/ls_read/ls_close 给主程序用）
//              diff 测试里 C 侧用 sed 把 rt_open 换回 ls_open 做对照。
//
// 返回：fd / 读取字节数 / 0；失败为负 errno（与 BSD 一致）。

module file_ls;

// ------------------------------------------------------------
// 通用 syscall 入口（.s 提供，纯 `syscall` 一句）
// ------------------------------------------------------------
extern ls_bit64 ls_syscall3(ls_bit64 nr, ls_bit64 a1, ls_bit64 a2, ls_bit64 a3);

// ------------------------------------------------------------
// rt_open(path, flags, mode) → fd
//   nr = 0x2000005
// ------------------------------------------------------------
ls_bit64 rt_open(ls_bit64 path, ls_bit64 flags, ls_bit64 mode){
    return ls_syscall3(0x2000005, path, flags, mode);
}

// ------------------------------------------------------------
// rt_read(fd, buf, len) → 实际读取字节数
//   nr = 0x2000003
// ------------------------------------------------------------
ls_bit64 rt_read(ls_bit64 fd, ls_bit64 buf, ls_bit64 len){
    return ls_syscall3(0x2000003, fd, buf, len);
}

// ------------------------------------------------------------
// rt_close(fd) → 0
//   nr = 0x2000006
// ------------------------------------------------------------
ls_bit64 rt_close(ls_bit64 fd){
    return ls_syscall3(0x2000006, fd, 0, 0);
}
