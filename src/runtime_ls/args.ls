// src/runtime_ls/args.ls
// 无名语言版 runtime：命令行参数访问（S8.4）
//
// 对应 C 版 runtime/args.s：
//   argv_at(argv, i) → argv[i]（char*），即 *(argv + i*8)
//
// 零 syscall。符号：模块内叫 rt_argv_at，由 make 重命名 _rt_argv_at → _ls_argv_at。
//
// 限制：不判 i 越界（与 .s 版一致）。

module args_ls;

import ls_platform;

// 坑：不能写 `ls_bit64 *pp[] = addr; return pp[0];`
//     编译器会生成 `movq $符号` 且不发重定位 → 运行时读到 0 / 跳错地址
//     （曾在 ld_main/mo_reader/mo_symtab/ld_layout 共 6 处踩过，此处补修）
ls_bit64 rt_a_load1(ls_bit64 addr){
    return ls_plat_loadu64(addr);
}

// ------------------------------------------------------------
// rt_argv_at(argv, i) → argv[i]
//   argv 是 char**，每个元素 8 字节
// ------------------------------------------------------------
ls_bit64 rt_argv_at(ls_bit64 argv, ls_bit64 i){
    return rt_a_load1(argv + i * 8);
}
