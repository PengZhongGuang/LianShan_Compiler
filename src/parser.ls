// ============================================================
// parser.ls —— 自举编译器第 2 层：语法分析
//   读取 lexer 产出的 token，构建 AST（parse + dump_ast）。
//   - Parser 结构体持有全部状态（无全局变量）
//   - Token SoA 数组 + AST SoA 数组，按需扩容
//   - Token 文本（IDENT/STRING/FLOAT）拷到 Arena
//   - 错误格式 path:line:col: error: msg
// ============================================================
module parser;

import ast_def;
import lexer;
import util_pure;


// ===== 运行时依赖 =====
extern ls_bit64 ls_ar_alloc_t:(ls_bit64)n;   // v2.0：hint 缓冲（TRANSIENT 层）
extern ls_bit64 ls_strlen:(ls_bit64)s;

// ===== Parser 结构体 =====
// ★ 2026-12-07：拍平为单层 Parser（与 sema_ls / ir_ls 同构，62 字段 < 64 上限）。
//   原先分成 ParserSrc/ParserTok/... 6 个子结构，导致字段偏移分层累加，
//   与 ir_ls 扁平布局不兼容。拍平后三层 Parser 布局一致，parser 可整体复用。
open bitGroup Parser {
    ls_bit64 src;
    ls_bit64 src_len;
    ls_bit64 pos;
    ls_bit64 tok_pos;
    ls_bit64 line;
    ls_bit64 col;

    ls_bit64 *tok_kind;
    ls_bit64 *tok_offset;
    ls_bit64 *tok_line;
    ls_bit64 *tok_col;
    ls_bit64 *tok_int;
    ls_bit64 *tok_str_ptr;
    ls_bit64 *tok_str_len;
    ls_bit64 tok_count;
    ls_bit64 tok_cap;

    ls_bit64 err_line;
    ls_bit64 err_col;
    ls_bit64 err_msg_ptr;
    ls_bit64 err_msg_len;
    ls_bit64 err_hint_ptr;
    ls_bit64 err_hint_len;
    ls_bit64 status;
    ls_bit64 call_chk_module;   // ★ 2026-12-10：调用实参校验期指向当前 module AST（0=不在校验）
    // ★ 2026-12-20（对齐 C 版 parser.c:119 suppress_arg_call_check）：Parser 已满 64 字段，
    //   不新增字段 → 复用 err_hint_len 的 bit63 作「汇编伪函数体放行」标志。
    //   err_hint_len 只在 set_error 时写（此时解析已终止），平时恒 0，安全。

    ls_bit64 *ast_kind;
    ls_bit64 *ast_line;
    ls_bit64 *ast_col;
    ls_bit64 *ast_name_ptr;
    ls_bit64 *ast_name_len;
    ls_bit64 *ast_child1;
    ls_bit64 *ast_child2;
    ls_bit64 *ast_child3;
    ls_bit64 *ast_child4;
    ls_bit64 *ast_child5;
    ls_bit64 *ast_int;
    ls_bit64 *ast_op;
    ls_bit64 *ast_flags;
    ls_bit64 *ast_children_start;
    ls_bit64 *ast_children_count;
    ls_bit64 *ast_children_cap_per;
    ls_bit64 ast_count;
    ls_bit64 ast_cap;
    ls_bit64 ast_children_count_total;
    ls_bit64 ast_children_cap;
    ls_bit64 *ast_array_dims_start;
    ls_bit64 *ast_n_dims;
    ls_bit64 *ast_array_size;

    ls_bit64 *type_name_ptrs;
    ls_bit64 *type_name_lens;
    ls_bit64 n_type_names;
    ls_bit64 cap_type_names;

    ls_bit64 *func_req_start;
    ls_bit64 *func_req_count;
    ls_bit64 *req_cond;
    ls_bit64 *req_msg_ptr;
    ls_bit64 *req_msg_len;
    ls_bit64 *req_is_pre;
    ls_bit64 n_reqs;
    ls_bit64 cap_reqs;
    ls_bit64 *req_is_type_form;
    ls_bit64 *req_type_ast;
    ls_bit64 *req_init_ast;
    ls_bit64 *req_name_ptr;
    ls_bit64 *req_name_len;
}
// 扫描一个 or 臂（对齐 C 版 parse_or_chain 单臂结构）
//   返回：1 = 该臂完整且后面不是 or；2 = 该臂后又是 or；0 = 结构非法
ls_bit64 or_arm_scan:(Parser *)p;
ls_bit64 or_chain_to_if:(Parser *)p;


// ===== Loader 结构体（模块加载器）=====
open bitGroup Loader {
    // dump 顺序（DFS 后序，依赖在前、入口在后）
    ls_bit64 *parsers;        // Parser* 地址数组
    ls_bit64 *mod_asts;       // module AST id
    ls_bit64 *mod_names;      // 模块名 ptr
    ls_bit64 *mod_name_lens;
    ls_bit64 *mod_paths;      // 文件路径 ptr
    ls_bit64 *mod_path_lens;
    ls_bit64 n_mods;
    ls_bit64 cap_mods;

    // 已访问（防循环 + 重名检测）
    ls_bit64 *visited_names;
    ls_bit64 *visited_name_lens;
    ls_bit64 *visited_paths;
    ls_bit64 *visited_path_lens;
    ls_bit64 n_visited;
    ls_bit64 cap_visited;

    // ★ 2026-12-10：模块搜索目录（--module-dir，可重复，按顺序查找）
    ls_bit64 *module_dirs;       // 目录 ptr 数组
    ls_bit64 *module_dir_lens;   // 目录长度数组
    ls_bit64 n_module_dirs;
    ls_bit64 cap_module_dirs;

    // ★ 2026-12-16（对齐 C 版 module.c:809+）：多文件模块（mf_part1.ls / mf_*.ls 合并）
    //   扫描到 <name>_*.ls 片段时允许同名模块，不报「defined in two files」
    ls_bit64 allow_merge;

    // ★ 2026-12-18（对齐 C 版 module.c:839 / main.c:741）：
    //   模块加载失败（找不到模块 / 缺 module 声明 / tokenize 失败 …）置 1，
    //   主流程据此返回 1（编译失败），不能吞掉错误继续生成产物。
    ls_bit64 load_failed;
}


// ============================================================
// Token SoA getter
// ============================================================
open ls_bit64 get_tok_kind:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_kind;
    return tk[i];
}
open ls_bit64 get_tok_line:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_line;
    return tk[i];
}
open ls_bit64 get_tok_col:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_col;
    return tk[i];
}
open ls_bit64 get_tok_int:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_int;
    return tk[i];
}
open ls_bit64 get_tok_str_ptr:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_str_ptr;
    return tk[i];
}
open ls_bit64 get_tok_str_len:(Parser *)p,i:(ls_bit64)i{
    ls_bit64 tk[] = p.tok_str_len;
    return tk[i];
}

// ============================================================
// 关键字识别
// ============================================================


ls_bool is_builtin_type_name:(ls_bit64)sp,len:(ls_bit64)len{
    ls_bit64 _hv1 = as_lit:"ls_bit8";
    or (str_eq:sp,len:len,lit:_hv1,lit_len:7){ return LS_TRUE; };
    ls_bit64 _hv2 = as_lit:"ls_bool";
    or (str_eq:sp,len:len,lit:_hv2,lit_len:7){ return LS_TRUE; };
    ls_bit64 _hv3 = as_lit:"ls_bit16";
    or (str_eq:sp,len:len,lit:_hv3,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv4 = as_lit:"ls_bit32";
    or (str_eq:sp,len:len,lit:_hv4,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv5 = as_lit:"ls_bit64";
    or (str_eq:sp,len:len,lit:_hv5,lit_len:8){ return LS_TRUE; };
    ls_bit64 _hv6 = as_lit:"ls_bit8_symbol";
    or (str_eq:sp,len:len,lit:_hv6,lit_len:14){ return LS_TRUE; };
    ls_bit64 _hv7 = as_lit:"ls_bit16_symbol";
    or (str_eq:sp,len:len,lit:_hv7,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv8 = as_lit:"ls_bit32_symbol";
    or (str_eq:sp,len:len,lit:_hv8,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv9 = as_lit:"ls_bit64_symbol";
    or (str_eq:sp,len:len,lit:_hv9,lit_len:15){ return LS_TRUE; };
    ls_bit64 _hv10 = as_lit:"ls_bit1_bit8_bit23";
    or (str_eq:sp,len:len,lit:_hv10,lit_len:18){ return LS_TRUE; };
    ls_bit64 _hv11 = as_lit:"ls_bit1_bit11_bit52";
    or (str_eq:sp,len:len,lit:_hv11,lit_len:19){ return LS_TRUE; };
    ls_bit64 _hv12 = as_lit:"ls_bit64_bit64";
    or (str_eq:sp,len:len,lit:_hv12,lit_len:14){ return LS_TRUE; };
    ls_bit64 _hv13 = as_lit:"ls_bit64_size";
    or (str_eq:sp,len:len,lit:_hv13,lit_len:13){ return LS_TRUE; };
    ls_bit64 _hv14 = as_lit:"ls_bit64_symbol_size";
    or (str_eq:sp,len:len,lit:_hv14,lit_len:20){ return LS_TRUE; };
    ls_bit64 _hv15 = as_lit:"ls_bit64_symbol_ptrdiff";
    or (str_eq:sp,len:len,lit:_hv15,lit_len:23){ return LS_TRUE; };
    ls_bit64 _hv16 = as_lit:"ls_bit64_uintptr";
    or (str_eq:sp,len:len,lit:_hv16,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv17 = as_lit:"ls_bit64_uint";
    or (str_eq:sp,len:len,lit:_hv17,lit_len:13){ return LS_TRUE; };   // S8.10 无符号 64 位
    ls_bit64 _hv18 = as_lit:"ls_bit64_symbol_intptr";
    or (str_eq:sp,len:len,lit:_hv18,lit_len:22){ return LS_TRUE; };
    ls_bit64 _hv19 = as_lit:"ls_bit128";
    or (str_eq:sp,len:len,lit:_hv19,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv20 = as_lit:"ls_bit128_symbol";
    or (str_eq:sp,len:len,lit:_hv20,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv21 = as_lit:"ls_bit256";
    or (str_eq:sp,len:len,lit:_hv21,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv22 = as_lit:"ls_bit256_symbol";
    or (str_eq:sp,len:len,lit:_hv22,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv23 = as_lit:"ls_bit512";
    or (str_eq:sp,len:len,lit:_hv23,lit_len:9){ return LS_TRUE; };
    ls_bit64 _hv24 = as_lit:"ls_bit512_symbol";
    or (str_eq:sp,len:len,lit:_hv24,lit_len:16){ return LS_TRUE; };
    ls_bit64 _hv25 = as_lit:"ls_bit64_bit64";
    or (str_eq:sp,len:len,lit:_hv25,lit_len:14){ return LS_TRUE; };
    return LS_FALSE;
}

// classify_word：根据标识符长度和内容分类
// 参数 n 是标识符长度（字符数），不是 TokenKind
// ============================================================
// 扩容
// ============================================================
// 把字符串字面量转成 ls_bit64 地址（用于需要 ls_bit64 形参的场合）
open ls_bit64 as_lit:(ls_bit8 *)s{
    ls_bit64 v = s;
    return v;
}

// 字符串字面量拷贝：把 src 字面量拷进 dst（ls_memcpy 的 src 形参是 ls_bit64，字面量需此包装）
open ls_bit64 put_str:(ls_bit64)dst,src:(ls_bit8 *)src,n:(ls_bit64)n{
    ls_bit64 sv = src;
    ls_memcpy:dst,src:sv,n:n;
    return 0;
}

open ls_mem * grow_arr:(ls_bit64 *)old,old_bytes:(ls_bit64)old_bytes,new_bytes:(ls_bit64)new_bytes{
    ls_bit64 *np = ls_alloc:new_bytes;
    or (old != 0){
        // ★ 不能用 np[i] = old[i]：old 是「指针参数」，索引取到的是地址而非值
        //   （GCC_ls_bin 对指针形参下标取值生成 address-of 的既有 bug）。
        //   改用 ls_memcpy 做字节拷贝。
        ls_bit64 ov = old;
        ls_bit64 nv = np;
        ls_memcpy:nv,src:ov,n:old_bytes;
    };
    return np;
}


// ============================================================
// ★ 2026-12-08 架构A：词法分析委托给 lexer_ls 模块
//   parser 不再自带 tokenize/scan_*/classify_word；
//   构造一个 Lexer（借用 parser 已分配的 tok 数组），调 lexer_ls 的 tokenize，
//   扫描完成后把结果（可能被 realloc 扩容的指针 + 计数 + 错误）回写 Parser。
// ============================================================
open ls_bit64 parser_tokenize:(Parser *)p{
    Lexer *lx = ls_alloc:256;

    lx.src       = p.src;
    lx.src_len   = p.src_len;
    lx.pos       = 0;
    lx.line      = 1;
    lx.col       = 1;

    // 借用 parser 已分配的 token SoA 数组（避免二次分配）
    lx.tok_kind    = p.tok_kind;
    lx.tok_offset  = p.tok_offset;
    lx.tok_line    = p.tok_line;
    lx.tok_col     = p.tok_col;
    lx.tok_int     = p.tok_int;
    lx.tok_str_ptr = p.tok_str_ptr;
    lx.tok_str_len = p.tok_str_len;
    lx.tok_count   = 0;
    lx.tok_cap     = p.tok_cap;
    lx.status      = 0;

    tokenize:lx;

    // 回写（ensure_cap 里的 realloc 可能换了指针）
    p.tok_kind    = lx.tok_kind;
    p.tok_offset  = lx.tok_offset;
    p.tok_line    = lx.tok_line;
    p.tok_col     = lx.tok_col;
    p.tok_int     = lx.tok_int;
    p.tok_str_ptr = lx.tok_str_ptr;
    p.tok_str_len = lx.tok_str_len;
    p.tok_count   = lx.tok_count;
    p.tok_cap     = lx.tok_cap;
    p.status      = lx.status;
    p.err_line    = lx.err_line;
    p.err_col     = lx.err_col;
    p.err_msg_ptr = lx.err_msg_ptr;
    p.err_msg_len = lx.err_msg_len;
    return 0;
}


// ============================================================
// 错误
// ============================================================
ls_bit64 set_error:(Parser *)p,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit8 *)msg_ptr,msg_len:(ls_bit64)msg_len{
    ls_bit64 mp = msg_ptr;
    or (p.status != 0){ return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = mp;
    p.err_msg_len = ls_strlen:mp;
    p.status = 1;
    return 0;
}

// ===== v2.0 hint（sync_v2_hint.py）=====
// v2.0：带「正确写法示例」的报错（C 版 set_error_ex 的 .ls 实现）
//   msg / hint 都是 (ptr, len)；len 传 0 表示「没有 hint」
//   ⚠️ 只在 status == 0 时生效（与 set_error 一致：只记第一个错误）
open ls_bit64 set_error_ex:(Parser *)p,line:(ls_bit64)line,col:(ls_bit64)col,msg_ptr:(ls_bit8 *)msg_ptr,msg_len:(ls_bit64)msg_len,hint_ptr:(ls_bit64)hint_ptr,hint_len:(ls_bit64)hint_len{
    ls_bit64 mp = msg_ptr;
    ls_bit64 hp = hint_ptr;
    or (p.status != 0){ return 0; };
    p.err_line = line;
    p.err_col = col;
    p.err_msg_ptr = mp;
    p.err_msg_len = msg_len;
    p.err_hint_ptr = hp;
    p.err_hint_len = hint_len;
    p.status = 1;
    return 0;
}

/* ★ 2026-12-13：-error=N 对齐 C 版。
   注：C 版 parse 层实际「报第一条即停」（实测 C 版对多个顶层错误也只显示 1 条），
   sema 层才是多错主战场（main.ls 打印处按 opts.max_errors 截断）。
   parse 层这里只需提供接口给 main 调用；parse 不累计多条，故 error_count 返回 0/1。 */
open ls_bit64 ls_parser_set_max_errors:(Parser *)p,max_err:(ls_bit64)max_err{
    return 0;
}
open ls_bit64 ls_parser_error_count:(Parser *)p{
    or (p.status != 0){ return 1; };
    return 0;
}

// ============================================================
// AST 扩容
// ============================================================
ls_bit64 ast_ensure_cap:(Parser *)p{
    or (p.ast_count < p.ast_cap){ return 0; };
    ls_bit64 ncap = p.ast_cap * 2;
    ls_bit64 old_bytes = p.ast_cap * 8;
    ls_bit64 nbytes = ncap * 8;

    p.ast_kind       = grow_arr:(p.ast_kind),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_line       = grow_arr:(p.ast_line),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_col        = grow_arr:(p.ast_col),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_name_ptr   = grow_arr:(p.ast_name_ptr),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_name_len   = grow_arr:(p.ast_name_len),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child1     = grow_arr:(p.ast_child1),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child2     = grow_arr:(p.ast_child2),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child3     = grow_arr:(p.ast_child3),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child4     = grow_arr:(p.ast_child4),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_child5     = grow_arr:(p.ast_child5),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_int        = grow_arr:(p.ast_int),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_op         = grow_arr:(p.ast_op),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_flags      = grow_arr:(p.ast_flags),old_bytes:old_bytes,new_bytes:nbytes;

    p.ast_children_start = grow_arr:(p.ast_children_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_children_count = grow_arr:(p.ast_children_count),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_children_cap_per = grow_arr:(p.ast_children_cap_per),old_bytes:old_bytes,new_bytes:nbytes;

    p.ast_array_dims_start = grow_arr:(p.ast_array_dims_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_n_dims = grow_arr:(p.ast_n_dims),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_array_size = grow_arr:(p.ast_array_size),old_bytes:old_bytes,new_bytes:nbytes;

    p.func_req_start = grow_arr:(p.func_req_start),old_bytes:old_bytes,new_bytes:nbytes;
    p.func_req_count = grow_arr:(p.func_req_count),old_bytes:old_bytes,new_bytes:nbytes;
    p.ast_cap = ncap;
    return 0;
}

// ============================================================
// AST 节点创建 / 填充
// ============================================================
open ls_bit64 ast_new:(Parser *)p,kind:(ls_bit64)kind,line:(ls_bit64)line,col:(ls_bit64)col{
    ast_ensure_cap:p;
    ls_bit64 kv = kind;
    ls_bit64 id = p.ast_count;
    ls_bit64 ak[] = p.ast_kind;
    ls_bit64 al[] = p.ast_line;
    ls_bit64 ac[] = p.ast_col;
    ls_bit64 anp[] = p.ast_name_ptr;
    ls_bit64 anl[] = p.ast_name_len;
    ls_bit64 a1[] = p.ast_child1;
    ls_bit64 a2[] = p.ast_child2;
    ls_bit64 a3[] = p.ast_child3;
    ls_bit64 a4[] = p.ast_child4;
    ls_bit64 a5[] = p.ast_child5;
    ls_bit64 ai[] = p.ast_int;
    ls_bit64 ao[] = p.ast_op;
    ls_bit64 af[] = p.ast_flags;
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    ls_bit64 acp[] = p.ast_children_cap_per;

    ak[id] = kv;
    al[id] = line;
    ac[id] = col;
    anp[id] = 0;
    anl[id] = 0;
    a1[id] = 0;
    a2[id] = 0;
    a3[id] = 0;
    a4[id] = 0;
    a5[id] = 0;
    ai[id] = 0;
    ao[id] = 0;
    af[id] = 0;

    acs[id] = 0;
    acc[id] = 0;
    acp[id] = 0;

    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 ands[] = p.ast_n_dims;
    ls_bit64 asz[] = p.ast_array_size;
    aads[id] = 0;
    ands[id] = 0;
    asz[id] = 0;


    ls_bit64 frs[] = p.func_req_start;
    ls_bit64 frc[] = p.func_req_count;
    frs[id] = 0;
    frc[id] = 0;

    p.ast_count = id + 1;
    return id;
}

ls_bit64 ast_set_name:(Parser *)p,id:(ls_bit64)id,ptr:(ls_bit64)ptr,len:(ls_bit64)len{
    ls_bit64 pv = ptr;
    ls_bit64 anp[] = p.ast_name_ptr;
    ls_bit64 anl[] = p.ast_name_len;
    anp[id] = pv;
    anl[id] = len;
    return 0;
}
open ls_bit64 ast_set_int:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 ai[] = p.ast_int;
    ai[id] = v;
    return 0;
}
ls_bit64 ast_set_op:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 vv = v;
    ls_bit64 ao[] = p.ast_op;
    ao[id] = vv;
    return 0;
}
open ls_bit64 ast_set_flags:(Parser *)p,id:(ls_bit64)id,v:(ls_bit64)v{
    ls_bit64 af[] = p.ast_flags;
    af[id] = v;
    return 0;
}
// ============================================================
// AST 数组维度读写
// ============================================================

// 设置节点第 k 维大小（k = 0..7）
// 如果块未分配，分配 64 字节并清零
ls_bit64 ast_set_array_dim:(Parser *)p,id:(ls_bit64)id,k:(ls_bit64)k,v:(ls_bit64)v{
    or (k < 0 || k >= 8){ return 0; };

    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 block = aads[id];
    or (block == 0){
        ls_mem *np = ls_alloc:64;
        block = np;
        aads[id] = block;
        // 初始化 8 个 0
        ls_bit64 barr[] = block;
        ls_bit64 i = 0;
        loop (; i < 8 ; i = i + 1 ;0;) {
            barr[i] = 0;
        };
    };

    ls_bit64 barr_2[] = block;
    barr_2[k] = v;
    return 0;
}

// 设置维度数
ls_bit64 ast_set_n_dims:(Parser *)p,id:(ls_bit64)id,n:(ls_bit64)n{
    ls_bit64 ands[] = p.ast_n_dims;
    ands[id] = n;
    return 0;
}

// 设置 array_size（各维乘积）
ls_bit64 ast_set_array_size:(Parser *)p,id:(ls_bit64)id,sz:(ls_bit64)sz{
    ls_bit64 asz[] = p.ast_array_size;
    asz[id] = sz;
    return 0;
}

// 读维度数
open ls_bit64_size ast_get_n_dims:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 ands[] = p.ast_n_dims;
    return ands[id];
}

// 读第 k 维大小
open ls_bit64_size ast_get_array_dim:(Parser *)p,id:(ls_bit64)id,k:(ls_bit64)k{
    or (k < 0 || k >= 8){ return 0; };
    ls_bit64 aads[] = p.ast_array_dims_start;
    ls_bit64 block = aads[id];
    or (block == 0){ return 0; };
    ls_bit64 barr[] = block;
    return barr[k];
}

// 读 array_size
open ls_bit64_size ast_get_array_size:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 asz[] = p.ast_array_size;
    return asz[id];
}

// 设置节点的数组维度：
//   n_dims：维度数（0 = 非数组，1-8）
//   dims[]：各维大小
//   array_size：各维乘积
ls_bit64 ast_set_array_dims:(Parser *)p,id:(ls_bit64)id,n_dims:(ls_bit64)n_dims,dims:(ls_bit64 *)dims,array_size:(ls_bit64)array_size{
    or (n_dims < 0 || n_dims > 8){ return 0; };

    or (n_dims == 0){
        // 非数组：不分配块
        ls_bit64 aads[] = p.ast_array_dims_start;
        ls_bit64 ands[] = p.ast_n_dims;
        ls_bit64 asz[] = p.ast_array_size;
        aads[id] = 0;
        ands[id] = 0;
        asz[id] = 0;
        return 0;
    };

    // 分配 8 * 8 字节块
    ls_mem *np = ls_alloc:64;
    ls_bit64 block[] = np;
    ls_bit64 i = 0;
    loop (; i < 8 ; i = i + 1 ;0;) {
        ls_bit64 v = 0;
        or (i < n_dims){
            ls_bit64 dims_i[] = dims;
            v = dims_i[i];
        };
        block[i] = v;
    };

    ls_bit64 aads_e[] = p.ast_array_dims_start;
    ls_bit64 ands_e[] = p.ast_n_dims;
    ls_bit64 asz_e[] = p.ast_array_size;
    aads_e[id] = block;
    ands_e[id] = n_dims;
    asz_e[id] = array_size;
    return 0;
}


open ls_bit64 ast_set_child1:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a1[] = p.ast_child1;
    a1[id] = c;
    return 0;
}
open ls_bit64 ast_set_child2:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a2[] = p.ast_child2;
    a2[id] = c;
    return 0;
}
open ls_bit64 ast_set_child3:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a3[] = p.ast_child3;
    a3[id] = c;
    return 0;
}
open ls_bit64 ast_set_child4:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a4[] = p.ast_child4;
    a4[id] = c;
    return 0;
}
open ls_bit64 get_ast_child3:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child3;
    return a[id];
}
open ls_bit64 get_ast_child4:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child4;
    return a[id];
}
open ls_bit64 ast_set_child5:(Parser *)p,id:(ls_bit64)id,c:(ls_bit64)c{
    ls_bit64 a5[] = p.ast_child5;
    a5[id] = c;
    return 0;
}
open ls_bit64 get_ast_child5:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child5;
    return a[id];
}
open ls_bit64 ast_add_child:(Parser *)p,id:(ls_bit64)id,child:(ls_bit64)child{
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    ls_bit64 acp[] = p.ast_children_cap_per;

    or (acp[id] == 0){
        ls_mem *np = ls_alloc:64;
        acs[id] = np;
        acp[id] = 8;
    };

    or (acc[id] >= acp[id]){
        ls_bit64 new_cap = acp[id] * 2;
        ls_bit64 np2 = ls_alloc:(new_cap * 8);
        ls_memcpy:np2,src:(acs[id]),n:(acc[id] * 8);
        acs[id] = np2;
        acp[id] = new_cap;
    };

    ls_bit64 ptr[] = acs[id];
    ptr[acc[id]] = child;
    acc[id] = acc[id] + 1;
    return 0;
}

open ls_bit64 ast_child:(Parser *)p,id:(ls_bit64)id,i:(ls_bit64)i{
    ls_bit64 acs[] = p.ast_children_start;
    ls_bit64 acc[] = p.ast_children_count;
    or (i >= acc[id]){ return 0; };
    ls_bit64 ptr[] = acs[id];
    return ptr[i];
}
open ls_bit64_size ast_child_count:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 acc[] = p.ast_children_count;
    return acc[id];
}

// ============================================================
// AST getter
// ============================================================
open ls_bit64 get_ast_kind:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_kind;
    return a[id];
}
open ls_bit64 get_ast_name_ptr:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_name_ptr;
    return a[id];
}
open ls_bit64_size get_ast_name_len:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_name_len;
    return a[id];
}
open ls_bit64 get_ast_child1:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child1;
    return a[id];
}
open ls_bit64 get_ast_child2:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_child2;
    return a[id];
}
open ls_bit64 get_ast_int:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_int;
    return a[id];
}
open ls_bit64 get_ast_op:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_op;
    return a[id];
}
open ls_bit64 get_ast_flags:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 a[] = p.ast_flags;
    return a[id];
}

// ============================================================
// Token 当前 / 前进
// ============================================================
open ls_bit64 cur_kind:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return TOK_EOF; };
    return get_tok_kind:p,i:(p.tok_pos);
}
open ls_bit64 cur_line:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_line:p,i:(p.tok_pos);
}
open ls_bit64 cur_col:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_col:p,i:(p.tok_pos);
}
ls_bit64 cur_int:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_int:p,i:(p.tok_pos);
}
ls_bit64 cur_str_ptr:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };

    return get_tok_str_ptr:p,i:(p.tok_pos);
}
ls_bit64_size cur_str_len:(Parser *)p{
    or (p.tok_pos >= p.tok_count){ return 0; };
    return get_tok_str_len:p,i:(p.tok_pos);
}
open ls_bit64 peek_kind:(Parser *)p,off:(ls_bit64)off{
    ls_bit64 idx = p.tok_pos + off;
    or (idx >= p.tok_count){ return TOK_EOF; };
    return get_tok_kind:p,i:idx;
}
// 模块级变量声明判定（对齐 C 版 parser.c peek_is_var_decl，2026-12-08 从 sema 归位）
open ls_bool peek_is_var_decl:(Parser *)p{
    ls_bit64 k1 = peek_kind:p,off:1;
    or (k1 == TOK_STAR) {
        ls_bit64 off = 1;
        loop (; (peek_kind:p,off:off) == TOK_STAR ; ; ;) { off = off + 1; };
        ls_bit64 nmk = peek_kind:p,off:off;
        or (nmk == TOK_IDENT) {
            ls_bit64 sfx = peek_kind:p,off:(off + 1);
            or (sfx == TOK_LBRACKET || sfx == TOK_ASSIGN || sfx == TOK_SEMI || sfx == TOK_COMMA) {
                return LS_TRUE;
            };
        };
        return LS_FALSE;
    };
    or (k1 != TOK_IDENT) { return LS_FALSE; };
    ls_bit64 after = peek_kind:p,off:2;
    or (after == TOK_LPAREN) { return LS_FALSE; };
    or (after == TOK_LBRACKET) { return LS_TRUE; };
    or (after == TOK_ASSIGN) { return LS_TRUE; };
    or (after == TOK_SEMI) { return LS_TRUE; };
    or (after == TOK_COMMA) { return LS_TRUE; };
    return LS_FALSE;
}

// token 是否算术/比较/位运算符（2026-12-08 从 sema 归位，原名 sema_tok_is_arith）
open ls_bool tok_is_arith:(ls_bit64)k{
    or (k == TOK_PLUS) { return LS_TRUE; }
    or (k == TOK_MINUS) { return LS_TRUE; }
    or (k == TOK_STAR) { return LS_TRUE; }
    or (k == TOK_SLASH) { return LS_TRUE; }
    or (k == TOK_PERCENT) { return LS_TRUE; }
    or (k == TOK_EQ) { return LS_TRUE; }
    or (k == TOK_NE) { return LS_TRUE; }
    or (k == TOK_LT) { return LS_TRUE; }
    or (k == TOK_GT) { return LS_TRUE; }
    or (k == TOK_LE) { return LS_TRUE; }
    or (k == TOK_GE) { return LS_TRUE; }
    or (k == TOK_AMP) { return LS_TRUE; }
    or (k == TOK_PIPE) { return LS_TRUE; }
    or (k == TOK_CARET) { return LS_TRUE; }
    or (k == TOK_SHL) { return LS_TRUE; }
    or (k == TOK_SHR) { return LS_TRUE; };
    return LS_FALSE;
}

open ls_bit64 advance:(Parser *)p{
    or (p.tok_pos < p.tok_count){ p.tok_pos = p.tok_pos + 1; };
    return 0;
}
open ls_bit64 expect:(Parser *)p,kind:(ls_bit64)kind,msg:(ls_bit8 *)msg,msglen:(ls_bit64)msglen{
    ls_bit64 msgv = msg;
    ls_bit64 kindv = kind;
    or ((cur_kind:p)!= kind){
        ls_bit64 _hv26 = cur_line:p;
        ls_bit64 _hv27 = cur_col:p;
        set_error:p,line:_hv26,col:_hv27,msg_ptr:msg,msg_len:msglen;
        return 0;
    };
    advance:p;
    return 1;
}

// ============================================================
// 表达式解析（前置声明）
// ============================================================
ls_bit64 parse_assignment:(Parser *)p;
ls_bit64 parse_logic_or:(Parser *)p;
ls_bit64 parse_logic_and:(Parser *)p;
ls_bit64 parse_bit_or:(Parser *)p;
ls_bit64 parse_bit_xor:(Parser *)p;
ls_bit64 parse_bit_and:(Parser *)p;
ls_bit64 parse_equality:(Parser *)p;
ls_bit64 parse_comparison:(Parser *)p;
ls_bit64 parse_shift:(Parser *)p;
ls_bit64 parse_additive:(Parser *)p;
ls_bit64 parse_multiplicative:(Parser *)p;
ls_bit64 parse_unary:(Parser *)p;
ls_bit64 parse_postfix:(Parser *)p;
ls_bit64 parse_primary:(Parser *)p;

// ============================================================
// ★ 2026-12-14（伪函数）：识别 FALSE_FUNC_ 前缀的函数实现，按前缀细分两路。
//   FALSE_FUNC_ASSEMBLER_* = 后汇编分支：函数体是汇编块，逐条语句是反引号
//     `...` 汇编串（AST_EXPR_STMT(AST_STRING_LIT)）；这里拼进 func.assembler_text_len
//     （借 ast_int 字段存总字节数；文本按语句顺序由 codegen 后期从 body 读取落 .s）。
//     含非汇编语句 → 报错。
//   FALSE_FUNC_*（其余） = 普通伪函数：置位后走独立编译判断（空体）。
//   对齐 C 版 parser_note_false_func / parser_mark_false_funcs。
// ============================================================
// ★ 2026-12-14 伪函数识别前置声明（实现见 parse_primary 之后）
ls_bit64 parser_note_false_func:(Parser *)p,fn:(ls_bit64)fn,suppress_msg:(ls_bit64)suppress_msg;
ls_bit64 parser_mark_false_funcs:(Parser *)p,mid:(ls_bit64)mid,suppress_msg:(ls_bit64)suppress_msg;
ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id;

// ★ 2026-12-20（对齐 C 版 parser.c:3877 is_assembler_instr_stmt）：
//   「指令伪函数调用」判定：语句是 AST_CALL，被调名 IDENT 是助记符/伪指令(含 mem)。
//   C 版把助记符表写在函数内 static 数组里；自举版没有数组初始化列表，
//   所以用 as_lit + 逐字节比对的一串 or 链，语义与 C 版表一致。
ls_bit64 is_mnemonic_name:(ls_bit64)nm_ptr,mlen:(ls_bit64)mlen{
    or (mlen < 2){ return 0; };
    ls_bit64 _m1 = as_lit:"mov";
    ls_bit64 _eq1 = str_eq:nm_ptr,len:3,lit:_m1,lit_len:3;
    or (mlen == 3 && _eq1 == 1){ return 1; };
    ls_bit64 _m2 = as_lit:"movq";
    ls_bit64 _eq2 = str_eq:nm_ptr,len:4,lit:_m2,lit_len:4;
    or (mlen == 4 && _eq2 == 1){ return 1; };
    ls_bit64 _m3 = as_lit:"movl";
    ls_bit64 _eq3 = str_eq:nm_ptr,len:4,lit:_m3,lit_len:4;
    or (mlen == 4 && _eq3 == 1){ return 1; };
    ls_bit64 _m4 = as_lit:"movw";
    ls_bit64 _eq4 = str_eq:nm_ptr,len:4,lit:_m4,lit_len:4;
    or (mlen == 4 && _eq4 == 1){ return 1; };
    ls_bit64 _m5 = as_lit:"movb";
    ls_bit64 _eq5 = str_eq:nm_ptr,len:4,lit:_m5,lit_len:4;
    or (mlen == 4 && _eq5 == 1){ return 1; };
    ls_bit64 _m6 = as_lit:"movabs";
    ls_bit64 _eq6 = str_eq:nm_ptr,len:6,lit:_m6,lit_len:6;
    or (mlen == 6 && _eq6 == 1){ return 1; };
    ls_bit64 _m7 = as_lit:"movzbq";
    ls_bit64 _eq7 = str_eq:nm_ptr,len:6,lit:_m7,lit_len:6;
    or (mlen == 6 && _eq7 == 1){ return 1; };
    ls_bit64 _m8 = as_lit:"movzbl";
    ls_bit64 _eq8 = str_eq:nm_ptr,len:6,lit:_m8,lit_len:6;
    or (mlen == 6 && _eq8 == 1){ return 1; };
    ls_bit64 _m9 = as_lit:"movzbw";
    ls_bit64 _eq9 = str_eq:nm_ptr,len:6,lit:_m9,lit_len:6;
    or (mlen == 6 && _eq9 == 1){ return 1; };
    ls_bit64 _m10 = as_lit:"movzwq";
    ls_bit64 _eq10 = str_eq:nm_ptr,len:6,lit:_m10,lit_len:6;
    or (mlen == 6 && _eq10 == 1){ return 1; };
    ls_bit64 _m11 = as_lit:"movzwl";
    ls_bit64 _eq11 = str_eq:nm_ptr,len:6,lit:_m11,lit_len:6;
    or (mlen == 6 && _eq11 == 1){ return 1; };
    ls_bit64 _m12 = as_lit:"movsbq";
    ls_bit64 _eq12 = str_eq:nm_ptr,len:6,lit:_m12,lit_len:6;
    or (mlen == 6 && _eq12 == 1){ return 1; };
    ls_bit64 _m13 = as_lit:"movsbl";
    ls_bit64 _eq13 = str_eq:nm_ptr,len:6,lit:_m13,lit_len:6;
    or (mlen == 6 && _eq13 == 1){ return 1; };
    ls_bit64 _m14 = as_lit:"movsbw";
    ls_bit64 _eq14 = str_eq:nm_ptr,len:6,lit:_m14,lit_len:6;
    or (mlen == 6 && _eq14 == 1){ return 1; };
    ls_bit64 _m15 = as_lit:"movswq";
    ls_bit64 _eq15 = str_eq:nm_ptr,len:6,lit:_m15,lit_len:6;
    or (mlen == 6 && _eq15 == 1){ return 1; };
    ls_bit64 _m16 = as_lit:"movswl";
    ls_bit64 _eq16 = str_eq:nm_ptr,len:6,lit:_m16,lit_len:6;
    or (mlen == 6 && _eq16 == 1){ return 1; };
    ls_bit64 _m17 = as_lit:"movslq";
    ls_bit64 _eq17 = str_eq:nm_ptr,len:6,lit:_m17,lit_len:6;
    or (mlen == 6 && _eq17 == 1){ return 1; };
    ls_bit64 _m18 = as_lit:"add";
    ls_bit64 _eq18 = str_eq:nm_ptr,len:3,lit:_m18,lit_len:3;
    or (mlen == 3 && _eq18 == 1){ return 1; };
    ls_bit64 _m19 = as_lit:"addq";
    ls_bit64 _eq19 = str_eq:nm_ptr,len:4,lit:_m19,lit_len:4;
    or (mlen == 4 && _eq19 == 1){ return 1; };
    ls_bit64 _m20 = as_lit:"addl";
    ls_bit64 _eq20 = str_eq:nm_ptr,len:4,lit:_m20,lit_len:4;
    or (mlen == 4 && _eq20 == 1){ return 1; };
    ls_bit64 _m21 = as_lit:"sub";
    ls_bit64 _eq21 = str_eq:nm_ptr,len:3,lit:_m21,lit_len:3;
    or (mlen == 3 && _eq21 == 1){ return 1; };
    ls_bit64 _m22 = as_lit:"subq";
    ls_bit64 _eq22 = str_eq:nm_ptr,len:4,lit:_m22,lit_len:4;
    or (mlen == 4 && _eq22 == 1){ return 1; };
    ls_bit64 _m23 = as_lit:"subl";
    ls_bit64 _eq23 = str_eq:nm_ptr,len:4,lit:_m23,lit_len:4;
    or (mlen == 4 && _eq23 == 1){ return 1; };
    ls_bit64 _m24 = as_lit:"and";
    ls_bit64 _eq24 = str_eq:nm_ptr,len:3,lit:_m24,lit_len:3;
    or (mlen == 3 && _eq24 == 1){ return 1; };
    ls_bit64 _m25 = as_lit:"andq";
    ls_bit64 _eq25 = str_eq:nm_ptr,len:4,lit:_m25,lit_len:4;
    or (mlen == 4 && _eq25 == 1){ return 1; };
    ls_bit64 _m26 = as_lit:"andl";
    ls_bit64 _eq26 = str_eq:nm_ptr,len:4,lit:_m26,lit_len:4;
    or (mlen == 4 && _eq26 == 1){ return 1; };
    ls_bit64 _m27 = as_lit:"or";
    ls_bit64 _eq27 = str_eq:nm_ptr,len:2,lit:_m27,lit_len:2;
    or (mlen == 2 && _eq27 == 1){ return 1; };
    ls_bit64 _m28 = as_lit:"orq";
    ls_bit64 _eq28 = str_eq:nm_ptr,len:3,lit:_m28,lit_len:3;
    or (mlen == 3 && _eq28 == 1){ return 1; };
    ls_bit64 _m29 = as_lit:"orl";
    ls_bit64 _eq29 = str_eq:nm_ptr,len:3,lit:_m29,lit_len:3;
    or (mlen == 3 && _eq29 == 1){ return 1; };
    ls_bit64 _m30 = as_lit:"xor";
    ls_bit64 _eq30 = str_eq:nm_ptr,len:3,lit:_m30,lit_len:3;
    or (mlen == 3 && _eq30 == 1){ return 1; };
    ls_bit64 _m31 = as_lit:"xorq";
    ls_bit64 _eq31 = str_eq:nm_ptr,len:4,lit:_m31,lit_len:4;
    or (mlen == 4 && _eq31 == 1){ return 1; };
    ls_bit64 _m32 = as_lit:"xorl";
    ls_bit64 _eq32 = str_eq:nm_ptr,len:4,lit:_m32,lit_len:4;
    or (mlen == 4 && _eq32 == 1){ return 1; };
    ls_bit64 _m33 = as_lit:"imul";
    ls_bit64 _eq33 = str_eq:nm_ptr,len:4,lit:_m33,lit_len:4;
    or (mlen == 4 && _eq33 == 1){ return 1; };
    ls_bit64 _m34 = as_lit:"imulq";
    ls_bit64 _eq34 = str_eq:nm_ptr,len:5,lit:_m34,lit_len:5;
    or (mlen == 5 && _eq34 == 1){ return 1; };
    ls_bit64 _m35 = as_lit:"mul";
    ls_bit64 _eq35 = str_eq:nm_ptr,len:3,lit:_m35,lit_len:3;
    or (mlen == 3 && _eq35 == 1){ return 1; };
    ls_bit64 _m36 = as_lit:"mulq";
    ls_bit64 _eq36 = str_eq:nm_ptr,len:4,lit:_m36,lit_len:4;
    or (mlen == 4 && _eq36 == 1){ return 1; };
    ls_bit64 _m37 = as_lit:"neg";
    ls_bit64 _eq37 = str_eq:nm_ptr,len:3,lit:_m37,lit_len:3;
    or (mlen == 3 && _eq37 == 1){ return 1; };
    ls_bit64 _m38 = as_lit:"negq";
    ls_bit64 _eq38 = str_eq:nm_ptr,len:4,lit:_m38,lit_len:4;
    or (mlen == 4 && _eq38 == 1){ return 1; };
    ls_bit64 _m39 = as_lit:"not";
    ls_bit64 _eq39 = str_eq:nm_ptr,len:3,lit:_m39,lit_len:3;
    or (mlen == 3 && _eq39 == 1){ return 1; };
    ls_bit64 _m40 = as_lit:"notq";
    ls_bit64 _eq40 = str_eq:nm_ptr,len:4,lit:_m40,lit_len:4;
    or (mlen == 4 && _eq40 == 1){ return 1; };
    ls_bit64 _m41 = as_lit:"inc";
    ls_bit64 _eq41 = str_eq:nm_ptr,len:3,lit:_m41,lit_len:3;
    or (mlen == 3 && _eq41 == 1){ return 1; };
    ls_bit64 _m42 = as_lit:"incq";
    ls_bit64 _eq42 = str_eq:nm_ptr,len:4,lit:_m42,lit_len:4;
    or (mlen == 4 && _eq42 == 1){ return 1; };
    ls_bit64 _m43 = as_lit:"dec";
    ls_bit64 _eq43 = str_eq:nm_ptr,len:3,lit:_m43,lit_len:3;
    or (mlen == 3 && _eq43 == 1){ return 1; };
    ls_bit64 _m44 = as_lit:"decq";
    ls_bit64 _eq44 = str_eq:nm_ptr,len:4,lit:_m44,lit_len:4;
    or (mlen == 4 && _eq44 == 1){ return 1; };
    ls_bit64 _m45 = as_lit:"idiv";
    ls_bit64 _eq45 = str_eq:nm_ptr,len:4,lit:_m45,lit_len:4;
    or (mlen == 4 && _eq45 == 1){ return 1; };
    ls_bit64 _m46 = as_lit:"idivq";
    ls_bit64 _eq46 = str_eq:nm_ptr,len:5,lit:_m46,lit_len:5;
    or (mlen == 5 && _eq46 == 1){ return 1; };
    ls_bit64 _m47 = as_lit:"div";
    ls_bit64 _eq47 = str_eq:nm_ptr,len:3,lit:_m47,lit_len:3;
    or (mlen == 3 && _eq47 == 1){ return 1; };
    ls_bit64 _m48 = as_lit:"divq";
    ls_bit64 _eq48 = str_eq:nm_ptr,len:4,lit:_m48,lit_len:4;
    or (mlen == 4 && _eq48 == 1){ return 1; };
    ls_bit64 _m49 = as_lit:"shl";
    ls_bit64 _eq49 = str_eq:nm_ptr,len:3,lit:_m49,lit_len:3;
    or (mlen == 3 && _eq49 == 1){ return 1; };
    ls_bit64 _m50 = as_lit:"shlq";
    ls_bit64 _eq50 = str_eq:nm_ptr,len:4,lit:_m50,lit_len:4;
    or (mlen == 4 && _eq50 == 1){ return 1; };
    ls_bit64 _m51 = as_lit:"shll";
    ls_bit64 _eq51 = str_eq:nm_ptr,len:4,lit:_m51,lit_len:4;
    or (mlen == 4 && _eq51 == 1){ return 1; };
    ls_bit64 _m52 = as_lit:"shr";
    ls_bit64 _eq52 = str_eq:nm_ptr,len:3,lit:_m52,lit_len:3;
    or (mlen == 3 && _eq52 == 1){ return 1; };
    ls_bit64 _m53 = as_lit:"shrq";
    ls_bit64 _eq53 = str_eq:nm_ptr,len:4,lit:_m53,lit_len:4;
    or (mlen == 4 && _eq53 == 1){ return 1; };
    ls_bit64 _m54 = as_lit:"shrl";
    ls_bit64 _eq54 = str_eq:nm_ptr,len:4,lit:_m54,lit_len:4;
    or (mlen == 4 && _eq54 == 1){ return 1; };
    ls_bit64 _m55 = as_lit:"sar";
    ls_bit64 _eq55 = str_eq:nm_ptr,len:3,lit:_m55,lit_len:3;
    or (mlen == 3 && _eq55 == 1){ return 1; };
    ls_bit64 _m56 = as_lit:"sarq";
    ls_bit64 _eq56 = str_eq:nm_ptr,len:4,lit:_m56,lit_len:4;
    or (mlen == 4 && _eq56 == 1){ return 1; };
    ls_bit64 _m57 = as_lit:"sarl";
    ls_bit64 _eq57 = str_eq:nm_ptr,len:4,lit:_m57,lit_len:4;
    or (mlen == 4 && _eq57 == 1){ return 1; };
    ls_bit64 _m58 = as_lit:"sal";
    ls_bit64 _eq58 = str_eq:nm_ptr,len:3,lit:_m58,lit_len:3;
    or (mlen == 3 && _eq58 == 1){ return 1; };
    ls_bit64 _m59 = as_lit:"salq";
    ls_bit64 _eq59 = str_eq:nm_ptr,len:4,lit:_m59,lit_len:4;
    or (mlen == 4 && _eq59 == 1){ return 1; };
    ls_bit64 _m60 = as_lit:"cmp";
    ls_bit64 _eq60 = str_eq:nm_ptr,len:3,lit:_m60,lit_len:3;
    or (mlen == 3 && _eq60 == 1){ return 1; };
    ls_bit64 _m61 = as_lit:"cmpq";
    ls_bit64 _eq61 = str_eq:nm_ptr,len:4,lit:_m61,lit_len:4;
    or (mlen == 4 && _eq61 == 1){ return 1; };
    ls_bit64 _m62 = as_lit:"cmpl";
    ls_bit64 _eq62 = str_eq:nm_ptr,len:4,lit:_m62,lit_len:4;
    or (mlen == 4 && _eq62 == 1){ return 1; };
    ls_bit64 _m63 = as_lit:"cmpw";
    ls_bit64 _eq63 = str_eq:nm_ptr,len:4,lit:_m63,lit_len:4;
    or (mlen == 4 && _eq63 == 1){ return 1; };
    ls_bit64 _m64 = as_lit:"cmpb";
    ls_bit64 _eq64 = str_eq:nm_ptr,len:4,lit:_m64,lit_len:4;
    or (mlen == 4 && _eq64 == 1){ return 1; };
    ls_bit64 _m65 = as_lit:"test";
    ls_bit64 _eq65 = str_eq:nm_ptr,len:4,lit:_m65,lit_len:4;
    or (mlen == 4 && _eq65 == 1){ return 1; };
    ls_bit64 _m66 = as_lit:"testq";
    ls_bit64 _eq66 = str_eq:nm_ptr,len:5,lit:_m66,lit_len:5;
    or (mlen == 5 && _eq66 == 1){ return 1; };
    ls_bit64 _m67 = as_lit:"testl";
    ls_bit64 _eq67 = str_eq:nm_ptr,len:5,lit:_m67,lit_len:5;
    or (mlen == 5 && _eq67 == 1){ return 1; };
    ls_bit64 _m68 = as_lit:"testw";
    ls_bit64 _eq68 = str_eq:nm_ptr,len:5,lit:_m68,lit_len:5;
    or (mlen == 5 && _eq68 == 1){ return 1; };
    ls_bit64 _m69 = as_lit:"testb";
    ls_bit64 _eq69 = str_eq:nm_ptr,len:5,lit:_m69,lit_len:5;
    or (mlen == 5 && _eq69 == 1){ return 1; };
    ls_bit64 _m70 = as_lit:"seta";
    ls_bit64 _eq70 = str_eq:nm_ptr,len:4,lit:_m70,lit_len:4;
    or (mlen == 4 && _eq70 == 1){ return 1; };
    ls_bit64 _m71 = as_lit:"setae";
    ls_bit64 _eq71 = str_eq:nm_ptr,len:5,lit:_m71,lit_len:5;
    or (mlen == 5 && _eq71 == 1){ return 1; };
    ls_bit64 _m72 = as_lit:"setb";
    ls_bit64 _eq72 = str_eq:nm_ptr,len:4,lit:_m72,lit_len:4;
    or (mlen == 4 && _eq72 == 1){ return 1; };
    ls_bit64 _m73 = as_lit:"setbe";
    ls_bit64 _eq73 = str_eq:nm_ptr,len:5,lit:_m73,lit_len:5;
    or (mlen == 5 && _eq73 == 1){ return 1; };
    ls_bit64 _m74 = as_lit:"setg";
    ls_bit64 _eq74 = str_eq:nm_ptr,len:4,lit:_m74,lit_len:4;
    or (mlen == 4 && _eq74 == 1){ return 1; };
    ls_bit64 _m75 = as_lit:"setge";
    ls_bit64 _eq75 = str_eq:nm_ptr,len:5,lit:_m75,lit_len:5;
    or (mlen == 5 && _eq75 == 1){ return 1; };
    ls_bit64 _m76 = as_lit:"setl";
    ls_bit64 _eq76 = str_eq:nm_ptr,len:4,lit:_m76,lit_len:4;
    or (mlen == 4 && _eq76 == 1){ return 1; };
    ls_bit64 _m77 = as_lit:"setle";
    ls_bit64 _eq77 = str_eq:nm_ptr,len:5,lit:_m77,lit_len:5;
    or (mlen == 5 && _eq77 == 1){ return 1; };
    ls_bit64 _m78 = as_lit:"sete";
    ls_bit64 _eq78 = str_eq:nm_ptr,len:4,lit:_m78,lit_len:4;
    or (mlen == 4 && _eq78 == 1){ return 1; };
    ls_bit64 _m79 = as_lit:"setne";
    ls_bit64 _eq79 = str_eq:nm_ptr,len:5,lit:_m79,lit_len:5;
    or (mlen == 5 && _eq79 == 1){ return 1; };
    ls_bit64 _m80 = as_lit:"setz";
    ls_bit64 _eq80 = str_eq:nm_ptr,len:4,lit:_m80,lit_len:4;
    or (mlen == 4 && _eq80 == 1){ return 1; };
    ls_bit64 _m81 = as_lit:"setnz";
    ls_bit64 _eq81 = str_eq:nm_ptr,len:5,lit:_m81,lit_len:5;
    or (mlen == 5 && _eq81 == 1){ return 1; };
    ls_bit64 _m82 = as_lit:"sets";
    ls_bit64 _eq82 = str_eq:nm_ptr,len:4,lit:_m82,lit_len:4;
    or (mlen == 4 && _eq82 == 1){ return 1; };
    ls_bit64 _m83 = as_lit:"setns";
    ls_bit64 _eq83 = str_eq:nm_ptr,len:5,lit:_m83,lit_len:5;
    or (mlen == 5 && _eq83 == 1){ return 1; };
    ls_bit64 _m84 = as_lit:"call";
    ls_bit64 _eq84 = str_eq:nm_ptr,len:4,lit:_m84,lit_len:4;
    or (mlen == 4 && _eq84 == 1){ return 1; };
    ls_bit64 _m85 = as_lit:"callq";
    ls_bit64 _eq85 = str_eq:nm_ptr,len:5,lit:_m85,lit_len:5;
    or (mlen == 5 && _eq85 == 1){ return 1; };
    ls_bit64 _m86 = as_lit:"jmp";
    ls_bit64 _eq86 = str_eq:nm_ptr,len:3,lit:_m86,lit_len:3;
    or (mlen == 3 && _eq86 == 1){ return 1; };
    ls_bit64 _m87 = as_lit:"je";
    ls_bit64 _eq87 = str_eq:nm_ptr,len:2,lit:_m87,lit_len:2;
    or (mlen == 2 && _eq87 == 1){ return 1; };
    ls_bit64 _m88 = as_lit:"jne";
    ls_bit64 _eq88 = str_eq:nm_ptr,len:3,lit:_m88,lit_len:3;
    or (mlen == 3 && _eq88 == 1){ return 1; };
    ls_bit64 _m89 = as_lit:"jnz";
    ls_bit64 _eq89 = str_eq:nm_ptr,len:3,lit:_m89,lit_len:3;
    or (mlen == 3 && _eq89 == 1){ return 1; };
    ls_bit64 _m90 = as_lit:"jz";
    ls_bit64 _eq90 = str_eq:nm_ptr,len:2,lit:_m90,lit_len:2;
    or (mlen == 2 && _eq90 == 1){ return 1; };
    ls_bit64 _m91 = as_lit:"ja";
    ls_bit64 _eq91 = str_eq:nm_ptr,len:2,lit:_m91,lit_len:2;
    or (mlen == 2 && _eq91 == 1){ return 1; };
    ls_bit64 _m92 = as_lit:"jae";
    ls_bit64 _eq92 = str_eq:nm_ptr,len:3,lit:_m92,lit_len:3;
    or (mlen == 3 && _eq92 == 1){ return 1; };
    ls_bit64 _m93 = as_lit:"jb";
    ls_bit64 _eq93 = str_eq:nm_ptr,len:2,lit:_m93,lit_len:2;
    or (mlen == 2 && _eq93 == 1){ return 1; };
    ls_bit64 _m94 = as_lit:"jbe";
    ls_bit64 _eq94 = str_eq:nm_ptr,len:3,lit:_m94,lit_len:3;
    or (mlen == 3 && _eq94 == 1){ return 1; };
    ls_bit64 _m95 = as_lit:"jg";
    ls_bit64 _eq95 = str_eq:nm_ptr,len:2,lit:_m95,lit_len:2;
    or (mlen == 2 && _eq95 == 1){ return 1; };
    ls_bit64 _m96 = as_lit:"jge";
    ls_bit64 _eq96 = str_eq:nm_ptr,len:3,lit:_m96,lit_len:3;
    or (mlen == 3 && _eq96 == 1){ return 1; };
    ls_bit64 _m97 = as_lit:"jl";
    ls_bit64 _eq97 = str_eq:nm_ptr,len:2,lit:_m97,lit_len:2;
    or (mlen == 2 && _eq97 == 1){ return 1; };
    ls_bit64 _m98 = as_lit:"jle";
    ls_bit64 _eq98 = str_eq:nm_ptr,len:3,lit:_m98,lit_len:3;
    or (mlen == 3 && _eq98 == 1){ return 1; };
    ls_bit64 _m99 = as_lit:"js";
    ls_bit64 _eq99 = str_eq:nm_ptr,len:2,lit:_m99,lit_len:2;
    or (mlen == 2 && _eq99 == 1){ return 1; };
    ls_bit64 _m100 = as_lit:"jns";
    ls_bit64 _eq100 = str_eq:nm_ptr,len:3,lit:_m100,lit_len:3;
    or (mlen == 3 && _eq100 == 1){ return 1; };
    ls_bit64 _m101 = as_lit:"loop";
    ls_bit64 _eq101 = str_eq:nm_ptr,len:4,lit:_m101,lit_len:4;
    or (mlen == 4 && _eq101 == 1){ return 1; };
    ls_bit64 _m102 = as_lit:"ret";
    ls_bit64 _eq102 = str_eq:nm_ptr,len:3,lit:_m102,lit_len:3;
    or (mlen == 3 && _eq102 == 1){ return 1; };
    ls_bit64 _m103 = as_lit:"leave";
    ls_bit64 _eq103 = str_eq:nm_ptr,len:5,lit:_m103,lit_len:5;
    or (mlen == 5 && _eq103 == 1){ return 1; };
    ls_bit64 _m104 = as_lit:"push";
    ls_bit64 _eq104 = str_eq:nm_ptr,len:4,lit:_m104,lit_len:4;
    or (mlen == 4 && _eq104 == 1){ return 1; };
    ls_bit64 _m105 = as_lit:"pushq";
    ls_bit64 _eq105 = str_eq:nm_ptr,len:5,lit:_m105,lit_len:5;
    or (mlen == 5 && _eq105 == 1){ return 1; };
    ls_bit64 _m106 = as_lit:"pop";
    ls_bit64 _eq106 = str_eq:nm_ptr,len:3,lit:_m106,lit_len:3;
    or (mlen == 3 && _eq106 == 1){ return 1; };
    ls_bit64 _m107 = as_lit:"popq";
    ls_bit64 _eq107 = str_eq:nm_ptr,len:4,lit:_m107,lit_len:4;
    or (mlen == 4 && _eq107 == 1){ return 1; };
    ls_bit64 _m108 = as_lit:"lea";
    ls_bit64 _eq108 = str_eq:nm_ptr,len:3,lit:_m108,lit_len:3;
    or (mlen == 3 && _eq108 == 1){ return 1; };
    ls_bit64 _m109 = as_lit:"leaq";
    ls_bit64 _eq109 = str_eq:nm_ptr,len:4,lit:_m109,lit_len:4;
    or (mlen == 4 && _eq109 == 1){ return 1; };
    ls_bit64 _m110 = as_lit:"movd";
    ls_bit64 _eq110 = str_eq:nm_ptr,len:4,lit:_m110,lit_len:4;
    or (mlen == 4 && _eq110 == 1){ return 1; };
    ls_bit64 _m111 = as_lit:"movss";
    ls_bit64 _eq111 = str_eq:nm_ptr,len:5,lit:_m111,lit_len:5;
    or (mlen == 5 && _eq111 == 1){ return 1; };
    ls_bit64 _m112 = as_lit:"movsd";
    ls_bit64 _eq112 = str_eq:nm_ptr,len:5,lit:_m112,lit_len:5;
    or (mlen == 5 && _eq112 == 1){ return 1; };
    ls_bit64 _m113 = as_lit:"movapd";
    ls_bit64 _eq113 = str_eq:nm_ptr,len:6,lit:_m113,lit_len:6;
    or (mlen == 6 && _eq113 == 1){ return 1; };
    ls_bit64 _m114 = as_lit:"movaps";
    ls_bit64 _eq114 = str_eq:nm_ptr,len:6,lit:_m114,lit_len:6;
    or (mlen == 6 && _eq114 == 1){ return 1; };
    ls_bit64 _m115 = as_lit:"movups";
    ls_bit64 _eq115 = str_eq:nm_ptr,len:6,lit:_m115,lit_len:6;
    or (mlen == 6 && _eq115 == 1){ return 1; };
    ls_bit64 _m116 = as_lit:"addsd";
    ls_bit64 _eq116 = str_eq:nm_ptr,len:5,lit:_m116,lit_len:5;
    or (mlen == 5 && _eq116 == 1){ return 1; };
    ls_bit64 _m117 = as_lit:"subsd";
    ls_bit64 _eq117 = str_eq:nm_ptr,len:5,lit:_m117,lit_len:5;
    or (mlen == 5 && _eq117 == 1){ return 1; };
    ls_bit64 _m118 = as_lit:"mulsd";
    ls_bit64 _eq118 = str_eq:nm_ptr,len:5,lit:_m118,lit_len:5;
    or (mlen == 5 && _eq118 == 1){ return 1; };
    ls_bit64 _m119 = as_lit:"divsd";
    ls_bit64 _eq119 = str_eq:nm_ptr,len:5,lit:_m119,lit_len:5;
    or (mlen == 5 && _eq119 == 1){ return 1; };
    ls_bit64 _m120 = as_lit:"addss";
    ls_bit64 _eq120 = str_eq:nm_ptr,len:5,lit:_m120,lit_len:5;
    or (mlen == 5 && _eq120 == 1){ return 1; };
    ls_bit64 _m121 = as_lit:"subss";
    ls_bit64 _eq121 = str_eq:nm_ptr,len:5,lit:_m121,lit_len:5;
    or (mlen == 5 && _eq121 == 1){ return 1; };
    ls_bit64 _m122 = as_lit:"mulss";
    ls_bit64 _eq122 = str_eq:nm_ptr,len:5,lit:_m122,lit_len:5;
    or (mlen == 5 && _eq122 == 1){ return 1; };
    ls_bit64 _m123 = as_lit:"divss";
    ls_bit64 _eq123 = str_eq:nm_ptr,len:5,lit:_m123,lit_len:5;
    or (mlen == 5 && _eq123 == 1){ return 1; };
    ls_bit64 _m124 = as_lit:"ucomisd";
    ls_bit64 _eq124 = str_eq:nm_ptr,len:7,lit:_m124,lit_len:7;
    or (mlen == 7 && _eq124 == 1){ return 1; };
    ls_bit64 _m125 = as_lit:"comisd";
    ls_bit64 _eq125 = str_eq:nm_ptr,len:6,lit:_m125,lit_len:6;
    or (mlen == 6 && _eq125 == 1){ return 1; };
    ls_bit64 _m126 = as_lit:"ucomiss";
    ls_bit64 _eq126 = str_eq:nm_ptr,len:7,lit:_m126,lit_len:7;
    or (mlen == 7 && _eq126 == 1){ return 1; };
    ls_bit64 _m127 = as_lit:"comiss";
    ls_bit64 _eq127 = str_eq:nm_ptr,len:6,lit:_m127,lit_len:6;
    or (mlen == 6 && _eq127 == 1){ return 1; };
    ls_bit64 _m128 = as_lit:"cvtsi2sdq";
    ls_bit64 _eq128 = str_eq:nm_ptr,len:9,lit:_m128,lit_len:9;
    or (mlen == 9 && _eq128 == 1){ return 1; };
    ls_bit64 _m129 = as_lit:"cvtsi2sdl";
    ls_bit64 _eq129 = str_eq:nm_ptr,len:9,lit:_m129,lit_len:9;
    or (mlen == 9 && _eq129 == 1){ return 1; };
    ls_bit64 _m130 = as_lit:"cvtsi2ssq";
    ls_bit64 _eq130 = str_eq:nm_ptr,len:9,lit:_m130,lit_len:9;
    or (mlen == 9 && _eq130 == 1){ return 1; };
    ls_bit64 _m131 = as_lit:"cvtsi2ssl";
    ls_bit64 _eq131 = str_eq:nm_ptr,len:9,lit:_m131,lit_len:9;
    or (mlen == 9 && _eq131 == 1){ return 1; };
    ls_bit64 _m132 = as_lit:"cvtss2sd";
    ls_bit64 _eq132 = str_eq:nm_ptr,len:8,lit:_m132,lit_len:8;
    or (mlen == 8 && _eq132 == 1){ return 1; };
    ls_bit64 _m133 = as_lit:"cvtsd2ss";
    ls_bit64 _eq133 = str_eq:nm_ptr,len:8,lit:_m133,lit_len:8;
    or (mlen == 8 && _eq133 == 1){ return 1; };
    ls_bit64 _m134 = as_lit:"cvttsd2si";
    ls_bit64 _eq134 = str_eq:nm_ptr,len:9,lit:_m134,lit_len:9;
    or (mlen == 9 && _eq134 == 1){ return 1; };
    ls_bit64 _m135 = as_lit:"cvttsd2siq";
    ls_bit64 _eq135 = str_eq:nm_ptr,len:10,lit:_m135,lit_len:10;
    or (mlen == 10 && _eq135 == 1){ return 1; };
    ls_bit64 _m136 = as_lit:"cvttss2si";
    ls_bit64 _eq136 = str_eq:nm_ptr,len:9,lit:_m136,lit_len:9;
    or (mlen == 9 && _eq136 == 1){ return 1; };
    ls_bit64 _m137 = as_lit:"cltq";
    ls_bit64 _eq137 = str_eq:nm_ptr,len:4,lit:_m137,lit_len:4;
    or (mlen == 4 && _eq137 == 1){ return 1; };
    ls_bit64 _m138 = as_lit:"cqto";
    ls_bit64 _eq138 = str_eq:nm_ptr,len:4,lit:_m138,lit_len:4;
    or (mlen == 4 && _eq138 == 1){ return 1; };
    ls_bit64 _m139 = as_lit:"cqo";
    ls_bit64 _eq139 = str_eq:nm_ptr,len:3,lit:_m139,lit_len:3;
    or (mlen == 3 && _eq139 == 1){ return 1; };
    ls_bit64 _m140 = as_lit:"nop";
    ls_bit64 _eq140 = str_eq:nm_ptr,len:3,lit:_m140,lit_len:3;
    or (mlen == 3 && _eq140 == 1){ return 1; };
    ls_bit64 _m141 = as_lit:"hlt";
    ls_bit64 _eq141 = str_eq:nm_ptr,len:3,lit:_m141,lit_len:3;
    or (mlen == 3 && _eq141 == 1){ return 1; };
    ls_bit64 _m142 = as_lit:"globl";
    ls_bit64 _eq142 = str_eq:nm_ptr,len:5,lit:_m142,lit_len:5;
    or (mlen == 5 && _eq142 == 1){ return 1; };
    ls_bit64 _m143 = as_lit:"text";
    ls_bit64 _eq143 = str_eq:nm_ptr,len:4,lit:_m143,lit_len:4;
    or (mlen == 4 && _eq143 == 1){ return 1; };
    ls_bit64 _m144 = as_lit:"section";
    ls_bit64 _eq144 = str_eq:nm_ptr,len:7,lit:_m144,lit_len:7;
    or (mlen == 7 && _eq144 == 1){ return 1; };
    ls_bit64 _m145 = as_lit:"p2align";
    ls_bit64 _eq145 = str_eq:nm_ptr,len:7,lit:_m145,lit_len:7;
    or (mlen == 7 && _eq145 == 1){ return 1; };
    ls_bit64 _m146 = as_lit:"ascii";
    ls_bit64 _eq146 = str_eq:nm_ptr,len:5,lit:_m146,lit_len:5;
    or (mlen == 5 && _eq146 == 1){ return 1; };
    ls_bit64 _m147 = as_lit:"asciz";
    ls_bit64 _eq147 = str_eq:nm_ptr,len:5,lit:_m147,lit_len:5;
    or (mlen == 5 && _eq147 == 1){ return 1; };
    ls_bit64 _m148 = as_lit:"byte";
    ls_bit64 _eq148 = str_eq:nm_ptr,len:4,lit:_m148,lit_len:4;
    or (mlen == 4 && _eq148 == 1){ return 1; };
    ls_bit64 _m149 = as_lit:"short";
    ls_bit64 _eq149 = str_eq:nm_ptr,len:5,lit:_m149,lit_len:5;
    or (mlen == 5 && _eq149 == 1){ return 1; };
    ls_bit64 _m150 = as_lit:"long";
    ls_bit64 _eq150 = str_eq:nm_ptr,len:4,lit:_m150,lit_len:4;
    or (mlen == 4 && _eq150 == 1){ return 1; };
    ls_bit64 _m151 = as_lit:"quad";
    ls_bit64 _eq151 = str_eq:nm_ptr,len:4,lit:_m151,lit_len:4;
    or (mlen == 4 && _eq151 == 1){ return 1; };
    ls_bit64 _m152 = as_lit:"zero";
    ls_bit64 _eq152 = str_eq:nm_ptr,len:4,lit:_m152,lit_len:4;
    or (mlen == 4 && _eq152 == 1){ return 1; };
    ls_bit64 _m153 = as_lit:"label";
    ls_bit64 _eq153 = str_eq:nm_ptr,len:5,lit:_m153,lit_len:5;
    or (mlen == 5 && _eq153 == 1){ return 1; };
    ls_bit64 _m154 = as_lit:"mem";
    ls_bit64 _eq154 = str_eq:nm_ptr,len:3,lit:_m154,lit_len:3;
    or (mlen == 3 && _eq154 == 1){ return 1; };
    return 0;
}
// ★ 2026-12-20（对齐 C 版 parser.c:3854 strncmp 检查 FALSE_FUNC_ASSEMBLER_）：
ls_bit64 is_asm_body_fn:(ls_bit64)nptr,nlen:(ls_bit64)nlen{
    or (nptr == 0){ return 0; };
    or (nlen < 21){ return 0; };
    ls_bit64 pfx = as_lit:"FALSE_FUNC_ASSEMBLER_";
    ls_bit64 ci = 0;
    loop (; ci < 21 ; ci = ci + 1 ;0;){
        ls_bit64 c1 = ls_char_at:nptr,i:ci;
        ls_bit64 c2 = ls_char_at:pfx,i:ci;
        or (c1 != c2){ return 0; };
    };
    return 1;
}

// ★ 2026-12-20（立项 §三 3.1 规则 2/3/4）：判名字是否伪函数前缀 FALSE_FUNC_
ls_bit64 is_false_func_name:(ls_bit64)nptr,nlen:(ls_bit64)nlen{
    or (nptr == 0){ return 0; };
    or (nlen < 11){ return 0; };
    ls_bit64 pfx = as_lit:"FALSE_FUNC_";
    ls_bit64 ci = 0;
    loop (; ci < 11 ; ci = ci + 1 ;0;){
        ls_bit64 c1 = ls_char_at:nptr,i:ci;
        ls_bit64 c2 = ls_char_at:pfx,i:ci;
        or (c1 != c2){ return 0; };
    };
    return 1;
}

ls_bit64 is_assembler_instr_stmt:(ls_bit64)s{
    or (s == 0){ return 0; };
    /* 自举版此函数为向下兼容的占位实现（本文件内 ABI 不同，见下）；
     * 真正判定请用 is_assembler_instr_stmt_p:(Parser*)p,id:s。 */
    return 0;
}

ls_bit64 is_assembler_instr_stmt_p:(Parser *)p,id:(ls_bit64)s0{
    ls_bit64 s = s0;
    or (s == 0){ return 0; };
    or ((get_ast_kind:p,id:s) == AST_EXPR_STMT){
        ls_bit64 s_in = get_ast_child1:p,id:s;
        s = s_in;
    };
    or (s == 0){ return 0; };
    or ((get_ast_kind:p,id:s) != AST_CALL){ return 0; };
    ls_bit64 callee = get_ast_child1:p,id:s;
    or (callee == 0){ return 0; };
    or ((get_ast_kind:p,id:callee) != AST_IDENT){ return 0; };
    ls_bit64 nm = get_ast_name_ptr:p,id:callee;
    ls_bit64 ml = get_ast_name_len:p,id:callee;
    or (nm == 0){ return 0; };
    /* ★ 2026-12-20（立项 §4.3 触发路径）：汇编伪函数体内允许「调用 ASSEMBLER 伪函数」
     *   —— 这条语句不进 .s 文本（也不累加 asm 字节），但会被 check_call_rec 的
     *   is_const_arg 校验实参必须是编译期常量。 */
    ls_bit64 _ias = is_asm_body_fn:nm,nlen:ml;
    or (_ias == 1){ return 1; };
    return is_mnemonic_name:nm,mlen:ml;
}

ls_bit64 parser_note_false_func:(Parser *)p,fn:(ls_bit64)fn,suppress_msg:(ls_bit64)suppress_msg{
    ls_bit64 dummy_pn = 0;
    or (dummy_pn != 0) { print_name:p,id:fn; };
    or ((get_ast_kind:p,id:fn) != AST_FUNC_DECL){ return 0; };
    ls_bit64 fl = get_ast_flags:p,id:fn;
    or ((fl & AST_FLAG_FUNC_IS_EXTERN) != 0){ return 0; };
    or ((fl & AST_FLAG_FUNC_IS_FORWARD) != 0){ return 0; };
    ls_bit64 body = get_ast_child2:p,id:fn;
    or (body == 0){ return 0; };
    ls_bit64 nptr = get_ast_name_ptr:p,id:fn;
    ls_bit64 nlen = get_ast_name_len:p,id:fn;
    or (nptr == 0){ return 0; };

    /* 前缀判断 FALSE_FUNC_（11 字节，逐字节比对，避免把函数调用当实参） */
    ls_bit64 pfx = as_lit:"FALSE_FUNC_";
    or (nlen < 11){ return 0; };
    ls_bit64 ci = 0;
    ls_bit64 isff = 1;
    loop (; ci < 11 ; ci = ci + 1 ;0;){
        ls_bit64 c1 = ls_char_at:nptr,i:ci;
        ls_bit64 c2 = ls_char_at:pfx,i:ci;
        or (c1 != c2){ isff = 0; };
    };
    or (isff == 0){ return 0; };

    /* 命中 FALSE_FUNC_ → 置伪函数位 */
    fl = fl + AST_FLAG_FUNC_IS_FALSE_FUNC;
    ast_set_flags:p,id:fn,v:fl;

    /* 打印识别信息（stdout）：识别到伪函数`名字` */
    or (suppress_msg == 0){
        ls_emit_print_str:"识别到伪函数`";
        print_name:p,id:fn;
        ls_emit_print_str:"`\n";
    };

    /* 再细分 FALSE_FUNC_ASSEMBLER_（21 字节）后汇编分支 */
    ls_bit64 apfx = as_lit:"FALSE_FUNC_ASSEMBLER_";
    ls_bit64 isasm = 0;
    or (nlen >= 21){
        isasm = 1;
        ls_bit64 ai = 0;
        loop (; ai < 21 ; ai = ai + 1 ;0;){
            ls_bit64 a1 = ls_char_at:nptr,i:ai;
            ls_bit64 a2 = ls_char_at:apfx,i:ai;
            or (a1 != a2){ isasm = 0; };
        };
    };
    or (isasm != 0){
        fl = fl + AST_FLAG_FUNC_IS_ASSEMBLER;
        ast_set_flags:p,id:fn,v:fl;
        ls_bit64 ns = ast_child_count:p,id:body;
        ls_bit64 si = 0;
        ls_bit64 asm_bytes = 0;
        loop (; si < ns ; si = si + 1 ;0;){
            ls_bit64 s = ast_child:p,id:body,i:si;
            or (s == 0){ loopStop; };
            /* 反引号汇编串在语句层是 EXPR_STMT(STRING_LIT)，先剥一层 */
            or ((get_ast_kind:p,id:s) == AST_EXPR_STMT){ s = get_ast_child1:p,id:s; };
            /* ★ 2026-12-20（对齐 C 版 parser.c:3982）：允许两种语句混用——
             *   (a) 反引号原样汇编串 → 累计文本字节（codegen 据 body 顺序读取落 .s）
             *   (b) 指令伪函数调用 `mov:a:RAX,b:RCX;` → 放行，字节数不加 */
            ls_bit64 _asis = is_assembler_instr_stmt_p:p,id:s;
            /* ★ 2026-12-20（立项 §4.1 走 A）：JSON 对象字面量语句放行（{"k": v}） */
            ls_bit64 _ajson = 0;
            or (_asis != 1 && (get_ast_kind:p,id:s) == AST_JSON_OBJ){ _ajson = 1; };
            or (_asis == 1){
                /* 指令伪函数调用：跳过，不累加字节 */
            } or (_ajson == 1){
                /* JSON 对象字面量：跳过，不累加字节 */
            } or ((get_ast_kind:p,id:s) != AST_STRING_LIT){
                ls_emit_print_str:"错误：伪函数`";
                print_name:p,id:fn;
                ls_emit_print_str:"`（后汇编分支）函数体只允许反引号汇编串或指令伪函数调用，遇到非汇编语句\n";
                loopStop;
            } or (1){
                asm_bytes = asm_bytes + (get_ast_name_len:p,id:s);
            };
        };
        /* 文本总字节数存 ast_int（codegen 后期据 body 顺序读取落 .s） */
        ast_set_int:p,id:fn,v:asm_bytes;
        or (suppress_msg == 0){
            ls_emit_print_str:"识别到后汇编伪函数`";
            print_name:p,id:fn;
            ls_emit_print_str:"`（";
            ls_print_int:ns;
            ls_emit_print_str:" 段汇编）\n";
        };
    };
    return 1;
}

ls_bit64 parser_mark_false_funcs:(Parser *)p,mid:(ls_bit64)mid,suppress_msg:(ls_bit64)suppress_msg{
    ls_bit64 n = ast_child_count:p,id:mid;
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;){
        ls_bit64 d = ast_child:p,id:mid,i:i;
        or (d == 0){ loopStop; };
        or ((get_ast_kind:p,id:d) == AST_FUNC_DECL){
            parser_note_false_func:p,fn:d,suppress_msg:suppress_msg;
        };
    };
    return 0;
}
ls_bit64 parse_call:(Parser *)p,callee:(ls_bit64)callee;
ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee,qual:(ls_bit64)qual;
ls_bit64 parse_type:(Parser *)p;

ls_bit64 parse_init_list:(Parser *)p;
ls_bit64 parse_json_obj:(Parser *)p;
ls_bit64 parse_expr:(Parser *)p;
ls_bit64 parse_int_lit:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 v = cur_int:p;
    advance:p;
    ls_bit64 id = ast_new:p,kind:AST_INT_LIT,line:line,col:col;
    ast_set_int:p,id:id,v:v;
    return id;
}

ls_bit64 parse_ident_node:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 ptr = cur_str_ptr:p;
    ls_bit64 len = cur_str_len:p;
    advance:p;
    ls_bit64 id = ast_new:p,kind:AST_IDENT,line:line,col:col;
    ast_set_name:p,id:id,ptr:ptr,len:len;
    return id;
}

// ★ 2026-12-16（对齐 C 版 parser.c:2005 parse_init_list）：
//   初始化列表 {e0, e1, ...}，支持嵌套；元素表交替存 (index, elem)：
//   index = 0（顺序）| AST_INT_LIT（[i] 指定）| AST_IDENT（.field 指定）
ls_bit64 parse_init_list:(Parser *)p{
    ls_bit64 lb_line = cur_line:p;
    ls_bit64 lb_col = cur_col:p;
    advance:p;                        // '{'
    ls_bit64 nid = ast_new:p,kind:AST_INIT_LIST,line:lb_line,col:lb_col;
    or ((cur_kind:p) == TOK_RBRACE) {
        advance:p;
        return nid;
    };
    loop (; 1 ; ; ;) {
        ls_bit64 idx = 0;
        or ((cur_kind:p) == TOK_LBRACKET) {
            advance:p;                // '['
            idx = parse_expr:p;
            or (idx == 0) { return 0; };
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
            or ((cur_kind:p) != TOK_ASSIGN) {
                ls_bit64 _ie1 = cur_line:p;
                ls_bit64 _ie2 = cur_col:p;
                set_error:p,line:_ie1,col:_ie2,msg_ptr:"指定初始化器必须写成 [下标] = 值",msg_len:54;
                return 0;
            };
            advance:p;                // '='
        };
        or ((cur_kind:p) == TOK_DOT) {
            advance:p;                // '.'
            or ((cur_kind:p) != TOK_IDENT) {
                ls_bit64 _ie3 = cur_line:p;
                ls_bit64 _ie4 = cur_col:p;
                set_error:p,line:_ie3,col:_ie4,msg_ptr:"指定初始化器必须写成 .名字 = 值",msg_len:0;
                return 0;
            };
            ls_bit64 fn_line = cur_line:p;
            ls_bit64 fn_col = cur_col:p;
            ls_bit64 fn_ptr = cur_str_ptr:p;
            ls_bit64 fn_len = cur_str_len:p;
            advance:p;
            idx = ast_new:p,kind:AST_IDENT,line:fn_line,col:fn_col;
            ast_set_name:p,id:idx,ptr:fn_ptr,len:fn_len;
            or ((cur_kind:p) != TOK_ASSIGN) {
                ls_bit64 _ie5 = cur_line:p;
                ls_bit64 _ie6 = cur_col:p;
                set_error:p,line:_ie5,col:_ie6,msg_ptr:"指定初始化器必须写成 .名字 = 值",msg_len:0;
                return 0;
            };
            advance:p;                // '='
        };
        ls_bit64 e = 0;
        or ((cur_kind:p) == TOK_LBRACE) {
            e = parse_init_list:p;
        }
        or ((cur_kind:p) != TOK_LBRACE) {
            e = parse_expr:p;
        }
        or (e == 0) { return 0; };
        ast_add_child:p,id:nid,child:idx;
        ast_add_child:p,id:nid,child:e;
        or ((cur_kind:p) == TOK_COMMA) {
            advance:p;
            or ((cur_kind:p) == TOK_RBRACE) { loopStop; };
        } or (1) {
            loopStop;
        };
    };
    or ((cur_kind:p) != TOK_RBRACE) {
        ls_bit64 _ie7 = cur_line:p;
        ls_bit64 _ie8 = cur_col:p;
        set_error:p,line:_ie7,col:_ie8,msg_ptr:"初始化列表缺右花括号 '}'",msg_len:0;
        return 0;
    };
    advance:p;
    return nid;
}

// ★ 2026-12-20（立项 FALSE_FUNC_ASSEMBLER_JSON结构体 §4.1 · 走 A 通用语法）：
//   JSON 对象字面量 {"k": v, ...}。只在「{ 且 peek1 是字符串 且 peek2 是 ':'」时走这里，
//   否则 { ... } 仍是 parse_init_list（互不干扰）。
//   child 表交替存 (key_node, val_node)：key_node = AST_STRING_LIT（键名，name=键内容）。
ls_bit64 parse_json_obj:(Parser *)p{
    ls_bit64 lb_line = cur_line:p;
    ls_bit64 lb_col = cur_col:p;
    advance:p;                        // '{'
    ls_bit64 nid = ast_new:p,kind:AST_JSON_OBJ,line:lb_line,col:lb_col;
    or ((cur_kind:p) == TOK_RBRACE) {
        advance:p;
        return nid;
    };
    loop (; 1 ; ; ;) {
        // 键必须是字符串字面量
        ls_bit64 kk = cur_kind:p;
        or (kk != TOK_STRING_LIT) {
            ls_bit64 _jline = cur_line:p;
            ls_bit64 _jcol = cur_col:p;
            ls_bit8 * _jmsg = "JSON 对象的键必须是字符串字面量";
            set_error:p,line:_jline,col:_jcol,msg_ptr:_jmsg,msg_len:0;
            return 0;
        };
        ls_bit64 kline = cur_line:p;
        ls_bit64 kcol = cur_col:p;
        ls_bit64 kptr = cur_str_ptr:p;
        ls_bit64 klen = cur_str_len:p;
        advance:p;                    // 键字符串
        ls_bit64 knode = ast_new:p,kind:AST_STRING_LIT,line:kline,col:kcol;
        ast_set_name:p,id:knode,ptr:kptr,len:klen;
        or ((cur_kind:p) != TOK_COLON) {
            ls_bit64 _jline2 = cur_line:p;
            ls_bit64 _jcol2 = cur_col:p;
            ls_bit8 * _jmsg2 = "JSON 对象的键必须写成 \"key\": value";
            set_error:p,line:_jline2,col:_jcol2,msg_ptr:_jmsg2,msg_len:0;
            return 0;
        };
        advance:p;                    // ':'
        // 值：嵌套对象 或 任意表达式
        ls_bit64 v = 0;
        or ((cur_kind:p) == TOK_LBRACE) {
            ls_bit64 pk1 = peek_kind:p,off:1;
            ls_bit64 pk2 = peek_kind:p,off:2;
            ls_bit64 pk_isobj = 0;
            or (pk1 == TOK_STRING_LIT && pk2 == TOK_COLON) { pk_isobj = 1; };
            or (pk1 == TOK_RBRACE) { pk_isobj = 1; };
            or (pk_isobj == 1) { v = parse_json_obj:p; };
            or (pk_isobj == 0) { v = parse_init_list:p; };
        };
        or (v == 0 && (cur_kind:p) != TOK_LBRACE) {
            v = parse_expr:p;
        };
        or (v == 0) { return 0; };
        ast_add_child:p,id:nid,child:knode;
        ast_add_child:p,id:nid,child:v;
        or ((cur_kind:p) == TOK_COMMA) {
            advance:p;
            or ((cur_kind:p) == TOK_RBRACE) { loopStop; };
        } or (1) {
            loopStop;
        };
    };
    or ((cur_kind:p) != TOK_RBRACE) {
        ls_bit64 _jline3 = cur_line:p;
        ls_bit64 _jcol3 = cur_col:p;
        ls_bit8 * _jmsg3 = "JSON 对象缺右花括号 '}'";
        set_error:p,line:_jline3,col:_jcol3,msg_ptr:_jmsg3,msg_len:0;
        return 0;
    };
    advance:p;
    return nid;
}

open ls_bit64 parse_expr:(Parser *)p{
    return parse_assignment:p;
}

ls_bit64 parse_assignment:(Parser *)p{
    ls_bit64 lhs = parse_logic_or:p;
    or (lhs == 0){ return 0; };
    ls_bit64 k = cur_kind:p;
    ls_bit64 op = AST_OP_NONE;
    or (k == TOK_ASSIGN){ op = AST_OP_ASSIGN; }
    or (k == TOK_PLUS_ASSIGN){ op = AST_OP_ADD_ASSIGN; }
    or (k == TOK_MINUS_ASSIGN){ op = AST_OP_SUB_ASSIGN; }
    or (k == TOK_STAR_ASSIGN){ op = AST_OP_MUL_ASSIGN; }
    or (k == TOK_SLASH_ASSIGN){ op = AST_OP_DIV_ASSIGN; }
    or (k == TOK_PERCENT_ASSIGN){ op = AST_OP_MOD_ASSIGN; }
    or (k == TOK_AMP_ASSIGN){ op = AST_OP_AND_ASSIGN; }
    or (k == TOK_PIPE_ASSIGN){ op = AST_OP_OR_ASSIGN; }
    or (k == TOK_CARET_ASSIGN){ op = AST_OP_XOR_ASSIGN; }
    or (k == TOK_SHL_ASSIGN){ op = AST_OP_SHL_ASSIGN; }
    or (k == TOK_SHR_ASSIGN){ op = AST_OP_SHR_ASSIGN; };
    or (op == 0){ return lhs; };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    ls_bit64 rhs = parse_assignment:p;
    or (rhs == 0){ return 0; };
    ls_bit64 nid = ast_new:p,kind:AST_ASSIGN,line:line,col:col;
    ast_set_op:p,id:nid,v:op;
    ast_set_child1:p,id:nid,c:lhs;
    ast_set_child2:p,id:nid,c:rhs;
    return nid;
}

ls_bit64 parse_logic_or:(Parser *)p{
    ls_bit64 lhs = parse_logic_and:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_OR){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_logic_and:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_LOR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_logic_and:(Parser *)p{
    ls_bit64 lhs = parse_bit_or:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_AND){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_or:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_LAND;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_or:(Parser *)p{
    ls_bit64 lhs = parse_bit_xor:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_PIPE){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_xor:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_OR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_xor:(Parser *)p{
    ls_bit64 lhs = parse_bit_and:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_CARET){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_bit_and:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_XOR;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_bit_and:(Parser *)p{
    ls_bit64 lhs = parse_equality:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        or ((cur_kind:p)!= TOK_AMP){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_equality:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_AND;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_equality:(Parser *)p{
    ls_bit64 lhs = parse_comparison:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        ls_bit64 op = AST_OP_NONE;
        or (k == TOK_EQ){ op = AST_OP_EQ; };
        or (k == TOK_NE){ op = AST_OP_NE; };
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_comparison:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_comparison:(Parser *)p{
    ls_bit64 lhs = parse_shift:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        ls_bit64 op = AST_OP_NONE;
        or (k == TOK_LT){ op = AST_OP_LT; }
        or (k == TOK_GT){ op = AST_OP_GT; }
        or (k == TOK_LE){ op = AST_OP_LE; }
        or (k == TOK_GE){ op = AST_OP_GE; }
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_shift:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_shift:(Parser *)p{
    ls_bit64 lhs = parse_additive:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        ls_bit64 op = AST_OP_NONE;
        or (k == TOK_SHL){ op = AST_OP_SHL; }
        or (k == TOK_SHR){ op = AST_OP_SHR; }
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_additive:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_additive:(Parser *)p{
    ls_bit64 lhs = parse_multiplicative:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        ls_bit64 op = AST_OP_NONE;
        or (k == TOK_PLUS){ op = AST_OP_ADD; }
        or (k == TOK_MINUS){ op = AST_OP_SUB; }
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_multiplicative:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_multiplicative:(Parser *)p{
    ls_bit64 lhs = parse_unary:p;
    or (lhs == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        ls_bit64 op = AST_OP_NONE;
        or (k == TOK_STAR){op = AST_OP_MUL;}
        or (k == TOK_SLASH){ op = AST_OP_DIV; }
        or (k == TOK_PERCENT){ op = AST_OP_MOD; }
        or (op == 0){ loopStop; };
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 rhs = parse_unary:p;
        or (rhs == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_BINARY,line:line,col:col;
        ast_set_op:p,id:nid,v:op;
        ast_set_child1:p,id:nid,c:lhs;
        ast_set_child2:p,id:nid,c:rhs;
        lhs = nid;
    };
    return lhs;
}

ls_bit64 parse_unary:(Parser *)p{
    ls_bit64 k = cur_kind:p;

    /* 一元负号 -x */
    or (k == TOK_MINUS){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        ls_bit64 operand = parse_unary:p;
        or (operand == 0){ return 0; };
        ls_bit64 nid = ast_new:p,kind:AST_UNARY,line:line,col:col;
        ast_set_op:p,id:nid,v:AST_OP_NEG;
        ast_set_child1:p,id:nid,c:operand;
        return nid;
    };

    /* 逻辑非 !x */
    or (k == TOK_NOT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        ls_bit64 operand_2 = parse_unary:p;
        or (operand_2 == 0){ return 0; };
        ls_bit64 nid_2 = ast_new:p,kind:AST_UNARY,line:line_2,col:col_2;
        ast_set_op:p,id:nid_2,v:AST_OP_LNOT;
        ast_set_child1:p,id:nid_2,c:operand_2;
        return nid_2;
    };

    /* 按位取反 ~x */
    or (k == TOK_TILDE){
        ls_bit64 line_3 = cur_line:p;
        ls_bit64 col_3 = cur_col:p;
        advance:p;
        ls_bit64 operand_3 = parse_unary:p;
        or (operand_3 == 0){ return 0; };
        ls_bit64 nid_3 = ast_new:p,kind:AST_UNARY,line:line_3,col:col_3;
        ast_set_op:p,id:nid_3,v:AST_OP_NOT;
        ast_set_child1:p,id:nid_3,c:operand_3;
        return nid_3;
    };

    /* 解引用 *p：* 后必须紧贴变量名 */
    or (k == TOK_STAR){
        ls_bit64 line_4 = cur_line:p;
        ls_bit64 col_4 = cur_col:p;
        advance:p;
        ls_bit64 operand_4 = parse_unary:p;
        or (operand_4 == 0){ return 0; };
        ls_bit64 nid_4 = ast_new:p,kind:AST_DEREF,line:line_4,col:col_4;
        ast_set_child1:p,id:nid_4,c:operand_4;
        return nid_4;
    };

    /* 取地址 &x */
    or (k == TOK_AMP){
        ls_bit64 line_5 = cur_line:p;
        ls_bit64 col_5 = cur_col:p;
        advance:p;
        ls_bit64 operand_5 = parse_unary:p;
        or (operand_5 == 0){ return 0; };
        ls_bit64 nid_5 = ast_new:p,kind:AST_ADDR,line:line_5,col:col_5;
        ast_set_child1:p,id:nid_5,c:operand_5;
        return nid_5;
    };

    /* sizeof(T)—— 2026-11-17 新增，与 C 侧 / 生产侧一致 */
    or (k == TOK_KW_SIZEOF){
        ls_bit64 line_6 = cur_line:p;
        ls_bit64 col_6 = cur_col:p;
        advance:p;
        or ((cur_kind:p)!= TOK_LPAREN){
            ls_bit64 _hv28 = cur_line:p;
            ls_bit64 _hv29 = cur_col:p;
            ls_bit8 * _hv30 = "sizeof 后必须跟 '(' ，形如 sizeof(ls_bit64)";
            set_error:p,line:_hv28,col:_hv29,msg_ptr:_hv30,msg_len:44;
            return 0;
        };
        advance:p;
        // ★ 2026-12-16（对齐 C 版 parser.c sizeof 的「先试类型，不行走表达式」）：
        //   sizeByte(g.e) / sizeByte(arr[0]) 里 g / arr 是变量不是类型名 → 走 expr。
        ls_bit64 sxk = cur_kind:p;
        ls_bit64 sx_next = peek_kind:p,off:1;
        ls_bit64 sx_is_type = 0;
        or (sxk == TOK_KW_VOID || sxk == TOK_KW_LS_MEM) { sx_is_type = 1; };
        or (sxk == TOK_IDENT) {
            ls_bit64 sx_np = cur_str_ptr:p;
            ls_bit64 sx_nl = cur_str_len:p;
            or ((is_builtin_type_name:sx_np,len:sx_nl) == LS_TRUE) { sx_is_type = 1; };
            or ((tns_has_ls:p,name_ptr:sx_np,len:sx_nl) == 1) { sx_is_type = 1; };
            // 类型带指针：sizeByte(ls_bit64*) / sizeByte(E8*)
            or (sx_is_type == 0 && sx_next == TOK_STAR) { sx_is_type = 1; };
        };
        ls_bit64 ttype = 0;
        or (sx_is_type == 1) {
            ls_bit64 ptype = parse_type:p;
            or (ptype == 0){ return 0; };
            or ((cur_kind:p)!= TOK_RPAREN){
                ls_bit64 _hv31 = cur_line:p;
                ls_bit64 _hv32 = cur_col:p;
                set_error:p,line:_hv31,col:_hv32,msg_ptr:"sizeof(...)缺右括号 ')'",msg_len:26;
                return 0;
            };
            ttype = ptype;
        }
        or (sx_is_type == 0) {
            ls_bit64 sexpr = parse_expr:p;
            or (sexpr == 0){ return 0; };
            or ((cur_kind:p)!= TOK_RPAREN){
                ls_bit64 _hv31b = cur_line:p;
                ls_bit64 _hv32b = cur_col:p;
                set_error:p,line:_hv31b,col:_hv32b,msg_ptr:"sizeof(...)缺右括号 ')'",msg_len:26;
                return 0;
            };
            ttype = sexpr;
        };
        advance:p;
        ls_bit64 nid_6 = ast_new:p,kind:AST_SIZE_OF,line:line_6,col:col_6;
        ast_set_child1:p,id:nid_6,c:ttype;
        return nid_6;
    };

    /* 前置 ++x / --x（对齐 C 的 ++/--） */
    or (k == 71 || k == 72){
        ls_bit64 line_7 = cur_line:p;
        ls_bit64 col_7 = cur_col:p;
        ls_bit64 is_inc = 0;
        or (k == 71){ is_inc = 1; };
        advance:p;
        ls_bit64 operand_7 = parse_unary:p;
        or (operand_7 == 0){ return 0; };
        ls_bit64 opk = get_ast_kind:p,id:operand_7;
        or ((opk != AST_IDENT) && (opk != AST_DEREF) && (opk != AST_ARRAY_SUBSCRIPT) && (opk != AST_MEMBER_ACCESS)){
            set_error:p,line:line_7,col:col_7,msg_ptr:"++/-- 的操作数必须是可赋值变量",msg_len:33;
            return 0;
        };
        ls_bit64 nid_7 = ast_new:p,kind:AST_UNARY,line:line_7,col:col_7;
        or (is_inc == 1){ ast_set_op:p,id:nid_7,v:AST_OP_PRE_INC; };
        or (is_inc == 0){ ast_set_op:p,id:nid_7,v:AST_OP_PRE_DEC; };
        ast_set_child1:p,id:nid_7,c:operand_7;
        return nid_7;
    };

    return parse_postfix:p;
}

ls_bit64 parse_postfix:(Parser *)p{
    ls_bit64 e = parse_primary:p;
    or (e == 0){ return 0; };
    loop (; ; ; ;){
        ls_bit64 k = cur_kind:p;
        or (k == TOK_DOT){   /* . */
            ls_bit64 line = cur_line:p;
            ls_bit64 col = cur_col:p;
            advance:p;
            or ((cur_kind:p)!= TOK_IDENT){
                ls_bit64 _hv33 = cur_line:p;
                ls_bit64 _hv34 = cur_col:p;
                set_error:p,line:_hv33,col:_hv34,msg_ptr:"期待字段名",msg_len:0;
                return 0;
            };
            ls_bit64 field_ptr = cur_str_ptr:p;
            ls_bit64_size field_len = cur_str_len:p;
            advance:p;
            /* ★ 2026-12-16（对齐 C 版 module §1.2.3）：限定名调用 `qual_a.f:10` / `qual_a.f(10)`
             *   语法：IDLEQUAL . IDENT ( ':' | '(' ) → AST_CALL，child1=被调名 IDENT，
             *   child5=模块名 IDENT（qualifier）。与 C 版 parser.c:944-1010 对齐。 */
            ls_bit64 _qdone = 0;
            or ((cur_kind:p)== TOK_COLON || (cur_kind:p)== TOK_LPAREN){
                ls_bit64 qcallee = ast_new:p,kind:AST_IDENT,line:line,col:col;
                ast_set_name:p,id:qcallee,ptr:field_ptr,len:field_len;
                ls_bit64 qcall = 0;
                or ((cur_kind:p)== TOK_LPAREN){
                    qcall = parse_call:p,callee:qcallee;
                };
                or ((cur_kind:p)== TOK_COLON){
                    qcall = parse_call_colon:p,callee:qcallee,qual:1;
                };
                or (qcall == 0){ return 0; };
                ast_set_child5:p,id:qcall,c:e;
                e = qcall;
                _qdone = 1;
            };
            or (_qdone == 0){
                ls_bit64 mid = ast_new:p,kind:AST_MEMBER_ACCESS,line:line,col:col;
                ast_set_child1:p,id:mid,c:e;
                ast_set_name:p,id:mid,ptr:field_ptr,len:field_len;
                e = mid;
            };
        };
        or (k == TOK_LBRACKET){   /* [ */
            ls_bit64 line_2 = cur_line:p;
            ls_bit64 col_2 = cur_col:p;
            advance:p;
            ls_bit64 idx = parse_expr:p;
            or (idx == 0){ return 0; };
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
            ls_bit64 sid = ast_new:p,kind:AST_ARRAY_SUBSCRIPT,line:line_2,col:col_2;
            ast_set_child1:p,id:sid,c:e;
            ast_set_child2:p,id:sid,c:idx;
            e = sid;
        };
        or (k == 71 || k == 72){   /* 后置 ++/-- */
            ls_bit64 line_3 = cur_line:p;
            ls_bit64 col_3 = cur_col:p;
            ls_bit64 is_inc_2 = 0;
            or (k == 71){ is_inc_2 = 1; };
            ls_bit64 opk_2 = get_ast_kind:p,id:e;
            or ((opk_2 != AST_IDENT) && (opk_2 != AST_DEREF) && (opk_2 != AST_ARRAY_SUBSCRIPT) && (opk_2 != AST_MEMBER_ACCESS)){
                set_error:p,line:line_3,col:col_3,msg_ptr:"++/-- 的操作数必须是可赋值变量",msg_len:33;
                return 0;
            };
            advance:p;
            ls_bit64 iid = ast_new:p,kind:AST_UNARY,line:line_3,col:col_3;
            or (is_inc_2 == 1){ ast_set_op:p,id:iid,v:AST_OP_POST_INC; };
            or (is_inc_2 == 0){ ast_set_op:p,id:iid,v:AST_OP_POST_DEC; };
            ast_set_child1:p,id:iid,c:e;
            e = iid;
        };
        or (k != TOK_DOT && k != TOK_LBRACKET && k != 71 && k != 72){ loopStop; };
    };
    return e;
}

ls_bit64 parse_call:(Parser *)p,callee:(ls_bit64)callee{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    ls_bit64 cid = ast_new:p,kind:AST_CALL,line:line,col:col;
    ast_set_child1:p,id:cid,c:callee;
    loop (; ; ; ;){
        or ((cur_kind:p)== TOK_RPAREN || (cur_kind:p)== TOK_EOF){ loopStop; };
        ls_bit64 a = parse_expr:p;
        or (a == 0){ return 0; };
        ast_add_child:p,id:cid,child:a;
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
    };
    expect:p,kind:TOK_RPAREN,msg:"期待 ')'",msglen:0;
    return cid;
}

// 函数名 f:实参,标签:实参 -- 连山绑定式调用
// 首个 token 为冒号，实参写法：
//     - 裸表达式 f:3,str:b        （规范写法）
//     - 括号包裹 f:x,b:(1+2)    （兼容写法，一律剥括号）
//   裸写法以 IDENT ':' 开头 → 按标签处理（即 advance 两次）
//   嵌套调用必须带括号 f:(g:c)；f:g:c 会把 g: 当标签
// ★ 2026-12-20（对齐 C 版 parser.c:652 mem 字段白名单）：mem 的字段名是否为
//   白名单 {base,index,idx,scale,disp,sym}（ptr/len 直接比对，不依赖 NUL）。
open ls_bit64  p_mem_field_ok:(ls_bit64)cp,cl:(ls_bit64)cl{
    or (cl == 3){
        ls_bit64 a0 = ls_plat_loadu8:(cp+0);
        ls_bit64 a1 = ls_plat_loadu8:(cp+1);
        ls_bit64 a2 = ls_plat_loadu8:(cp+2);
        or (a0 == 105 && a1 == 100 && a2 == 120){ return 1; };
        or (a0 == 115 && a1 == 121 && a2 == 109){ return 1; };
    };
    or (cl == 4){
        ls_bit64 b0 = ls_plat_loadu8:(cp+0);
        ls_bit64 b1 = ls_plat_loadu8:(cp+1);
        ls_bit64 b2 = ls_plat_loadu8:(cp+2);
        ls_bit64 b3 = ls_plat_loadu8:(cp+3);
        or (b0 == 98 && b1 == 97 && b2 == 115 && b3 == 101){ return 1; };
        or (b0 == 100 && b1 == 105 && b2 == 115 && b3 == 112){ return 1; };
    };
    or (cl == 5){
        ls_bit64 c0 = ls_plat_loadu8:(cp+0);
        ls_bit64 c1 = ls_plat_loadu8:(cp+1);
        ls_bit64 c2 = ls_plat_loadu8:(cp+2);
        ls_bit64 c3 = ls_plat_loadu8:(cp+3);
        ls_bit64 c4 = ls_plat_loadu8:(cp+4);
        or (c0 == 105 && c1 == 110 && c2 == 100 && c3 == 101 && c4 == 120){ return 1; };
        or (c0 == 115 && c1 == 99 && c2 == 97 && c3 == 108 && c4 == 101){ return 1; };
    };
    return 0;
}

ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee,qual:(ls_bit64)qual{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 cid = ast_new:p,kind:AST_CALL,line:line,col:col;
    advance:p;                      // ':'
    ast_set_child1:p,id:cid,c:callee;
    /* ★ 2026-12-10：绑定式调用标记（flags bit1 = 2），供调用实参数量/名称校验 */
    ls_bit64 _cf0 = get_ast_flags:p,id:cid;
    ast_set_flags:p,id:cid,v:(_cf0 + 2);
    or ((cur_kind:p)== TOK_SEMI){ return cid; };
    or ((cur_kind:p)== TOK_RPAREN){ return cid; };
    loop (; ; ; ;){
        // 标签剥离：IDENT ':' 开头一律当标签
        ls_bit64 cur_lbl = 0;
        ls_bit64 cur_lbl_len = 0;
        or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){
            cur_lbl = cur_str_ptr:p;
            cur_lbl_len = cur_str_len:p;
            advance:p;
            advance:p;
        };
        ls_bit64 _mmem_have = 0;
        ls_bit64 a = 0;
        // ★ 2026-12-20（对齐 C 版 parser.c:633-720）：汇编函数体里 `mem:base:RBP, disp:-8`
        //   的 mem 操作数 —— 外层标签是某个助记符实参标签（cur_lbl 非 0，如 `a:mem:...`），
        //   紧跟着 IDENT "mem" + ':' 时，把 mem 的整条 field:value 链吃进来构造成内层
        //   CALL(mem)，作为这一槽的实参值。字段名白名单：base/index/idx/scale/disp/sym。
        //   逗号后若还是 mem 字段则继续属于 mem；否则逗号属于外层（结束 mem）。
        or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON && cur_lbl != 0){
            ls_bit64 _mc_nm = cur_str_ptr:p;
            ls_bit64 _mc_nl = cur_str_len:p;
            ls_bit64 _lsmem = as_lit:"mem";
            ls_bit64 _is_mem = 0;
            or (_mc_nl == 3){
                ls_bit64 _mc0 = ls_plat_loadu8:(_mc_nm + 0);
                ls_bit64 _mc1 = ls_plat_loadu8:(_mc_nm + 1);
                ls_bit64 _mc2 = ls_plat_loadu8:(_mc_nm + 2);
                or (_mc0 == 109 && _mc1 == 101 && _mc2 == 109){ _is_mem = 1; };
            };
            or (_is_mem == 1){
                ls_bit64 _mline = cur_line:p;
                ls_bit64 _mcol = cur_col:p;
                advance:p;   // 'mem'
                advance:p;   // ':'
                ls_bit64 _mcallee = ast_new:p,kind:AST_IDENT,line:_mline,col:_mcol;
                ast_set_name:p,id:_mcallee,ptr:_mc_nm,len:3;
                ls_bit64 _mcall = ast_new:p,kind:AST_CALL,line:_mline,col:_mcol;
                ast_set_child1:p,id:_mcall,c:_mcallee;
                ls_bit64 _mcf0 = get_ast_flags:p,id:_mcall;
                ast_set_flags:p,id:_mcall,v:(_mcf0 + 2);
                ls_bit64 _mdone = 0;
                loop (; ; ; ;){
                    // 字段名白名单
                    ls_bit64 _fn_ptr = 0;
                    ls_bit64 _fn_len = 0;
                    or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){
                        ls_bit64 _cp = cur_str_ptr:p;
                        ls_bit64 _cl = cur_str_len:p;
                        ls_bit64 _ok = p_mem_field_ok:_cp,cl:_cl;
                        or (_ok == 1){
                            _fn_ptr = _cp;
                            _fn_len = _cl;
                            advance:p; advance:p;
                        };
                    };
                    or (_fn_ptr == 0){ loopStop; };
                    ls_bit64 _fval = 0;
                    or ((cur_kind:p)== TOK_DOT){
                        // sym:.Lstr_0 → 拼成字符串操作数
                        ls_bit64 _sp = cur_str_ptr:p;
                        ls_bit64 _sl = cur_str_len:p;
                        advance:p;
                        loop (; (cur_kind:p)== TOK_DOT || (cur_kind:p)== TOK_IDENT || (cur_kind:p)== TOK_INT_LIT ; ;) {
                            ls_bit64 _mp = cur_str_ptr:p;
                            ls_bit64 _ml = cur_str_len:p;
                            ls_bit64 _nb = ls_alloc:((_sl + _ml) + 1);
                            ls_bit64 _k2 = 0;
                            loop (; _k2 < _sl ; _k2 = _k2 + 1 ;0;) {
                                ls_bit64 _b2 = ls_plat_loadu8:(_sp + _k2) & 255;
                                ls_bit64 _d2 = _nb + _k2;
                                ls_plat_storeu8:_d2,v:_b2;
                            };
                            ls_bit64 _k3 = 0;
                            loop (; _k3 < _ml ; _k3 = _k3 + 1 ;0;) {
                                ls_bit64 _b3 = ls_plat_loadu8:(_mp + _k3) & 255;
                                ls_bit64 _d3 = _nb + (_sl + _k3);
                                ls_plat_storeu8:_d3,v:_b3;
                            };
                            _sp = _nb;
                            _sl = _sl + _ml;
                            advance:p;
                        };
                        ls_bit64 _fl = cur_line:p;
                        ls_bit64 _fc = cur_col:p;
                        _fval = ast_new:p,kind:AST_STRING_LIT,line:_fl,col:_fc;
                        ast_set_name:p,id:_fval,ptr:_sp,len:_sl;
                    } or (1) {
                        _fval = parse_unary:p;
                        or (_fval == 0){ return 0; };
                    };
                    ast_add_child:p,id:_mcall,child:_fval;
                    ast_set_child4:p,id:_fval,c:_fn_ptr;
                    ast_set_child5:p,id:_fval,c:_fn_len;
                    or ((cur_kind:p)== TOK_COMMA){
                        advance:p;
                        // 逗号后还是 mem 字段？是 → 继续；否 → 结束 mem（逗号已在上面吃掉，
                        // 外层循环稍后自然继续下一实参）
                        ls_bit64 _nx_ok = 0;
                        or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){
                            ls_bit64 _nc = cur_str_ptr:p;
                            ls_bit64 _nl = cur_str_len:p;
                            _nx_ok = p_mem_field_ok:_nc,cl:_nl;
                        };
                        or (_nx_ok == 1){ } or (1) { loopStop; };
                    } or (1) {
                        loopStop;
                    };
                };  // ★ 2026-12-20：内层 mem 字段循环（loop (; ; ; ;)）结束
                // mem 吃完 → 挂到外层 call
                ast_add_child:p,id:cid,child:_mcall;
                ls_bit64 _mhcomma = 0;
                or ((cur_kind:p)== TOK_COMMA){ advance:p; _mhcomma = 1; };
                or (_mhcomma == 1){
                    // 逗号已吃 + 下面还有下一实参（标签形式）
                    or ((cur_kind:p)!= TOK_IDENT){ loopStop; };
                } or (1) {
                    or ((cur_kind:p)== TOK_SEMI){ loopStop; };
                    or ((cur_kind:p)== TOK_RPAREN){ loopStop; };
                    or ((cur_kind:p)== TOK_RBRACE){ loopStop; };
                    or ((cur_kind:p)!= TOK_IDENT){ loopStop; };
                    or ((peek_kind:p,off:1)!= TOK_COLON){ loopStop; };
                };
                // ★ 注意：mem 已在外层 cid 上挂好了实参 → 跳过本循环剩下的「解析 a / 挂 a」步骤
                //   用特殊标记：a 设为 0 且跳到 continue。由于连山没有 continue，
                //   这里直接让 a=0 并在下方 or (a == 0){ a = parse_unary } 前加守卫。
                _mmem_have = 1;
            };
        };
        ls_bit64 arg_sl = cur_line:p;
        ls_bit64 arg_sc = cur_col:p;
        or (_mmem_have == 1){} or (1) {
        or ((cur_kind:p)== TOK_LPAREN){
            // 括号包裹：剥 '(' parse_expr 剥 ')'
            advance:p;
            arg_sl = cur_line:p;
            arg_sc = cur_col:p;
            a = parse_expr:p;
            or (a == 0){ return 0; };
            // ★ 2026-12-19（对齐 C 版 parser.c:740-760）：括号实参必须含运算。
            //   f:(a) / f:(7) —— 裸变量/字面量加 () → 报错。
            //   仅当括号内只有一个原子（IDENT/INT_LIT/FLOAT_LIT）且下一个 token 是 ')'
            //   且在同一行时命中（与 C 版 arg_is_bare 判据一致）。
            ls_bit64 _ak = get_ast_kind:p,id:a;
            ls_bit64 _bare = 0;
            or (_ak == AST_IDENT){ _bare = 1; };
            or (_ak == AST_INT_LIT){ _bare = 1; };
            or (_ak == AST_FLOAT_LIT){ _bare = 1; };
            ls_bit64 _cnd = 0;
            or (_bare == 1){ _cnd = 1; };
            ls_bit64 _ckr2 = (cur_kind:p);
            or (_ckr2 != TOK_RPAREN){ _cnd = 0; };
            ls_bit64 _cl2 = (cur_line:p);
            or (_cl2 != arg_sl){ _cnd = 0; };
            or (_cnd == 1){
                ls_bit64 _bh = as_lit:"没有运算就直接写值，例如\n    ls_bit32 e = funcC:a;\n    ls_bit32 f = funcC:7;";
                ls_bit64 _bh_len = ls_strlen:_bh;
                set_error_ex:p,line:arg_sl,col:arg_sc,msg_ptr:"禁止给没有运算的变量加 `()`",msg_len:25,hint_ptr:_bh,hint_len:_bh_len;
                return 0;
            };
            or ((cur_kind:p) != TOK_RPAREN){
                ls_bit64 el = cur_line:p;
                ls_bit64 ec = cur_col:p;
                ls_bit64 _hvX = as_lit:"";
                set_error_ex:p,line:el,col:ec,msg_ptr:"实参括号不匹配",msg_len:21,hint_ptr:_hvX,hint_len:0;
                return 0;
            };
            advance:p;
        };
        or (a == 0){
            a = parse_unary:p;
            or (a == 0){ return 0; };
            ls_bit64 _ck_ar = cur_kind:p;
            or ((tok_is_arith:_ck_ar) == LS_TRUE){
                // ★ 2026-12-16（对齐 C 版 parser.c:1055-1065）：限定名绑定调用
                //   `lib.f:10 + lib.g:20` 的裸实参是单原子；后面的算术符属于
                //   **外层表达式** → 结束本次调用（不报错）。
                or (qual == 1){
                    ast_add_child:p,id:cid,child:a;
                    return cid;
                };
                ls_bit64 al2 = cur_line:p;
                ls_bit64 ac2 = cur_col:p;
                ls_mem *_armsg = as_lit:"运算的变量需要加 `()`";
                set_error_ex:p,line:al2,col:ac2,msg_ptr:_armsg,msg_len:29,hint_ptr:0,hint_len:0;
                return 0;
            };
        };
        or ((get_ast_kind:p,id:a) == AST_CALL){
            /* ★ 2026-12-20（对齐 C 版 parser.c:524 suppress_arg_call_check）：
             *   汇编伪函数体里 `mov:a:RAX,b:RCX` 的 `:RAX` 会被误判为嵌套调用 → 放行 */
            ls_bit64 _ehl = p.err_hint_len;
            or ((_ehl & 9223372036854775808) != 0){
                /* 放行，不报错 */
            } or (1){
                ls_mem *_cm2 = as_lit:"实参中不允许调用函数：被调函数的实参不能是函数调用";
                set_error_ex:p,line:arg_sl,col:arg_sc,msg_ptr:_cm2,msg_len:75,hint_ptr:0,hint_len:0;
                return 0;
            };
        };
        ast_add_child:p,id:cid,child:a;
        /* 记本实参的标签名 ptr（0=无标签）。
         * ★ 2026-12-10 修复：标签不能存 child2 —— 实参可能是 SUBSCRIPT/BINARY/ASSIGN
         *   等「child2 已是语义子节点」的节点，存标签会踩坏下标/右操作数（跨模块数组下标
         *   LOOKUP 失败的根因）。改存 child4（标签名）+ child5（标签长度），
         *   实参节点类型（IDENT/INT/FLOAT/SUBSCRIPT/BINARY/UNARY/MEMBER）均不占用 child4/5。 */
        or (cur_lbl != 0){
            ast_set_child4:p,id:a,c:cur_lbl;
            ast_set_child5:p,id:a,c:cur_lbl_len;
        };
        ls_bit64 _had_comma = 0;
        or ((cur_kind:p)== TOK_COMMA){ advance:p; _had_comma = 1; };
        or (_had_comma == 0){
            // 无逗号：下一个 token 不是标签开头则结束
            or ((cur_kind:p)== TOK_SEMI){ loopStop; };
            or ((cur_kind:p)== TOK_RPAREN){ loopStop; };
            or ((cur_kind:p)== TOK_RBRACE){ loopStop; };
            // ★ 2026-12-16 16:20 对齐 C 版 parser.c:1082：无逗号时必须 break，
            //   只有「下一个是标签式实参（IDENT ':'）」才继续。(x+0) != 0
            //   这类括号实参后面的运算符属于外层表达式 → 结束调用
            // ★ 2026-12-16 16:40 修：逗号后面（_had_comma==1）是普通的下一实参
            //   （如 `f:dst, src, n`），不能要求「IDENT ':'」
            or ((cur_kind:p)!= TOK_IDENT){ loopStop; };
            or ((peek_kind:p,off:1)!= TOK_COLON){ loopStop; };
        };
        };  // ★ 2026-12-20：or (_mmem_have == 1){} or (1) { ... } 结束
    };
    return cid;
}

// v3.0：@fun(cond)调用点契约
//   AST_CALL_CONTRACT（函数协议 @名(传参列表)）
//     child1 = AST_IDENT（被调函数名）
//     child2 = AST_BLOCK（传参列表），ast_int = 传参个数
//     flags bit 11 (2048)= 传参中有表达式（全无 → 打印 + 穿透）
// 传参是否「有表达式」：IDENT/字面量/下标/成员/解引用/强转 视为无表达式
open ls_bit64 arg_has_expr:(Parser *)p,arg_id:(ls_bit64)arg_id{
    or (arg_id == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:arg_id;
    or (k == AST_IDENT){ return 0; }
    or (k == AST_INT_LIT){ return 0; }
    or (k == AST_FLOAT_LIT){ return 0; }
    or (k == AST_STRING_LIT){ return 0; }
    or (k == AST_ARRAY_SUBSCRIPT){ return 0; }
    or (k == AST_MEMBER_ACCESS){ return 0; }
    or (k == AST_DEREF){ return 0; }
    or (k == AST_CAST){ return 0; };
    return 1;
}

// ------------------------------------------------------------
// ============================================================
// ★ 2026-12-08：@ 契约语法整体废弃，与 sema 对齐
//   改用 ENSURE:(条件) 返回契约 / REQUIRE:(条件) 传参契约
//   旧写法 @(...) / @f(...) 一律报错引导
// ============================================================
ls_bit64 at_deprecated:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 _al247 = as_lit:"@ 契约语法已废弃，请改用 ENSURE: / REQUIRE:";
    ls_bit64 _al248 = as_lit:"返回契约写 ENSURE:(条件) T f:(...)，传参契约写 f:(REQUIRE:(条件) T*)a；旧写法 @(...) / @f(...) 一律不再支持";
    ls_bit64 _hv369 = ls_strlen:_al247;
    ls_bit64 _hv370 = ls_strlen:_al248;
    set_error_ex:p,line:line,col:col,msg_ptr:"@ 契约语法已废弃，请改用 ENSURE: / REQUIRE:",msg_len:_hv369,hint_ptr:_al248,hint_len:_hv370;
    return 0;
}

// 以下 4 个入口保留声明（调用方仍可能引用），统一转 at_deprecated 报错
ls_bit64 parse_at_cond:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_contract_var:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_contract_return:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_call_contract:(Parser *)p{
    return at_deprecated:p;
}

ls_bit64 parse_primary:(Parser *)p{
    ls_bit64 k = cur_kind:p;

    /* v3.1：@ 三路分派
     *   @(P) → 谓词（只能出现在 return / 变量声明里，走到这里就是错）
     *   @名字(    → 函数契约
     *   其它      → 报错 */
    or (k == TOK_AT){
        or ((peek_kind:p,off:1)== TOK_LPAREN){
            ls_bit64 _al12 = as_lit:"正确写法：T x = @(条件)(初值);";
            ls_bit64 _bv17 = cur_line:p;
            ls_bit64 _bv18 = cur_col:p;
            set_error_ex:p,line:_bv17,col:_bv18,msg_ptr:"语句级的 @(条件)不成立：变量契约必须写在变量声明里",msg_len:74,hint_ptr:_al12,hint_len:39;
            return 0;
        };
        or ((peek_kind:p,off:2)== TOK_LPAREN){ return parse_call_contract:p; };
        ls_bit64 _al13 = as_lit:"正确写法：return @(条件);";
        ls_bit64 _bv19 = cur_line:p;
        ls_bit64 _bv20 = cur_col:p;
        set_error_ex:p,line:_bv19,col:_bv20,msg_ptr:"返回契约只能在 return 之后出现",msg_len:41,hint_ptr:_al13,hint_len:32;
        return 0;
    };

    or (k == TOK_INT_LIT){ return parse_int_lit:p; };

    or (k == TOK_STRING_LIT){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        ls_bit64 sptr = cur_str_ptr:p;
        ls_bit64 slen = cur_str_len:p;
        advance:p;
        ls_bit64 nid = ast_new:p,kind:AST_STRING_LIT,line:line,col:col;
        ast_set_name:p,id:nid,ptr:sptr,len:slen;
        return nid;
    };

    /* ★ 2026-12-14（伪函数·后汇编分支）：反引号汇编串 `...` 落成 STRING_LIT，
     *   文本原样保留（供 parser_note_false_func 拼接给 codegen）。 */
    or (k == TOK_ASM){
        ls_bit64 asm_line = cur_line:p;
        ls_bit64 asm_col = cur_col:p;
        ls_bit64 asm_ptr = cur_str_ptr:p;
        ls_bit64 asm_len = cur_str_len:p;
        advance:p;
        ls_bit64 asm_id = ast_new:p,kind:AST_STRING_LIT,line:asm_line,col:asm_col;
        ast_set_name:p,id:asm_id,ptr:asm_ptr,len:asm_len;
        return asm_id;
    };

    or (k == TOK_FLOAT_LIT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        ls_bit64 sptr_2 = cur_str_ptr:p;
        ls_bit64 slen_2 = cur_str_len:p;
        advance:p;
        ls_bit64 nid_2 = ast_new:p,kind:AST_FLOAT_LIT,line:line_2,col:col_2;
        ast_set_name:p,id:nid_2,ptr:sptr_2,len:slen_2;
        return nid_2;
    };

    or (k == TOK_IDENT){
        ls_bit64 id = parse_ident_node:p;
        or ((cur_kind:p)== TOK_LPAREN){ return parse_call:p,callee:id; };
        or ((cur_kind:p)== TOK_COLON){ return parse_call_colon:p,callee:id,qual:0; };
        return id;
    };
    or (k == TOK_LPAREN){
        // ===== 显式强转 (T)expr —— 对齐 C 的 (int64_t)x =====
        // 判据："( IDENT " 且 IDENT 是内置类型名
        //      ")" 后面紧跟表达式起始 → 强转；否则普通括号表达式
        ls_bit64 is_cast = 0;
        ls_bit64 cast_is_ptr = 0;
        or ((peek_kind:p,off:1)== TOK_IDENT){
            ls_bit64 ti = p.tok_pos + 1;
            ls_bit64 tptr = get_tok_str_ptr:p,i:ti;
            ls_bit64 tlen = get_tok_str_len:p,i:ti;
            or ((is_builtin_type_name:tptr,len:tlen)== LS_TRUE){
                is_cast = 1;
                or ((peek_kind:p,off:2)== TOK_STAR){ cast_is_ptr = 1; };
            };
        };

        or (is_cast == 1){
            ls_bit64 cline = cur_line:p;
            ls_bit64 ccol  = cur_col:p;
            advance:p;                     // (
            ls_bit64 ti2 = p.tok_pos;
            ls_bit64 tptr2 = get_tok_str_ptr:p,i:ti2;
            ls_bit64 tlen2 = get_tok_str_len:p,i:ti2;
            advance:p;                     // IDENT
            or (cast_is_ptr == 1){ advance:p; };   // *
            or ((cur_kind:p)!= TOK_RPAREN){
                ls_bit64 _bv21 = cur_line:p;
                ls_bit64 _bv22 = cur_col:p;
                set_error:p,line:_bv21,col:_bv22,msg_ptr:"强转缺少 ')'",msg_len:16;
                return 0;
            };
            advance:p;                     // )

            // ")" 后面必须是表达式起始
            ls_bit64 nk = cur_kind:p;
            ls_bit64 starts = 0;
            or (nk == TOK_IDENT || nk == TOK_INT_LIT || nk == TOK_FLOAT_LIT ||
                nk == TOK_STRING_LIT || nk == TOK_ASM || nk == TOK_LPAREN || nk == TOK_MINUS ||
                nk == TOK_NOT || nk == TOK_TILDE || nk == TOK_PLUS){ starts = 1; };
            or (starts == 0){
                ls_bit64 _bv23 = cur_line:p;
                ls_bit64 _bv24 = cur_col:p;
                set_error:p,line:_bv23,col:_bv24,msg_ptr:"强转后缺少表达式",msg_len:24;
                return 0;
            };

            ls_bit64 operand = parse_unary:p;
            or (operand == 0){ return 0; };
            ls_bit64 nid_3 = ast_new:p,kind:AST_CAST,line:cline,col:ccol;
            ls_bit64 np[] = p.ast_name_ptr;
            ls_bit64 nl[] = p.ast_name_len;
            np[nid_3] = tptr2;
            nl[nid_3] = tlen2;
            ast_set_int:p,id:nid_3,v:cast_is_ptr;   // ast_int 存 is_ptr
            ast_set_child1:p,id:nid_3,c:operand;
            return nid_3;
        };

        advance:p;
        ls_bit64 e = parse_expr:p;
        expect:p,kind:TOK_RPAREN,msg:"期待 ')'",msglen:0;
        return e;
    };
    ls_bit64 _bv25 = cur_line:p;
    ls_bit64 _bv26 = cur_col:p;
    set_error:p,line:_bv25,col:_bv26,msg_ptr:"期待表达式（语法错误）",msg_len:0;
    return 0;
}

// ============================================================
// 类型解析
// ============================================================
ls_bit64 parse_type:(Parser *)p{

    ls_bit64 t = cur_kind:p;

    /* const 前缀（唯一合法位置） */
    ls_bit64 is_const = 0;
    or (t == TOK_KW_CONST){
        advance:p;
        is_const = 1;
        t = cur_kind:p;
    };

    /* void / ls_void：不能有 * 和 const */
    or (t == TOK_KW_VOID){
        or (is_const == 1){
            ls_bit64 _bv27 = cur_line:p;
            ls_bit64 _bv28 = cur_col:p;
            set_error:p,line:_bv27,col:_bv28,msg_ptr:"void/ls_void 不能有 const",msg_len:28;
            return 0;
        };
        advance:p;
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        ls_bit64 tid = ast_new:p,kind:AST_TYPE,line:line,col:col;
        ls_bit64 _al14 = as_lit:"ls_void";
        ast_set_name:p,id:tid,ptr:_al14,len:7;
        or ((cur_kind:p)== TOK_STAR){
            ls_bit8 * _al15 = "void/ls_void 不能有指针";
            ls_bit64 _bv29 = cur_line:p;
            ls_bit64 _bv30 = cur_col:p;
            set_error:p,line:_bv29,col:_bv30,msg_ptr:_al15,msg_len:28;
            return 0;
        };
        or ((cur_kind:p)== TOK_LBRACKET){
            ls_bit8 * _al16 = "void/ls_void 不能是数组";
            ls_bit64 _bv31 = cur_line:p;
            ls_bit64 _bv32 = cur_col:p;
            set_error:p,line:_bv31,col:_bv32,msg_ptr:_al16,msg_len:28;
            return 0;
        };
        return tid;
    };

    /* ls_mem：至少一个 * */
    or (t == TOK_KW_LS_MEM){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        ls_bit64 tid_2 = ast_new:p,kind:AST_TYPE,line:line_2,col:col_2;
        ls_bit64 _al17 = as_lit:"ls_mem";
        ast_set_name:p,id:tid_2,ptr:_al17,len:6;
        ls_bit64 flags = 0;
        or (is_const == 1){ flags = flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
        ls_bit64 depth = 0;

        loop (; (cur_kind:p)== TOK_STAR ; depth = depth + 1 ;0;) {
            advance:p;
        };
        // ★ 2026-12-16（对齐 C 版 parser.c:1805 的 2026-11-26 实验）
        //   C 版已屏蔽「ls_mem 后必须跟至少一个 '*'」：实测 ls_mem sm 与 ls_mem *sm 等价
        //   （is_ptr 仍设 LS_TRUE）。自举版用 flags 的 ptr_depth 判 is_ptr → 记 depth 至少 1
        ls_bit64 eff_depth = depth;
        or (eff_depth == 0) { eff_depth = 1; };
        ast_set_flags:p,id:tid_2,v:(flags + eff_depth);   // ← ptr_depth 在 bit 0-3
        return tid_2;
    };

    or (t != TOK_IDENT){
        ls_bit64 _bv33 = cur_line:p;
        ls_bit64 _bv34 = cur_col:p;
        set_error:p,line:_bv33,col:_bv34,msg_ptr:"期待类型名",msg_len:0;
        return 0;
    };
    ls_bit64 line_3 = cur_line:p;
    ls_bit64 col_3 = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;
    ls_bit64 tid_3 = ast_new:p,kind:AST_TYPE,line:line_3,col:col_3;
    ast_set_name:p,id:tid_3,ptr:name_ptr,len:name_len;
    ls_bit64 base_flags = 0;
    or (is_const == 1){ base_flags = base_flags + AST_FLAG_TYPE_IS_CONST; };   // ← bit 4 = is_const
    ast_set_flags:p,id:tid_3,v:base_flags;

    /* 禁止 const 出现在类型名后 */
    or ((cur_kind:p)== TOK_KW_CONST){
        ls_bit8 * _al19 = "const 必须出现在声明第一位（'const T ...'），不能出现在类型名后";
        ls_bit64 _bv35 = cur_line:p;
        ls_bit64 _bv36 = cur_col:p;
        set_error:p,line:_bv35,col:_bv36,msg_ptr:_al19,msg_len:85;
        return 0;
    };

    /* 指针：* / ** / ... */
    loop (; (cur_kind:p)== TOK_STAR ; ; ;){
        advance:p;
        ls_bit64 f0 = get_ast_flags:p,id:tid_3;
        ast_set_flags:p,id:tid_3,v:(f0 + 1);   // ← ptr_depth++，bit 0-3
    };

    /* 数组 */
    ls_bit64 dims[8];
    ls_bit64 di = 0;
    loop (; di < 8 ; di = di + 1; ;){
        dims[di] = 0;
    };
    ls_bit64 n_dims = 0;
    ls_bit64 array_size = 0;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET){
            advance:p;
            // 动态数组 []：n_dims = 0，array_size = -1（哨兵）
            array_size = 0 - 1;
            loopStop;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            ls_bit64 sz = cur_int:p;
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
            or (n_dims < 8){
                dims[n_dims] = sz;
                n_dims = n_dims + 1;
            };
        };
    };

    // 计算 array_size（各维乘积）
    or (n_dims > 0 && array_size != 0 - 1){
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < n_dims ; k = k + 1 ;0;) {
            total = total * dims[k];
        };
        array_size = total;
    };

    ast_set_n_dims:p,id:tid_3,n:0;
    ast_set_array_size:p,id:tid_3,sz:0;
    or (n_dims > 0){
        ls_bit64 k_2 = 0;
        loop (; k_2 < n_dims ; k_2 = k_2 + 1 ;0;) {
            ast_set_array_dim:p,id:tid_3,k:k_2,v:(dims[k_2]);
        };
        ast_set_n_dims:p,id:tid_3,n:n_dims;
        ast_set_array_size:p,id:tid_3,sz:array_size;
    };
    return tid_3;
}


// ============================================================
// 语句解析
// ============================================================
open ls_bit64 parse_block:(Parser *)p;
ls_bit64 parse_stmt:(Parser *)p;
ls_bit64 parse_if:(Parser *)p;
ls_bit64 parse_for:(Parser *)p;
open ls_bit64 parse_or_chain:(Parser *)p;
ls_bit64 parse_expr_stmt:(Parser *)p;
ls_bit64 parse_return:(Parser *)p;
ls_bit64 parse_at_cond:(Parser *)p;
ls_bit64 parse_contract_var:(Parser *)p;
ls_bit64 parse_contract_return:(Parser *)p;
ls_bit64 parse_call_contract:(Parser *)p;
ls_bit64 parse_var_decl_c_style:(Parser *)p,is_const:(ls_bit64)is_const;
open ls_bit64 parse_var_decl_c_style_no_semi:(Parser *)p,is_const:(ls_bit64)is_const;
ls_bit64 parse_func:(Parser *)p,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open;
ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id,fn_line:(ls_bit64)fn_line,fn_col:(ls_bit64)fn_col;
ls_bit64 parse_one_param:(Parser *)p,fid:(ls_bit64)fid;
ls_bit64 parse_contract_pred:(Parser *)p;
ls_bit64 parse_struct:(Parser *)p;
ls_bit64 parse_enum:(Parser *)p;
ls_bit64 parse_typedef:(Parser *)p;
ls_bit64 parse_module:(Parser *)p;
ls_bit64 dump_indent:(ls_bit64)n;
ls_bit64 dump_ast:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 dump_ast_body:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent,base:(ls_bit64)base;
ls_bit64 dump_ast_first:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 dump_child_extra:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent;
ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id;

// ============================================================
// 语句
// ============================================================
open ls_bit64 parse_block:(Parser *)p{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    or ((cur_kind:p)!= TOK_LBRACE){
        set_error:p,line:line,col:col,msg_ptr:"期待 '{'",msg_len:0;
        return 0;
    };
    advance:p;
    ls_bit64 blk = ast_new:p,kind:AST_BLOCK,line:line,col:col;
    // ★ 空块不推荐（不是错误）：打印提示，照常建 BLOCK 节点
    or ((cur_kind:p)== TOK_RBRACE){
        ls_emit_print_str:"发现空块，连山不推荐没有意义的空块 '{}' ";
    };
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 s = parse_stmt:p;
        or (s == 0){ return 0; };
        ast_add_child:p,id:blk,child:s;
    };
    expect:p,kind:TOK_RBRACE,msg:"期待 '}'",msglen:0;
    return blk;
}

ls_bit64 parse_return:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    // v3.1：return @ 后只有两种可能（守门员已保证）
    //   return @(P);     → 返回契约 AST_RETURN_CONTRACT
    //   return @名字(    → 函数契约，当返回值用（包一层 AST_RETURN）
    or ((cur_kind:p)== TOK_AT){
        ls_bit64 inner = 0;
        or ((peek_kind:p,off:1)== TOK_LPAREN){
            inner = parse_contract_return:p;
        };
        or (inner == 0){ return 0; };
        // 返回契约自己已吃掉 ';'；函数契约还要补一个
        or ((get_ast_kind:p,id:inner)== AST_RETURN_CONTRACT){ return inner; };
        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
        ls_bit64 rw = ast_new:p,kind:AST_RETURN,line:line,col:col;
        ast_set_child1:p,id:rw,c:inner;
        return rw;
    };

    ls_bit64 expr = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        expr = parse_expr:p;
        or (expr == 0){ return 0; };
    };
    expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
    ls_bit64 rid = ast_new:p,kind:AST_RETURN,line:line,col:col;
    or (expr != 0){ ast_set_child1:p,id:rid,c:expr; };
    return rid;
}
 
ls_bit64 parse_for:(Parser *)p
{
// ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
    // 4 段报错共用的 hint 缓冲（连山没有块作用域，声明一次即可）
    ls_bit64_size hs_len = 0;
    ls_bit64 hs_p = 0;

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;
    expect:p,kind:TOK_LPAREN,msg:"期待 '('",msglen:0;
    /* init */
    ls_bit64 init = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        or ((cur_kind:p)== TOK_KW_CONST){   /* const */
            advance:p;
            init = parse_var_decl_c_style_no_semi:p,is_const:1;
        };
        or (init == 0 && (cur_kind:p)== TOK_IDENT){
            ls_bit64 pk = peek_kind:p,off:1;
            or (pk == TOK_IDENT){
                init = parse_var_decl_c_style_no_semi:p,is_const:0;
            };
            or (pk == TOK_STAR){
                init = parse_var_decl_c_style_no_semi:p,is_const:0;
            };
        };
        or ((cur_kind:p)== TOK_KW_LS_MEM){   /* ls_mem */
            init = parse_var_decl_c_style_no_semi:p,is_const:0;
        };
        or (init == 0){
            ls_bit64 e0 = parse_expr:p;
            or (e0 == 0){ return 0; };
            ls_bit64 stmt = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
            ast_set_child1:p,id:stmt,c:e0;
            init = stmt;
        };
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_a = 256;
        ls_mem *hs_mb_a = ls_ar_alloc_t:(hs_len_a + 1);
        ls_bit64 hs_p_a = hs_mb_a;
        put_str:(hs_p_a + 0),src:"loop 是四段式，4 个分号： ",n:35;
        put_str:(hs_p_a + 35),src:"  loop (init; cond; step;;)    ← 4 个，省略 extra ",n:56;
        put_str:(hs_p_a + 91),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:55;
        put_str:(hs_p_a + 146),src:"示例： ",n:10;
        put_str:(hs_p_a + 156),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:42;
        put_str:(hs_p_a + 198),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:58;
        put_str:(hs_p_a + 256),src:"",n:0;
        ls_bit64 _bv37 = cur_line:p;
        ls_bit64 _bv38 = cur_col:p;
        set_error_ex:p,line:_bv37,col:_bv38,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_a,hint_len:hs_len_a;
        return 0;
    };
    advance:p;


    /* cond */
    ls_bit64 cond = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        cond = parse_expr:p;
        or (cond == 0){ return 0; };
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_b = 256;
        ls_mem *hs_mb_b = ls_ar_alloc_t:(hs_len_b + 1);
        ls_bit64 hs_p_b = hs_mb_b;
        put_str:(hs_p_b + 0),src:"loop 是四段式，4 个分号： ",n:35;
        put_str:(hs_p_b + 35),src:"  loop (init; cond; step;;)    ← 4 个，省略 extra ",n:56;
        put_str:(hs_p_b + 91),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:55;
        put_str:(hs_p_b + 146),src:"示例： ",n:10;
        put_str:(hs_p_b + 156),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:42;
        put_str:(hs_p_b + 198),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:58;
        put_str:(hs_p_b + 256),src:"",n:0;
        ls_bit64 _bv39 = cur_line:p;
        ls_bit64 _bv40 = cur_col:p;
        set_error_ex:p,line:_bv39,col:_bv40,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_b,hint_len:hs_len_b;
        return 0;
    };
    advance:p;


    /* step */
    ls_bit64 step = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        step = parse_expr:p;
        or (step == 0){ return 0; };
        ls_bit64 stmt2 = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
        ast_set_child1:p,id:stmt2,c:step;
        step = stmt2;
    };
        or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_c = 256;
        ls_mem *hs_mb_c = ls_ar_alloc_t:(hs_len_c + 1);
        ls_bit64 hs_p_c = hs_mb_c;
        put_str:(hs_p_c + 0),src:"loop 是四段式，4 个分号： ",n:35;
        put_str:(hs_p_c + 35),src:"  loop (init; cond; step;;)    ← 4 个，省略 extra ",n:56;
        put_str:(hs_p_c + 91),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:55;
        put_str:(hs_p_c + 146),src:"示例： ",n:10;
        put_str:(hs_p_c + 156),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:42;
        put_str:(hs_p_c + 198),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:58;
        put_str:(hs_p_c + 256),src:"",n:0;
        ls_bit64 _bv41 = cur_line:p;
        ls_bit64 _bv42 = cur_col:p;
        set_error_ex:p,line:_bv41,col:_bv42,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_c,hint_len:hs_len_c;
        return 0;
    };
    advance:p;


    /* extra：第 4 段，与 init/cond/step 同在括号内
     *   0 / 省略 → 先判断后执行（loop / while）
     *   1 / LS_TRUE / LS_UNKNOWN → 先执行后判断（do-while）
     *   其它常量 → 先判断后执行；变量 → 报错 */
    ls_bit64 extra = 0;
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;                 /* 空 extra：loop (a; b; c; ;)*/
    };
    or ((cur_kind:p)!= TOK_SEMI && (cur_kind:p)!= TOK_RPAREN){
        extra = parse_expr:p;
        or (extra == 0){ return 0; };
            or ((cur_kind:p)!= TOK_SEMI){
        // ===== v2.0 hint msgs（sync_v2_hint_msgs.py）=====
        ls_bit64 hs_len_d = 256;
        ls_mem *hs_mb_d = ls_ar_alloc_t:(hs_len_d + 1);
        ls_bit64 hs_p_d = hs_mb_d;
        put_str:(hs_p_d + 0),src:"loop 是四段式，4 个分号： ",n:35;
        put_str:(hs_p_d + 35),src:"  loop (init; cond; step;;)    ← 4 个，省略 extra ",n:56;
        put_str:(hs_p_d + 91),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:55;
        put_str:(hs_p_d + 146),src:"示例： ",n:10;
        put_str:(hs_p_d + 156),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:42;
        put_str:(hs_p_d + 198),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:58;
        put_str:(hs_p_d + 256),src:"",n:0;
        ls_bit64 _bv43 = cur_line:p;
        ls_bit64 _bv44 = cur_col:p;
        set_error_ex:p,line:_bv43,col:_bv44,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_d,hint_len:hs_len_d;
        return 0;
    };
    advance:p;

    };

    expect:p,kind:TOK_RPAREN,msg:"期待 ')'",msglen:0;

    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };

    // ★ 2026-12-06：loop 语句必须以 ';' 结尾（与 C 版一致）
    or ((cur_kind:p)!= TOK_SEMI){
        ls_bit64 hs_len_s = 97;
        ls_mem *hs_mb_s = ls_ar_alloc_t:(hs_len_s + 1);
        ls_bit64 hs_p_s = hs_mb_s;
        put_str:(hs_p_s + 0),src:"loop 是完整语句，必须以 ';' 结尾：\n",n:47;
        put_str:(hs_p_s + 72),src:"  ✓ loop (...) { ... };",n:25;
        put_str:(hs_p_s + 97),src:"",n:0;
        set_error_ex:p,line:line,col:col,msg_ptr:"loop 循环体后缺少 ';'",msg_len:27,hint_ptr:hs_p_s,hint_len:hs_len_s;
        return 0;
    };
    advance:p;

    ls_bit64 nid = ast_new:p,kind:AST_FOR,line:line,col:col;
    or (init != 0){ ast_set_child1:p,id:nid,c:init; };
    or (cond != 0){ ast_set_child2:p,id:nid,c:cond; };
    or (step != 0){ ast_set_child3:p,id:nid,c:step; };
    ast_set_child4:p,id:nid,c:body;
    or (extra != 0){ ast_set_child5:p,id:nid,c:extra; };
    return nid;
}

// ============================================================
// if 降级为 or 链（对齐 C 版 parse_if）
//   if (C){ A } else { B }  →  or (C){ A } or (1){ B };
//   判定「语句开头是不是变量声明」需要作用域类型表（known_types）
// ============================================================

// k 这个 token 能否当类型名用（ls_mem / 已知类型名）
ls_bool tok_is_type_kind:(Parser *)p,idx:(ls_bit64)idx{
    ls_bit64 k = get_tok_kind:p,i:idx;
    or (k == TOK_KW_LS_MEM){ return LS_TRUE; };
    or (k != TOK_IDENT){ return LS_FALSE; };
    ls_bit64 ptr = get_tok_str_ptr:p,i:idx;
    ls_bit64 len = get_tok_str_len:p,i:idx;
    or (ptr == 0 || len == 0){ return LS_FALSE; };
    or ((tns_has_ls:p,name_ptr:ptr,len:len)== 1){ return LS_TRUE; };
    return LS_FALSE;
}

ls_bool tok_is_lit:(Parser *)p,idx:(ls_bit64)idx{
    ls_bit64 k = get_tok_kind:p,i:idx;
    or (k == TOK_INT_LIT){ return LS_TRUE; };
    or (k == TOK_FLOAT_LIT){ return LS_TRUE; };
    or (k == TOK_STRING_LIT){ return LS_TRUE; };
    or (k == TOK_ASM){ return LS_TRUE; };
    return LS_FALSE;
}

// 语句开头是不是变量声明（对齐 C 版 if_start_collect）
ls_bit64 if_start_collect:(Parser *)p{
    ls_bit64 idx = p.tok_pos;
    or ((get_tok_kind:p,i:idx)== TOK_KW_CONST){
        idx = idx + 1;
    };
    or ((tok_is_type_kind:p,idx:idx)== LS_TRUE){ return 1; };
    or ((get_tok_kind:p,i:idx)== TOK_STAR){ idx = idx + 1; };
    or ((tok_is_type_kind:p,idx:idx)== LS_FALSE){ return 0; };
    or ((get_tok_kind:p,i:(idx + 1))== TOK_IDENT || (tok_is_lit:p,idx:(idx + 1))== LS_TRUE){ return 1; };
    return 0;
}

// 收集语句序列（到 '}' 或 EOF），返回第一句 ast_id，n 存到 p.ast_int? 改用 out 缓冲
//   这里用「块内连续 ast_id」—— ast_new 是顺序分配，所以首尾 id 连续
ls_bit64 parse_stmt_seq:(Parser *)p,out_first:(ls_bit64 *)out_first,out_n:(ls_bit64 *)out_n,out_last:(ls_bit64 *)out_last{
    *out_first = 0;
    *out_n = 0;
    *out_last = 0;
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 sid = parse_stmt:p;
        or (sid == 0){ return 0; };
        or (*out_n == 0){ *out_first = sid; };
        *out_last = sid;
        *out_n = *out_n + 1;
    };
    return 1;
}

// ============================================================
// ★ 2026-12-08：if/else 已废弃（对齐 C 版 2026-11-09），改报错引导 or 链
//   if(C){A}else{B}  →  or(C){A} or(1){B};
// ============================================================
ls_bit64 parse_if:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64_size hi_len = 203;
    ls_mem *hi_mb = ls_ar_alloc_t:(hi_len + 1);
    ls_bit64 hi_p = hi_mb;
    put_str:(hi_p + 0),src:"正确写法： ",n:16;
    put_str:(hi_p + 16),src:"  if (C){ A } else { B } ",n:25;
    put_str:(hi_p + 42),src:"  → or (C){ A } ",n:18;
    put_str:(hi_p + 61),src:"    or (1){ B }; ",n:17;
    put_str:(hi_p + 79),src:" ",n:1;
    put_str:(hi_p + 80),src:"else if 链： ",n:15;
    put_str:(hi_p + 95),src:"  if (C1){ A1 } else if (C2){ A2 } else { A3 }\n",n:47;
    put_str:(hi_p + 144),src:"  → or (C1){ A1 }\n",n:20;
    put_str:(hi_p + 165),src:"    or (C2){ A2 } ",n:18;
    put_str:(hi_p + 184),src:"    or (1){ A3 };",n:17;
    put_str:(hi_p + 203),src:"",n:0;
    set_error_ex:p,line:line,col:col,msg_ptr:"if 已废弃，请用 or 链（if(C){A}else{B} → or(C){A}or(1){B};）",msg_len:71,hint_ptr:hi_p,hint_len:hi_len;
    return 0;
}
open ls_bit64 parse_or_chain:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 chain = ast_new:p,kind:AST_OR_CHAIN,line:line,col:col;
    loop (; (cur_kind:p)== TOK_KW_OR ; ; ;){
        advance:p;
        expect:p,kind:TOK_LPAREN,msg:"期待 '('",msglen:0;
        ls_bit64 cond = parse_expr:p;
        or (cond == 0){ return 0; };
        expect:p,kind:TOK_RPAREN,msg:"期待 ')'",msglen:0;
        ls_bit64 body = parse_block:p;
        or (body == 0){ return 0; };
        ls_bit64 branch = ast_new:p,kind:AST_OR_BRANCH,line:line,col:col;
        ast_set_child1:p,id:branch,c:cond;
        ast_set_child2:p,id:branch,c:body;
        ast_add_child:p,id:chain,child:branch;
        or ((cur_kind:p)== TOK_SEMI){
            advance:p;
            loopStop;
        };
        or ((cur_kind:p)!= TOK_KW_OR){
            // ===== v2.0 hint msgs2（sync_v2_hint_msgs2.py）=====
            ls_bit64_size ho_len = 280;
            ls_mem *ho_mb = ls_ar_alloc_t:(ho_len + 1);
            ls_bit64 ho_p = ho_mb;
            put_str:(ho_p + 0),src:"原因：or 链中间不能插入其它语句。 ",n:49;
            put_str:(ho_p + 49),src:"正确写法 A（整条链结束）： ",n:39;
            put_str:(ho_p + 88),src:"  or (C1){ A1 } ",n:16;
            put_str:(ho_p + 104),src:"  or (C2){ A2 };   ← 加 ; 结束整链 ",n:42;
            put_str:(ho_p + 146),src:"\n",n:1;
            put_str:(ho_p + 147),src:"正确写法 B（两条独立链）： ",n:39;
            put_str:(ho_p + 186),src:"  or (C1){ A1 };   ← 链 1 结束 ",n:36;
            put_str:(ho_p + 222),src:"  其它语句; ",n:16;
            put_str:(ho_p + 238),src:"  or (C2){ A2 };   ← 链 2 开始/结束",n:42;
            ls_bit64 _bv49 = cur_line:p;
            ls_bit64 _bv50 = cur_col:p;
            set_error_ex:p,line:_bv49,col:_bv50,msg_ptr:"一个or组成的or链必须有';'结尾。(no code between or blocks)",msg_len:70,hint_ptr:ho_p,hint_len:ho_len;
            return 0;
        };
    };
    return chain;
}

// === or 链多臂 → SWITCH 分派标记（对齐 C 版 parser.c mark_or_chain_dispatch）===
// 判定每臂都是 `ident == 常量` 形态，且 body 无 stop_or，则给 chain 打 AST_FLAG_OR_SWITCH(256)，
// 供 ir 的 build_or_chain 生成 SWITCH 跳转表（否则退化成 if 链）。
ls_bit64 or_cond_is_eq_ident_int:(Parser *)p,cond:(ls_bit64)cond{
    ls_bit64 ck = get_ast_kind:p,id:cond;
    or (ck != AST_BINARY){ return 0; };
    ls_bit64 cop = get_ast_op:p,id:cond;
    or (cop != AST_OP_EQ){ return 0; };
    ls_bit64 lhs = get_ast_child1:p,id:cond;
    ls_bit64 rhs = get_ast_child2:p,id:cond;
    or (lhs == 0 || rhs == 0){ return 0; };
    ls_bit64 lk = get_ast_kind:p,id:lhs;
    or (lk != AST_IDENT){ return 0; };
    ls_bit64 rk = get_ast_kind:p,id:rhs;
    or (rk != AST_INT_LIT){ return 0; };
    return 1;
}

ls_bit64 or_body_is_terminal:(Parser *)p,body:(ls_bit64)body{
    or (body == 0){ return 0; };
    ls_bit64 bk = get_ast_kind:p,id:body;
    or (bk != AST_BLOCK){ return 0; };
    ls_bit64 n = ast_child_count:p,id:body;
    or (n == 0){ return 0; };
    ls_bit64 last = ast_child:p,id:body,i:(n - 1);
    or (last == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:last;
    or (k == AST_RETURN){ return 1; };
    or (k == AST_BREAK){ return 1; };
    return 0;
}

ls_bit64 or_body_has_stop_or:(Parser *)p,body:(ls_bit64)body{
    or (body == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:body;
    or (k == AST_STOP_OR){ return 1; };
    or (k == AST_BLOCK){
        ls_bit64 n = ast_child_count:p,id:body;
        ls_bit64 i = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 _ch = ast_child:p,id:body,i:i;
            ls_bit64 r = or_body_has_stop_or:p,body:_ch;
            or (r == 1){ return 1; };
        };
        return 0;
    };
    or (k == AST_IF){
        ls_bit64 _c2 = get_ast_child2:p,id:body;
        ls_bit64 r2 = or_body_has_stop_or:p,body:_c2;
        or (r2 == 1){ return 1; };
        ls_bit64 _c3 = get_ast_child3:p,id:body;
        ls_bit64 r3 = or_body_has_stop_or:p,body:_c3;
        or (r3 == 1){ return 1; };
        return 0;
    };
    or (k == AST_FOR){
        ls_bit64 _fb = get_ast_child3:p,id:body;
        return or_body_has_stop_or:p,body:_fb;
    };
    or (k == AST_OR_CHAIN){
        ls_bit64 nr = ast_child_count:p,id:body;
        ls_bit64 ir = 0;
        loop (; ir < nr ; ir = ir + 1 ;0;) {
            ls_bit64 b = ast_child:p,id:body,i:ir;
            or (b != 0){
                ls_bit64 _ob = get_ast_child2:p,id:b;
                ls_bit64 ro = or_body_has_stop_or:p,body:_ob;
                or (ro == 1){ return 1; };
            };
        };
        return 0;
    };
    return 0;
}

ls_bit64 mark_or_chain_dispatch:(Parser *)p,chain:(ls_bit64)chain{
    ls_bit64 n = ast_child_count:p,id:chain;
    or (n < 3){ return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 b = ast_child:p,id:chain,i:i;
        or (b == 0){ return 0; };
        ls_bit64 cond = get_ast_child1:p,id:b;
        ls_bit64 eqc = or_cond_is_eq_ident_int:p,cond:cond;
        or (eqc == 0){ return 0; };
        ls_bit64 body = get_ast_child2:p,id:b;
        ls_bit64 hs = or_body_has_stop_or:p,body:body;
        or (hs == 1){ return 0; };
    };
    ls_bit64 _cf = get_ast_flags:p,id:chain;
    ast_set_flags:p,id:chain,v:(_cf + 256);
    ls_bit64 unreachable = 0;
    i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_bit64 br = ast_child:p,id:chain,i:i;
        or (br != 0){
            or (unreachable == 1){
                ls_bit64 _bf = get_ast_flags:p,id:br;
                ast_set_flags:p,id:br,v:(_bf + 512);
            };
            ls_bit64 _tb = get_ast_child2:p,id:br;
            ls_bit64 term = or_body_is_terminal:p,body:_tb;
            or (term == 1){
                unreachable = 1;
            };
        };
    };
    return 0;
}

// 单遍解析 + 事后降级：单臂 or 链 → BLOCK{IF}，对齐 C 版 ls_ast_chain_as_single_statement
ls_bit64 or_chain_to_if:(Parser *)p{
    ls_bit64 chain = parse_or_chain:p;
    or (chain == 0){ return 0; };
    or ((ast_child_count:p,id:chain)== 1){
        ls_bit64 br = ast_child:p,id:chain,i:0;
        // ★ 2026-12-16：line/col 用 or 链的位置（or 关键字行），不是解析完的当前位置
        ls_bit64 _cl[] = p.ast_line;
        ls_bit64 _cc2[] = p.ast_col;
        ls_bit64 line = _cl[chain];
        ls_bit64 col = _cc2[chain];
        ls_bit64 ifn = ast_new:p,kind:AST_IF,line:line,col:col;
        ls_bit64 child1_L2997 = get_ast_child1:p,id:br;
        ast_set_child1:p,id:ifn,c:child1_L2997;
        ls_bit64 child2_L2999 = get_ast_child2:p,id:br;
        ast_set_child2:p,id:ifn,c:child2_L2999;
        ls_bit64 wrap = ast_new:p,kind:AST_BLOCK,line:line,col:col;
        ast_add_child:p,id:wrap,child:ifn;
        return wrap;
    };
    mark_or_chain_dispatch:p,chain:chain;
    return chain;
}

ls_bit64 parse_expr_stmt:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 e = parse_expr:p;
    or (e == 0){ return 0; };
    expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
    /* v3.0：@fun(...)作独立语句时直接返回契约节点 */
    or ((get_ast_kind:p,id:e)== AST_CALL_CONTRACT){ return e; };
    ls_bit64 sid = ast_new:p,kind:AST_EXPR_STMT,line:line,col:col;
    ast_set_child1:p,id:sid,c:e;
    return sid;
}



ls_bit64 parse_stmt:(Parser *)p{

    ls_bit64 k = cur_kind:p;

    /* const */
    or (k == TOK_KW_CONST){
        advance:p;
        return parse_var_decl_c_style:p,is_const:1;
    };

    /* { */
    or (k == TOK_LBRACE){
        // ★ 2026-12-20（§4.1 A）：{ "k": v } → JSON 对象字面量（否则仍是块）
        ls_bit64 _jp1 = peek_kind:p,off:1;
        ls_bit64 _jp2 = peek_kind:p,off:2;
        or (_jp1 == TOK_STRING_LIT && _jp2 == TOK_COLON) {
            ls_bit64 _jobj = parse_json_obj:p;
            or (_jobj == 0){ return 0; };
            expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
            ls_bit64 _jline = cur_line:p;
            ls_bit64 _jcol = cur_col:p;
            ls_bit64 _jst = ast_new:p,kind:AST_EXPR_STMT,line:_jline,col:_jcol;
            ast_set_child1:p,id:_jst,c:_jobj;
            return _jst;
        };
        return parse_block:p;
    };

    /* loopStop */
    or (k == TOK_KW_BREAK){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
        ls_bit64 nid = ast_new:p,kind:AST_BREAK,line:line,col:col;
        return nid;
    };

    /* stop_or */
    or (k == TOK_KW_OR_NEXT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
        ls_bit64 nid_2 = ast_new:p,kind:AST_STOP_OR,line:line_2,col:col_2;
        return nid_2;
    };

    /* if */
    or (k == TOK_KW_IF){ return parse_if:p; };

    /* for */
    or (k == TOK_KW_FOR){ return parse_for:p; };

    /* or 链 */
    or (k == TOK_KW_OR){ return or_chain_to_if:p; };

    /* return */
    or (k == TOK_KW_RETURN){ return parse_return:p; };

    /* ls_void 不能声明变量 */
    or (k == TOK_KW_VOID){
        ls_bit8 * _al21 = "void/ls_void 不能声明变量";
        ls_bit64 _bv51 = cur_line:p;
        ls_bit64 _bv52 = cur_col:p;
        set_error:p,line:_bv51,col:_bv52,msg_ptr:_al21,msg_len:31;
        return 0;
    };

    /* ls_mem *mem = ...; */
    or (k == TOK_KW_LS_MEM){ return parse_var_decl_c_style:p,is_const:0; };

    /* IDENT 开头：C 风格变量声明 或 表达式 */
    or (k == TOK_IDENT){
        ls_bit64 pk = peek_kind:p,off:1;

        /* a b; → 一定是声明 */
        or (pk == TOK_IDENT){
            return parse_var_decl_c_style:p,is_const:0;
        };

        /* a * ...; → 一律当声明（连山语法里 a*b 语句开头无意义） */
        or (pk == TOK_STAR){
            return parse_var_decl_c_style:p,is_const:0;
        };

        /* 其他 → 表达式 */
        return parse_expr_stmt:p;
    };

    return parse_expr_stmt:p;
}

/* C 风格变量声明：type name [= init]; */
ls_bit64 parse_var_decl_c_style:(Parser *)p,is_const:(ls_bit64)is_const{

    ls_bit64 type = parse_type:p;
    or (type == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv53 = cur_line:p;
        ls_bit64 _bv54 = cur_col:p;
        set_error:p,line:_bv53,col:_bv54,msg_ptr:"期待变量名",msg_len:0;
        return 0;
    };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 数组维度 name[N][M] 或 name[]（S5.3：存到 AST_TYPE） */
    ls_bit64 d_dims[8];
    ls_bit64 d_di = 0;
    loop (; d_di < 8 ; ;){ d_dims[d_di] = 0; d_di = d_di + 1; };
    ls_bit64 d_n_dims = 0;
    ls_bit64 d_is_dynamic = 0;
    // ★ 2026-12-16（对齐 C 版 §9.18 C99 VLA）：`ls_bit64 a[k]` 维度是表达式不是常量
    ls_mem *d_vla_m = ls_alloc:64;
    ls_bit64 d_vla[] = d_vla_m;
    ls_bit64 d_n_vla = 0;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET){
            advance:p;
            d_is_dynamic = 1;
            loopStop;
        };
        ls_bit64 d_handled = 0;
        or ((cur_kind:p)== TOK_INT_LIT){
            ls_bit64 sz = cur_int:p;
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
            or (d_n_dims < 8){
                d_dims[d_n_dims] = sz;
                d_n_dims = d_n_dims + 1;
            };
            d_handled = 1;
        };
        or (d_handled == 0 && (cur_kind:p)!= TOK_RBRACKET){
            // VLA：维度是变量/表达式 → 记 AST 表达式 id，dims 填 0
            ls_bit64 dexpr = parse_expr:p;
            or (dexpr == 0) { return 0; };
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
            or (d_n_dims < 8){
                // ★ VLA 维度槽：存负的 dim 表达式 AST id（IR 用 0 - v 还原）
                d_dims[d_n_dims] = 0 - dexpr;
                or (d_n_vla < 8) { d_vla[d_n_vla] = dexpr; };
                d_n_vla = d_n_vla + 1;
                d_n_dims = d_n_dims + 1;
            };
        };
    };

    // 写 type：array_size / n_dims / array_dims（照 C 版）
    ast_set_n_dims:p,id:type,n:0;
    ast_set_array_size:p,id:type,sz:0;


    or (d_is_dynamic == 1){
        ast_set_array_size:p,id:type,sz:(0 - 1);
    };
    or (d_n_dims > 0 && d_is_dynamic == 0){
        ls_bit64 total = 1;
        ls_bit64 k = 0;
        loop (; k < d_n_dims ; ;){ total = total * d_dims[k]; k = k + 1; };
        k = 0;
        loop (; k < d_n_dims ; k = k + 1 ;0;) {
            ast_set_array_dim:p,id:type,k:k,v:(d_dims[k]);
        };
        ast_set_n_dims:p,id:type,n:d_n_dims;
        // ★ 2026-12-16：VLA（有任一维为表达式）→ array_size = -2（C99 VLA 标记）
        or (d_n_vla > 0) { total = 0 - 2; };
        ast_set_array_size:p,id:type,sz:total;
    };

    ls_bit64 init = 0;
    or ((cur_kind:p)== TOK_ASSIGN){
        advance:p;
        // v3.1：= 后接 @( → 变量契约；接 @名字( → 函数契约表达式
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)== TOK_LPAREN){
            init = parse_contract_var:p;
        }
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)!= TOK_LPAREN){
            init = parse_expr:p;
        }
        or ((cur_kind:p)!= TOK_AT && (cur_kind:p)== TOK_LBRACE){
            ls_bit64 _vp1 = peek_kind:p,off:1;
            ls_bit64 _vp2 = peek_kind:p,off:2;
            ls_bit64 _visjson = 0;
            or (_vp1 == TOK_STRING_LIT && _vp2 == TOK_COLON){ _visjson = 1; };
            or (_vp1 == TOK_RBRACE){ _visjson = 1; };
            or (_visjson == 1){ init = parse_json_obj:p; };
            or (_visjson == 0){ init = parse_init_list:p; };
        }
        or ((cur_kind:p)!= TOK_AT && (cur_kind:p)!= TOK_LBRACE){
            init = parse_expr:p;
        };
        or (init == 0){ return 0; };
    };

    expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;

    ls_bit64 vid = ast_new:p,kind:AST_VAR_DECL,line:line,col:col;
    ast_set_name:p,id:vid,ptr:name_ptr,len:name_len;
    ast_set_child1:p,id:vid,c:type;
    or (init != 0){ ast_set_child2:p,id:vid,c:init; };
    or (is_const == 1){
        ls_bit64 f0 = get_ast_flags:p,id:vid;
        ast_set_flags:p,id:vid,v:(f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

/* C 风格变量声明（不消费 ;）—— for init 用 */
open ls_bit64 parse_var_decl_c_style_no_semi:(Parser *)p,is_const:(ls_bit64)is_const{
    ls_bit64 type = parse_type:p;
    or (type == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv55 = cur_line:p;
        ls_bit64 _bv56 = cur_col:p;
        set_error:p,line:_bv55,col:_bv56,msg_ptr:"期待变量名",msg_len:0;
        return 0;
    };
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_SEMI){
            advance:p;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
        };
    };

    ls_bit64 init = 0;
    or ((cur_kind:p)== TOK_ASSIGN){
        advance:p;
        // v3.1：= 后接 @( → 变量契约；接 @名字( → 函数契约表达式
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)== TOK_LPAREN){
            init = parse_contract_var:p;
        };
        or ((cur_kind:p)== TOK_AT && (peek_kind:p,off:1)!= TOK_LPAREN){
            init = parse_expr:p;
        };
        or ((cur_kind:p)!= TOK_AT){
            init = parse_expr:p;
        };
        or (init == 0){ return 0; };
    };

    ls_bit64 vid = ast_new:p,kind:4,line:line,col:col;
    ast_set_name:p,id:vid,ptr:name_ptr,len:name_len;
    ast_set_child1:p,id:vid,c:type;
    or (init != 0){ ast_set_child2:p,id:vid,c:init; };
    or (is_const == 1){
        ls_bit64 f0 = get_ast_flags:p,id:vid;
        ast_set_flags:p,id:vid,v:(f0 + AST_FLAG_VAR_IS_CONST);
    };
    return vid;
}

// ============================================================
// 函数解析
// ============================================================
ls_bit64 parse_func:(Parser *)p,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    /* ★ 2026-12-03（对齐 C 版 parse_func）：ENSURE:(条件) T f:(...) —— 返回契约。
       连山侧 AST_FUNC_DECL 没有 ensure_cond 字段，只做语法接受（消费谓词），
       语义检查（sema）待另有契约时再补。 */
    ls_bit64 ensure_id = parse_contract_pred:p;
    or ((p.status)!= 0){ return 0; };
    /* 返回类型 */
    ls_bit64 ret_type = parse_type:p;
    or (ret_type == 0){ return 0; };

    /* 返回类型不能 const */
    ls_bit64 rf = get_ast_flags:p,id:ret_type;
    or ((rf & AST_FLAG_TYPE_IS_CONST)!= 0){
        set_error:p,line:line,col:col,msg_ptr:"函数返回类型不能用 const",msg_len:33;
        return 0;
    };

    /* 函数名 */
    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv57 = cur_line:p;
        ls_bit64 _bv58 = cur_col:p;
        set_error:p,line:_bv57,col:_bv58,msg_ptr:"期待函数名",msg_len:0;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    ls_bit64 _name_ln = cur_line:p;
    ls_bit64 _name_cl = cur_col:p;
    advance:p;

    /* 新语法：函数名后紧跟 ':' → 双份形参声明 */
    or ((cur_kind:p)== TOK_COLON){
        return parse_func_colon:p,ret_type:ret_type,name_ptr:name_ptr,name_len:name_len,is_static:is_static,is_extern:is_extern,is_open:is_open,ensure_id:ensure_id,fn_line:_name_ln,fn_col:_name_cl;
    };

    /* ★ 2026-12-13：只支持新连山语法 —— 函数名后非 ':' 即旧 C 语法 `T f(T a)`，
       对齐 C 版 LEGACY_C_SYNTAX==0，直接报错（不再解析旧式形参）。
       报错定位在函数名（对齐 C 版 name_tok.pos）。 */
    or ((cur_kind:p)!= TOK_LPAREN){
        ls_bit64 _bv_leg = cur_line:p;
        ls_bit64 _bv_legc = cur_col:p;
        set_error:p,line:_bv_leg,col:_bv_legc,msg_ptr:"期待 '('",msg_len:0;
        return 0;
    };
    or (1) {
        ls_bit8 * _al_leg = "不支持传统的函数声明/实现方式，请使用连山语法。";
        ls_bit64 _hint_leg = as_lit:"正确写法：\n  ls_bit64 f:(ls_bit64)a { ... }\n  零参用 ls_bit64 f:() { ... }\n  形参写成「名字:(类型)」双份形参，多个用逗号分隔：\n  ls_bit64 f:(ls_bit64)a,str:(ls_bit64*)b { ... }";
        set_error_ex:p,line:_name_ln,col:_name_cl,msg_ptr:_al_leg,msg_len:72,hint_ptr:_hint_leg,hint_len:0;
        return 0;
    };

    expect:p,kind:TOK_LPAREN,msg:"期待 '('",msglen:0;

    /* 禁止 (void)/ (ls_void)空参数 */
    or ((cur_kind:p)== TOK_KW_VOID && (peek_kind:p,off:1)== TOK_RPAREN){
        ls_bit8 * _al22 = "空参数请用 '()'，不要用 '(void)' 或 '(ls_void)'";
        ls_bit64 _bv59 = cur_line:p;
        ls_bit64 _bv60 = cur_col:p;
        set_error:p,line:_bv59,col:_bv60,msg_ptr:_al22,msg_len:57;
        return 0;
    };

    ls_bit64 fid = ast_new:p,kind:AST_FUNC_DECL,line:line,col:col;
    ast_set_name:p,id:fid,ptr:name_ptr,len:name_len;
    ast_set_int:p,id:fid,v:0;   // 参数个数累计（对齐 C 版 n_params）
    ls_bit64 f0 = 0;
    or (is_extern != 0){ f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0){ f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags:p,id:fid,v:f0;
    ast_set_child3:p,id:fid,c:ret_type;   // S4: 存 ret_type
    // ★ 2026-12-03（对齐 sema_ls get_ensure_cond）：ENSURE: 条件挂 child4
    or (ensure_id != 0){
        ls_bit64 en = ast_new:p,kind:AST_ENSURE_COND,line:line,col:col;
        ast_set_child1:p,id:en,c:ensure_id;
        ast_set_child4:p,id:fid,c:en;
    };

    /* 参数循环 */
    loop (; ; ; ;){
        or ((cur_kind:p)== TOK_RPAREN || (cur_kind:p)== TOK_EOF){ loopStop; };

        /* 参数开头 const 报错 */
        or ((cur_kind:p)== TOK_KW_CONST){
            ls_bit8 * _al23 = "函数参数不能用const，传参用指针来判断是否能修改（'*'传参可在函数体内修改，否则禁止函数体内修改）";
            ls_bit64 _bv61 = cur_line:p;
            ls_bit64 _bv62 = cur_col:p;
            set_error:p,line:_bv61,col:_bv62,msg_ptr:_al23,msg_len:140;
            return 0;
        };

        ls_bit64 ptype = parse_type:p;
        or (ptype == 0){ return 0; };

        /* 参数类型里 is_const 报错 */
        ls_bit64 pf = get_ast_flags:p,id:ptype;
        or ((pf & AST_FLAG_TYPE_IS_CONST)!= 0){
            ls_bit8 * _al24 = "函数参数不能用 const";
            ls_bit64 _bv63 = cur_line:p;
            ls_bit64 _bv64 = cur_col:p;
            set_error:p,line:_bv63,col:_bv64,msg_ptr:_al24,msg_len:27;
            return 0;
        };

        /* void / ls_void 不能作参数类型 */
        ls_bit64 tn_ptr = get_ast_name_ptr:p,id:ptype;
        ls_bit64_size tn_len = get_ast_name_len:p,id:ptype;
        ls_bit64 _al25 = as_lit:"void";
        or (str_eq:tn_ptr,len:tn_len,lit:_al25,lit_len:4){
            ls_bit8 * _al26 = "void/ls_void 不能作参数类型";
            ls_bit64 _bv65 = cur_line:p;
            ls_bit64 _bv66 = cur_col:p;
            set_error:p,line:_bv65,col:_bv66,msg_ptr:_al26,msg_len:34;
            return 0;
        };
        ls_bit64 _al27 = as_lit:"ls_void";
        or (str_eq:tn_ptr,len:tn_len,lit:_al27,lit_len:7){
            ls_bit8 * _al28 = "void/ls_void 不能作参数类型";
            ls_bit64 _bv67 = cur_line:p;
            ls_bit64 _bv68 = cur_col:p;
            set_error:p,line:_bv67,col:_bv68,msg_ptr:_al28,msg_len:34;
            return 0;
        };

        /* 参数名 */
        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv69 = cur_line:p;
            ls_bit64 _bv70 = cur_col:p;
            set_error:p,line:_bv69,col:_bv70,msg_ptr:"期待形参名",msg_len:0;
            return 0;
        };
        ls_bit64 pline = cur_line:p;
        ls_bit64 pcol = cur_col:p;
        ls_bit64 pp = cur_str_ptr:p;
        ls_bit64 pl = cur_str_len:p;
        advance:p;

        ls_bit64 pid = ast_new:p,kind:AST_PARAM,line:pline,col:pcol;
        ast_set_name:p,id:pid,ptr:pp,len:pl;
        ast_set_child1:p,id:pid,c:ptype;
        ast_add_child:p,id:fid,child:pid;
        ls_bit64 _ai = get_ast_int:p,id:fid;
        ast_set_int:p,id:fid,v:(_ai + 1);

        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
    };
    expect:p,kind:TOK_RPAREN,msg:"期待 ')'",msglen:0;

    /* 禁止 -> 返回类型 */
    or ((cur_kind:p)== TOK_ARROW){
        ls_bit8 * _al29 = "返回类型应写在函数名之前，不要用 '->'";
        ls_bit64 _bv71 = cur_line:p;
        ls_bit64 _bv72 = cur_col:p;
        set_error:p,line:_bv71,col:_bv72,msg_ptr:_al29,msg_len:53;
        return 0;
    };

    /* v3.1（2026-11-11 爸爸定）：@EnterMust / @OutputEnsures 声明方式整体删除。
     * 契约只认 '@' 三种形态：函数契约 @f(args)、返回契约 return @(P)、变量契约 T x=@(P)(E)。
     * 函数头后不再接受任何 @ 声明。 */
    or ((cur_kind:p)== TOK_AT){
        ls_bit64 _al30 = as_lit:"契约写法：函数契约 @f(参数)、返回契约 return @(条件)、变量契约 T x = @(条件)(初值);";
        ls_bit64 _bv73 = cur_line:p;
        ls_bit64 _bv74 = cur_col:p;
        set_error_ex:p,line:_bv73,col:_bv74,msg_ptr:"函数头后不能再写 @ 契约声明（@EnterMust/@OutputEnsures 已删除）",msg_len:80,hint_ptr:_al30,hint_len:110;
        return 0;
    };

    /* extern 函数无体 */
    or (is_extern != 0){
        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
        return fid;
    };

    /* 前向声明 */
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 ff = get_ast_flags:p,id:fid;
        ast_set_flags:p,id:fid,v:(ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };

    /* 函数体 */
    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };
    ast_set_child2:p,id:fid,c:body;
    return fid;
}


// ============================================================
// 新语法函数声明（双份形参）的解析 —— 照搬 C 版 parse_func_colon
//   ls_bit64 f:(ls_bit64)a,str:(ls_bit64*)b{ ... }
//   extern ls_bit64 f:(ls_bit64)a;
//   ls_bit64 f:(ls_bit64)a;              ← 前向声明
// 形参类型名必须保存（括号里写的类型），裸形参默认 ls_bit64。
// ============================================================

// 解析单个形参，成功 add_child 到 fid 并返回 1；遇到结束返回 0
// 解析 REQUIRE:cond，返回 cond AST id（无则 0）
ls_bit64 parse_contract_pred:(Parser *)p{
    or ((cur_kind:p)!= TOK_IDENT){ return 0; };
    or ((peek_kind:p,off:1)!= TOK_COLON){ return 0; };
    ls_bit64 sp = cur_str_ptr:p;
    ls_bit64 sl = cur_str_len:p;
    // 支持 ENSURE:(...)：6 字符；REQUIRE:(...)：7 字符（对齐 C 版 parse_contract_pred）
    ls_bit64 is_ensure = 0;
    ls_bit64 _al31 = as_lit:"ENSURE";
    or ((str_eq:sp,len:sl,lit:_al31,lit_len:6) == 1){ is_ensure = 1; };
    ls_bit64 is_require = 0;
    ls_bit64 _al32 = as_lit:"REQUIRE";
    or ((str_eq:sp,len:sl,lit:_al32,lit_len:7) == 1){ is_require = 1; };
    or (is_ensure == 0 && is_require == 0){ return 0; };
    advance:p;   // 名字
    advance:p;   // ':'
    ls_bit64 lp_cur = cur_kind:p;
    or (lp_cur == TOK_LPAREN){
        advance:p;
    };
    // ⚠️ 连山 or 链坑：不能在 or 块里 return，也不能靠「第二个 or 判定」接续；
    //    统一先设标志，块外再判死。
    ls_bit64 no_lp = 0;
    or (lp_cur != TOK_LPAREN){ no_lp = 1; };
    or (no_lp == 1 && is_ensure == 1){
        ls_bit8 * _al33 = "ENSURE: 后面必须跟 (条件)，例如 ENSURE:(b != 0)";
        ls_bit64 _bv75 = cur_line:p;
        ls_bit64 _bv76 = cur_col:p;
        set_error:p,line:_bv75,col:_bv76,msg_ptr:_al33,msg_len:59;
        return 0;
    };
    or (no_lp == 1 && is_require == 1){
        ls_bit8 * _al34 = "REQUIRE: 后面必须跟 (条件)，例如 REQUIRE:(b != 0)";
        ls_bit64 _bv77 = cur_line:p;
        ls_bit64 _bv78 = cur_col:p;
        set_error:p,line:_bv77,col:_bv78,msg_ptr:_al34,msg_len:60;
        return 0;
    };
    ls_bit64 c = parse_expr:p;
    or (c == 0){ return 0; };
    ls_bit64 rp_cur = cur_kind:p;
    ls_bit64 no_rp = 0;
    or (rp_cur != TOK_RPAREN){ no_rp = 1; };
    or (rp_cur == TOK_RPAREN){ advance:p; };
    or (no_rp == 1 && is_ensure == 1){
        ls_bit8 * _al35 = "ENSURE: 的条件缺少 ')'";
        ls_bit64 _bv79 = cur_line:p;
        ls_bit64 _bv80 = cur_col:p;
        set_error:p,line:_bv79,col:_bv80,msg_ptr:_al35,msg_len:26;
        return 0;
    };
    or (no_rp == 1 && is_require == 1){
        ls_bit8 * _al36 = "REQUIRE: 的条件缺少 ')'";
        ls_bit64 _bv81 = cur_line:p;
        ls_bit64 _bv82 = cur_col:p;
        set_error:p,line:_bv81,col:_bv82,msg_ptr:_al36,msg_len:27;
        return 0;
    };
    return c;
}

ls_bit64 parse_one_param:(Parser *)p,fid:(ls_bit64)fid{
    ls_bit64 type_ptr = as_lit:"ls_bit64";
    ls_bit64_size type_len = 8;
    ls_bit64 t_ptr = 0;
    ls_bit64 require_cond = 0;

    /* 形态一：标签:(类型[*])名字 —— 只在 f1 为空时探测一次 */
    ls_bit64 f1 = 0;
    or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_COLON){ f1 = 1; };

    /* ★ 2026-12-10（函数声明/实现规范语法检查）：
     *   冒号形参**首参**不能带标签。首参写成 `IDENT :` 即非法（标签在了首参位置），
     *   不论后面跟 `(` 还是别的。合法单参是 `(类型)名`（LPAREN 开头，f1=0）。
     *   对齐 C 版 parse_func_colon 的 guard==0 判定：这里用「已加形参数==0」判首参。 */
    ls_bit64 _is_first = 0;
    or ((get_ast_int:p,id:fid)== 0){ _is_first = 1; };
    or (_is_first != 0 && f1 != 0){
        ls_bit64 _cl = cur_line:p;
        ls_bit64 _cc = cur_col:p;
        set_error:p,line:_cl,col:_cc,msg_ptr:"该函数声明/实现不合法，`func_ensure_cap:`实参没有写数据类型和变量名。形参的正确写法是 `标签:(类型)变量名`",msg_len:65;
        return 0;
    };

    /* 形态二：括号开头 */
    ls_bit64 f2 = 0;
    or ((cur_kind:p)== TOK_LPAREN){ f2 = 1; };

    /* 标签名（仅形态一，供调用点按名绑定校验） */
    ls_bit64 p_label = 0;
    ls_bit64 p_label_len = 0;
    or (f1 != 0){ p_label = cur_str_ptr:p; };
    or (f1 != 0){ p_label_len = cur_str_len:p; };

    /* --- 形态一分支（显式 or 链，无嵌套） --- */
    or (f1 != 0){ advance:p; };
    or (f1 != 0){ advance:p; };

    /* 形态一括号内 或 形态二括号 —— 统一处理一次 '(' */
    ls_bit64 have_lp = 0;
    or ((f1 != 0 || f2 != 0) && (cur_kind:p)== TOK_LPAREN){ have_lp = 1; };
    or (have_lp != 0){ advance:p; };
    or (have_lp != 0){ require_cond = parse_contract_pred:p; };

    /* 括号内（或形态一裸类型）读类型名
       2026-12-13：ls_mem 是关键字 TOK_KW_LS_MEM（不是 IDENT），须并入，对齐 C 版 parse_func_colon
       五处 IDENT 类型读取；类型名取 "ls_mem" 一致（后续 * 循环计 t_ptr）。 */
    ls_bit64 have_ty = 0;
    ls_bit64 _ty_is_mem = 0;
    or ((have_lp != 0 || f1 != 0) && (cur_kind:p)== TOK_IDENT){ have_ty = 1; };
    or ((have_lp != 0 || f1 != 0) && (cur_kind:p)== TOK_KW_LS_MEM){ have_ty = 1; _ty_is_mem = 1; };
    or (_ty_is_mem != 0){ type_ptr = as_lit:"ls_mem"; };
    or (_ty_is_mem != 0){ type_len = 6; };
    or (have_ty != 0){ type_ptr = cur_str_ptr:p; };
    or (have_ty != 0){ type_len = cur_str_len:p; };
    or (have_ty != 0){ advance:p; };

    /* 读 '*' */
    ls_bit64 star = 0;
    or (have_ty != 0 && (cur_kind:p)== TOK_STAR){ star = 1; };
    loop (; (have_ty != 0) && (cur_kind:p)== TOK_STAR ; t_ptr = t_ptr + 1 ;0;) {
        advance:p;
    };

    /* 括号收尾 */
    or (have_lp != 0 && (cur_kind:p)!= TOK_RPAREN){
        ls_bit8 * _al37 = "形参类型括号不匹配，例如 str:(ls_bit64*)b";
        ls_bit64 _bv83 = cur_line:p;
        ls_bit64 _bv84 = cur_col:p;
        set_error:p,line:_bv83,col:_bv84,msg_ptr:_al37,msg_len:53;
        return 0;
    };
    or (have_lp != 0){ advance:p; };

    /* 形态一裸类型（f1 且无 '('）：读完后什么都不用做（已读完） */

    /* 参数名 */
    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv85 = cur_line:p;
        ls_bit64 _bv86 = cur_col:p;
        set_error:p,line:_bv85,col:_bv86,msg_ptr:"期待形参名",msg_len:0;
        return 0;
    };
    ls_bit64 pline = cur_line:p;
    ls_bit64 pcol = cur_col:p;
    ls_bit64 pp = cur_str_ptr:p;
    ls_bit64 pl = cur_str_len:p;
    advance:p;
    loop (; (cur_kind:p)== TOK_STAR ; ; ;){ advance:p; t_ptr = t_ptr + 1; };
    // ★ 2026-12-16（对齐 C 版 parse_func_colon）：指针数组形参 `(ls_bit64*)a[3]`
    //   读掉 [N] 序列；形参退化为「指针的下一级」——每个 [N] 视为等效多一层指针
    // ★ 2026-12-16：形参数组维度 `(ls_bit64)a[2][3][4]` 收集到 pdims（多维数组形参）
    //   ⚠ 带 `*` 的指针形参 `(ls_bit64*)a[3]` 不走 n_dims（t_ptr 递增已表达），
    //     它的下标靠 IR 的「指针多级下标」路径。
    ls_bit64 t_ptr_pre = t_ptr;
    ls_mem *pdims_m = ls_alloc:64;
    ls_bit64 pdims[] = pdims_m;
    ls_bit64 pdims_n = 0;
    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET) { advance:p; }
        or ((cur_kind:p)!= TOK_RBRACKET) {
            or ((cur_kind:p)== TOK_INT_LIT) {
                or (pdims_n < 8) { pdims[pdims_n] = cur_int:p; };
                advance:p;
            };
            or ((cur_kind:p)== TOK_RBRACKET) { advance:p; }
            or ((cur_kind:p)!= TOK_RBRACKET) {
                ls_bit64 _bkl = cur_line:p;
                ls_bit64 _bkc = cur_col:p;
                set_error:p,line:_bkl,col:_bkc,msg_ptr:"形参数组维度缺 ']'",msg_len:26;
                return 0;
            };
        };
        pdims_n = pdims_n + 1;
        t_ptr = t_ptr + 1;
    };

    ls_bit64 ptype = ast_new:p,kind:AST_TYPE,line:pline,col:pcol;
    ast_set_name:p,id:ptype,ptr:type_ptr,len:type_len;
    ast_set_flags:p,id:ptype,v:t_ptr;
    // ★ 2026-12-16：多维数组形参记维度（`(ls_bit64)a[2][3][4]` → n_dims=3）
    or (pdims_n > 0 && t_ptr_pre == 0) {
        ast_set_array_dims:p,id:ptype,n_dims:pdims_n,dims:pdims,array_size:0;
    };
    ls_bit64 pid = ast_new:p,kind:AST_PARAM,line:pline,col:pcol;
    ast_set_name:p,id:pid,ptr:pp,len:pl;
    ast_set_child1:p,id:pid,c:ptype;
    /* ★ 2026-12-10：记标签名，供「名称对」校验。标签存 child2，param 名(pp/pl)保持变量名不变。
     *   标签长度由 checker 用 ls_strlen 现算（ast_int 已被上面 require_cond 占用，不能用）。 */
    or (p_label != 0){
        ast_set_child2:p,id:pid,c:p_label;
        /* ★ #1 零拷贝后 label 不再 NUL 终止，必须存长度（child3 存 label 长度） */
        ast_set_child3:p,id:pid,c:p_label_len;
    };
    or (require_cond != 0){
        ast_set_op:p,id:pid,v:AST_OP_REQUIRE;
        ast_set_int:p,id:pid,v:require_cond;
    };
    ast_add_child:p,id:fid,child:pid;
    ls_bit64 _ai2 = get_ast_int:p,id:fid;
    ast_set_int:p,id:fid,v:(_ai2 + 1);
    return 1;
}

ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id,fn_line:(ls_bit64)fn_line,fn_col:(ls_bit64)fn_col{

    // ★ 2026-12-16：函数节点 line/col 用函数名 token 的位置（对齐 C 版 ls_ast_func(t.pos)）
    ls_bit64 line = fn_line;
    ls_bit64 col = fn_col;

    expect:p,kind:TOK_COLON,msg:"期待 ':'",msglen:0;
    or ((p.status)!= 0){ return 0; };

    /* ★ 2026-12-13（对齐 C 版 parser.c:3446）：零参声明 `T f:(){...}` / `T f:();`
       冒号后紧跟空括号 `()` → 零参函数。用 peek 判 `(` `)`，不 advance 以免影响非零参
       （非零参时 cur 仍是 '('，交给形参循环 parse_one_param 从 '(' 解析）。
       C 版是 if/else-if：吃完 '()' 就不进形参循环 → 这里用 _zero_param 标志等价实现。 */
    ls_bit64 _zk0 = cur_kind:p;
    ls_bit64 _zk1 = peek_kind:p,off:1;
    ls_bit64 _zero_param = 0;
    or (_zk0 == TOK_LPAREN && _zk1 == TOK_RPAREN){
        advance:p;
        advance:p;
        _zero_param = 1;
    };

    ls_bit64 fid = ast_new:p,kind:AST_FUNC_DECL,line:line,col:col;
    ast_set_name:p,id:fid,ptr:name_ptr,len:name_len;
    ast_set_int:p,id:fid,v:0;   // 参数个数
    ls_bit64 f0 = 0;
    or (is_extern != 0){ f0 = f0 + AST_FLAG_FUNC_IS_EXTERN; };
    or (is_open != 0){ f0 = f0 + AST_FLAG_FUNC_IS_OPEN; };
    ast_set_flags:p,id:fid,v:f0;
    ast_set_child3:p,id:fid,c:ret_type;   // S4: ret_type
    // ★ 2026-12-03（对齐 sema_ls get_ensure_cond）：ENSURE: 条件挂 child4
    or (ensure_id != 0){
        ls_bit64 en = ast_new:p,kind:AST_ENSURE_COND,line:line,col:col;
        ast_set_child1:p,id:en,c:ensure_id;
        ast_set_child4:p,id:fid,c:en;
    };

    /* 形参循环（最多 64 个，同 C 版 guard）；零参已吃完 '()' 则跳过 */
    or (_zero_param == 0 && (cur_kind:p)!= TOK_RPAREN && (cur_kind:p)!= TOK_LBRACE){
        ls_bit64 guard = 0;
        loop (; guard < 64 ; ; ;){
            guard = guard + 1;
            or ((parse_one_param:p,fid:fid) == 0){
                return 0;
            };
            or ((cur_kind:p)!= TOK_COMMA){ loopStop; };
            advance:p;
        };
    };
    /* 有包裹的右括号 */
    or ((cur_kind:p)== TOK_RPAREN){ advance:p; };

    or (is_extern != 0){
        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;
        or ((p.status)!= 0){ return 0; };
        return fid;
    };
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 ff = get_ast_flags:p,id:fid;
        ast_set_flags:p,id:fid,v:(ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };
    /* ★ 2026-12-20（对齐 C 版 parser.c:3852-3863 汇编伪函数体）：
     *   FALSE_FUNC_ASSEMBLER_* 的函数体是汇编语句，`mov:a:RAX,b:RCX`
     *   里 `:RAX` 会被「实参里禁止调函数」铁律误拦 → 解析这段期间关掉该检查。 */
    ls_bit64 _saved_suppress = p.err_hint_len;
    ls_bit64 _asmfn1 = is_asm_body_fn:name_ptr,nlen:name_len;
    or (_asmfn1 == 1){
        p.err_hint_len = _saved_suppress | 9223372036854775808;
    };
    ls_bit64 body = parse_block:p;
    p.err_hint_len = _saved_suppress;
    or (body == 0){ return 0; };
    ast_set_child2:p,id:fid,c:body;
    return fid;
}

// ============================================================
// struct / enum / typedef
// ============================================================
ls_bit64 parse_struct:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv87 = cur_line:p;
        ls_bit64 _bv88 = cur_col:p;
        set_error:p,line:_bv87,col:_bv88,msg_ptr:"期待 bitGroup 名",msg_len:0;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 前向声明 struct Name; */
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 sid = ast_new:p,kind:AST_STRUCT_DECL,line:line,col:col;
        ast_set_name:p,id:sid,ptr:name_ptr,len:name_len;
        tns_add_ls:p,name_ptr:name_ptr,len:name_len;
        ast_set_flags:p,id:sid,v:(0 + AST_FLAG_STRUCT_IS_FORWARD);   /* is_forward = 2 */
        return sid;
    };

    expect:p,kind:TOK_LBRACE,msg:"期待 '{'",msglen:0;

    ls_bit64 sid_2 = ast_new:p,kind:AST_STRUCT_DECL,line:line,col:col;
    ast_set_name:p,id:sid_2,ptr:name_ptr,len:name_len;
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;





    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        /* C 风格：type name [N] [M] ...; */
        ls_bit64 ftype = parse_type:p;
        or (ftype == 0){ return 0; };

        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv89 = cur_line:p;
            ls_bit64 _bv90 = cur_col:p;
            set_error:p,line:_bv89,col:_bv90,msg_ptr:"期待字段名",msg_len:0;
            return 0;
        };
        ls_bit64 fline = cur_line:p;
        ls_bit64 fcol = cur_col:p;
        ls_bit64 fptr = cur_str_ptr:p;
        ls_bit64 flen = cur_str_len:p;
        advance:p;

        /* 新增：字段数组维度 type name[N][M]... 或 type name[] */
        ls_bit64 fdims[8];
        ls_bit64 fdi = 0;
        loop (; fdi < 8 ; fdi = fdi + 1 ;0;) {
            fdims[fdi] = 0;
        };
        ls_bit64 fn_dims = 0;
        ls_bit64 farray_size = 0;
        ls_bit64 is_dynamic = 0;

        ls_bit64 fis_flex = 0;
        loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
            advance:p;
            or ((cur_kind:p)== TOK_RBRACKET){
                advance:p;
                // ★ 2026-12-16：柔性数组字段 `T name[]`（对齐 C99 最后字段）
                or (fis_flex == 1 || fn_dims > 0){
                    ls_bit8 * _al38 = "柔性数组 '[]' 必须是唯一的维度且只能一维";
                    ls_bit64 _bv91 = cur_line:p;
                    ls_bit64 _bv92 = cur_col:p;
                    set_error:p,line:_bv91,col:_bv92,msg_ptr:_al38,msg_len:57;
                    return 0;
                }
                or (1){
                    fis_flex = 1;
                    or (fn_dims < 8){
                        fdims[fn_dims] = 0;
                        fn_dims = fn_dims + 1;
                    };
                };
            }
            or ((cur_kind:p)== TOK_INT_LIT){
                ls_bit64 sz = cur_int:p;
                advance:p;
                expect:p,kind:TOK_RBRACKET,msg:"期待 ']'",msglen:0;
                or (fis_flex == 1){
                    ls_bit8 * _al40 = "柔性数组 '[]' 后不能再跟定长维度";
                    ls_bit64 _bv95 = cur_line:p;
                    ls_bit64 _bv96 = cur_col:p;
                    set_error:p,line:_bv95,col:_bv96,msg_ptr:_al40,msg_len:45;
                    return 0;
                };
                or (fn_dims < 8){
                    fdims[fn_dims] = sz;
                    fn_dims = fn_dims + 1;
                };
            };
        };

        // 计算 array_size
        or (fis_flex == 1){
            farray_size = 0 - 1;   // 柔性数组标记
        };
        or (fis_flex == 0 && fn_dims > 0){
            ls_bit64 total = 1;
            ls_bit64 k = 0;
            loop (; k < fn_dims ; k = k + 1 ;0;) {
                total = total * fdims[k];
            };
            farray_size = total;
        };

        // 写 ftype 的数组维度（如果 ftype 不是数组，fn_dims=0，ast_set_array_dims 清零）
        ast_set_n_dims:p,id:ftype,n:0;
        ast_set_array_size:p,id:ftype,sz:0;
        or (fn_dims > 0){
            ls_bit64 fk = 0;
            loop (; fk < fn_dims ; fk = fk + 1 ;0;) {
                ast_set_array_dim:p,id:ftype,k:fk,v:(fdims[fk]);
            };
            ast_set_n_dims:p,id:ftype,n:fn_dims;
            ast_set_array_size:p,id:ftype,sz:farray_size;
        };

        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;

        ls_bit64 fid = ast_new:p,kind:AST_VAR_DECL,line:fline,col:fcol;
        ast_set_name:p,id:fid,ptr:fptr,len:flen;
        ast_set_child1:p,id:fid,c:ftype;
        ast_add_child:p,id:sid_2,child:fid;
        // ★ 2026-12-16：柔性数组必须是结构的最后一个字段
        or (fis_flex == 1 && (cur_kind:p) != TOK_RBRACE){
            ls_bit8 * _al39 = "柔性数组 '[]' 必须是结构的最后一个字段";
            ls_bit64 _bv93 = cur_line:p;
            ls_bit64 _bv94 = cur_col:p;
            set_error:p,line:_bv93,col:_bv94,msg_ptr:_al39,msg_len:54;
            return 0;
        };
    };




    expect:p,kind:TOK_RBRACE,msg:"期待 '}'",msglen:0;
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    return sid_2;
}

ls_bit64 parse_enum:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    // ★ 2026-12-11（对齐 C 版 parse_enum，补显式底层类型语法）：
    //   bitSort ls_bit32 E { ... }   —— 第一个名字是底层类型，第二个是枚举名
    //   bitSort E { ... }            —— 老写法（第一个名字就是枚举名），保留兼容
    //   判据：当前 IDENT + 下一个也 IDENT → 「类型 + 名」；否则老写法。
    ls_bit64 base_ty = 0;
    or ((cur_kind:p)== TOK_IDENT && (peek_kind:p,off:1)== TOK_IDENT){
        ls_bit64 cand_ptr = cur_str_ptr:p;
        ls_bit64_size cand_len = cur_str_len:p;
        or (is_builtin_type_name:cand_ptr,len:cand_len){
            ls_bit64 bline = cur_line:p;
            ls_bit64 bcol = cur_col:p;
            ls_bit64 bid = ast_new:p,kind:AST_TYPE,line:bline,col:bcol;
            ast_set_name:p,id:bid,ptr:cand_ptr,len:cand_len;
            base_ty = bid;
            advance:p;   // 吃掉底层类型 token
        };
        // 两个名字但第一个不是合法底层类型 → 走老写法路径会把它当枚举名，
        //   expect '{' 时报错（与老行为一致，不额外处理）。
    };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv93 = cur_line:p;
        ls_bit64 _bv94 = cur_col:p;
        set_error:p,line:_bv93,col:_bv94,msg_ptr:"期待 bitSort 名",msg_len:0;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_LBRACE,msg:"期待 '{'",msglen:0;

    ls_bit64 eid = ast_new:p,kind:AST_ENUM_DECL,line:line,col:col;
    ast_set_name:p,id:eid,ptr:name_ptr,len:name_len;
    // 底层类型节点存入 child1 槽（枚举值用 ast_child 列表，不冲突）
    or (base_ty != 0) { ast_set_child1:p,id:eid,c:base_ty; };
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;

    ls_bit64 enum_next_val = 0;
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv95 = cur_line:p;
            ls_bit64 _bv96 = cur_col:p;
            set_error:p,line:_bv95,col:_bv96,msg_ptr:"期待 bitSort 值名",msg_len:0;
            return 0;
        };
        ls_bit64 vline = cur_line:p;
        ls_bit64 vcol = cur_col:p;
        ls_bit64 vptr = cur_str_ptr:p;
        ls_bit64 vlen = cur_str_len:p;
        advance:p;

        ls_bit64 vval = 0;
        ls_bit64 had_init = 0;
        or ((cur_kind:p)== TOK_ASSIGN){
            advance:p;
            ls_bit64 vexpr = parse_expr:p;
            or (vexpr == 0){ return 0; };
            had_init = 1;
            // 折叠为数值：字面量直接取（完整 const 求值后续下沉）
            or ((get_ast_kind:p,id:vexpr) == 27){ vval = get_ast_int:p,id:vexpr; };
            // ★ 2026-12-16（对齐 C 版 parser.c:4422）：枚举不允许负数
            //   只认一元负号折出来的整数字面量
            or ((get_ast_kind:p,id:vexpr) == AST_UNARY && (get_ast_op:p,id:vexpr) == AST_OP_NEG) {
                ls_bit64 _neg_oper = get_ast_child1:p,id:vexpr;
                or ((get_ast_kind:p,id:_neg_oper) == 27) {
                    vval = 0 - (get_ast_int:p,id:_neg_oper);
                };
            };
            ls_bit64_symbol _vsv = vval;
            or (_vsv < 0) {
                set_error:p,line:vline,col:vcol,msg_ptr:"枚举不允许负数",msg_len:0;
                return 0;
            };
        };
        // 无显式初值 → 沿用自增计数
        or (had_init == 0){ vval = enum_next_val; };
        enum_next_val = vval + 1;
        ls_bit64 vid = ast_new:p,kind:AST_IDENT,line:vline,col:vcol;
        ast_set_name:p,id:vid,ptr:vptr,len:vlen;
        ast_set_int:p,id:vid,v:vval;
        ast_add_child:p,id:eid,child:vid;
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
        or ((cur_kind:p)== TOK_RBRACE || (cur_kind:p)== 0){ loopStop; };
    };
    expect:p,kind:TOK_RBRACE,msg:"期待 '}'",msglen:0;
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    return eid;
}

// ============================================================
// 绑定式调用「实参数量/名称」校验（★ 2026-12-10，对齐 C 版 parser_check_pending_calls）
//   遍历整棵 module AST，对每条绑定式调用 f:...,标签:值：
//     1) 实参数量 == 形参数量，否则「被调函数实参数量不对」
//     2) 带标签实参的标签 == 对应形参标签，否则「被调函数实参名称不对」
// ============================================================

// 在 module decls 里查同名函数定义（跳过前向声明）。注意形参名不能叫 module（关键字）
open ls_bit64 find_func_sig:(Parser *)p,mod_ast:(ls_bit64)mod_ast,fname_ptr:(ls_bit64)fname_ptr,fname_len:(ls_bit64)fname_len{
    ls_bit64 best = 0;
    ls_bit64 best_n = 0;
    ls_bit64 nd = ast_child_count:p,id:mod_ast;
    ls_bit64 di = 0;
    loop (; di < nd ; di = di + 1 ;0;) {
        ls_bit64 d = ast_child:p,id:mod_ast,i:di;
        ls_bit64 dk = get_ast_kind:p,id:d;
        or (dk == AST_FUNC_DECL){
            ls_bit64 dnp = get_ast_name_ptr:p,id:d;
            ls_bit64 dnl = get_ast_name_len:p,id:d;
            ls_bit64 fl = get_ast_flags:p,id:d;
            ls_bit64 is_fwd = fl & AST_FLAG_FUNC_IS_FORWARD;
            or (is_fwd == 0 && str_eq:dnp,len:dnl,lit:fname_ptr,lit_len:fname_len){
                ls_bit64 dpn = get_ast_int:p,id:d;
                or (best == 0 || dpn > best_n){
                    best = d;
                    best_n = dpn;
                };
            };
        };
    };
    return best;
}

// ★ 2026-12-20（立项 §4.3 形参固定值约束）：
//   伪函数（FALSE_FUNC_ASSEMBLER_*）的实参必须是「编译期常量」：字面量、const 变量、常量表达式。
//   不能是运行时变量 / 函数返回值。返回 1=固定值，0=动态值。
//   （用函数体里的 AST_VAR_DECL + AST_FLAG_VAR_IS_CONST 判 const 变量）
ls_bit64 is_const_arg:(Parser *)p,node:(ls_bit64)node,curfn:(ls_bit64)curfn{
    or (node == 0){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;
    or (k == AST_INT_LIT){ return 1; };
    or (k == AST_STRING_LIT){ return 1; };
    or (k == AST_UNARY){
        ls_bit64 op2 = get_ast_op:p,id:node;
        or (op2 == AST_OP_NEG){
            ls_bit64 _uc1 = get_ast_child1:p,id:node;
            return is_const_arg:p,node:_uc1,curfn:curfn;
        };
        return 0;
    };
    or (k == AST_BINARY){
        ls_bit64 _bc1 = get_ast_child1:p,id:node;
        ls_bit64 _bc2 = get_ast_child2:p,id:node;
        ls_bit64 r1 = is_const_arg:p,node:_bc1,curfn:curfn;
        ls_bit64 r2 = is_const_arg:p,node:_bc2,curfn:curfn;
        or (r1 == 1 && r2 == 1){ return 1; };
        return 0;
    };
    or (k == AST_IDENT){
        // 查函数体内同名 var_decl 是否 const
        ls_bit64 np = get_ast_name_ptr:p,id:node;
        ls_bit64 nl = get_ast_name_len:p,id:node;
        or (curfn == 0){ return 0; };   // 模块级引用暂不认
        ls_bit64 body = get_ast_child2:p,id:curfn;
        or (body == 0){ return 0; };
        ls_bit64 n = ast_child_count:p,id:body;
        ls_bit64 i = 0;
        loop (; i < n ; i = i + 1 ;0;){
            ls_bit64 st = ast_child:p,id:body,i:i;
            ls_bit64 sk = get_ast_kind:p,id:st;
            or (sk == AST_EXPR_STMT){
                ls_bit64 st2 = get_ast_child1:p,id:st;
                or (st2 != 0 && (get_ast_kind:p,id:st2) == AST_VAR_DECL){ st = st2; sk = AST_VAR_DECL; };
            };
            or (sk == AST_VAR_DECL){
                ls_bit64 vp = get_ast_name_ptr:p,id:st;
                ls_bit64 vl = get_ast_name_len:p,id:st;
                or (vp != 0 && vl == nl && str_eq:vp,len:vl,lit:np,lit_len:nl){
                    ls_bit64 vf = get_ast_flags:p,id:st;
                    or ((vf & AST_FLAG_VAR_IS_CONST) != 0){ return 1; };
                };
            };
        };
        return 0;
    };
    return 0;
}

// 遍历 module AST，校验绑定式调用数量/名称（chk=1 时校验自身，所有节点都下钻子节点）
ls_bit64 check_call_rec:(Parser *)p,node:(ls_bit64)node,chk:(ls_bit64)chk,curfn:(ls_bit64)curfn{
    or (node == 0){ return 0; };
    or (node >= p.ast_count){ return 0; };
    ls_bit64 k = get_ast_kind:p,id:node;

    or (chk != 0 && k == AST_CALL){
        ls_bit64 fl = get_ast_flags:p,id:node;
        or ((fl & 2)!= 0){
            ls_bit64 callee = get_ast_child1:p,id:node;
            ls_bit64 ck = get_ast_kind:p,id:callee;
            or (ck == AST_IDENT){
                ls_bit64 fnp = get_ast_name_ptr:p,id:callee;
                ls_bit64 fnl = get_ast_name_len:p,id:callee;
                ls_bit64 chkm = p.call_chk_module;
                ls_bit64 fn = find_func_sig:p,mod_ast:chkm,fname_ptr:fnp,fname_len:fnl;
                /* ★ 2026-12-20（立项 §三 3.1 规则 2/3/4）：伪函数 × 普通函数 的调用禁令 */
                or (fn != 0){
                    ls_bit64 _caller_is_ff = 0;
                    ls_bit64 _caller_is_asm = 0;
                    or (curfn != 0){
                        ls_bit64 _cfp = get_ast_name_ptr:p,id:curfn;
                        ls_bit64 _cfl = get_ast_name_len:p,id:curfn;
                        _caller_is_ff = is_false_func_name:_cfp,nlen:_cfl;
                        _caller_is_asm = is_asm_body_fn:_cfp,nlen:_cfl;
                    };
                    ls_bit64 _callee_is_ff = is_false_func_name:fnp,nlen:fnl;
                    ls_bit64 _callee_is_asm = is_asm_body_fn:fnp,nlen:fnl;
                    or (_caller_is_ff == 0 && _callee_is_ff == 1){
                        ls_bit64 _al3[] = p.ast_line;
                        ls_bit64 _ac3[] = p.ast_col;
                        set_error:p,line:_al3[node],col:_ac3[node],msg_ptr:"普通函数禁止调用伪函数",msg_len:33;
                        return 0;
                    };
                    or (_caller_is_ff == 1 && _callee_is_ff == 1 && _callee_is_asm == 0){
                        ls_bit64 _al4[] = p.ast_line;
                        ls_bit64 _ac4[] = p.ast_col;
                        set_error:p,line:_al4[node],col:_ac4[node],msg_ptr:"暂不支持伪函数逻辑调用",msg_len:33;
                        return 0;
                    };
                    or (_caller_is_ff == 1 && _callee_is_ff == 0){
                        ls_bit64 _al5[] = p.ast_line;
                        ls_bit64 _ac5[] = p.ast_col;
                        set_error:p,line:_al5[node],col:_ac5[node],msg_ptr:"暂不支持伪函数调用普通函数",msg_len:39;
                        return 0;
                    };
                    /* ★ 2026-12-20（立项 §4.3 固定值约束）：
                     *   伪函数（FALSE_FUNC_ASSEMBLER_*）的实参必须是固定值（编译期常量），
                     *   不能是运行时变量/函数返回值 */
                    or (_callee_is_asm == 1){
                        ls_bit64 _an = ast_child_count:p,id:node;
                        ls_bit64 _ai = 0;
                        loop (; _ai < _an ; _ai = _ai + 1 ;0;){
                            ls_bit64 _aa = ast_child:p,id:node,i:_ai;
                            ls_bit64 _aok = is_const_arg:p,node:_aa,curfn:curfn;
                            or (_aok == 0){
                                ls_bit64 _al6[] = p.ast_line;
                                ls_bit64 _ac6[] = p.ast_col;
                                set_error:p,line:_al6[_aa],col:_ac6[_aa],msg_ptr:"伪函数实参必须是固定值（不能是动态值）",msg_len:57;
                                return 0;
                            };
                        };
                    };
                    ls_bit64 expected = get_ast_int:p,id:fn;
                    or (expected > 0){
                        ls_bit64 actual = ast_child_count:p,id:node;
                        or (actual != expected){
                            ls_bit64 _al[] = p.ast_line;
                            ls_bit64 _ac[] = p.ast_col;
                            set_error:p,line:_al[node],col:_ac[node],msg_ptr:"被调函数实参数量不对",msg_len:27;
                            return 0;
                        };
                        ls_bit64 pi = 0;
                        loop (; pi < actual ; pi = pi + 1 ;0;) {
                            ls_bit64 param = ast_child:p,id:fn,i:pi;
                            ls_bit64 pk = get_ast_kind:p,id:param;
                            or (pk == AST_PARAM){
                                ls_bit64 want = get_ast_child2:p,id:param;
                                or (want != 0){
                                    ls_bit64 a = ast_child:p,id:node,i:pi;
                                    ls_bit64 got = get_ast_child4:p,id:a;
                                    /* ★ 2026-12-10：实参标签改存 child4/child5（不撞语义 child2） */
                                    ls_bit64 wl = get_ast_child3:p,id:param;
                                    ls_bit64 gl = 0;
                                    or (got != 0){ gl = get_ast_child5:p,id:a; };
                                    ls_bit64 ok = 0;
                                    or (got != 0 && wl == gl && str_eq:want,len:wl,lit:got,lit_len:gl){ ok = 1; };
                                    or (ok == 0){
                                        ls_bit64 _al2[] = p.ast_line;
                                        ls_bit64 _ac2[] = p.ast_col;
                                        set_error:p,line:_al2[a],col:_ac2[a],msg_ptr:"被调函数实参名称不对",msg_len:27;
                                        return 0;
                                    };
                                };
                            };
                        };
                    };
                };
            };
        };
    };

    or (k == AST_MODULE || k == AST_BLOCK || k == AST_OR_CHAIN || k == AST_CALL || k == AST_MEMBER_ACCESS){
        ls_bit64 n = ast_child_count:p,id:node;
        ls_bit64 i = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 ch = ast_child:p,id:node,i:i;
            check_call_rec:p,node:ch,chk:chk,curfn:curfn;
            or (p.status != 0){ return 0; };
        };
        return 0;
    };
    or (k == AST_FUNC_DECL || k == AST_VAR_DECL){
        ls_bit64 _recur2_1 = get_ast_child2:p,id:node;
        ls_bit64 _cf = curfn;
        or (k == AST_FUNC_DECL){ _cf = node; };
        check_call_rec:p,node:_recur2_1,chk:chk,curfn:_cf;
        return 0;
    };
    or (k == AST_ASSIGN || k == AST_BINARY || k == AST_ARRAY_SUBSCRIPT){
        ls_bit64 _recur1_2 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_2,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_3 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_3,chk:chk,curfn:curfn;
        return 0;
    };
    or (k == AST_IF){
        ls_bit64 _recur1_4 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_4,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_5 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_5,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_6 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_6,chk:chk,curfn:curfn;
        return 0;
    };
    or (k == AST_FOR){
        ls_bit64 _recur1_7 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_7,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_8 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_8,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_9 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_9,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur4_10 = get_ast_child4:p,id:node;
        check_call_rec:p,node:_recur4_10,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur5_11 = get_ast_child5:p,id:node;
        check_call_rec:p,node:_recur5_11,chk:chk,curfn:curfn;
        return 0;
    };
    or (k == AST_OR_BRANCH){
        ls_bit64 _recur1_12 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_12,chk:chk,curfn:curfn;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_13 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_13,chk:chk,curfn:curfn;
        return 0;
    };
    or (k == AST_RETURN || k == AST_EXPR_STMT || k == AST_CAST || k == AST_UNARY || k == AST_DEREF || k == AST_ADDR){
        ls_bit64 _recur1_14 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_14,chk:chk,curfn:curfn;
        return 0;
    };
    return 0;
}

ls_bit64 parse_typedef:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    ls_bit64 base = parse_type:p;
    or (base == 0){ return 0; };

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv97 = cur_line:p;
        ls_bit64 _bv98 = cur_col:p;
        set_error:p,line:_bv97,col:_bv98,msg_ptr:"期待 bitNickName 别名",msg_len:0;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;

    ls_bit64 tid = ast_new:p,kind:AST_TYPEDEF_DECL,line:line,col:col;
    ast_set_name:p,id:tid,ptr:name_ptr,len:name_len;
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;

    ast_set_child1:p,id:tid,c:base;
    return tid;
}

// ============================================================
// module 解析
// ============================================================
open ls_bit64 parse_module:(Parser *)p{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    or ((cur_kind:p)!= TOK_KW_MODULE){
        set_error:p,line:line,col:col,msg_ptr:"期待 'module'",msg_len:0;
        return 0;
    };
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv99 = cur_line:p;
        ls_bit64 _bv100 = cur_col:p;
        set_error:p,line:_bv99,col:_bv100,msg_ptr:"期待模块名",msg_len:0;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;

    ls_bit64 mid = ast_new:p,kind:AST_MODULE,line:line,col:col;
    ast_set_name:p,id:mid,ptr:name_ptr,len:name_len;

    /* import */
    loop (; (cur_kind:p)== TOK_KW_IMPORT ; ; ;){
        ls_bit64 iline = cur_line:p;
        ls_bit64 icol = cur_col:p;
        advance:p;

        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv101 = cur_line:p;
            ls_bit64 _bv102 = cur_col:p;
            set_error:p,line:_bv101,col:_bv102,msg_ptr:"期待模块名",msg_len:0;
            return 0;
        };
        ls_bit64 mptr = cur_str_ptr:p;
        ls_bit64 mlen = cur_str_len:p;
        advance:p;

        expect:p,kind:TOK_SEMI,msg:"期待 ';'",msglen:0;

        ls_bit64 imp = ast_new:p,kind:AST_IMPORT,line:iline,col:icol;
        ast_set_name:p,id:imp,ptr:mptr,len:mlen;
        ast_add_child:p,id:mid,child:imp;
    };

    //or(){}后没有";"的命中跳出整个or链。
    loop (; (cur_kind:p)!= TOK_EOF ; ; ;){
        ls_bit64 start_pos = p.tok_pos;
        ls_bit64 k = cur_kind:p;
        ls_bit64 is_extern = 0;

        //第一个or链开始
        /* extern */
        or (k == TOK_KW_EXTERN){
            is_extern = 1;
            advance:p;
            k = cur_kind:p;
        };

        //第二个or链开始
        /* open */
        or (k == TOK_KW_OPEN){
            advance:p;
            ls_bit64 pk = cur_kind:p;
            ls_bit64 open_done = 0;

            /* open const T x = ...; */
            or (pk == TOK_KW_CONST && open_done == 0){
                advance:p;
                ls_bit64 v = parse_var_decl_c_style:p,is_const:1;
                or (v == 0){ return 0; };
                ls_bit64 f0 = get_ast_flags:p,id:v;
                ast_set_flags:p,id:v,v:(f0 + AST_FLAG_VAR_IS_OPEN);    // ← bit 3 = is_open
                ast_add_child:p,id:mid,child:v;
                open_done = 1;
            };
            /* open bitGroup */
            or (pk == TOK_KW_STRUCT && open_done == 0){
                ls_bit64 s = parse_struct:p;
                or (s == 0){ return 0; };
                ls_bit64 f = get_ast_flags:p,id:s;
                ast_set_flags:p,id:s,v:(f + AST_FLAG_OPEN_IS_OPEN);   /* is_open = 1 */
                ast_add_child:p,id:mid,child:s;
                open_done = 1;
            };
            /* open enum */
            or (pk == TOK_KW_ENUM && open_done == 0){
                ls_bit64 e = parse_enum:p;
                or (e == 0){ return 0; };
                ls_bit64 f_2 = get_ast_flags:p,id:e;
                ast_set_flags:p,id:e,v:(f_2 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child:p,id:mid,child:e;
                open_done = 1;
            };
            /* open typedef */
            or (pk == TOK_KW_TYPEDEF && open_done == 0){
                ls_bit64 td = parse_typedef:p;
                or (td == 0){ return 0; };
                ls_bit64 f_3 = get_ast_flags:p,id:td;
                ast_set_flags:p,id:td,v:(f_3 + AST_FLAG_OPEN_IS_OPEN);
                ast_add_child:p,id:mid,child:td;
                open_done = 1;
            };
            /* ★ 2026-12-16（对齐 C 版 parser.c:4889）：open 变量 / 数组
             *   open ls_bit64 g = 7;  —— 不是函数（peek 看到名字后是 = / ; / [ / ,） */
            or ((pk == TOK_KW_VOID || pk == TOK_KW_LS_MEM || pk == TOK_IDENT) && open_done == 0){
                or ((peek_is_var_decl:p) == LS_TRUE){
                    ls_bit64 ov = parse_var_decl_c_style:p,is_const:0;
                    or (ov == 0){ return 0; };
                    ls_bit64 f_ov = get_ast_flags:p,id:ov;
                    ast_set_flags:p,id:ov,v:(f_ov + AST_FLAG_VAR_IS_OPEN);
                    ast_add_child:p,id:mid,child:ov;
                    open_done = 1;
                };
            };
            /* open 函数（内置关键字类型 / 内置类型名 / 用户类型名） */
            or ((pk == TOK_KW_VOID || pk == TOK_KW_LS_MEM || pk == TOK_IDENT)&& open_done == 0){
                ls_bit64 fn = parse_func:p,is_static:0,is_extern:is_extern,is_open:1;
                or (fn == 0){ return 0; };
                ast_add_child:p,id:mid,child:fn;
                open_done = 1;
            };
            /* open 后无合法声明 */
            or (open_done == 0){
                ls_bit8 * _al39 = "open 只能用于 const / struct / enum / typedef / 函数";
                ls_bit64 _bv103 = cur_line:p;
                ls_bit64 _bv104 = cur_col:p;
                set_error:p,line:_bv103,col:_bv104,msg_ptr:_al39,msg_len:54;
                return 0;
            };
        };

        //第三个or链开始
        /* static 报错 */
        or (k == TOK_IDENT){
            ls_bit64 sp = cur_str_ptr:p;
            ls_bit64 sl = cur_str_len:p;
            ls_bit64 _al40 = as_lit:"static";
            or (str_eq:sp,len:sl,lit:_al40,lit_len:6){
                ls_bit64 _bv105 = cur_line:p;
                ls_bit64 _bv106 = cur_col:p;
                set_error:p,line:_bv105,col:_bv106,msg_ptr:"static 不支持，所有声明默认私有，公有请用 open",msg_len:63;
                return 0;
            };
            ls_bit64 _al41 = as_lit:"inline";
            or (str_eq:sp,len:sl,lit:_al41,lit_len:6){
                ls_bit64 _bv107 = cur_line:p;
                ls_bit64 _bv108 = cur_col:p;
                set_error:p,line:_bv107,col:_bv108,msg_ptr:"inline 不支持，所有函数默认内联，请删除 inline",msg_len:62;
                return 0;
            };
        };

        //模块级变量声明（2026-12-08 从 sema 归位，对齐 C 版 parser.c 4330 区）
        /* 非 const：类型 + 名字 + ; = [ , → 变量；否则函数。extern 仍只当函数/声明 */
        ls_bit64 is_type_head = 0;
        or (k == TOK_IDENT){ is_type_head = 1; };
        or (k == TOK_KW_VOID || k == TOK_KW_LS_MEM){ is_type_head = 1; };
        or (is_type_head == 1 && is_extern == 0){
            or ((peek_is_var_decl:p) == LS_TRUE){
                ls_bit64 mv = parse_var_decl_c_style:p,is_const:0;
                or (mv == 0){ return 0; };
                ast_add_child:p,id:mid,child:mv;
                is_type_head = 2;   // 2 = 已处理为变量，跳过函数分支
            };
        };

        //第四个or链开始
        /* 函数声明：k==TOK_IDENT（IDENT 类型名）或 k==TOK_KW_VOID/LS_MEM（内置关键字类型） */
        ls_bit64 is_func_decl = 0;
        or (is_type_head == 1){ is_func_decl = 1; };
        or (is_func_decl == 1){
            ls_bit64 fn_2 = parse_func:p,is_static:0,is_extern:is_extern,is_open:0;
            or (fn_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:fn_2;
        };

        //第五个or链开始
        /* struct / enum / typedef */
        or (k == TOK_KW_STRUCT){
            ls_bit64 s_2 = parse_struct:p;
            or (s_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:s_2;
        }
        or (k == TOK_KW_ENUM){
            ls_bit64 e_2 = parse_enum:p;
            or (e_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:e_2;
        }
        or (k == TOK_KW_TYPEDEF){
            ls_bit64 td_2 = parse_typedef:p;
            or (td_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:td_2;
        }
        /* 模块级 const */
        or (k == TOK_KW_CONST){
            advance:p;
            ls_bit64 v_2 = parse_var_decl_c_style:p,is_const:1;
            or (v_2 == 0){ return 0; };
            ast_add_child:p,id:mid,child:v_2;
        }

        //第六个or链开始
        /* 哨兵 */
        or(p.tok_pos == start_pos){
            ls_bit64 _bv109 = cur_line:p;
            ls_bit64 _bv110 = cur_col:p;
            set_error:p,line:_bv109,col:_bv110,msg_ptr:"函数返回类型的声明缺失",msg_len:33;
            return 0;
        };
    };
    /* ★ 2026-12-10：整树已解析完 → 校验绑定式调用数量/名称（对齐 C 版 parser_check_pending_calls） */
    p.call_chk_module = mid;
    check_call_rec:p,node:mid,chk:1,curfn:0;
    p.call_chk_module = 0;
    or (p.status != 0){ return 0; };
    /* ★ 2026-12-14（伪函数）：整树就绪 → 扫描顶层函数统一打伪函数标记 + 打印识别信息。
     *   放在这里而非 parse_func 内，是为避免同一节点被多遍 parse 时重复打印。 */
    parser_mark_false_funcs:p,mid:mid,suppress_msg:0;
    return mid;
}

/* ★ 2026-12-14：供 module 层预解析遍调用，抑制「识别到伪函数」打印。 */
open ls_bit64 parser_set_suppress_false_func_msg:(Parser *)p,v:(ls_bit64)v{
    /* 预留接口：Parser 已无空位（64 上限），预解析遍的抑制由调用方决定不打印。暂空实现。 */
    return 0;
}

// ============================================================
// dump_ast（对齐 C 版 ls_ast_dump）
// ============================================================
ls_bit64 dump_indent:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; i = i + 1 ;0;) {
        ls_emit_print_str:"  ";
    };
    return 0;
}

ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 ptr = get_ast_name_ptr:p,id:id;
    ls_bit64 len = get_ast_name_len:p,id:id;
    ls_bit64 i = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        ls_print_str:(ptr + i),len:1;
    };
    return 0;
}

// ============================================================
// op 名字（对齐 C 版 ls_ast_op_name）
// ============================================================
ls_bit64 print_op_name:(ls_bit64)op{
    or (op == AST_OP_ADD)     { ls_emit_print_str:"+"; return 0; }
    or (op == AST_OP_SUB)     { ls_emit_print_str:"-"; return 0; }
    or (op == AST_OP_MUL)     { ls_emit_print_str:"*"; return 0; }
    or (op == AST_OP_DIV)     { ls_emit_print_str:"/"; return 0; }
    or (op == AST_OP_MOD)     { ls_emit_print_str:"%"; return 0; }
    or (op == AST_OP_NEG)     { ls_emit_print_str:"-"; return 0; }
    or (op == AST_OP_AND)     { ls_emit_print_str:"&"; return 0; }
    or (op == AST_OP_OR)      { ls_emit_print_str:"|"; return 0; }
    or (op == AST_OP_XOR)     { ls_emit_print_str:"^"; return 0; }
    or (op == AST_OP_NOT)     { ls_emit_print_str:"~"; return 0; }
    or (op == AST_OP_SHL)     { ls_emit_print_str:"<<"; return 0; }
    or (op == AST_OP_SHR)     { ls_emit_print_str:">>"; return 0; }
    or (op == AST_OP_LAND)    { ls_emit_print_str:"&&"; return 0; }
    or (op == AST_OP_LOR)     { ls_emit_print_str:"||"; return 0; }
    or (op == AST_OP_LNOT)    { ls_emit_print_str:"!"; return 0; }
    or (op == AST_OP_EQ)      { ls_emit_print_str:"=="; return 0; }
    or (op == AST_OP_NE)      { ls_emit_print_str:"!="; return 0; }
    or (op == AST_OP_LT)      { ls_emit_print_str:"<"; return 0; }
    or (op == AST_OP_GT)      { ls_emit_print_str:">"; return 0; }
    or (op == AST_OP_LE)      { ls_emit_print_str:"<="; return 0; }
    or (op == AST_OP_GE)      { ls_emit_print_str:">="; return 0; }
    or (op == AST_OP_ASSIGN)  { ls_emit_print_str:"="; return 0; }
    or (op == AST_OP_ADD_ASSIGN){ ls_emit_print_str:"+="; return 0; }
    or (op == AST_OP_SUB_ASSIGN){ ls_emit_print_str:"-="; return 0; }
    or (op == AST_OP_MUL_ASSIGN){ ls_emit_print_str:"*="; return 0; }
    or (op == AST_OP_DIV_ASSIGN){ ls_emit_print_str:"/="; return 0; }
    or (op == AST_OP_MOD_ASSIGN){ ls_emit_print_str:"%="; return 0; }
    or (op == AST_OP_AND_ASSIGN){ ls_emit_print_str:"&="; return 0; }
    or (op == AST_OP_OR_ASSIGN){ ls_emit_print_str:"|="; return 0; }
    or (op == AST_OP_XOR_ASSIGN){ ls_emit_print_str:"^="; return 0; }
    or (op == AST_OP_SHL_ASSIGN){ ls_emit_print_str:"<<="; return 0; }
    or (op == AST_OP_SHR_ASSIGN){ ls_emit_print_str:">>="; return 0; };
    ls_emit_print_str:"?";
    return 0;
}

// 打印子节点（缩进 indent 层）
// 打印子节点：C 版对绝大多数节点**不增加缩进**（与父节点齐平），
// 只有 MODULE 子节点缩进 1、IF/FOR 带标签分支缩进 2。
ls_bit64 dump_child:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_ast:p,id:id,indent:indent;
    return 0;
}

// C 版 IF/FOR 的标签分支：indent(out,2)只作用于**第一个**子节点，
// 之后兄弟节点回到 indent(out,1)。dump_ast 递归时会带 1 层缩进，
// 所以这里先多打 1 层，把多出的那层「抵掉」。
ls_bit64 dump_child_extra:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_indent:1;
    dump_ast:p,id:id,indent:indent;
    return 0;
}

// dump_ast（对齐 C 版 ls_ast_dump 的全部 case，2026-11-18 重写）
// 缩进由调用方传入 indent，节点自己打 indent 层（MODULE 除外）
// IF/FOR 标签分支：C 版 indent(out,2)后紧跟 dump —— 首行缩进 indent+1，子节点按 indent
ls_bit64 dump_ast_first:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    or (id == 0){ return 0; };
    dump_ast_body:p,id:id,indent:(indent + 1),base:(indent + 1);
    return 0;
}

open ls_bit64 dump_ast:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent{
    dump_ast_body:p,id:id,indent:indent,base:indent;
    return 0;
}
ls_bit64 dump_ast_body:(Parser *)p,id:(ls_bit64)id,indent:(ls_bit64)indent,base:(ls_bit64)base{
    or (id == 0){
        dump_indent:indent;
        ls_emit_print_str:"(null)";
        ls_print_ln:;
        return 0;
    };
    ls_bit64 kind = get_ast_kind:p,id:id;
    or (kind != AST_MODULE){ dump_indent:base; }

    // ---------- 模块 ----------
    or (kind == AST_MODULE){
        ls_emit_print_str:"MODULE ";
        print_name:p,id:id;
        ls_print_ln:;
        ls_bit64 n = ast_child_count:p,id:id;
        ls_bit64 i = 0;
        loop (; i < n ; i = i + 1 ;0;) {
            ls_bit64 child_L4152 = ast_child:p,id:id,i:i;
            dump_ast:p,id:child_L4152,indent:1;
        };
        return 0;
    }

    // ---------- import ----------
    or (kind == AST_IMPORT){
        ls_emit_print_str:"IMPORT ";
        print_name:p,id:id;
        ls_print_ln:;
        return 0;
    }

    // ---------- 函数 ----------
    or (kind == AST_FUNC_DECL){
        ls_emit_print_str:"FUNC ";
        ls_bit64 fl = get_ast_flags:p,id:id;
        or ((fl & AST_FLAG_FUNC_IS_OPEN)!= 0){ ls_emit_print_str:"open "; };
        print_name:p,id:id;
        or ((fl & AST_FLAG_FUNC_IS_FORWARD)!= 0){ ls_emit_print_str:" (forward)"; };
        ls_emit_print_str:" (";
        ls_bit64 nparam = get_ast_int:p,id:id;
        ls_print_int:nparam;
        ls_emit_print_str:" params)";
        ls_print_ln:;
        ls_bit64 n_2 = ast_child_count:p,id:id;
        ls_bit64 i_2 = 0;
        loop (; i_2 < nparam && i_2 < n_2 ; i_2 = i_2 + 1 ;0;) {
            ls_bit64 p_L4182 = ast_child:p,id:id,i:i_2;
            dump_child:p,id:p_L4182,indent:indent;
        };
        // 参数之后剩下的是函数体
        ls_bit64 init_expr_L4187 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4187,indent:indent;
        return 0;
    }

    or (kind == AST_PARAM){
        ls_emit_print_str:"PARAM ";
        print_name:p,id:id;
        ls_print_ln:;
        return 0;
    }

    // ---------- 变量声明 ----------
    or (kind == AST_VAR_DECL){
        ls_emit_print_str:"VAR ";
        print_name:p,id:id;
        ls_print_ln:;
        // child1 = 类型（C 版不打印），child2 = 初始化表达式
        ls_bit64 init_expr_L4205 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4205,indent:indent;
        return 0;
    }

    or (kind == AST_TYPE){
        ls_emit_print_str:"TYPE ";
        print_name:p,id:id;
        ls_print_ln:;
        return 0;
    }

    // ---------- 语句 ----------
    or (kind == AST_BLOCK){
        ls_emit_print_str:"BLOCK (";
        ls_bit64 child_L4220 = ast_child_count:p,id:id;
        ls_print_int:child_L4220;
        ls_emit_print_str:" stmts)";
        ls_print_ln:;
        ls_bit64 n_3 = ast_child_count:p,id:id;
        ls_bit64 i_3 = 0;
        loop (; i_3 < n_3 ; i_3 = i_3 + 1 ;0;) {
            ls_bit64 p_L4227 = ast_child:p,id:id,i:i_3;
            dump_child:p,id:p_L4227,indent:indent;
        };
        return 0;
    }

    or (kind == AST_RETURN){
        ls_emit_print_str:"RETURN";
        ls_print_ln:;
        ls_bit64 child1_L4237 = get_ast_child1:p,id:id;
        dump_child:p,id:child1_L4237,indent:indent;
        return 0;
    }

    or (kind == AST_IF){
        ls_emit_print_str:"IF";
        ls_print_ln:;
        dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln:;
        ls_bit64 p1_L4246 = get_ast_child1:p,id:id;
        dump_child_extra:p,id:p1_L4246,indent:indent;
        dump_indent:indent; ls_emit_print_str:"then:"; ls_print_ln:;
        ls_bit64 _gc2 = get_ast_child2:p,id:id;
        dump_child_extra:p,id:_gc2,indent:indent;
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"else:"; ls_print_ln:;
            ls_bit64 _gc3 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:_gc3,indent:indent;
        };
        return 0;
    }

    or (kind == AST_FOR){
        ls_emit_print_str:"FOR";
        ls_print_ln:;
        or ((get_ast_child1:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"init:"; ls_print_ln:;
            ls_bit64 p2_L4264 = get_ast_child1:p,id:id;
            dump_child_extra:p,id:p2_L4264,indent:indent;
        };
        or ((get_ast_child2:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln:;
            ls_bit64 p3_L4269 = get_ast_child2:p,id:id;
            dump_child_extra:p,id:p3_L4269,indent:indent;
        };
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"step:"; ls_print_ln:;
            ls_bit64 p4_L4274 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:p4_L4274,indent:indent;
        };
        or ((get_ast_child5:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"extra:"; ls_print_ln:;
            ls_bit64 p5 = get_ast_child5:p,id:id;
            dump_child_extra:p,id:p5,indent:indent;
        };
        or ((get_ast_child4:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"body:"; ls_print_ln:;
            ls_bit64 p6 = get_ast_child4:p,id:id;
            dump_child_extra:p,id:p6,indent:indent;
        };
        return 0;
    }

    or (kind == AST_ASSIGN){
        ls_emit_print_str:"ASSIGN ";
        ls_bit64 op1 = get_ast_op:p,id:id;
        print_op_name:op1;
        ls_print_ln:;
        ls_bit64 child2_L4295 = get_ast_child1:p,id:id;
        dump_child:p,id:child2_L4295,indent:indent;
        ls_bit64 init_expr_L4297 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4297,indent:indent;
        return 0;
    }

    or (kind == AST_EXPR_STMT){
        ls_emit_print_str:"EXPR_STMT";
        ls_print_ln:;
        ls_bit64 child3_L4305 = get_ast_child1:p,id:id;
        dump_child:p,id:child3_L4305,indent:indent;
        return 0;
    }

    or (kind == AST_BREAK){
        ls_emit_print_str:"(BREAK)";
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_STOP_OR){
        ls_emit_print_str:"STOP_OR_CHAIN";
        ls_print_ln:;
        return 0;
    }

    // ---------- 声明 ----------
    or (kind == AST_STRUCT_DECL){
        ls_emit_print_str:"STRUCT ";
        print_name:p,id:id;
        ls_emit_print_str:" (";
        ls_bit64 child_L4327 = ast_child_count:p,id:id;
        ls_print_int:child_L4327;
        ls_emit_print_str:" fields)";
        ls_print_ln:;
        ls_bit64 n_4 = ast_child_count:p,id:id;
        ls_bit64 i_4 = 0;
        loop (; i_4 < n_4 ; i_4 = i_4 + 1 ;0;) {
            ls_bit64 p_L4334 = ast_child:p,id:id,i:i_4;
            dump_child:p,id:p_L4334,indent:indent;
        };
        return 0;
    }

    or (kind == AST_ENUM_DECL){
        ls_emit_print_str:"(ENUM_DECL)";
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_TYPEDEF_DECL){
        ls_emit_print_str:"(TYPEDEF_DECL)";
        ls_print_ln:;
        return 0;
    }

    // ---------- 表达式 ----------
    or (kind == AST_MEMBER_ACCESS){
        ls_emit_print_str:"MEMBER";
        ls_print_ln:;
        ls_bit64 child4 = get_ast_child1:p,id:id;
        dump_child:p,id:child4,indent:indent;
        ls_emit_print_str:"  .";
        print_name:p,id:id;
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_ADDR){
        ls_emit_print_str:"ADDR";
        ls_print_ln:;
        ls_bit64 child5 = get_ast_child1:p,id:id;
        dump_child:p,id:child5,indent:indent;
        return 0;
    }

    or (kind == AST_DEREF){
        ls_emit_print_str:"DEREF";
        ls_print_ln:;
        ls_bit64 child6 = get_ast_child1:p,id:id;
        dump_child:p,id:child6,indent:indent;
        return 0;
    }

    or (kind == AST_ARRAY_SUBSCRIPT){
        ls_emit_print_str:"SUBSCRIPT";
        ls_print_ln:;
        ls_bit64 child7 = get_ast_child1:p,id:id;
        dump_child:p,id:child7,indent:indent;
        ls_bit64 init_expr_L4386 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4386,indent:indent;
        return 0;
    }

    or (kind == AST_BINARY){
        ls_emit_print_str:"BINARY ";
        ls_bit64 op2 = get_ast_op:p,id:id;
        print_op_name:op2;
        ls_print_ln:;
        ls_bit64 child8 = get_ast_child1:p,id:id;
        dump_child:p,id:child8,indent:indent;
        ls_bit64 init_expr_L4398 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4398,indent:indent;
        return 0;
    }

    or (kind == AST_UNARY){
        ls_emit_print_str:"UNARY ";
        ls_bit64 op3 = get_ast_op:p,id:id;
        print_op_name:op3;
        ls_print_ln:;
        ls_bit64 child9 = get_ast_child1:p,id:id;
        dump_child:p,id:child9,indent:indent;
        return 0;
    }

    or (kind == AST_CALL){
        ls_emit_print_str:"CALL (";
        ls_bit64 child_L4415 = ast_child_count:p,id:id;
        ls_print_int:child_L4415;
        ls_emit_print_str:" args)";
        ls_print_ln:;
        // 实参存在 children（callee 在 child1，不在 children 里）
        ls_bit64 child10 = get_ast_child1:p,id:id;
        dump_child:p,id:child10,indent:indent;
        ls_bit64 n_5 = ast_child_count:p,id:id;
        ls_bit64 i_5 = 0;
        loop (; i_5 < n_5 ; i_5 = i_5 + 1 ;0;) {
            ls_bit64 p2_L4425 = ast_child:p,id:id,i:i_5;
            dump_child:p,id:p2_L4425,indent:indent;
        };
        return 0;
    }

    or (kind == AST_IDENT){
        ls_emit_print_str:"IDENT ";
        print_name:p,id:id;
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_INT_LIT){
        ls_emit_print_str:"INT ";
        ls_bit64 v1 = get_ast_int:p,id:id;
        ls_print_int:v1;
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_FLOAT_LIT){
        ls_emit_print_str:"(FLOAT_LIT)";
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_STRING_LIT){
        ls_emit_print_str:"STRING \"";
        ls_bit64 sptr = get_ast_name_ptr:p,id:id;
        ls_bit64 slen = get_ast_name_len:p,id:id;
        ls_bit64 i_6 = 0;
        loop (; i_6 < slen ; ; ;){
            ls_bit64 c = ls_char_at:sptr,i:i_6;
            ls_bit64 handled = 0;
            or (c == 92 && i_6 + 1 < slen){
                ls_bit64 nc = ls_char_at:sptr,i:(i_6 + 1);
                or (nc == 110){ ls_print_ln:; i_6 = i_6 + 2; handled = 1; };
                or (nc == 116){ ls_emit_print_str:"\t"; i_6 = i_6 + 2; handled = 1; };
                or (nc == 34){ ls_emit_print_str:"\""; i_6 = i_6 + 2; handled = 1; };
                or (nc == 92){ ls_emit_print_str:"\\"; i_6 = i_6 + 2; handled = 1; };
            };
            or (handled == 0){
                ls_print_str:(sptr + i_6),len:1;
                i_6 = i_6 + 1;
            };
        };
        ls_emit_print_str:"\"";
        ls_print_ln:;
        return 0;
    }

    // ---------- or 链 ----------
    or (kind == AST_OR_CHAIN){
        ls_emit_print_str:"(OR_CHAIN)";
        ls_print_ln:;
        return 0;
    }

    or (kind == AST_OR_BRANCH){
        ls_emit_print_str:"(OR_BRANCH)";
        ls_print_ln:;
        return 0;
    }

    // ---------- 契约 ----------
    or (kind == AST_REQUIRES) { ls_emit_print_str:"REQUIRES"; ls_print_ln:; return 0; }
    or (kind == AST_ENSURES)  { ls_emit_print_str:"ENSURES"; ls_print_ln:; return 0; }
    or (kind == AST_CALL_CONTRACT){ ls_emit_print_str:"(CALL_CONTRACT)"; ls_print_ln:; return 0; }
    or (kind == AST_RETURN_CONTRACT){ ls_emit_print_str:"(RETURN_CONTRACT)"; ls_print_ln:; return 0; }
    or (kind == AST_VAR_CONTRACT){ ls_emit_print_str:"(VAR_CONTRACT)"; ls_print_ln:; return 0; }
    or (kind == AST_SIZE_OF)  { ls_emit_print_str:"SIZEOF"; ls_print_ln:; return 0; }
    or (kind == AST_CAST)     { ls_emit_print_str:"(CAST)"; ls_print_ln:; return 0; };

    // ---------- 兜底 ----------
    ls_emit_print_str:"(";
    ls_print_int:kind;
    ls_emit_print_str:")";
    ls_print_ln:;
    return 0;
}


ls_bit64 tns_has_ls:(Parser *)p,name_ptr:(ls_bit64)name_ptr,len:(ls_bit64)len{

    ls_bit64 i = 0;
    loop (; i < p.n_type_names ; i = i + 1 ;0;) {
        ls_bit64 ptrs[] = p.type_name_ptrs;
        ls_bit64 lens[] = p.type_name_lens;


        ls_bit64 pi = ptrs[i];
        ls_bit64 li = lens[i];
        or (li == len){
            or ((str_eq:pi,len:li,lit:name_ptr,lit_len:len)== 1){
                return 1;
            };
        };



    };
    return 0;
}

ls_bit64 tns_add_ls:(Parser *)p,name_ptr:(ls_bit64)name_ptr,len:(ls_bit64)len{
    or ((tns_has_ls:p,name_ptr:name_ptr,len:len)== 1){ return 0; };
    or (p.n_type_names >= p.cap_type_names){
        ls_bit64 new_cap = p.cap_type_names * 2;
        ls_bit64 old_bytes = p.cap_type_names * 8;
        ls_bit64 new_bytes = new_cap * 8;
        p.type_name_ptrs = grow_arr:(p.type_name_ptrs),old_bytes:old_bytes,new_bytes:new_bytes;
        p.type_name_lens = grow_arr:(p.type_name_lens),old_bytes:old_bytes,new_bytes:new_bytes;
        p.cap_type_names = new_cap;
    };
    ls_bit64 copy = ls_alloc:(len + 1);
    ls_memcpy:copy,src:name_ptr,n:len;
    ls_bit64 ptrs[] = p.type_name_ptrs;
    ls_bit64 lens[] = p.type_name_lens;
    ptrs[p.n_type_names] = copy;
    lens[p.n_type_names] = len;
    p.n_type_names = p.n_type_names + 1;
    return 0;
}


open Loader *loader_new:(){
    ls_mem *lm = ls_alloc:256;
    Loader *l = lm;

    ls_bit64 cap = 64;
    ls_bit64 bytes = cap * 8;

    ls_mem *m;
    m = ls_alloc:bytes; l.parsers          = m;
    m = ls_alloc:bytes; l.mod_asts         = m;
    m = ls_alloc:bytes; l.mod_names        = m;
    m = ls_alloc:bytes; l.mod_name_lens    = m;
    m = ls_alloc:bytes; l.mod_paths        = m;
    m = ls_alloc:bytes; l.mod_path_lens    = m;
    l.n_mods = 0;
    l.cap_mods = cap;

    m = ls_alloc:bytes; l.visited_names     = m;
    m = ls_alloc:bytes; l.visited_name_lens = m;
    m = ls_alloc:bytes; l.visited_paths     = m;
    m = ls_alloc:bytes; l.visited_path_lens = m;
    l.n_visited = 0;
    l.cap_visited = cap;
    l.allow_merge = 0;

    // ★ 2026-12-10：模块搜索目录
    m = ls_alloc:bytes; l.module_dirs      = m;
    m = ls_alloc:bytes; l.module_dir_lens  = m;
    l.n_module_dirs = 0;
    l.cap_module_dirs = cap;
    l.load_failed = 0;
    return l;
}

// 追加一个模块搜索目录（--module-dir 的值）
// 规整：统一存成「带尾 '/'」形式，便于 make_import_path 直接拼 <dir>/<name>.ls
open ls_bit64 loader_add_module_dir:(Loader *)l,dir:(ls_bit64)dir,dir_len:(ls_bit64)dir_len{
    ls_bit64 norm_ptr = dir;
    ls_bit64_size norm_len = dir_len;
    or (dir_len > 0){
        ls_mem *nb = ls_alloc:(dir_len + 2);
        ls_bit64 np = nb;
        ls_memcpy:np,src:dir,n:dir_len;
        // 读原 dir 末字符（用指针算术，避免依赖 plat load8 签名）
        ls_mem *lp = dir + (dir_len - 1);
        ls_bit64 lastc = lp[0];
        or (lastc != 47){   // 47 = '/'
            ls_bit8 *sc = "/";
            ls_bit64 scp = sc;
            ls_memcpy:(np + dir_len),src:scp,n:1;
            norm_len = dir_len + 1;
        };
        norm_ptr = np;
    };
    ls_bit64 *dp[] = l.module_dirs;
    ls_bit64 *dl[] = l.module_dir_lens;
    ls_bit64 k = l.n_module_dirs;
    dp[k] = norm_ptr;
    dl[k] = norm_len;
    l.n_module_dirs = k + 1;
    return 0;
}

// ============================================================
// 初始化
// ============================================================
open Parser * parser_new:(ls_bit64)src,src_len:(ls_bit64)src_len,init_cap:(ls_bit64)init_cap{
    ls_mem *pm = ls_alloc:512;
    Parser *p = pm;
    p.src = src;
    p.src_len = src_len;
    p.pos = 0;
    p.line = 1;
    p.col = 1;
    p.tok_pos = 0;

    ls_bit64 cap = init_cap;
    ls_bit64 bytes = cap * 8;

    ls_mem *m;
    m = ls_alloc:bytes; p.tok_kind    = m;
    m = ls_alloc:bytes; p.tok_offset  = m;
    m = ls_alloc:bytes; p.tok_line    = m;
    m = ls_alloc:bytes; p.tok_col     = m;
    m = ls_alloc:bytes; p.tok_int     = m;
    m = ls_alloc:bytes; p.tok_str_ptr = m;
    m = ls_alloc:bytes; p.tok_str_len = m;
    p.tok_count = 0;
    p.tok_cap = cap;

    p.err_line = 0;
    p.err_col = 0;
    p.err_msg_ptr = 0;
    p.err_msg_len = 0;
    p.status = 0;
    p.call_chk_module = 0;

    ls_bit64 acap = init_cap;
    ls_bit64 abytes = acap * 8;
    m = ls_alloc:abytes; p.ast_kind       = m;
    m = ls_alloc:abytes; p.ast_line       = m;
    m = ls_alloc:abytes; p.ast_col        = m;
    m = ls_alloc:abytes; p.ast_name_ptr   = m;
    m = ls_alloc:abytes; p.ast_name_len   = m;
    m = ls_alloc:abytes; p.ast_child1     = m;
    m = ls_alloc:abytes; p.ast_child2     = m;
    m = ls_alloc:abytes; p.ast_child3     = m;
    m = ls_alloc:abytes; p.ast_child4     = m;
    m = ls_alloc:abytes; p.ast_child5     = m;
    m = ls_alloc:abytes; p.ast_int        = m;
    m = ls_alloc:abytes; p.ast_op         = m;
    m = ls_alloc:abytes; p.ast_flags      = m;
    m = ls_alloc:abytes; p.ast_children_start = m;
    m = ls_alloc:abytes; p.ast_children_count = m;
    m = ls_alloc:abytes; p.ast_children_cap_per = m;

    m = ls_alloc:abytes; p.ast_array_dims_start = m;
    m = ls_alloc:abytes; p.ast_n_dims = m;
    m = ls_alloc:abytes; p.ast_array_size = m;

    p.ast_count = 1;
    p.ast_cap = acap;
    p.ast_children_count_total = 0;
    p.ast_children_cap = acap * 4;

    /* ★ 新增：TypeNameSet 初始化 */
    p.type_name_ptrs = ls_alloc:128;
    p.type_name_lens = ls_alloc:128;
    p.n_type_names = 0;
    p.cap_type_names = 16;



    /* S3.3: FUNC 契约存储 */
    p.func_req_start = ls_alloc:abytes;
    p.func_req_count = ls_alloc:abytes;
    p.req_cond    = ls_alloc:128;
    p.req_msg_ptr = ls_alloc:128;
    p.req_msg_len = ls_alloc:128;
    p.req_is_pre  = ls_alloc:128;
    /* v2.0：契约类型声明形态新列 */
    p.req_is_type_form = ls_alloc:128;
    p.req_type_ast     = ls_alloc:128;
    p.req_init_ast     = ls_alloc:128;
    p.req_name_ptr     = ls_alloc:128;
    p.req_name_len     = ls_alloc:128;
    p.n_reqs = 0;
    p.cap_reqs = 16;
    p.n_reqs = 0;



    /* 预置内置类型 */
    ls_bit64 _al42 = as_lit:"ls_bit8";
    tns_add_ls:p,name_ptr:_al42,len:7;
    ls_bit64 _al43 = as_lit:"ls_bit8_symbol";
    tns_add_ls:p,name_ptr:_al43,len:14;
    ls_bit64 _al44 = as_lit:"ls_bit16";
    tns_add_ls:p,name_ptr:_al44,len:8;
    ls_bit64 _al45 = as_lit:"ls_bit16_symbol";
    tns_add_ls:p,name_ptr:_al45,len:15;
    ls_bit64 _al46 = as_lit:"ls_bit32";
    tns_add_ls:p,name_ptr:_al46,len:8;
    ls_bit64 _al47 = as_lit:"ls_bit32_symbol";
    tns_add_ls:p,name_ptr:_al47,len:15;
    ls_bit64 _al48 = as_lit:"ls_bit64";
    tns_add_ls:p,name_ptr:_al48,len:8;
    ls_bit64 _al49 = as_lit:"ls_bit64_symbol";
    tns_add_ls:p,name_ptr:_al49,len:15;

    ls_bit64 _al50 = as_lit:"ls_bit1_bit8_bit23";
    tns_add_ls:p,name_ptr:_al50,len:18;
    ls_bit64 _al51 = as_lit:"ls_bit1_bit11_bit52";
    tns_add_ls:p,name_ptr:_al51,len:19;
    ls_bit64 _al52 = as_lit:"ls_bit64_bit64";
    tns_add_ls:p,name_ptr:_al52,len:14;

    ls_bit64 _al53 = as_lit:"ls_bool";
    tns_add_ls:p,name_ptr:_al53,len:7;
    ls_bit64 _al54 = as_lit:"ls_mem";
    tns_add_ls:p,name_ptr:_al54,len:6;
    ls_bit64 _al55 = as_lit:"ls_bit64_size";
    tns_add_ls:p,name_ptr:_al55,len:13;
    ls_bit64 _al56 = as_lit:"ls_bit64_symbol_size";
    tns_add_ls:p,name_ptr:_al56,len:20;
    ls_bit64 _al57 = as_lit:"ls_bit64_symbol_ptrdiff";
    tns_add_ls:p,name_ptr:_al57,len:23;
    ls_bit64 _al58 = as_lit:"ls_bit64_uintptr";
    tns_add_ls:p,name_ptr:_al58,len:16;
    ls_bit64 _al59 = as_lit:"ls_bit64_symbol_intptr";
    tns_add_ls:p,name_ptr:_al59,len:22;

    ls_bit64 _al60 = as_lit:"ls_bit128";
    tns_add_ls:p,name_ptr:_al60,len:9;
    ls_bit64 _al61 = as_lit:"ls_bit128_symbol";
    tns_add_ls:p,name_ptr:_al61,len:16;
    ls_bit64 _al62 = as_lit:"ls_bit256";
    tns_add_ls:p,name_ptr:_al62,len:9;
    ls_bit64 _al63 = as_lit:"ls_bit256_symbol";
    tns_add_ls:p,name_ptr:_al63,len:16;
    ls_bit64 _al64 = as_lit:"ls_bit512";
    tns_add_ls:p,name_ptr:_al64,len:9;
    ls_bit64 _al65 = as_lit:"ls_bit512_symbol";
    tns_add_ls:p,name_ptr:_al65,len:16;
    ls_bit64 _al66 = as_lit:"ls_bit64_bit64";
    tns_add_ls:p,name_ptr:_al66,len:14;

    return p;
}



// 从 path 取目录部分（到最后一个 '/'），拼 X.ls
// 返回新分配的字符串（Arena），存到 *out_ptr/*out_len
ls_bit64 make_import_path:(ls_bit64)dir_ptr,dir_len:(ls_bit64)dir_len,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    ls_bit64_size ext_len = 3;   // ".ls"
    ls_bit64 total = dir_len + name_len + ext_len;
    ls_mem *buf = ls_alloc:(total + 1);
    ls_bit64 bp = buf;

    // 复制目录
    or (dir_len > 0){
        ls_memcpy:bp,src:dir_ptr,n:dir_len;
    };
    // 复制名字
    ls_memcpy:(bp + dir_len),src:name_ptr,n:name_len;
    // 加 ".ls"
    put_str:(bp + dir_len + name_len),src:".ls",n:3;

    return bp;
}


// 找 path 最后一个 '/'，返回目录长度（不含 '/'）
ls_bit64 dir_len_of:(ls_bit64)path,len:(ls_bit64)len{
    ls_bit64 i = 0;
    ls_bit64 last = 0;
    loop (; i < len ; i = i + 1 ;0;) {
        or ((ls_char_at:path,i:i)== 47){ last = i + 1; };   // '/' = 47
    };
    return last;
}

// 文件是否存在（能打开即存在）—— 用于 --module-dir 候选搜索
ls_bit64 ls_file_exists:(ls_bit64)path,len:(ls_bit64)len{
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0){ return 0; };
    ls_close:fd;
    return 1;
}

// ★ 2026-12-16：多文件模块片段扫描（对齐 C 版 module.c:809 load_module_parts）
//   macOS getdirentries64 = syscall 344：(fd, buf, nbytes, &base) -> n
//   struct dirent: d_reclen@16, d_namlen@18, d_name@21
extern ls_bit64 ls_plat_syscall4:(ls_bit64)nr, a1:(ls_bit64)a1, a2:(ls_bit64)a2, a3:(ls_bit64)a3, a4:(ls_bit64)a4;
extern ls_bit64 ls_plat_syscall1:(ls_bit64)nr, a1:(ls_bit64)a1;
extern ls_bit64 ls_plat_loadu16:(ls_bit64)p;
extern ls_bit64 ls_plat_loadu8:(ls_bit64)p;
extern ls_bit64 ls_plat_storeu8:(ls_bit64)p, v:(ls_bit64)v;

// 扫目录 dir（dir_len==0 表示 "."），找 <name>_*.ls 并逐个 collect_modules（allow_merge=1）
//   dir_ptr 是 "<...>/<name>.ls" 这样的模板：直接取其目录部分
//   返回找到并加载的片段数
open ls_bit64 collect_parts:(Loader *)l,dir_ptr:(ls_bit64)dir_ptr,dir_len:(ls_bit64)dir_len,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len{
    // 1. 构造以 0 结尾的目录路径
    ls_bit64 need = dir_len + 2;
    ls_mem *dbm = ls_alloc:need;
    ls_bit64 dbp = dbm;
    or (dir_len > 0) {
        ls_memcpy:dbp,src:dir_ptr,n:dir_len;
    };
    or (dir_len == 0) {
        ls_plat_storeu8:dbp,v:46;
        ls_plat_storeu8:(dbp + 1),v:0;
    };
    // 2. open 目录（O_RDONLY）
    ls_bit64_symbol dfd = ls_open:dbp,flags:0,mode:0;
    or (dfd < 0) { return 0; };
    // 3. getdirentries64 循环
    ls_bit64 dbuf = ls_alloc:8192;
    ls_bit64 basep = ls_alloc:8;
    ls_bit64 found_n = 0;
    ls_bit64 done = 0;
    loop (; done == 0 ; ;) {
        ls_bit64 nread = ls_plat_syscall4:344, a1:dfd, a2:dbuf, a3:8192, a4:basep;
        or (nread <= 0) { done = 1; };
        or (nread > 0) {
            ls_bit64 off = 0;
            loop (; off < nread ; ;) {
                ls_bit64 reclen = ls_plat_loadu16:(dbuf + off + 16);
                ls_bit64 namlen = ls_plat_loadu16:(dbuf + off + 18);
                or (reclen <= 0) { off = nread; };
                or (reclen > 0) {
                    ls_bit64 nm = dbuf + off + 21;
                    // 名字是否以 <name>_ 开头、以 .ls 结尾
                    or (namlen > name_len + 4) {
                        ls_bit64 pref_ok = 1;
                        ls_bit64 mi = 0;
                        loop (; mi < name_len ; ;) {
                            ls_bit64 cb = ls_plat_loadu8:(nm + mi);
                            ls_bit64 nb = ls_plat_loadu8:(name_ptr + mi);
                            or (cb != nb) { pref_ok = 0; };
                            mi = mi + 1;
                        };
                        ls_bit64 cb_u = ls_plat_loadu8:(nm + name_len);
                        or (pref_ok == 1 && cb_u == 95) {
                            // 后缀 .ls
                            ls_bit64 s1 = ls_plat_loadu8:(nm + namlen - 3);
                            ls_bit64 s2 = ls_plat_loadu8:(nm + namlen - 2);
                            ls_bit64 s3 = ls_plat_loadu8:(nm + namlen - 1);
                            or (s1 == 46 && s2 == 108 && s3 == 115) {
                                // 拼完整路径 <dir>/<d_name>
                                ls_bit64 plen = dir_len + 1 + namlen;
                                ls_mem *pbm = ls_alloc:(plen + 1);
                                ls_bit64 pbp = pbm;
                                or (dir_len > 0) { ls_memcpy:pbp,src:dir_ptr,n:dir_len; };
                                ls_plat_storeu8:(pbp + dir_len),v:47;
                                ls_memcpy:(pbp + dir_len + 1),src:nm,n:namlen;
                                ls_bit64 prev_am = l.allow_merge;
                                l.allow_merge = 1;
                                collect_modules:l,path:pbp,path_len:plen;
                                l.allow_merge = prev_am;
                                found_n = found_n + 1;
                            };
                        };
                    };
                    off = off + reclen;
                };
            };
        };
    };
    ls_plat_syscall1:6, a1:dfd;
    return found_n;
}

// 第一遍：收集模块名 + 重名检测 + 循环 import
open ls_bit64 collect_modules:(Loader *)l,path:(ls_bit64)path,path_len:(ls_bit64)path_len{

    // 1. 读文件
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0){
        ls_emit_print_str:"错误：无法打开文件： ";
        ls_bit64 i = 0;
        loop (; i < path_len ; ;){ ls_print_str:(path + i),len:1; i = i + 1; };
        ls_print_ln:;
        return 0;
    };
    ls_mem *bm = ls_alloc:1048576;
    ls_bit64 buf = bm;
    ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
    ls_close:fd;

    // 2. tokenize
    Parser *p = parser_new:buf,src_len:n,init_cap:256;
    parser_tokenize:p;

    // 3. 扫 module 名
    or ((cur_kind:p)!= TOK_KW_MODULE){   // module
        ls_emit_print_str:"错误：缺少 module 声明，文件： ";
        ls_bit64 i_err = 0;
        loop (; i_err < path_len ; ;){ ls_print_str:(path + i_err),len:1; i_err = i_err + 1; };
        ls_print_ln:;
        return 0;
    };
    advance:p;
    or ((cur_kind:p)!= TOK_IDENT){   // IDENT
        ls_emit_print_str:"错误：期待模块名\n";
        return 0;
    };
    ls_bit64 mod_name_ptr = cur_str_ptr:p;
    ls_bit64_size mod_name_len = cur_str_len:p;
    advance:p;
    // 跳过 ';'
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    // 4. 查 visited（重名 / 循环 import）
    ls_bit64 i_3 = 0;
    loop (; i_3 < l.n_visited ; i_3 = i_3 + 1 ;0;) {
        ls_bit64 vn_ptr[] = l.visited_names;
        ls_bit64 vn_len[] = l.visited_name_lens;
        or (vn_len[i_3] == mod_name_len){
            or ((str_eq:(vn_ptr[i_3]),len:(vn_len[i_3]),lit:mod_name_ptr,lit_len:mod_name_len)== 1){
                ls_bit64 vp_ptr[] = l.visited_paths;
                ls_bit64 vp_len[] = l.visited_path_lens;
                // 同一文件 → 循环 import，跳过
                or (vp_len[i_3] == path_len){
                    or ((str_eq:(vp_ptr[i_3]),len:(vp_len[i_3]),lit:path,lit_len:path_len)== 1){
                        return 0;
                    };
                };
                // 不同文件 → 重名报错（★ allow_merge=1：多文件模块片段合并，允许并继续加载）
                or (l.allow_merge == 0) {
                    ls_emit_print_str:"错误：模块名 '";
                    ls_bit64 k = 0;
                    loop (; k < mod_name_len ; ;){ ls_print_str:(mod_name_ptr + k),len:1; k = k + 1; };
                    ls_emit_print_str:"' defined in two files\n";
                    return 0;
                };
            };
        };
    };

    // 5. 存 visited
    ls_bit64 vi = l.n_visited;
    ls_bit64 vn_ptr_2[] = l.visited_names;
    ls_bit64 vn_len_2[] = l.visited_name_lens;
    ls_bit64 vp_ptr_2[] = l.visited_paths;
    ls_bit64 vp_len_2[] = l.visited_path_lens;
    vn_ptr_2[vi] = mod_name_ptr;
    vn_len_2[vi] = mod_name_len;
    vp_ptr_2[vi] = path;
    vp_len_2[vi] = path_len;
    l.n_visited = l.n_visited + 1;

    // 6. 扫 import，递归
    ls_bit64_size dir_len = dir_len_of:path,len:path_len;
    loop (; (cur_kind:p)== TOK_KW_IMPORT ; ; ;){   // import
        advance:p;
        or ((cur_kind:p)!= TOK_IDENT){
            ls_emit_print_str:"错误：期待 import 名\n";
            return 0;
        };
        ls_bit64 imp_ptr = cur_str_ptr:p;
        ls_bit64_size imp_len = cur_str_len:p;
        advance:p;
        // 跳过 ';'
        or ((cur_kind:p)== TOK_SEMI){ advance:p; };

        // 拼路径并按候选目录搜索（对齐 C 版 load_module_by_name）：
        //   ① 当前文件所在目录  ② --module-dir 列表（按顺序）
        ls_bit64 full_ptr = make_import_path:path,dir_len:dir_len,name_ptr:imp_ptr,name_len:imp_len;
        ls_bit64_size full_len = dir_len + imp_len + 3;   // dir + name + ".ls"
        ls_bit64 found = 0;
        or (ls_file_exists:full_ptr,len:full_len){
            // ① 命中：当前目录
            found = 1;
            collect_modules:l,path:full_ptr,path_len:full_len;
        };
        // ② 逐个试模块搜索目录
        ls_bit64 mdi = 0;
        ls_bit64 nmd = l.n_module_dirs;
        ls_bit64 *mdv[] = l.module_dirs;
        ls_bit64 *mdl[] = l.module_dir_lens;
        loop (; found == 0 && mdi < nmd ; mdi = mdi + 1 ;0;) {
            // 用模块搜索目录作 dir，拼 <module-dir>/<name>.ls
            ls_bit64 cand_ptr = make_import_path:mdv[mdi],dir_len:mdl[mdi],name_ptr:imp_ptr,name_len:imp_len;
            ls_bit64_size cand_len = mdl[mdi] + imp_len + 3;
            or (ls_file_exists:cand_ptr,len:cand_len){
                found = 1;
                collect_modules:l,path:cand_ptr,path_len:cand_len;
            };
        };
        // ★ 2026-12-16（对齐 C 版 module.c:809）：多文件模块 —— <name>_*.ls 片段
        //   ① 当前目录扫 <name>_*.ls
        or (found == 0){
            ls_bit64 pc0 = collect_parts:l,dir_ptr:path,dir_len:dir_len,name_ptr:imp_ptr,name_len:imp_len;
            or (pc0 > 0) { found = 1; };
        };
        //   ② 模块搜索目录扫 <name>_*.ls
        ls_bit64 mdi2 = 0;
        loop (; found == 0 && mdi2 < nmd ; mdi2 = mdi2 + 1 ;0;) {
            ls_bit64 pdir = mdv[mdi2];
            ls_bit64 pc2 = collect_parts:l,dir_ptr:pdir,dir_len:mdl[mdi2],name_ptr:imp_ptr,name_len:imp_len;
            or (pc2 > 0) { found = 1; };
        };
        // ③ 当前目录兜底（与旧行为一致：让 collect_modules 打印友好错误）
        // ★ 2026-12-16 16:10 对齐 C 版 module.c:839：找不到模块时列出所有试过的路径
        //   格式：错误：找不到模块：<name> (searched: <cur>/x.ls, <dir1>/x.ls, ...)
        or (found == 0){
            l.load_failed = 1;
            ls_emit_print_str:"错误：找不到模块：";
            ls_print_str:imp_ptr,len:imp_len;
            ls_emit_print_str:" (searched: ";
            ls_print_str:full_ptr,len:full_len;
            ls_bit64 mdi3 = 0;
            loop (; mdi3 < nmd ; mdi3 = mdi3 + 1 ;0;) {
                ls_emit_print_str:", ";
                ls_print_str:mdv[mdi3],len:mdl[mdi3];
                ls_print_str:imp_ptr,len:imp_len;
                ls_emit_print_str:".ls";
            };
            ls_emit_print_str:")\n";
        };
    };

    // 7. 存 loaded（后序，dump 顺序）
    ls_bit64 mi = l.n_mods;
    ls_bit64 mp[] = l.mod_names;
    ls_bit64 ml[] = l.mod_name_lens;
    ls_bit64 mt[] = l.mod_paths;
    ls_bit64 mtl[] = l.mod_path_lens;
    ls_bit64 ma[] = l.mod_asts;

    mp[mi] = mod_name_ptr;
    ml[mi] = mod_name_len;
    mt[mi] = path;
    mtl[mi] = path_len;
    ma[mi] = 0;   // 第二遍填
    l.n_mods = l.n_mods + 1;

    return 0;
}


// 第二遍：按 loaded 顺序 parse + dump
open ls_bit64 parse_and_dump:(Loader *)l{
    // 1. parse 每个模块
    ls_bit64 i = 0;
    loop (; i < l.n_mods ; i = i + 1 ;0;) {
        ls_bit64 mp[] = l.mod_paths;
        ls_bit64 ml[] = l.mod_path_lens;
        ls_bit64 path = mp[i];
        ls_bit64_size path_len = ml[i];

        ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
        or (fd < 0){
            ls_emit_print_str:"错误：无法打开文件\n";
            return 0;
        };
        ls_mem *bm = ls_alloc:1048576;
        ls_bit64 buf = bm;
        ls_bit64 n = ls_read:fd,buf:buf,len:1048576;
        ls_close:fd;

        Parser *p = parser_new:buf,src_len:n,init_cap:256;
        parser_tokenize:p;
        ls_bit64 ast_id = parse_module:p;

        or (p.status != 0){
            ls_emit_print_str:"错误，文件： ";
            ls_bit64 k = 0;
            loop (; k < path_len ; ;){ ls_print_str:(path + k),len:1; k = k + 1; };
            ls_print_ln:;
            return 0;
        };

        // 存 Parser* 和 AST
        ls_bit64 ps[] = l.parsers;
        ls_bit64 ma[] = l.mod_asts;
        ps[i] = p;
        ma[i] = ast_id;
    };

    // 2. dump 每个模块（按 mod_asts 顺序）
    i = 0;
    loop (; i < l.n_mods ; i = i + 1 ;0;) {
        ls_bit64 ps_2[] = l.parsers;
        ls_bit64 ma_2[] = l.mod_asts;
        ls_bit64 mt[] = l.mod_paths;
        ls_bit64 mtl[] = l.mod_path_lens;

        Parser *pp = ps_2[i];
        ls_bit64 ast_id_2 = ma_2[i];

        ls_emit_print_str:"=== AST: ";
        ls_bit64 k_2 = 0;
        loop (; k_2 < mtl[i] ; ;){ ls_print_str:(mt[i] + k_2),len:1; k_2 = k_2 + 1; };
        ls_emit_print_str:" ===\n";

        dump_ast:pp,id:ast_id_2,indent:1;
    };

    return 0;
}



// ============================================================
// main
// ============================================================
open ls_bit64 parser_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:67108864;   // 64MB

    Loader *l = loader_new:;

    // 解析参数：<input.ls> [--module-dir <dir>]...
    ls_bit64 md_tag = as_lit:"--module-dir";
    ls_bit64 path = 0;
    ls_bit64 i = 1;
    loop (; i < argc ; i = i + 1 ;0;) {
        ls_bit64 arg = ls_argv_at:argv,i:i;
        ls_bit64_size arg_len = ls_strlen:arg;
        or (arg_len == 12 && str_eq:arg,len:12,lit:md_tag,lit_len:12){
            or (i + 1 < argc){
                i = i + 1;
                ls_bit64 md = ls_argv_at:argv,i:i;
                ls_bit64_size md_len = ls_strlen:md;
                loader_add_module_dir:l,dir:md,dir_len:md_len;
            };
        };
        ls_bit64 c0 = ls_char_at:arg,i:0;
        or (path == 0 && arg_len > 0 && c0 != 45){   // 非 '-' 开头 → 输入文件
            path = arg;
        };
    };
    ls_bit64_size path_len = ls_strlen:path;

    // 第一遍：收集模块名 + 重名检测
    collect_modules:l,path:path,path_len:path_len;
    // 第二遍：parse + dump
    parse_and_dump:l;

    return 0;
}
