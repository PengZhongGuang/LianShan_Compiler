// ============================================================
// main.ls —— 自举编译器主程序（驱动入口）
//   import 各层库（lexer/parser/sema/ir/codegen/ast_def 及工具库），
//   解析命令行、按阶段调用各层，汇总为最终可执行编译器。
// ============================================================
module main_ls;

// 各层库
import ast_def;
import lexer;
import parser;
import sema;
import ir;
import codegen;
import as_lower;

// 工具库（纯函数 / TRANSIENT 分配 / PERSISTENT 分配）
import util_pure;
import util_alloc_t;
import util_alloc_p;

// ===== 编译选项（优化 #4：原散装全局 g_ctr_* 收敛为结构体）=====
//   main_compile 已 10 参逼近 11 上限，故把契约开关聚合成单个指针参数传递。
open bitGroup CompileOptions {
    ls_bit64 ctr_chk;
    ls_bit64 ctr_emit;
    ls_bit64 ctr_strict;
    ls_bit64 max_errors;   // ★ 2026-12-13：-error=N 报够 N 条即停（0=不限），对齐 C 版
    // ★ 2026-12-16 16:05：--module-dir 可重复（对齐 C 版 main.c:176 opts->module_dirs）
    ls_bit64 md_ptr;       // 目录 ptr 数组（ls_bit64 指针数组）
    ls_bit64 md_len;       // 长度数组（ls_bit64_size 数组）
    ls_bit64 n_md;         // 个数
}

open CompileOptions * compile_options_new:(ls_bit64)chk,emit:(ls_bit64)emit,strict:(ls_bit64)strict{
    ls_mem *om = ls_alloc:64;
    CompileOptions *o = om;
    o.ctr_chk = chk;
    o.ctr_emit = emit;
    o.ctr_strict = strict;
    o.max_errors = 0;
    o.md_ptr = 0;
    o.md_len = 0;
    o.n_md = 0;
    return o;
}

// ===== IR 构建状态位（driver 打印失败位用）=====



// ===== 运行时依赖（BaseLibrary / platform lslib 提供）=====
// [dup extern removed] extern ls_mem *ls_alloc(ls_bit64 n);
// [dup extern removed] extern ls_mem *ls_alloc_p(ls_bit64 n);   // PERSISTENT 层（AST/SymTab/IR/Loader）
extern ls_bit64  ls_arena_used:();
// [dup extern removed] extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_memset(ls_bit64 dst, ls_bit64 val, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
// [dup extern removed] arena_ar_reset —— 统一单层 arena，改用 ls_arena_reset（若需要）

// 字符串字面量直传 ls_bit8* 形参（对齐 sema.ls 的 put_str）



extern ls_bit64  ls_fork:();
extern ls_bit64  ls_execve:(ls_bit64)path,argv:(ls_bit64)argv,envp:(ls_bit64)envp;
extern ls_bit64  ls_waitpid:(ls_bit64)pid,status:(ls_bit64)status,options:(ls_bit64)options;
extern ls_bit64  ls_exit:(ls_bit64)code;

extern ls_bit64  ls_dup:(ls_bit64)fd;
extern ls_bit64  ls_dup2:(ls_bit64)oldfd,newfd:(ls_bit64)newfd;
extern ls_bit64  ls_plat_write:(ls_bit64)fd, buf:(ls_bit64)buf, n:(ls_bit64)n;
extern ls_bit64  ls_plat_pipe:(ls_bit64)fds;
extern ls_bit64  ls_plat_close:(ls_bit64)fd;
extern ls_bit64  ls_plat_loadu32:(ls_bit64)p;
extern ls_bit64  ls_plat_store64:(ls_bit64)p,(ls_bit64)v;


// ===== 字面量/字节辅助 =====
// 字符串字面量直传 ls_bit8* 形参

// 把字符串字面量转成 ls_bit64 指针值（解绑「字面量不能直传 ls_bit64 形参」限制）
ls_bit64  lit_ptr:(ls_bit8 *)s{
    ls_bit64 sv = s;
    return sv;
}

// ★ 2026-12-13：解析十进制正整数串（用于 -error=N），非数字停止。返回解析值。
ls_bit64 parse_dec:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 v = 0;
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;){
        ls_bit64 ch = ls_char_at:ptr,i:i;
        or (ch < 48 || ch > 57){ loopStop; };
        v = v * 10 + (ch - 48);
    };
    return v;
}

// 往 dst 写一个字节（对齐 C 版逐字节写，避免 8 字节 store 越界覆盖）
ls_bit64  emit_byte:(ls_bit64)dst,v:(ls_bit64)v{
    ls_bit64 tmp = ls_alloc:8;
    ls_bit64 *tp[] = tmp;
    tp[0] = v;
    ls_memcpy:dst,src:tmp,n:1;
    return 0;
}
extern ls_bit64  ls_nprint_uint_to:(ls_bit64)fd,x:(ls_bit64)x;

// ===== --dump-tokens 辅助 =====
ls_bit64  tok_kind_str:(ls_bit64)k{
    or (k == TOK_EOF)           { return "EOF"; }
    or (k == TOK_ERROR)         { return "ERROR"; }
    or (k == TOK_IDENT)         { return "IDENT"; }
    or (k == TOK_INT_LIT)       { return "INT_LIT"; }
    or (k == TOK_STRING_LIT)    { return "STRING_LIT"; }
    or (k == TOK_FLOAT_LIT)     { return "FLOAT_LIT"; }
    or (k == TOK_KW_VOID)       { return "ls_void"; }
    or (k == TOK_KW_LS_MEM)     { return "ls_mem"; }
    or (k == TOK_KW_STRUCT)     { return "bitGroup"; }
    or (k == TOK_KW_ENUM)       { return "bitSort"; }
    or (k == TOK_KW_RESERVED)   { return "reserved"; }
    or (k == TOK_KW_TYPEDEF)    { return "bitNickName"; }
    or (k == TOK_KW_CONST)      { return "const"; }
    or (k == TOK_KW_BREAK)      { return "loopStop"; }
    or (k == TOK_KW_RETURN)     { return "return"; }
    or (k == TOK_KW_SIZEOF)     { return "sizeof"; }
    or (k == TOK_KW_EXTERN)     { return "extern"; }
    or (k == TOK_KW_INLINE)     { return "inline"; }
    or (k == TOK_KW_IF)         { return "if"; }
    or (k == TOK_KW_ELSE)       { return "else"; }
    or (k == TOK_KW_FOR)        { return "loop"; }
    or (k == TOK_KW_OR)         { return "or"; }
    or (k == TOK_KW_OR_NEXT)    { return "orNext"; }
    or (k == TOK_KW_MODULE)     { return "module"; }
    or (k == TOK_KW_IMPORT)     { return "import"; }
    or (k == TOK_KW_OPEN)       { return "open"; }
    or (k == TOK_LPAREN)        { return "("; }
    or (k == TOK_RPAREN)        { return ")"; }
    or (k == TOK_LBRACE)        { return "{"; }
    or (k == TOK_RBRACE)        { return "}"; }
    or (k == TOK_LBRACKET)      { return "["; }
    or (k == TOK_RBRACKET)      { return "]"; }
    or (k == TOK_SEMI)          { return ";"; }
    or (k == TOK_COMMA)         { return ","; }
    or (k == TOK_DOT)           { return "."; }
    or (k == TOK_ARROW)         { return "->"; }
    or (k == TOK_COLON)         { return ":"; }
    or (k == TOK_AT)            { return "@"; }
    or (k == TOK_PLUS)          { return "+"; }
    or (k == TOK_MINUS)         { return "-"; }
    or (k == TOK_STAR)          { return "*"; }
    or (k == TOK_SLASH)         { return "/"; }
    or (k == TOK_PERCENT)       { return "%"; }
    or (k == TOK_ASSIGN)        { return "="; }
    or (k == TOK_EQ)            { return "=="; }
    or (k == TOK_NE)            { return "!="; }
    or (k == TOK_LT)            { return "<"; }
    or (k == TOK_GT)            { return ">"; }
    or (k == TOK_LE)            { return "<="; }
    or (k == TOK_GE)            { return ">="; }
    or (k == TOK_AMP)           { return "&"; }
    or (k == TOK_PIPE)          { return "|"; }
    or (k == TOK_CARET)         { return "^"; }
    or (k == TOK_TILDE)         { return "~"; }
    or (k == TOK_SHL)           { return "<<"; }
    or (k == TOK_SHR)           { return ">>"; }
    or (k == TOK_AND)           { return "&&"; }
    or (k == TOK_OR)            { return "||"; }
    or (k == TOK_NOT)           { return "!"; }
    or (k == TOK_QUESTION)      { return "?"; }
    or (k == TOK_PLUS_ASSIGN)   { return "+="; }
    or (k == TOK_MINUS_ASSIGN)  { return "-="; }
    or (k == TOK_STAR_ASSIGN)   { return "*="; }
    or (k == TOK_SLASH_ASSIGN)  { return "/="; }
    or (k == TOK_PERCENT_ASSIGN){ return "%="; }
    or (k == TOK_AMP_ASSIGN)    { return "&="; }
    or (k == TOK_PIPE_ASSIGN)   { return "|="; }
    or (k == TOK_CARET_ASSIGN)  { return "^="; }
    or (k == TOK_SHL_ASSIGN)    { return "<<="; }
    or (k == TOK_SHR_ASSIGN)    { return ">>="; }
    or (1){return "UNKNOWN";};
}

ls_bit64  dump_tokens_all:(Parser *)p{
    ls_bit64 j = 0;
    loop (; j < p.tok_count ; j = j + 1 ;0;) {
        ls_bit64 k = get_tok_kind:p,i:j;
        or (k == TOK_EOF) { loopStop; };
        ls_bit64 _xq637 = get_tok_line:p,i:j;
        ls_print_int:_xq637;
        ls_emit_print_str:":";
        ls_bit64 _xq639 = get_tok_col:p,i:j;
        ls_print_int:_xq639;
        ls_emit_print_str:": ";
        ls_bit64 _xq641 = tok_kind_str:k;
        ls_mem *ks = _xq641;
        ls_emit_print_str:ks;
        or (k == TOK_IDENT) {
            ls_bit64 sp = get_tok_str_ptr:p,i:j;
            ls_bit64 sl = get_tok_str_len:p,i:j;
            or (sp != 0 && sl > 0) {
                ls_emit_print_str:" '";
                ls_print_str_fd:1,buf:sp,len:sl;
                ls_emit_print_str:"'";
            };
        };
        or (k == TOK_INT_LIT) {
            ls_emit_print_str:" ";
            ls_bit64 _tk_int = get_tok_int:p,i:j;
            ls_print_int:_tk_int;
        };
        ls_print_ln:;
    };
    return 0;
}

// ===== 驱动入口 =====
ls_bit64  main_emit_asm:(ls_bit64)fpath,fpath_len:(ls_bit64)fpath_len{
    Loader *l = loader_new:;
    collect_modules:l,path:fpath,path_len:fpath_len;
    // ★ 2026-12-18（对齐 C 版 main.c:741）：模块加载失败 → 编译失败，别继续生成
    or (l.load_failed != 0) { return 1; };

    IrBuilder *big_ib = ir_builder_new:256;

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; li = li + 1 ;0;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open:mpath,flags:0,mode:0;
        or (fd < 0) {
            ls_emit_print_str:"错误：无法打开文件\n";
            return 1;
        };
        ls_mem *bm = ls_alloc:1048576;
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
        ls_close:fd;

        Parser *p = parser_new:buf,src_len:n,init_cap:256;
        parser_tokenize:p;
        ls_bit64 ast_id = parse_module:p;
        or (p.status != 0) { return 1; };

        SymTab *st = symtab_new:;
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module:big_ib,ast_id:ast_id;
        or (big_ib.status != 0) {
            ls_emit_print_str:"错误：构建 IR 失败\n";
            return 1;
        };

    };

    Codegen *cg = ls_codegen_create:0,emit_comments:1;
    ls_codegen_all:cg,ib:big_ib;
    return 0;
}

// --dump-ir 分支（从原 main 里提取）
ls_bit64  main_dump_ir:(ls_bit64)fpath,fpath_len:(ls_bit64)fpath_len{
    Loader *l = loader_new:;
    collect_modules:l,path:fpath,path_len:fpath_len;
    or (l.load_failed != 0) { return 1; };

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; li = li + 1 ;0;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open:mpath,flags:0,mode:0;
        or (fd < 0) {
            ls_emit_print_str:"错误：无法打开文件\n";
            return 1;
        };
        ls_mem *bm = ls_alloc:1048576;
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
        ls_close:fd;

        Parser *p = parser_new:buf,src_len:n,init_cap:256;
        parser_tokenize:p;
        ls_bit64 ast_id = parse_module:p;
        or (p.status != 0) { return 1; };

        IrBuilder *ib = ir_builder_new:256;
        ib.p = p;
        SymTab *st = symtab_new:;
        ib.st = st;
        ls_bit64 mid = build_module:ib,ast_id:ast_id;

        or (ib.status != 0) {
            ls_emit_print_str:"错误：构建 IR 失败\n";
            return 1;
        };

        ls_ir_module_dump:ib,mid:mid;
    };
    return 0;
}

// 通用编译（-S / -c / -o）
//
// ⚠️ 连山函数参数上限 11 个，超了静默丢参（envp 被吃掉 → 第二层自举 rc=1）。
// 所以 -S 的输出目标直接复用 output 参数，不额外加参数、也不用全局变量。
// 与 C 版 src/main.c:164 一致：opts->asm_path = emit_asm_only ? output : "a.s"
// v2.0：打印 hint（字面量里已含真换行，直接写 stderr）
ls_bit64  print_err_hint:(ls_bit64)p,n:(ls_bit64)n{
    ls_print_str_fd:2,buf:p,len:n;
    return 0;
}

// ★ 2026-12-20（对齐 C 版 main.c:931-953）：有汇编伪函数时，把 asm_prog 序列化到
//   libls_platform.json（工程根目录 = cwd），交给 LAS 编码。无汇编函数则不产文件。
ls_bit64  emit_asm_lsa_file:(IrBuilder *)ib,mod_ptr:(ls_bit64)mod_ptr,mod_len:(ls_bit64)mod_len,out_path:(ls_bit64)out_path{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 n_total = fs.n_funcs;
    ls_bit64 *app[] = fs.asm_prog_ptr;
    ls_bit64 *apn[] = fs.asm_prog_n;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *bhp[] = fs.body_hash;
    ls_bit64 ms = as_lit:"";
    ls_bit64 mptr = ms;
    ls_bit64 mlen = 0;
    or (mod_len > 0) { mptr = mod_ptr; mlen = mod_len; };
    ls_bit64 mbuf = ls_alloc:256;
    ls_bit64 i = 0;
    loop (; i < mlen && i < 250 ; i = i + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(mptr + i);
        ls_plat_store1:(mbuf + i),v:(ch & 255);
    };
    ls_plat_store1:(mbuf + i),v:0;
    return as_emit_lsa:app,apn:apn,fnp:fnp,fnl:fnl,n_total:n_total,module_name:mbuf,out_path:out_path,bhp:bhp,out_fd:0;
}

ls_bit64  main_compile:(ls_bit64)input,input_len:(ls_bit64)input_len,output:(ls_bit64)output,emit_asm_only:(ls_bit64)emit_asm_only,emit_obj_only:(ls_bit64)emit_obj_only,dump_ast:(ls_bit64)dump_ast,dump_tokens:(ls_bit64)dump_tokens,dump_sema_flag:(ls_bit64)dump_sema_flag,envp:(ls_bit64)envp,opts:(CompileOptions *)opts{
    // 优化 #4：契约开关经 CompileOptions 结构体传入（原散装全局 g_ctr_* 已删）
    // 优化 #4：契约开关经 CompileOptions 结构体传入（原散装全局 g_ctr_* 已删）
    ls_bit64_symbol fd = ls_open:input,flags:0,mode:0;
    or (fd < 0) {
        ls_emit_print_str:"错误：无法打开文件： ";
        ls_mem *inp_p = input;
        ls_emit_print_str:inp_p;
        ls_emit_print_str:"\n";
        return 1;
    };
    ls_mem *bm = ls_alloc:1048576;
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
    ls_close:fd;

    Parser *p = parser_new:buf,src_len:n,init_cap:256;
    /* ★ 2026-12-13：-error=N 传入 parser，语法错误累计到此数即停 */
    ls_parser_set_max_errors:p,max_err:opts.max_errors;
    parser_tokenize:p;
    or (p.status != 0) {
        ls_emit_print_str:"错误：";
        ls_mem *em_p = p.err_msg_ptr;
        ls_emit_print_str:em_p;
        ls_emit_print_str:"，位置 ";
        ls_print_int:p.err_line;
        ls_emit_print_str:":";
        ls_print_int:p.err_col;
        ls_emit_print_str:"\n";
        return 1;
    };
    // S9.2 阶段计时探针（测完保留注释，下次可直接复用）
    ls_bit64 ast_id = parse_module:p;
    or (p.status != 0) {
        ls_bit64 _nparse_err = ls_parser_error_count:p;
        ls_emit_print_str:"错误：";
        ls_mem *em_p2 = p.err_msg_ptr;
        ls_emit_print_str:em_p2;
        ls_emit_print_str:"，行 ";
        ls_print_int:p.err_line;
        ls_emit_print_str:":";
        ls_print_int:p.err_col;
        ls_emit_print_str:"\n";
        or (p.err_hint_ptr != 0) {
            print_err_hint:p.err_hint_ptr,n:p.err_hint_len;
            ls_emit_print_str:"\n";
        };
        /* ★ 2026-12-13：如实告知累计错误数（对齐 C 版「共 N 个语法错误」/ -error 上限提示） */
        or (_nparse_err > 1) {
            or (opts.max_errors > 0 && _nparse_err >= opts.max_errors) {
                ls_emit_print_str:"  ...(已报 ";
                ls_print_int:opts.max_errors;
                ls_emit_print_str:" 个语法错误，达到 -error ";
                ls_print_int:opts.max_errors;
                ls_emit_print_str:" 上限，停止编译)\n";
            };
            or (!(opts.max_errors > 0 && _nparse_err >= opts.max_errors)) {
                ls_emit_print_str:"  (共 ";
                ls_print_int:_nparse_err;
                ls_emit_print_str:" 个语法错误，仅显示第一个)\n";
            };
        };
        return 1;
    };

    // ===== v2.0 方案 A：语义检查（从 sema.ls 移植）=====
    //   走独立 SymTab（sema 侧不共享 IR 的符号表，避免互相污染）
    // ★ 2026-12-11 BUG2：折叠主模块模块级 const 常量表达式（open const A=1+2 等
    //   非字面量初值 → INT_LIT），对齐 ir_run 路径。必须在 sema/build 之前。
    fold_module_consts:p,ast_id:ast_id;
    or (dump_tokens == 1) { dump_tokens_all:p; };
    or (dump_ast == 1) {
        ls_emit_print_str:"=== AST ===\n";
        dump_ast:p,id:ast_id,indent:0;
    };

    IrBuilder *ib = ir_builder_new:256;
    SymTab *st = symtab_new:;
    ib.st = st;

    // 先构建依赖模块（import 的库），让它们的符号进入 SymTab，
    // 再构建主模块——否则主模块引用跨模块类型/函数时查不到符号。
    Loader *ld = loader_new:;
    // ★ 2026-12-16 16:05：把 --module-dir 传进 Loader（对齐 C 版 §1.2.6）
    or (opts.n_md > 0) {
        ls_bit64 *mdv2[] = opts.md_ptr;
        ls_bit64 *mdl2[] = opts.md_len;
        ls_bit64 mdi0 = 0;
        loop (; mdi0 < opts.n_md ; mdi0 = mdi0 + 1 ;0;) {
            loader_add_module_dir:ld,dir:mdv2[mdi0],dir_len:mdl2[mdi0];
        };
    };
    collect_modules:ld,path:input,path_len:input_len;
    or (ld.load_failed != 0) { return 1; };
    ls_bit64 dm = 0;
    loop (; dm < ld.n_mods ; dm = dm + 1 ;0;) {
        ls_bit64 *dp[] = ld.mod_paths;
        ls_bit64 *dl[] = ld.mod_path_lens;
        ls_bit64 dpath = dp[dm];
        ls_bit64_size dpath_len = dl[dm];
        or (dpath_len != input_len || (str_eq:dpath,len:dpath_len,lit:input,lit_len:input_len) == 0) {
            ls_bit64_symbol dfd = ls_open:dpath,flags:0,mode:0;
            or (dfd >= 0) {
                ls_mem *dbm = ls_alloc:1048576;
                ls_bit64 dbuf = dbm;
                ls_bit64 dn = ls_read:dfd,buf:dbuf,len:1048576;
                ls_close:dfd;
                Parser *dp2 = parser_new:dbuf,src_len:dn,init_cap:256;
                parser_tokenize:dp2;
                or (dp2.status == 0) {
                    /* ★ 2026-12-14：这一遍只为建依赖模块 IR（符号进入 SymTab），
                     *   伪函数识别信息在该模块真正 check_module_decls 遍才打印（此处抑制），
                     *   避免同一伪函数打印两遍（对齐 C 版 scan_imports 抑制）。 */
                    ls_bit64 dast = parse_module:dp2;
                    or (dp2.status == 0) {
                        ib.p = dp2;
                        fold_module_consts:dp2,ast_id:dast;
                        build_module:ib,ast_id:dast;
                    };
                };
            };
        };
    };

    // ★ 2026-11-10 修（关键）：上面循环里每个依赖模块都改过 ib.p = dp2，
    //   循环结束后 **必须恢复成主模块的 p**。
    //   否则下面 build_module(ib, ast_id) 会拿「最后一个依赖模块的 Parser」
    //   去解释主模块的 ast_id → AST id 空间错位 →
    //   主模块自己的 open const / 变量全部查不到（LS_MEM_PAGE_SIZE 就是这个）。
    ib.p = p;

    // ===== v2.0 方案 A：语义检查 =====
    //   两遍走：① 所有模块（依赖在前）只收顶层声明 → 同一张 scope 0
    //           ② 只查函数体（此时跨模块符号都可见）
    //   独立 SymTab，不与 IR 的 st 共享，避免互相污染。
    SymTab *sst = symtab_new:;
    Sema *sema = sema_new:sst;
    // v2.0：应用命令行契约开关（全局变量，见 main_compile 头部说明）
    sema_set_contract_flags:sema,check:opts.ctr_chk,emit:opts.ctr_emit;
    sema_set_contract_strict:sema,strict:opts.ctr_strict;
    symtab_push_scope:sst;                    // scope 0 = 全局，跨模块共用

    ls_bit64 smi = 0;
    loop (; smi < ld.n_mods ; smi = smi + 1 ;0;) {
        ls_bit64 *sdp[] = ld.mod_paths;
        ls_bit64 *sdl[] = ld.mod_path_lens;
        ls_bit64 spath = sdp[smi];
        ls_bit64 slen = sdl[smi];
        or (slen != input_len || (str_eq:spath,len:slen,lit:input,lit_len:input_len) == 0) {
            ls_bit64_symbol sfd = ls_open:spath,flags:0,mode:0;
            or (sfd >= 0) {
                ls_mem *sbm = ls_alloc:1048576;
                ls_bit64 sbuf = sbm;
                ls_bit64 sn2 = ls_read:sfd,buf:sbuf,len:1048576;
                ls_close:sfd;
                Parser *sp = parser_new:sbuf,src_len:sn2,init_cap:256;
                parser_tokenize:sp;
                or (sp.status == 0) {
                    /* ★ 2026-12-14：检查遍是真正的编译遍 → 打印伪函数识别信息（不抑制） */
                    ls_bit64 sast = parse_module:sp;
                    or (sp.status == 0) { sema.cur_is_main = 0; ls_bit64 _mud1 = sema_mod_uid:ld,idx:smi; sema_set_cur_module:sema,m:_mud1; check_module_decls:sema,p:sp,ast_id:sast; };
                };
            };
        };
    };
    sema.cur_is_main = 1;
    sema_set_cur_module:sema,m:1000000;
    check_module_decls:sema,p:p,ast_id:ast_id;

    // 第二遍：所有函数体
    smi = 0;
    loop (; smi < ld.n_mods ; smi = smi + 1 ;0;) {
        ls_bit64 *sdp2[] = ld.mod_paths;
        ls_bit64 *sdl2[] = ld.mod_path_lens;
        ls_bit64 spath2 = sdp2[smi];
        ls_bit64 slen2 = sdl2[smi];
        or (slen2 != input_len || (str_eq:spath2,len:slen2,lit:input,lit_len:input_len) == 0) {
            ls_bit64_symbol sfd2 = ls_open:spath2,flags:0,mode:0;
            or (sfd2 >= 0) {
                ls_mem *sbm2 = ls_alloc:1048576;
                ls_bit64 sbuf2 = sbm2;
                ls_bit64 sn3 = ls_read:sfd2,buf:sbuf2,len:1048576;
                ls_close:sfd2;
                Parser *sp2 = parser_new:sbuf2,src_len:sn3,init_cap:256;
                parser_tokenize:sp2;
                or (sp2.status == 0) {
                    ls_bit64 sast2 = parse_module:sp2;
                    or (sp2.status == 0) { ls_bit64 _mud2 = sema_mod_uid:ld,idx:smi; sema_set_cur_module:sema,m:_mud2; check_module_bodies:sema,p:sp2,ast_id:sast2; };
                };
            };
        };
    };
    sema_set_cur_module:sema,m:1000000;
    check_module_bodies:sema,p:p,ast_id:ast_id;

    // --dump-sema：语义检查通过后打印符号表（对齐 C 版 main.c: opts->dump_sema 在无错分支内）
    or (dump_sema_flag == 1 && sema.n_errors == 0) {
        ls_emit_print_str:"=== SEMA: ";
        ls_bit64 _dsp = 0;
        loop (; _dsp < input_len ; _dsp = _dsp + 1 ;0;) {
            ls_print_str:(input + _dsp),len:1;
        };
        ls_emit_print_str:" ===\n";
        dump_sema:p,st:sst;
    };

    or (sema.n_errors > 0) {
        ls_bit64 ei = 0;
        ls_bit64 *el[] = sema.err_line;
        ls_bit64 *ec[] = sema.err_col;
        ls_bit64 *emp[] = sema.err_msg_ptr;
        ls_bit64 *ehp[] = sema.err_hint_ptr;
        ls_bit64 *ehl[] = sema.err_hint_len;
        /* ★ 2026-12-13：-error=N —— 语义错误打印到第 N 条即停（对齐 C 版） */
        ls_bit64 _show_max = sema.n_errors;
        or (opts.max_errors > 0 && opts.max_errors < _show_max){ _show_max = opts.max_errors; };
        loop (; ei < _show_max ; ei = ei + 1 ;0;) {
            ls_emit_print_str:"错误：";
            ls_print_int:el[ei];
            ls_emit_print_str:":";
            ls_print_int:ec[ei];
            ls_emit_print_str:": ";
            ls_bit64 _elen = ls_strlen:emp[ei];
            ls_print_str:emp[ei],len:_elen;
            ls_emit_print_str:"\n";
            or (ehp[ei] != 0) {
                ls_print_str:ehp[ei],len:ehl[ei];
                ls_emit_print_str:"\n";
            };
        };
        /* ★ 2026-12-13：达到 -error 上限且还有剩余 → 如实告知（对齐 C 版） */
        or (opts.max_errors > 0 && sema.n_errors > opts.max_errors) {
            ls_emit_print_str:"  ...(已报 ";
            ls_print_int:opts.max_errors;
            ls_emit_print_str:" 个错误，达到 -error ";
            ls_print_int:opts.max_errors;
            ls_emit_print_str:" 上限，剩余 ";
            ls_print_int:(sema.n_errors - opts.max_errors);
            ls_emit_print_str:" 个不再显示)\n";
        };
        return 1;
    };

    // 主模块
    ib.p = p;
    ls_bit64 mid = build_module:ib,ast_id:ast_id;

    or ((ib.status & 0xFFFF) != 0) {          // ← 改成位掩码检查
        ls_emit_print_str:"错误：构建 IR 失败，status=";
        ls_print_uint:ib.status;
        ls_emit_print_str:"\n";
        // 打印具体失败位
        or ((ib.status & IB_ERR_BUILD_IDENT) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_IDENT\n";
        };
        or ((ib.status & IB_ERR_BUILD_BINARY) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_BINARY\n";
        };
        or ((ib.status & IB_ERR_BUILD_CALL) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_CALL\n";
        };
        or ((ib.status & IB_ERR_BUILD_MEMBER) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_MEMBER\n";
        };
        or ((ib.status & IB_ERR_BUILD_SUBSCRIPT) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_SUBSCRIPT\n";
        };
        or ((ib.status & IB_ERR_BUILD_ASSIGN) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_ASSIGN\n";
        };
        or ((ib.status & IB_ERR_BUILD_ADDR) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_ADDR\n";
        };
        or ((ib.status & IB_ERR_BUILD_LOOKUP) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_LOOKUP\n";
        };
        or ((ib.status & IB_ERR_BUILD_UNARY) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_UNARY\n";
        };
        or ((ib.status & IB_ERR_BUILD_STMT) != 0) {
            ls_emit_print_str:"  - IB_ERR_BUILD_STMT\n";
        };
        return 1;
    };

    or (ib.status != 0) {
        ls_emit_print_str:"错误：构建 IR 失败\n";
        return 1;
    };

        // -S：只出 .s，写到 output（与 C 版 opts->asm_path = output 一致）
    or (emit_asm_only == 1) {
        ls_bit64_symbol sfd_x15727 = ls_open:output,flags:0x601,mode:420;
        or (sfd_x15727 < 0) {
            ls_emit_print_str:"错误：无法创建 .s\n";
            return 1;
        };
        Codegen *cg = ls_codegen_create:sfd_x15727,emit_comments:1;
        ls_codegen_all:cg,ib:ib;
        ls_close:sfd_x15727;
        // ★ 2026-12-23（定案 B）：有汇编伪函数 → 写 .lsa 文件（与 -o 同路径，后缀 .lsa）
        ls_bit64 _mp1 = get_ast_name_ptr:p,id:ast_id;
        ls_bit64 _ml1 = get_ast_name_len:p,id:ast_id;
        ls_bit64 _lsa1 = lsa_path_of:output;
        ls_bit64 _jrc1 = emit_asm_lsa_file:ib,mod_ptr:_mp1,mod_len:_ml1,out_path:_lsa1;
        return 0;
    };

    // -c / -o：代码生成直接写入 .s 文件（不经 stdout 重定向，避免 fd 操作时序问题）
    ls_bit64 tmp_asm = "/tmp/lsc_tmp.s";
    ls_bit64 tmp_obj = "/tmp/lsc_tmp.o";

    ls_bit64_symbol asm_fd = ls_open:tmp_asm,flags:0x601,mode:420;
    or (asm_fd < 0) {
        ls_emit_print_str:"错误：无法创建 .s\n";
        return 1;
    };

    // 不用 dup2：codegen 直接用 out_fd 写文件
    // （_start 无 crt 时 dup2 重定向在 macOS 上有未解的平台怪癖）
    // ★ 2026-12-16 16:50：-c 对象模式不发射 ctor 哨兵（C 版 runtime 的
    //   ctors_begin.o/ctors_end.o 提供；否则 duplicate symbol）
    or (emit_obj_only == 1) { codegen_set_ctor_sentinel:0; };
    Codegen *cg_x15750 = ls_codegen_create:asm_fd,emit_comments:1;
    ls_codegen_all:cg_x15750,ib:ib;
    ls_close:asm_fd;
    // ★ 2026-12-23（定案 E/F）：有汇编伪函数 → 不落 .lsa 文件，pipe 喂 LSA（LSA - -o obj）
    ls_bit64 _mp2 = get_ast_name_ptr:p,id:ast_id;
    ls_bit64 _ml2 = get_ast_name_len:p,id:ast_id;

    // 有汇编函数？→ LSA 吃（pipe，stdin）
    IrFuncSoA *fs_l = ib.funcs;
    ls_bit64 n_asm_l = 0;
    ls_bit64 fi_l = 0;
    ls_bit64 *app_l[] = fs_l.asm_prog_ptr;
    loop (; fi_l < fs_l.n_funcs ; fi_l = fi_l + 1 ;0;) {
        or (app_l[fi_l] != 0) { n_asm_l = n_asm_l + 1; };
    };

    or (emit_obj_only == 1) {
        or (n_asm_l > 0) {
            ls_bit64 lsp = ls_lsa_path:;
            ls_bit64 rc_p = run_lsa_pipe:output,envp:envp,lsa_path:lsp,ib:ib,mod_ptr:_mp2,mod_len:_ml2;
            return rc_p;
        };
        return run_clang_assemble:tmp_asm,obj_path:output,envp:envp;
    };

    or (n_asm_l > 0) {
        ls_bit64 lsp2 = ls_lsa_path:;
        ls_bit64 rc1b = run_lsa_pipe:tmp_obj,envp:envp,lsa_path:lsp2,ib:ib,mod_ptr:_mp2,mod_len:_ml2;
        or (rc1b != 0) { return 1; };
        return run_clang_link:tmp_obj,out_path:output,envp:envp;
    };

    ls_bit64 rc1 = run_clang_assemble:tmp_asm,obj_path:tmp_obj,envp:envp;
    or (rc1 != 0) { return 1; };
    return run_clang_link:tmp_obj,out_path:output,envp:envp;
}

// ============================================================
// S7.3: 编译流程（写 .s → clang -c → ld）
// ============================================================

// ============================================================
// ★ 2026-12-23（定案 B/F/J）：编译器侧 .lsa 出口 + fork/pipe 调 LSA
// ============================================================

// 找 LSA 可执行：优先 环境变量没做，用约定路径（同目录 ./LSA 或 PATH 下 /usr/local/bin/LSA）
ls_bit64  ls_lsa_path:(){
    return lit_ptr:"/Users/zihua/Desktop/LianShan_Compiler/LSA";
}

// 有汇编伪函数时：
//   - 直接 fork+pipe 喂 LSA：LSA - -o obj_path（第二种吃法：stdin）
//   - 或先落 .lsa 文件（out_lsa_path 非 0）
ls_bit64  emit_asm_lsa:(IrBuilder *)ib,mod_ptr:(ls_bit64)mod_ptr,mod_len:(ls_bit64)mod_len,out_fd:(ls_bit64)out_fd{
    IrFuncSoA *fs = ib.funcs;
    ls_bit64 n_total = fs.n_funcs;
    ls_bit64 *app[] = fs.asm_prog_ptr;
    ls_bit64 *apn[] = fs.asm_prog_n;
    ls_bit64 *fnp[] = fs.name_ptr;
    ls_bit64 *fnl[] = fs.name_len;
    ls_bit64 *bhp[] = fs.body_hash;
    ls_bit64 ms = as_lit:"";
    ls_bit64 mptr = ms;
    ls_bit64 mlen = 0;
    or (mod_len > 0) { mptr = mod_ptr; mlen = mod_len; };
    // module 名要 NUL 结尾
    ls_bit64 mbuf = ls_alloc:256;
    ls_bit64 i = 0;
    loop (; i < mlen && i < 250 ; i = i + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(mptr + i);
        ls_plat_store1:(mbuf + i),v:(ch & 255);
    };
    ls_plat_store1:(mbuf + i),v:0;
    // ★ 2026-12-23（定案 E/F）：写给定 fd（管道写端）；out_fd=0 → 写 stdout(fd 1)
    return as_emit_lsa:app,apn:apn,fnp:fnp,fnl:fnl,n_total:n_total,module_name:mbuf,out_path:0,bhp:bhp,out_fd:out_fd;
}

// ★ 2026-12-23：-S 模式下 output 的 .lsa 路径（output 去掉 .s / 换 .lsa）
ls_bit64  lsa_path_of:(ls_bit64)output{
    ls_bit64 n = ls_strlen:output;
    ls_bit64 nb = ls_alloc:(n + 16);
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 ch = ls_plat_load1:(output + i);
        ls_plat_store1:(nb + i),v:(ch & 255);
    };
    // 若末尾是 .s / .o / .out，去掉 4 字节
    or (n >= 2) {
        ls_bit64 c1 = ls_plat_load1:(output + n - 2);
        ls_bit64 c2 = ls_plat_load1:(output + n - 1);
        or (c1 == 46 && (c2 == 115 || c2 == 111)) { i = n - 2; };
    };
    ls_plat_store1:(nb + i),v:46;
    ls_plat_store1:(nb + i + 1),v:108;
    ls_plat_store1:(nb + i + 2),v:115;
    ls_plat_store1:(nb + i + 3),v:97;
    ls_plat_store1:(nb + i + 4),v:0;
    return nb;
}

// ★ 2026-12-23（定案 E/F）：真·pipe 喂 LSA（LSA - -o obj / stdin 读法）
//   ① ls_plat_pipe(fds) 建管道
//   ② fork：
//      - 子进程：close(写端)；ls_dup2(读端 → 0)；close(读端)；execve(LSA, [lsa, "-", "-o", obj])
//      - 父进程：close(读端)；把 .lsa 文本写写端（emit_asm_lsa(..., out_fd=写端)）；close(写端)；waitpid
//   ★ 2026-12-23 17:xx 平台层新增 ls_plat_pipe（.s）：Darwin 的 pipe syscall 42 是
//     「fd0 in %eax、fd1 in %edx」，libc 的 __pipe 也这么读（先前误判为「返回 3 不写数组」）。
ls_bit64  run_lsa_pipe:(ls_bit64)obj_path,envp:(ls_bit64)envp,lsa_path:(ls_bit64)lsa_path,ib:(IrBuilder *)ib,mod_ptr:(ls_bit64)mod_ptr,mod_len:(ls_bit64)mod_len{
    ls_bit64 fds = ls_alloc:16;
    ls_plat_store64:fds, v:0;
    ls_plat_store64:(fds + 8), v:0;
    ls_bit64 prc = ls_plat_pipe:fds;
    or (prc != 0) { return 1; };
    // fds[0]/fds[1] 各是 4 字节 int（ls_plat_pipe 只写 movl）
    ls_bit64 rd = ls_plat_loadu32:fds;
    ls_bit64 wr = ls_plat_loadu32:(fds + 4);

    ls_bit64 argv_buf = ls_alloc:(6 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0] = lsa_path;
    argv_arr[1] = lit_ptr:"-";
    argv_arr[2] = "-o";
    argv_arr[3] = obj_path;
    argv_arr[4] = 0;

    ls_bit64 envp_buf = ls_alloc:(3 * 8);
    ls_bit64 *ep[] = envp_buf;
    ep[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    ep[1] = "HOME=/tmp";
    ep[2] = 0;

    ls_bit64 pid = ls_fork:;
    or (pid == 0) {
        // 子进程：stdin ← 管道读端
        ls_plat_close:wr;
        ls_dup2:rd,newfd:0;
        ls_plat_close:rd;
        ls_execve:lsa_path,argv:argv_buf,envp:envp_buf;
        ls_exit:127;
    };
    or (pid > 0) {
        ls_plat_close:rd;
        // 父进程：把 .lsa 文本写进管道写端（不落文件）
        ls_bit64 _jrcx = emit_asm_lsa:ib,mod_ptr:mod_ptr,mod_len:mod_len,out_fd:wr;
        ls_plat_close:wr;
        ls_bit64 status_m = ls_alloc:8;
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid:pid,status:status_m,options:0;
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    // fork 失败：关两端
    ls_plat_close:rd;
    ls_plat_close:wr;
    return 1;
}

// 汇编：clang -c asm_path -o obj_path
ls_bit64  run_clang_assemble:(ls_bit64)asm_path,obj_path:(ls_bit64)obj_path,envp:(ls_bit64)envp{
    // clang -c -o obj asm
    ls_bit64 argv_buf = ls_alloc:(6 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0] = "/usr/bin/clang";
    argv_arr[1] = "-c";
    argv_arr[2] = "-o";
    argv_arr[3] = obj_path;
    argv_arr[4] = asm_path;
    argv_arr[5] = 0;

    ls_bit64 envp_buf = ls_alloc:(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork:;
    or (pid == 0) {
        ls_bit64 _ls605 = lit_ptr:"/usr/bin/clang";
        ls_execve:_ls605,argv:argv_buf,envp:envp_buf;
        ls_exit:127;
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc:8;
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid:pid,status:status_m,options:0;
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    return 1;
}

ls_bit64  run_clang_link:(ls_bit64)obj_path,out_path:(ls_bit64)out_path,envp:(ls_bit64)envp{
    // clang -o out -nostartfiles -Wl,-e,start -Wl,-arch,x86_64
    //   -Wl,-platform_version,macos,13.0,13.0
    //   libls_baselib.lslib libls_platform.lslib obj_path
    //   ★ 铁律：链接只走 libls_baselib.lslib + libls_platform.lslib
    //     （入口 _start + ctor 哨兵由 libls_platform.lslib 导出）。
    ls_bit64 argv_buf = ls_alloc:(30 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0]  = "/usr/bin/clang";
    argv_arr[1]  = "-o";
    argv_arr[2]  = out_path;
    argv_arr[3]  = "-nostartfiles";
    // ★ 必须显式指定入口 = _start：加了 -nostartfiles 后 ld 默认把 _main 当入口（LC_MAIN
    //   entryoff 指向 _main），libls_platform 的 _start 虽然进了二进制却从不执行，
    //   _main 的 ret 会返回到 rsp 上的随机地址 → 返回值错乱（实测 n>=257 变量返回 n-256）。
    argv_arr[4]  = "-Wl,-e,_start";
    // 目标程序栈大小：裸 LC_MAIN 默认 stacksize=0，主线程栈受限。
    // 显式给 16MB，足够任何正常函数。
    argv_arr[5]  = "-Wl,-stack_size,0x1000000";
    argv_arr[6]  = "-Wl,-ld_classic";
    argv_arr[7]  = "-Wl,-arch,x86_64";
    argv_arr[8]  = "-Wl,-platform_version,macos,13.0,13.0";
    argv_arr[9]  = "-Wl,-rpath,/Users/zihua/Desktop/LianShan_self_bootstrap";
    argv_arr[10] = "-Wl,-rpath,/Users/zihua/Desktop/LianShan_BaseLibrary";
    argv_arr[11] = "/Users/zihua/Desktop/LianShan_self_bootstrap/libls_baselib.lslib";
    argv_arr[12] = "/Users/zihua/Desktop/LianShan_self_bootstrap/libls_platform.lslib";
    argv_arr[13] = obj_path;
    argv_arr[14] = 0;

    // envp: PATH 必须有，否则 clang 找不到工具链
    ls_bit64 envp_buf = ls_alloc:(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork:;
    or (pid == 0) {
        ls_bit64 _ls665 = lit_ptr:"/usr/bin/clang";
        ls_execve:_ls665,argv:argv_buf,envp:envp_buf;
        ls_exit:127;
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc:8;
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid:pid,status:status_m,options:0;
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    return 1;
}



// ============================================================
// main
// ============================================================
open ls_bit64  main:(ls_bit64)argc,argv:(ls_bit64)argv,envp:(ls_bit64)envp{
    ls_arena_init:134217728;


    // 无参数 → usage
    or (argc < 2) {
        ls_emit_print_str:"用法：lsc <输入.ls> [-o 输出] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast]\n";
        return 1;
    };

    // 解析参数
    ls_bit64 input = 0;
    ls_bit64_size input_len = 0;
    ls_bit64 output = "a.out";
    ls_bit64 emit_asm_only = 0;
    ls_bit64 emit_obj_only = 0;
    ls_bit64 do_dump_ast = 0;
    ls_bit64 dump_tokens = 0;
    ls_bit64 do_dump_sema = 0;
    ls_bit64 help = 0;
    ls_bit64 emit_asm_cmd = 0;
    ls_bit64 dump_ir_cmd = 0;
    ls_bit64 fpath_opt = 0;
    // v2.0 契约开关：默认 @yes + @yes_bin
    ls_bit64 check_contract = 1;
    ls_bit64 emit_contract = 1;
    ls_bit64 strict_contract = 0;   // --strict-contract
    ls_bit64 max_errors_opt = 0;    // ★ -error=N（0=不限）
    // ★ 2026-12-16 16:05：--module-dir（可重复）
    ls_bit64 md_cap = 64;
    ls_bit64 md_ptr = ls_alloc:(md_cap * 8);
    ls_bit64 md_len = ls_alloc:(md_cap * 8);
    ls_bit64 n_md = 0;
    ls_bit64 _tag_moddir = lit_ptr:"--module-dir";

    ls_bit64 _tag_o = lit_ptr:"-o";
    ls_bit64 _tag_S = lit_ptr:"-S";
    ls_bit64 _tag_c = lit_ptr:"-c";
    ls_bit64 _tag_h = lit_ptr:"-h";
    ls_bit64 _tag_q = lit_ptr:"-?";
    ls_bit64 _tag_help = lit_ptr:"--help";
    ls_bit64 _tag_dump_ast = lit_ptr:"--dump-ast";
    ls_bit64 _tag_dump_sema = lit_ptr:"--dump-sema";
    ls_bit64 _tag_contract = lit_ptr:"--contract";
    ls_bit64 _tag_no_contract = lit_ptr:"--no-contract";
    ls_bit64 _tag_contract_bin = lit_ptr:"--contract-bin";
    ls_bit64 _tag_no_contract_bin = lit_ptr:"--no-contract-bin";
    ls_bit64 _tag_protocol_print = lit_ptr:"--protocol-print";
    ls_bit64 _tag_no_protocol_print = lit_ptr:"--no-protocol-print";
    ls_bit64 _tag_strict_contract = lit_ptr:"--strict-contract";
    ls_bit64 _tag_dump_tokens = lit_ptr:"--dump-tokens";
    ls_bit64 _tag_emit_asm = lit_ptr:"--emit-asm";
    ls_bit64 _tag_dump_ir = lit_ptr:"--dump-ir";
    ls_bit64 i = 1;
    loop (; i < argc ; i = i + 1 ;0;) {
        ls_bit64 arg = ls_argv_at:argv,i:i;
        ls_bit64_size arg_len = ls_strlen:arg;

        // -o <file>
        or (arg_len == 2 && (str_eq:arg,len:2,lit:_tag_o,lit_len:2) == 1) {
            i = i + 1;
            or (i < argc) { output = ls_argv_at:argv,i:i;            
            };
        };
        or (arg_len == 2 && (str_eq:arg,len:2,lit:_tag_S,lit_len:2) == 1) { emit_asm_only = 1; };
        or (arg_len == 2 && (str_eq:arg,len:2,lit:_tag_c,lit_len:2) == 1) { emit_obj_only = 1; };
        or (arg_len == 2 && (str_eq:arg,len:2,lit:_tag_h,lit_len:2) == 1) { help = 1; };
        or (arg_len == 2 && (str_eq:arg,len:2,lit:_tag_q,lit_len:2) == 1) { help = 1; };
        or (arg_len == 6 && (str_eq:arg,len:6,lit:_tag_help,lit_len:6) == 1) { help = 1; };
        or (arg_len == 10 && (str_eq:arg,len:10,lit:_tag_dump_ast,lit_len:10) == 1) { do_dump_ast = 1; };
        or (arg_len == 11 && (str_eq:arg,len:11,lit:_tag_dump_sema,lit_len:11) == 1) { do_dump_sema = 1; };
        // v2.0 契约开关（2026-11-11）
        or (arg_len == 10 && (str_eq:arg,len:10,lit:_tag_contract,lit_len:10) == 1) {
            check_contract = 1;
            emit_contract = 1;
        };
        or (arg_len == 13 && (str_eq:arg,len:13,lit:_tag_no_contract,lit_len:13) == 1) { check_contract = 0; };
        or (arg_len == 14 && (str_eq:arg,len:14,lit:_tag_contract_bin,lit_len:14) == 1) { emit_contract = 1; };
        or (arg_len == 17 && (str_eq:arg,len:17,lit:_tag_no_contract_bin,lit_len:17) == 1) { emit_contract = 0; };
        or (arg_len == 16 && (str_eq:arg,len:16,lit:_tag_protocol_print,lit_len:16) == 1) { ir_set_protocol_print:1; };
        or (arg_len == 19 && (str_eq:arg,len:19,lit:_tag_no_protocol_print,lit_len:19) == 1) { ir_set_protocol_print:0; };
        or (arg_len == 17 && (str_eq:arg,len:17,lit:_tag_strict_contract,lit_len:17) == 1) { strict_contract = 1; };
        or (arg_len == 13 && (str_eq:arg,len:13,lit:_tag_dump_tokens,lit_len:13) == 1) { dump_tokens = 1; };

        // --emit-asm / --dump-ir 需要参数
        or (arg_len == 10 && (str_eq:arg,len:10,lit:_tag_emit_asm,lit_len:10) == 1) {
            emit_asm_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at:argv,i:(i + 1); i = i + 1; };
        };
        or (arg_len == 9 && (str_eq:arg,len:9,lit:_tag_dump_ir,lit_len:9) == 1) {
            dump_ir_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at:argv,i:(i + 1); i = i + 1; };
        };

        // ★ 2026-12-16 16:05：--module-dir <dir>（可重复，按命令行顺序）
        or (arg_len == 12 && (str_eq:arg,len:12,lit:_tag_moddir,lit_len:12) == 1) {
            or (i + 1 < argc) {
                ls_bit64 mdv = ls_argv_at:argv,i:(i + 1);
                ls_bit64_size mdl = ls_strlen:mdv;
                or (n_md < md_cap) {
                    ls_bit64 *mda[] = md_ptr;
                    ls_bit64 *mdla[] = md_len;
                    mda[n_md] = mdv;
                    mdla[n_md] = mdl;
                    n_md = n_md + 1;
                };
                i = i + 1;
            };
        };

        // ★ 2026-12-13：-error=N —— 报够 N 条错误即停（只认 = 形式，范围 1～200）
        ls_bit64 _tag_error_eq = lit_ptr:"-error=";
        or (arg_len > 7 && (str_prefix:arg,len:arg_len,lit:_tag_error_eq,lit_len:7) == 1) {
            ls_bit64 nval = parse_dec:(arg + 7),len:(arg_len - 7);
            or (nval < 1){ nval = 1; };
            or (nval > 200){ nval = 200; };
            max_errors_opt = nval;
        };


        // 其他 → 输入文件
        or (input == 0 && arg_len > 0 && (ls_char_at:arg,i:0) != 45) {
            input = arg;
            input_len = arg_len;
        };
    };

    // 优化 #4：把解析出的契约开关写进 CompileOptions（main_compile 读它）
    ls_bit64 _co_emit = 0;
    or (check_contract != 0 && emit_contract != 0) { _co_emit = 1; };
    ls_bit64 _co_strict = 0;
    or (strict_contract != 0) { _co_strict = 1; };
    CompileOptions *co = compile_options_new:check_contract,emit:_co_emit,strict:_co_strict;
    co.max_errors = max_errors_opt;   // ★ -error=N 传进 main_compile
    co.md_ptr = md_ptr;
    co.md_len = md_len;
    co.n_md = n_md;

    or (help == 1) {
        ls_emit_print_str:"用法：lsc <输入.ls> [-o 输出] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast]\n";
        ls_emit_print_str:"       [--contract|--no-contract] [--contract-bin|--no-contract-bin]\n";
        return 0;
    };

    or (emit_asm_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str:"错误：没有输入文件\n";
            return 1;
        };
        ls_bit64 _flen = ls_strlen:fpath_opt;
        return main_emit_asm:fpath_opt,fpath_len:_flen;
    };
    or (dump_ir_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str:"错误：没有输入文件\n";
            return 1;
        };
        ls_bit64 _flen2 = ls_strlen:fpath_opt;
        return main_dump_ir:fpath_opt,fpath_len:_flen2;
    };

    or (input == 0) {
        ls_emit_print_str:"错误：没有输入文件\n";
        return 1;
    };

    // -S 时 output 就是 .s 路径（默认 "a.out"，与 C 版一致）
    ls_bit64 rc = main_compile:input,input_len:input_len,output:output,emit_asm_only:emit_asm_only,emit_obj_only:emit_obj_only,dump_ast:do_dump_ast,dump_tokens:dump_tokens,dump_sema_flag:do_dump_sema,envp:envp,opts:co;
    return rc;
}
