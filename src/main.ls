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
}

open CompileOptions * compile_options_new(ls_bit64 chk, ls_bit64 emit, ls_bit64 strict){
    ls_mem *om = ls_alloc(64);
    CompileOptions *o = om;
    o.ctr_chk = chk;
    o.ctr_emit = emit;
    o.ctr_strict = strict;
    return o;
}

// ===== IR 构建状态位（driver 打印失败位用）=====



// ===== 运行时依赖（BaseLibrary / platform lslib 提供）=====
// [dup extern removed] extern ls_mem *ls_alloc(ls_bit64 n);
// [dup extern removed] extern ls_mem *ls_alloc_p(ls_bit64 n);   // PERSISTENT 层（AST/SymTab/IR/Loader）
extern ls_bit64 ls_arena_used();
// [dup extern removed] extern ls_bit64 ls_memcpy(ls_bit64 dst, ls_bit64 src, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_memset(ls_bit64 dst, ls_bit64 val, ls_bit64 n);
// [dup extern removed] extern ls_bit64 ls_char_at(ls_bit64 s, ls_bit64 i);
// [dup extern removed] arena_ar_reset —— 统一单层 arena，改用 ls_arena_reset（若需要）

// 字符串字面量直传 ls_bit8* 形参（对齐 sema.ls 的 put_str）



extern ls_bit64 ls_fork();
extern ls_bit64 ls_execve(ls_bit64 path, ls_bit64 argv, ls_bit64 envp);
extern ls_bit64 ls_waitpid(ls_bit64 pid, ls_bit64 status_ptr, ls_bit64 options);
extern ls_bit64 ls_exit(ls_bit64 code);

extern ls_bit64 ls_dup(ls_bit64 fd);
extern ls_bit64 ls_dup2(ls_bit64 oldfd, ls_bit64 newfd);

// ===== 字面量/字节辅助 =====
// 字符串字面量直传 ls_bit8* 形参

// 把字符串字面量转成 ls_bit64 指针值（解绑「字面量不能直传 ls_bit64 形参」限制）
ls_bit64 lit_ptr(ls_bit8 *s){
    ls_bit64 sv = s;
    return sv;
}

// 往 dst 写一个字节（对齐 C 版逐字节写，避免 8 字节 store 越界覆盖）
ls_bit64 emit_byte(ls_bit64 dst, ls_bit64 v){
    ls_bit64 tmp = ls_alloc(8);
    ls_bit64 *tp[] = tmp;
    tp[0] = v;
    ls_memcpy(dst, tmp, 1);
    return 0;
}
extern ls_bit64 ls_nprint_uint_to(ls_bit64 fd, ls_bit64 x);

// ===== --dump-tokens 辅助 =====
ls_bit64 tok_kind_str(ls_bit64 k){
    or (k == TOK_EOF)           { return "EOF"; };
    or (k == TOK_ERROR)         { return "ERROR"; };
    or (k == TOK_IDENT)         { return "IDENT"; };
    or (k == TOK_INT_LIT)       { return "INT_LIT"; };
    or (k == TOK_STRING_LIT)    { return "STRING_LIT"; };
    or (k == TOK_FLOAT_LIT)     { return "FLOAT_LIT"; };
    or (k == TOK_KW_VOID)    { return "ls_void"; };
    or (k == TOK_KW_LS_MEM)     { return "ls_mem"; };
    or (k == TOK_KW_STRUCT)     { return "bitGroup"; };
    or (k == TOK_KW_ENUM)       { return "bitSort"; };
    or (k == TOK_KW_RESERVED)   { return "reserved"; };
    or (k == TOK_KW_TYPEDEF)    { return "bitNickName"; };
    or (k == TOK_KW_CONST)      { return "const"; };
    or (k == TOK_KW_BREAK)      { return "loopStop"; };
    or (k == TOK_KW_RETURN)     { return "return"; };
    or (k == TOK_KW_SIZEOF)     { return "sizeof"; };
    or (k == TOK_KW_EXTERN)     { return "extern"; };
    or (k == TOK_KW_INLINE)     { return "inline"; };
    or (k == TOK_KW_IF)         { return "if"; };
    or (k == TOK_KW_ELSE)       { return "else"; };
    or (k == TOK_KW_FOR)        { return "loop"; };
    or (k == TOK_KW_OR)         { return "or"; };
    or (k == TOK_KW_OR_NEXT)    { return "orNext"; };
    or (k == TOK_KW_MODULE)     { return "module"; };
    or (k == TOK_KW_IMPORT)     { return "import"; };
    or (k == TOK_KW_OPEN)       { return "open"; };
    or (k == TOK_LPAREN)        { return "("; };
    or (k == TOK_RPAREN)        { return ")"; };
    or (k == TOK_LBRACE)        { return "{"; };
    or (k == TOK_RBRACE)        { return "}"; };
    or (k == TOK_LBRACKET)      { return "["; };
    or (k == TOK_RBRACKET)      { return "]"; };
    or (k == TOK_SEMI)          { return ";"; };
    or (k == TOK_COMMA)         { return ","; };
    or (k == TOK_DOT)           { return "."; };
    or (k == TOK_ARROW)         { return "->"; };
    or (k == TOK_COLON)         { return ":"; };
    or (k == TOK_AT)            { return "@"; };
    or (k == TOK_PLUS)          { return "+"; };
    or (k == TOK_MINUS)         { return "-"; };
    or (k == TOK_STAR)          { return "*"; };
    or (k == TOK_SLASH)         { return "/"; };
    or (k == TOK_PERCENT)       { return "%"; };
    or (k == TOK_ASSIGN)        { return "="; };
    or (k == TOK_EQ)            { return "=="; };
    or (k == TOK_NE)            { return "!="; };
    or (k == TOK_LT)            { return "<"; };
    or (k == TOK_GT)            { return ">"; };
    or (k == TOK_LE)            { return "<="; };
    or (k == TOK_GE)            { return ">="; };
    or (k == TOK_AMP)           { return "&"; };
    or (k == TOK_PIPE)          { return "|"; };
    or (k == TOK_CARET)         { return "^"; };
    or (k == TOK_TILDE)         { return "~"; };
    or (k == TOK_SHL)           { return "<<"; };
    or (k == TOK_SHR)           { return ">>"; };
    or (k == TOK_AND)           { return "&&"; };
    or (k == TOK_OR)            { return "||"; };
    or (k == TOK_NOT)           { return "!"; };
    or (k == TOK_QUESTION)      { return "?"; };
    or (k == TOK_PLUS_ASSIGN)   { return "+="; };
    or (k == TOK_MINUS_ASSIGN)  { return "-="; };
    or (k == TOK_STAR_ASSIGN)   { return "*="; };
    or (k == TOK_SLASH_ASSIGN)  { return "/="; };
    or (k == TOK_PERCENT_ASSIGN){ return "%="; };
    or (k == TOK_AMP_ASSIGN)    { return "&="; };
    or (k == TOK_PIPE_ASSIGN)   { return "|="; };
    or (k == TOK_CARET_ASSIGN)  { return "^="; };
    or (k == TOK_SHL_ASSIGN)    { return "<<="; };
    or (k == TOK_SHR_ASSIGN)    { return ">>="; };
    return "UNKNOWN";
}

ls_bit64 dump_tokens_all(Parser *p){
    ls_bit64 j = 0;
    loop (; j < p.tok_count ; ; ;) {
        ls_bit64 k = get_tok_kind(p, j);
        or (k == TOK_EOF) { loopStop; };
        ls_bit64 _xq637 = get_tok_line(p, j);
        ls_print_int(_xq637);
        ls_emit_print_str(":");
        ls_bit64 _xq639 = get_tok_col(p, j);
        ls_print_int(_xq639);
        ls_emit_print_str(": ");
        ls_bit64 _xq641 = tok_kind_str(k);
        ls_mem *ks = _xq641;
        ls_emit_print_str(ks);
        or (k == TOK_IDENT) {
            ls_bit64 sp = get_tok_str_ptr(p, j);
            ls_bit64 sl = get_tok_str_len(p, j);
            or (sp != 0 && sl > 0) {
                ls_emit_print_str(" '");
                ls_print_str_fd(1, sp, sl);
                ls_emit_print_str("'");
            };
        };
        or (k == TOK_INT_LIT) {
            ls_emit_print_str(" ");
            ls_bit64 _tk_int = get_tok_int(p, j);
            ls_print_int(_tk_int);
        };
        ls_print_ln();
        j = j + 1;
    };
    return 0;
}

// ===== 驱动入口 =====
ls_bit64 main_emit_asm(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    IrBuilder *big_ib = ir_builder_new(256);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        parser_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        SymTab *st = symtab_new();
        big_ib.p = p;
        big_ib.st = st;

        ls_bit64 mid = build_module(big_ib, ast_id);
        or (big_ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 1;
        };

        li = li + 1;
    };

    Codegen *cg = ls_codegen_create(0, 1);
    ls_codegen_all(cg, big_ib);
    return 0;
}

// --dump-ir 分支（从原 main 里提取）
ls_bit64 main_dump_ir(ls_bit64 fpath, ls_bit64 fpath_len){
    Loader *l = loader_new();
    collect_modules(l, fpath, fpath_len);

    ls_bit64 li = 0;
    loop (; li < l.n_mods ; ; ;) {
        ls_bit64 *mp[] = l.mod_paths;
        ls_bit64 *ml[] = l.mod_path_lens;
        ls_bit64 mpath = mp[li];
        ls_bit64_size mpath_len = ml[li];

        ls_bit64_symbol fd = ls_open(mpath, 0, 0);
        or (fd < 0) {
            ls_emit_print_str("error: cannot open file\n");
            return 1;
        };
        ls_mem *bm = ls_alloc(1048576);
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read(fd, buf, 1048576);
        ls_close(fd);

        Parser *p = parser_new(buf, n, 256);
        parser_tokenize(p);
        ls_bit64 ast_id = parse_module(p);
        or (p.status != 0) { return 1; };

        IrBuilder *ib = ir_builder_new(256);
        ib.p = p;
        SymTab *st = symtab_new();
        ib.st = st;
        ls_bit64 mid = build_module(ib, ast_id);

        or (ib.status != 0) {
            ls_emit_print_str("error: build IR failed\n");
            return 1;
        };

        ls_ir_module_dump(ib, mid);
        li = li + 1;
    };
    return 0;
}

// 通用编译（-S / -c / -o）
//
// ⚠️ 连山函数参数上限 11 个，超了静默丢参（envp 被吃掉 → 第二层自举 rc=1）。
// 所以 -S 的输出目标直接复用 output 参数，不额外加参数、也不用全局变量。
// 与 C 版 src/main.c:164 一致：opts->asm_path = emit_asm_only ? output : "a.s"
// v2.0：打印 hint（字面量里已含真换行，直接写 stderr）
ls_bit64 print_err_hint(ls_bit64 p, ls_bit64 n){
    ls_print_str_fd(2, p, n);
    return 0;
}
ls_bit64 main_compile(ls_bit64 input, ls_bit64 input_len,
                      ls_bit64 output,
                      ls_bit64 emit_asm_only, ls_bit64 emit_obj_only,
                      ls_bit64 dump_ast, ls_bit64 dump_tokens, ls_bit64 dump_sema,
                      ls_bit64 verbose, ls_bit64 envp, CompileOptions *opts){
    // 优化 #4：契约开关经 CompileOptions 结构体传入（原散装全局 g_ctr_* 已删）
    ls_bit64_symbol fd = ls_open(input, 0, 0);
    or (fd < 0) {
        ls_emit_print_str("error: cannot open file: ");
        ls_mem *inp_p = input;
        ls_emit_print_str(inp_p);
        ls_emit_print_str("\n");
        return 1;
    };
    ls_mem *bm = ls_alloc(1048576);
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read(fd, buf, 1048576);
    ls_close(fd);

    Parser *p = parser_new(buf, n, 256);
    parser_tokenize(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_mem *em_p = p.err_msg_ptr;
        ls_emit_print_str(em_p);
        ls_emit_print_str(" at ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        return 1;
    };
    // S9.2 阶段计时探针（测完保留注释，下次可直接复用）
    // or (emit_asm_only == 2) { return 0; };
    ls_bit64 ast_id = parse_module(p);
    or (p.status != 0) {
        ls_emit_print_str("error: ");
        ls_mem *em_p2 = p.err_msg_ptr;
        ls_emit_print_str(em_p2);
        ls_emit_print_str(" at line ");
        ls_print_int(p.err_line);
        ls_emit_print_str(":");
        ls_print_int(p.err_col);
        ls_emit_print_str("\n");
        or (p.err_hint_ptr != 0) {
            print_err_hint(p.err_hint_ptr, p.err_hint_len);
            ls_emit_print_str("\n");
        };
        return 1;
    };
    // or (emit_asm_only == 3) { return 0; };

    // ===== v2.0 方案 A：语义检查（从 sema.ls 移植）=====
    //   走独立 SymTab（sema 侧不共享 IR 的符号表，避免互相污染）
    or (dump_tokens == 1) { dump_tokens_all(p); };
    or (dump_ast == 1) {
        ls_emit_print_str("=== AST ===\n");
        dump_ast(p, ast_id, 0);
    };

    IrBuilder *ib = ir_builder_new(256);
    SymTab *st = symtab_new();
    ib.st = st;

    // 先构建依赖模块（import 的库），让它们的符号进入 SymTab，
    // 再构建主模块——否则主模块引用跨模块类型/函数时查不到符号。
    Loader *ld = loader_new();
    collect_modules(ld, input, input_len);
    ls_bit64 dm = 0;
    loop (; dm < ld.n_mods ; ; ;) {
        ls_bit64 *dp[] = ld.mod_paths;
        ls_bit64 *dl[] = ld.mod_path_lens;
        ls_bit64 dpath = dp[dm];
        ls_bit64_size dpath_len = dl[dm];
        or (dpath_len != input_len || str_eq(dpath, dpath_len, input, input_len) == 0) {
            ls_bit64_symbol dfd = ls_open(dpath, 0, 0);
            or (dfd >= 0) {
                ls_mem *dbm = ls_alloc(1048576);
                ls_bit64 dbuf = dbm;
                ls_bit64 dn = ls_read(dfd, dbuf, 1048576);
                ls_close(dfd);
                Parser *dp2 = parser_new(dbuf, dn, 256);
                parser_tokenize(dp2);
                or (dp2.status == 0) {
                    ls_bit64 dast = parse_module(dp2);
                    or (dp2.status == 0) {
                        ib.p = dp2;
                        build_module(ib, dast);
                    };
                };
            };
        };
        dm = dm + 1;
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
    SymTab *sst = symtab_new();
    Sema *sema = sema_new(sst);
    // v2.0：应用命令行契约开关（全局变量，见 main_compile 头部说明）
    sema_set_contract_flags(sema, opts.ctr_chk, opts.ctr_emit);
    sema_set_contract_strict(sema, opts.ctr_strict);
    symtab_push_scope(sst);                    // scope 0 = 全局，跨模块共用

    ls_bit64 smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp[] = ld.mod_paths;
        ls_bit64 *sdl[] = ld.mod_path_lens;
        ls_bit64 spath = sdp[smi];
        ls_bit64 slen = sdl[smi];
        or (slen != input_len || str_eq(spath, slen, input, input_len) == 0) {
            ls_bit64_symbol sfd = ls_open(spath, 0, 0);
            or (sfd >= 0) {
                ls_mem *sbm = ls_alloc(1048576);
                ls_bit64 sbuf = sbm;
                ls_bit64 sn2 = ls_read(sfd, sbuf, 1048576);
                ls_close(sfd);
                Parser *sp = parser_new(sbuf, sn2, 256);
                parser_tokenize(sp);
                or (sp.status == 0) {
                    ls_bit64 sast = parse_module(sp);
                    or (sp.status == 0) { check_module_decls(sema, sp, sast); };
                };
            };
        };
        smi = smi + 1;
    };
    check_module_decls(sema, p, ast_id);

    // 第二遍：所有函数体
    smi = 0;
    loop (; smi < ld.n_mods ; ; ;) {
        ls_bit64 *sdp2[] = ld.mod_paths;
        ls_bit64 *sdl2[] = ld.mod_path_lens;
        ls_bit64 spath2 = sdp2[smi];
        ls_bit64 slen2 = sdl2[smi];
        or (slen2 != input_len || str_eq(spath2, slen2, input, input_len) == 0) {
            ls_bit64_symbol sfd2 = ls_open(spath2, 0, 0);
            or (sfd2 >= 0) {
                ls_mem *sbm2 = ls_alloc(1048576);
                ls_bit64 sbuf2 = sbm2;
                ls_bit64 sn3 = ls_read(sfd2, sbuf2, 1048576);
                ls_close(sfd2);
                Parser *sp2 = parser_new(sbuf2, sn3, 256);
                parser_tokenize(sp2);
                or (sp2.status == 0) {
                    ls_bit64 sast2 = parse_module(sp2);
                    or (sp2.status == 0) { check_module_bodies(sema, sp2, sast2); };
                };
            };
        };
        smi = smi + 1;
    };
    check_module_bodies(sema, p, ast_id);

    or (sema.n_errors > 0) {
        ls_bit64 ei = 0;
        ls_bit64 *el[] = sema.err_line;
        ls_bit64 *ec[] = sema.err_col;
        ls_bit64 *emp[] = sema.err_msg_ptr;
        ls_bit64 *ehp[] = sema.err_hint_ptr;
        ls_bit64 *ehl[] = sema.err_hint_len;
        loop (; ei < sema.n_errors ; ; ;) {
            ls_emit_print_str("error: ");
            ls_print_int(el[ei]);
            ls_emit_print_str(":");
            ls_print_int(ec[ei]);
            ls_emit_print_str(": ");
            ls_bit64 _elen = ls_strlen(emp[ei]);
            ls_print_str(emp[ei], _elen);
            ls_emit_print_str("\n");
            or (ehp[ei] != 0) {
                ls_print_str(ehp[ei], ehl[ei]);
                ls_emit_print_str("\n");
            };
            ei = ei + 1;
        };
        return 1;
    };

    // 主模块
    ib.p = p;
    ls_bit64 mid = build_module(ib, ast_id);
    // or (emit_asm_only == 4) { return 0; };

    or ((ib.status & 0xFFFF) != 0) {          // ← 改成位掩码检查
        ls_emit_print_str("error: build IR failed, status=");
        ls_print_uint(ib.status);
        ls_emit_print_str("\n");
        // 打印具体失败位
        or ((ib.status & IB_ERR_BUILD_IDENT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_IDENT\n");
        };
        or ((ib.status & IB_ERR_BUILD_BINARY) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_BINARY\n");
        };
        or ((ib.status & IB_ERR_BUILD_CALL) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_CALL\n");
        };
        or ((ib.status & IB_ERR_BUILD_MEMBER) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_MEMBER\n");
        };
        or ((ib.status & IB_ERR_BUILD_SUBSCRIPT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_SUBSCRIPT\n");
        };
        or ((ib.status & IB_ERR_BUILD_ASSIGN) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_ASSIGN\n");
        };
        or ((ib.status & IB_ERR_BUILD_ADDR) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_ADDR\n");
        };
        or ((ib.status & IB_ERR_BUILD_LOOKUP) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_LOOKUP\n");
        };
        or ((ib.status & IB_ERR_BUILD_UNARY) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_UNARY\n");
        };
        or ((ib.status & IB_ERR_BUILD_STMT) != 0) {
            ls_emit_print_str("  - IB_ERR_BUILD_STMT\n");
        };
        return 1;
    };

    or (ib.status != 0) {
        ls_emit_print_str("error: build IR failed\n");
        return 1;
    };

        // -S：只出 .s，写到 output（与 C 版 opts->asm_path = output 一致）
    or (emit_asm_only == 1) {
        ls_bit64_symbol sfd_x15727 = ls_open(output, 0x601, 420);
        or (sfd_x15727 < 0) {
            ls_emit_print_str("error: cannot create .s\n");
            return 1;
        };
        Codegen *cg = ls_codegen_create(sfd_x15727, 1);
        ls_codegen_all(cg, ib);
        ls_close(sfd_x15727);
        return 0;
    };

    // -c / -o：代码生成直接写入 .s 文件（不经 stdout 重定向，避免 fd 操作时序问题）
    ls_bit64 tmp_asm = "/tmp/lsc_tmp.s";
    ls_bit64 tmp_obj = "/tmp/lsc_tmp.o";

    ls_bit64_symbol asm_fd = ls_open(tmp_asm, 0x601, 420);
    or (asm_fd < 0) {
        ls_emit_print_str("error: cannot create .s\n");
        return 1;
    };

    // 不用 dup2：codegen 直接用 out_fd 写文件
    // （_start 无 crt 时 dup2 重定向在 macOS 上有未解的平台怪癖）
    Codegen *cg_x15750 = ls_codegen_create(asm_fd, 1);
    ls_codegen_all(cg_x15750, ib);
    ls_close(asm_fd);

    or (emit_obj_only == 1) {
        return run_clang_assemble(tmp_asm, output, envp);
    };

    ls_bit64 rc1 = run_clang_assemble(tmp_asm, tmp_obj, envp);
    or (rc1 != 0) { return 1; };
    return run_clang_link(tmp_obj, output, envp);
}

// ============================================================
// S7.3: 编译流程（写 .s → clang -c → ld）
// ============================================================

// 汇编：clang -c asm_path -o obj_path
ls_bit64 run_clang_assemble(ls_bit64 asm_path, ls_bit64 obj_path, ls_bit64 envp){
    // clang -c -o obj asm
    ls_bit64 argv_buf = ls_alloc(6 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0] = "/usr/bin/clang";
    argv_arr[1] = "-c";
    argv_arr[2] = "-o";
    argv_arr[3] = obj_path;
    argv_arr[4] = asm_path;
    argv_arr[5] = 0;

    ls_bit64 envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_bit64 _ls605 = lit_ptr("/usr/bin/clang");
        ls_execve(_ls605, argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc(8);
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid(pid, status_m, 0);
        ls_bit64 status = st[0];
        ls_bit64 sig = status & 0x7F;
        ls_bit64 code = (status >> 8) & 0xFF;
        or (sig != 0 || code != 0) { return 1; };
        return 0;
    };
    return 1;
}

ls_bit64 run_clang_link(ls_bit64 obj_path, ls_bit64 out_path, ls_bit64 envp){
    // clang -o out -nostartfiles -Wl,-e,start -Wl,-arch,x86_64
    //   -Wl,-platform_version,macos,13.0,13.0
    //   runtime/start.o ... runtime/process.o runtime/platform.o obj_path
    ls_bit64 argv_buf = ls_alloc(30 * 8);
    ls_bit64 *argv_arr[] = argv_buf;
    argv_arr[0]  = "/usr/bin/clang";
    argv_arr[1]  = "-o";
    argv_arr[2]  = out_path;
    argv_arr[3]  = "-nostartfiles";
    // ★ 必须显式指定入口 = _start：加了 -nostartfiles 后 ld 默认把 _main 当入口（LC_MAIN
    //   entryoff 指向 _main），runtime/start.s 的 _start 虽然进了二进制却从不执行，
    //   _main 的 ret 会返回到 rsp 上的随机地址 → 返回值错乱（实测 n>=257 变量返回 n-256）。
    argv_arr[4]  = "-Wl,-e,_start";
    // 目标程序栈大小：裸 LC_MAIN 默认 stacksize=0，主线程栈受限。
    // 显式给 16MB，足够任何正常函数。
    argv_arr[5]  = "-Wl,-stack_size,0x1000000";
    argv_arr[6]  = "-Wl,-ld_classic";
    argv_arr[7]  = "-Wl,-arch,x86_64";
    argv_arr[8]  = "-Wl,-platform_version,macos,13.0,13.0";
    argv_arr[9]  = "runtime/start.o";
    argv_arr[10] = "runtime/syscall.o";
    argv_arr[11] = "runtime/print.o";
    argv_arr[12] = "runtime/string.o";
    argv_arr[13] = "runtime/arena.o";
    argv_arr[14] = "runtime/file.o";
    argv_arr[15] = "runtime/args.o";
    argv_arr[16] = "runtime/mem.o";
    argv_arr[17] = "runtime/process.o";
    argv_arr[18] = "runtime/platform.o";
    argv_arr[19] = obj_path;
    argv_arr[20] = 0;

    // envp: PATH 必须有，否则 clang 找不到工具链
    ls_bit64 envp_buf = ls_alloc(3 * 8);
    ls_bit64 *envp_arr[] = envp_buf;
    envp_arr[0] = "PATH=/usr/bin:/bin:/usr/sbin:/sbin";
    envp_arr[1] = "HOME=/tmp";
    envp_arr[2] = 0;

    ls_bit64 pid = ls_fork();
    or (pid == 0) {
        ls_bit64 _ls665 = lit_ptr("/usr/bin/clang");
        ls_execve(_ls665, argv_buf, envp_buf);
        ls_exit(127);
    };
    or (pid > 0) {
        // ls_waitpid(pid, 0);
        ls_bit64 status_m = ls_alloc(8);
        ls_bit64 *st[] = status_m;
        st[0] = 0;
        ls_waitpid(pid, status_m, 0);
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
ls_bit64 main(ls_bit64 argc, ls_bit64 argv, ls_bit64 envp){
    ls_arena_init(134217728);


    // 无参数 → usage
    or (argc < 2) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        return 1;
    };

    // 解析参数
    ls_bit64 input = 0;
    ls_bit64_size input_len = 0;
    ls_bit64 output = "a.out";
    ls_bit64 emit_asm_only = 0;
    ls_bit64 emit_obj_only = 0;
    ls_bit64 dump_ir = 0;
    ls_bit64 do_dump_ast = 0;
    ls_bit64 dump_tokens = 0;
    ls_bit64 do_dump_sema = 0;
    ls_bit64 verbose = 0;
    ls_bit64 help = 0;
    ls_bit64 emit_asm_cmd = 0;
    ls_bit64 dump_ir_cmd = 0;
    ls_bit64 fpath_opt = 0;
    // v2.0 契约开关：默认 @yes + @yes_bin
    ls_bit64 check_contract = 1;
    ls_bit64 emit_contract = 1;
    ls_bit64 strict_contract = 0;   // --strict-contract

    ls_bit64 _tag_o = lit_ptr("-o");
    ls_bit64 _tag_S = lit_ptr("-S");
    ls_bit64 _tag_S2 = lit_ptr("-S2");
    ls_bit64 _tag_S3 = lit_ptr("-S3");
    ls_bit64 _tag_S4 = lit_ptr("-S4");
    ls_bit64 _tag_c = lit_ptr("-c");
    ls_bit64 _tag_v = lit_ptr("-v");
    ls_bit64 _tag_h = lit_ptr("-h");
    ls_bit64 _tag_help = lit_ptr("--help");
    ls_bit64 _tag_dump_ast = lit_ptr("--dump-ast");
    ls_bit64 _tag_dump_sema = lit_ptr("--dump-sema");
    ls_bit64 _tag_contract = lit_ptr("--contract");
    ls_bit64 _tag_no_contract = lit_ptr("--no-contract");
    ls_bit64 _tag_contract_bin = lit_ptr("--contract-bin");
    ls_bit64 _tag_no_contract_bin = lit_ptr("--no-contract-bin");
    ls_bit64 _tag_protocol_print = lit_ptr("--protocol-print");
    ls_bit64 _tag_no_protocol_print = lit_ptr("--no-protocol-print");
    ls_bit64 _tag_strict_contract = lit_ptr("--strict-contract");
    ls_bit64 _tag_dump_tokens = lit_ptr("--dump-tokens");
    ls_bit64 _tag_emit_asm = lit_ptr("--emit-asm");
    ls_bit64 _tag_dump_ir = lit_ptr("--dump-ir");
    ls_bit64 i = 1;
    loop (; i < argc ; ; ;) {
        ls_bit64 arg = ls_argv_at(argv, i);
        ls_bit64_size arg_len = ls_strlen(arg);

        // -o <file>
        or (arg_len == 2 && str_eq(arg, 2, _tag_o, 2) == 1) {
            i = i + 1;
            or (i < argc) { output = ls_argv_at(argv, i);            
            };
        };
        or (arg_len == 2 && str_eq(arg, 2, _tag_S, 2) == 1) { emit_asm_only = 1; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S2, 3) == 1) { emit_asm_only = 2; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S3, 3) == 1) { emit_asm_only = 3; };
        or (arg_len == 3 && str_eq(arg, 3, _tag_S4, 3) == 1) { emit_asm_only = 4; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_c, 2) == 1) { emit_obj_only = 1; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_v, 2) == 1) { verbose = 1; };
        or (arg_len == 2 && str_eq(arg, 2, _tag_h, 2) == 1) { help = 1; };
        or (arg_len == 6 && str_eq(arg, 6, _tag_help, 6) == 1) { help = 1; };
        or (arg_len == 10 && str_eq(arg, 10, _tag_dump_ast, 10) == 1) { do_dump_ast = 1; };
        or (arg_len == 11 && str_eq(arg, 11, _tag_dump_sema, 11) == 1) { do_dump_sema = 1; };
        // v2.0 契约开关（2026-11-11）
        or (arg_len == 10 && str_eq(arg, 10, _tag_contract, 10) == 1) {
            check_contract = 1;
            emit_contract = 1;
        };
        or (arg_len == 13 && str_eq(arg, 13, _tag_no_contract, 13) == 1) { check_contract = 0; };
        or (arg_len == 14 && str_eq(arg, 14, _tag_contract_bin, 14) == 1) { emit_contract = 1; };
        or (arg_len == 17 && str_eq(arg, 17, _tag_no_contract_bin, 17) == 1) { emit_contract = 0; };
        or (arg_len == 16 && str_eq(arg, 16, _tag_protocol_print, 16) == 1) { ir_set_protocol_print(1); };
        or (arg_len == 19 && str_eq(arg, 19, _tag_no_protocol_print, 19) == 1) { ir_set_protocol_print(0); };
        or (arg_len == 17 && str_eq(arg, 17, _tag_strict_contract, 17) == 1) { strict_contract = 1; };
        or (arg_len == 13 && str_eq(arg, 13, _tag_dump_tokens, 13) == 1) { dump_tokens = 1; };

        // --emit-asm / --dump-ir 需要参数
        or (arg_len == 10 && str_eq(arg, 10, _tag_emit_asm, 10) == 1) {
            emit_asm_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };
        or (arg_len == 9 && str_eq(arg, 9, _tag_dump_ir, 9) == 1) {
            dump_ir_cmd = 1;
            or (i + 1 < argc) { fpath_opt = ls_argv_at(argv, i + 1); i = i + 1; };
        };

        // 其他 → 输入文件
        or (input == 0 && arg_len > 0 && ls_char_at(arg, 0) != 45) {
            input = arg;
            input_len = arg_len;
        };
        i = i + 1;
    };

    // 优化 #4：把解析出的契约开关写进 CompileOptions（main_compile 读它）
    ls_bit64 _co_emit = 0;
    or (check_contract != 0 && emit_contract != 0) { _co_emit = 1; };
    ls_bit64 _co_strict = 0;
    or (strict_contract != 0) { _co_strict = 1; };
    CompileOptions *co = compile_options_new(check_contract, _co_emit, _co_strict);

    or (help == 1) {
        ls_emit_print_str("usage: lsc <input.ls> [-o output] [-S] [-c] [--emit-asm] [--dump-ir] [--dump-ast] [-v]\n");
        ls_emit_print_str("       [--contract|--no-contract] [--contract-bin|--no-contract-bin]\n");
        return 0;
    };

    or (emit_asm_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            return 1;
        };
        ls_bit64 _flen = ls_strlen(fpath_opt);
        return main_emit_asm(fpath_opt, _flen);
    };
    or (dump_ir_cmd == 1) {
        or (fpath_opt == 0) {
            ls_emit_print_str("error: no input file\n");
            return 1;
        };
        ls_bit64 _flen2 = ls_strlen(fpath_opt);
        return main_dump_ir(fpath_opt, _flen2);
    };

    or (input == 0) {
        ls_emit_print_str("error: no input file\n");
        return 1;
    };

    // -S 时 output 就是 .s 路径（默认 "a.out"，与 C 版一致）
    ls_bit64 rc = main_compile(input, input_len, output, emit_asm_only, emit_obj_only,
                        do_dump_ast, dump_tokens, do_dump_sema, verbose, envp, co);
    return rc;
}
