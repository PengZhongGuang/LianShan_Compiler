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
        //   改用 ls_memcpy 做字节拷贝，与 runtime/mem.ls 一致。
        ls_bit64 ov = old;
        ls_bit64 nv = np;
        ls_memcpy(nv, ov, old_bytes);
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
        loop (; i < 8 ; ; ;){
            barr[i] = 0;
            i = i + 1;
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
    loop (; i < 8 ; ; ;){
        ls_bit64 v = 0;
        or (i < n_dims){
            ls_bit64 dims_i[] = dims;
            v = dims_i[i];
        };
        block[i] = v;
        i = i + 1;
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
    or (k == TOK_PLUS) { return LS_TRUE; };
    or (k == TOK_MINUS) { return LS_TRUE; };
    or (k == TOK_STAR) { return LS_TRUE; };
    or (k == TOK_SLASH) { return LS_TRUE; };
    or (k == TOK_PERCENT) { return LS_TRUE; };
    or (k == TOK_EQ) { return LS_TRUE; };
    or (k == TOK_NE) { return LS_TRUE; };
    or (k == TOK_LT) { return LS_TRUE; };
    or (k == TOK_GT) { return LS_TRUE; };
    or (k == TOK_LE) { return LS_TRUE; };
    or (k == TOK_GE) { return LS_TRUE; };
    or (k == TOK_AMP) { return LS_TRUE; };
    or (k == TOK_PIPE) { return LS_TRUE; };
    or (k == TOK_CARET) { return LS_TRUE; };
    or (k == TOK_SHL) { return LS_TRUE; };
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
ls_bit64 parse_call:(Parser *)p,callee:(ls_bit64)callee;
ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee;
ls_bit64 parse_type:(Parser *)p;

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

open ls_bit64 parse_expr:(Parser *)p{
    return parse_assignment:p;
}

ls_bit64 parse_assignment:(Parser *)p{
    ls_bit64 lhs = parse_logic_or:p;
    or (lhs == 0){ return 0; };
    ls_bit64 k = cur_kind:p;
    ls_bit64 op = AST_OP_NONE;
    or (k == TOK_ASSIGN){ op = AST_OP_ASSIGN; };
    or (k == TOK_PLUS_ASSIGN){ op = AST_OP_ADD_ASSIGN; };
    or (k == TOK_MINUS_ASSIGN){ op = AST_OP_SUB_ASSIGN; };
    or (k == TOK_STAR_ASSIGN){ op = AST_OP_MUL_ASSIGN; };
    or (k == TOK_SLASH_ASSIGN){ op = AST_OP_DIV_ASSIGN; };
    or (k == TOK_PERCENT_ASSIGN){ op = AST_OP_MOD_ASSIGN; };
    or (k == TOK_AMP_ASSIGN){ op = AST_OP_AND_ASSIGN; };
    or (k == TOK_PIPE_ASSIGN){ op = AST_OP_OR_ASSIGN; };
    or (k == TOK_CARET_ASSIGN){ op = AST_OP_XOR_ASSIGN; };
    or (k == TOK_SHL_ASSIGN){ op = AST_OP_SHL_ASSIGN; };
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
        or (k == TOK_LT){ op = AST_OP_LT; };
        or (k == TOK_GT){ op = AST_OP_GT; };
        or (k == TOK_LE){ op = AST_OP_LE; };
        or (k == TOK_GE){ op = AST_OP_GE; };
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
        or (k == TOK_SHL){ op = AST_OP_SHL; };
        or (k == TOK_SHR){ op = AST_OP_SHR; };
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
        or (k == TOK_PLUS){ op = AST_OP_ADD; };
        or (k == TOK_MINUS){ op = AST_OP_SUB; };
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
        or (k == TOK_STAR){op = AST_OP_MUL;};
        or (k == TOK_SLASH){ op = AST_OP_DIV; };
        or (k == TOK_PERCENT){ op = AST_OP_MOD; };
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
        ls_bit64 ttype = parse_type:p;
        or (ttype == 0){ return 0; };
        or ((cur_kind:p)!= TOK_RPAREN){
            ls_bit64 _hv31 = cur_line:p;
            ls_bit64 _hv32 = cur_col:p;
            set_error:p,line:_hv31,col:_hv32,msg_ptr:"sizeof(...)缺右括号 ')'",msg_len:26;
            return 0;
        };
        advance:p;
        ls_bit64 nid_6 = ast_new:p,kind:AST_SIZE_OF,line:line_6,col:col_6;
        ast_set_child1:p,id:nid_6,c:ttype;
        return nid_6;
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
                set_error:p,line:_hv33,col:_hv34,msg_ptr:"expected field name",msg_len:19;
                return 0;
            };
            ls_bit64 field_ptr = cur_str_ptr:p;
            ls_bit64_size field_len = cur_str_len:p;
            advance:p;
            ls_bit64 mid = ast_new:p,kind:AST_MEMBER_ACCESS,line:line,col:col;
            ast_set_child1:p,id:mid,c:e;
            ast_set_name:p,id:mid,ptr:field_ptr,len:field_len;
            e = mid;
        };
        or (k == TOK_LBRACKET){   /* [ */
            ls_bit64 line_2 = cur_line:p;
            ls_bit64 col_2 = cur_col:p;
            advance:p;
            ls_bit64 idx = parse_expr:p;
            or (idx == 0){ return 0; };
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
            ls_bit64 sid = ast_new:p,kind:AST_ARRAY_SUBSCRIPT,line:line_2,col:col_2;
            ast_set_child1:p,id:sid,c:e;
            ast_set_child2:p,id:sid,c:idx;
            e = sid;
        };
        or (k != TOK_DOT && k != TOK_LBRACKET){ loopStop; };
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
    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:11;
    return cid;
}

// 函数名 f:实参,标签:实参 -- 连山绑定式调用
// 首个 token 为冒号，实参写法：
//     - 裸表达式 f:3,str:b        （规范写法）
//     - 括号包裹 f:x,b:(1+2)    （兼容写法，一律剥括号）
//   裸写法以 IDENT ':' 开头 → 按标签处理（即 advance 两次）
//   嵌套调用必须带括号 f:(g:c)；f:g:c 会把 g: 当标签
ls_bit64 parse_call_colon:(Parser *)p,callee:(ls_bit64)callee{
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
        ls_bit64 a = 0;
        ls_bit64 arg_sl = cur_line:p;
        ls_bit64 arg_sc = cur_col:p;
        or ((cur_kind:p)== TOK_LPAREN){
            // 括号包裹：剥 '(' parse_expr 剥 ')'
            advance:p;
            arg_sl = cur_line:p;
            arg_sc = cur_col:p;
            a = parse_expr:p;
            or (a == 0){ return 0; };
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
                ls_bit64 al2 = cur_line:p;
                ls_bit64 ac2 = cur_col:p;
                ls_mem *_armsg = as_lit:"运算的变量需要加 `()`";
                set_error_ex:p,line:al2,col:ac2,msg_ptr:_armsg,msg_len:29,hint_ptr:0,hint_len:0;
                return 0;
            };
        };
        or ((get_ast_kind:p,id:a) == AST_CALL){
            ls_mem *_cm2 = as_lit:"实参中不允许调用函数：被调函数的实参不能是函数调用";
            set_error_ex:p,line:arg_sl,col:arg_sc,msg_ptr:_cm2,msg_len:75,hint_ptr:0,hint_len:0;
            return 0;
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
        or ((cur_kind:p)== TOK_COMMA){ advance:p; };
        or ((cur_kind:p)!= TOK_COMMA){
            // 无逗号：下一个 token 不是标签开头则结束
            or ((cur_kind:p)== TOK_SEMI){ loopStop; };
            or ((cur_kind:p)== TOK_RPAREN){ loopStop; };
            or ((cur_kind:p)== TOK_RBRACE){ loopStop; };
            // 否则继续（下一个标签式实参）
        };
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
    or (k == AST_IDENT){ return 0; };
    or (k == AST_INT_LIT){ return 0; };
    or (k == AST_FLOAT_LIT){ return 0; };
    or (k == AST_STRING_LIT){ return 0; };
    or (k == AST_ARRAY_SUBSCRIPT){ return 0; };
    or (k == AST_MEMBER_ACCESS){ return 0; };
    or (k == AST_DEREF){ return 0; };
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
        or ((cur_kind:p)== TOK_COLON){ return parse_call_colon:p,callee:id; };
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
                nk == TOK_STRING_LIT || nk == TOK_LPAREN || nk == TOK_MINUS ||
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
        expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:11;
        return e;
    };
    ls_bit64 _bv25 = cur_line:p;
    ls_bit64 _bv26 = cur_col:p;
    set_error:p,line:_bv25,col:_bv26,msg_ptr:"expected expression语法错误",msg_len:31;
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

        loop (; (cur_kind:p)== TOK_STAR ; ; ;){
            advance:p;
            depth = depth + 1;
        };
        or (depth == 0){
            ls_bit8 * _al18 = "ls_mem 后必须跟至少一个 '*'";
            set_error:p,line:line_2,col:col_2,msg_ptr:_al18,msg_len:35;
            return 0;
        };
        ast_set_flags:p,id:tid_2,v:(flags + depth);   // ← ptr_depth 在 bit 0-3
        return tid_2;
    };

    or (t != TOK_IDENT){
        ls_bit64 _bv33 = cur_line:p;
        ls_bit64 _bv34 = cur_col:p;
        set_error:p,line:_bv33,col:_bv34,msg_ptr:"expected type name",msg_len:17;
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
        di = di + 1;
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
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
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
        loop (; k < n_dims ; ; ;){
            total = total * dims[k];
            k = k + 1;
        };
        array_size = total;
    };

    ast_set_n_dims:p,id:tid_3,n:0;
    ast_set_array_size:p,id:tid_3,sz:0;
    or (n_dims > 0){
        ls_bit64 k_2 = 0;
        loop (; k_2 < n_dims ;; ;){
            ast_set_array_dim:p,id:tid_3,k:k_2,v:(dims[k_2]);
            k_2 = k_2 + 1;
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
ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id;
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
        set_error:p,line:line,col:col,msg_ptr:"expected '{'",msg_len:10;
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
    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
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
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        ls_bit64 rw = ast_new:p,kind:AST_RETURN,line:line,col:col;
        ast_set_child1:p,id:rw,c:inner;
        return rw;
    };

    ls_bit64 expr = 0;
    or ((cur_kind:p)!= TOK_SEMI){
        expr = parse_expr:p;
        or (expr == 0){ return 0; };
    };
    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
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
    expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;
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
        ls_bit64 hs_len_a = 277;
        ls_mem *hs_mb_a = ls_ar_alloc_t:(hs_len_a + 1);
        ls_bit64 hs_p_a = hs_mb_a;
        put_str:(hs_p_a + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_a + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_a + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_a + 165),src:"示例： ",n:10;
        put_str:(hs_p_a + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_a + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_a + 277),src:"",n:1;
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
        ls_bit64 hs_len_b = 277;
        ls_mem *hs_mb_b = ls_ar_alloc_t:(hs_len_b + 1);
        ls_bit64 hs_p_b = hs_mb_b;
        put_str:(hs_p_b + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_b + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_b + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_b + 165),src:"示例： ",n:10;
        put_str:(hs_p_b + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_b + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_b + 277),src:"",n:1;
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
        ls_bit64 hs_len_c = 277;
        ls_mem *hs_mb_c = ls_ar_alloc_t:(hs_len_c + 1);
        ls_bit64 hs_p_c = hs_mb_c;
        put_str:(hs_p_c + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_c + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_c + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_c + 165),src:"示例： ",n:10;
        put_str:(hs_p_c + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_c + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_c + 277),src:"",n:1;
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
        ls_bit64 hs_len_d = 277;
        ls_mem *hs_mb_d = ls_ar_alloc_t:(hs_len_d + 1);
        ls_bit64 hs_p_d = hs_mb_d;
        put_str:(hs_p_d + 0),src:"loop 是四段式，固定 3 或 4 个分号： ",n:48;
        put_str:(hs_p_d + 48),src:"  loop (init; cond; step;)    ← 3 个，省略 extra ",n:60;
        put_str:(hs_p_d + 108),src:"  loop (init; cond; step; extra;)← 4 个，含 extra ",n:57;
        put_str:(hs_p_d + 165),src:"示例： ",n:10;
        put_str:(hs_p_d + 175),src:"  loop (i = 0; i < 10; i = i + 1;){ ... } ",n:43;
        put_str:(hs_p_d + 218),src:"  loop (i = 0; i < 10; i = i + 1; 1;){ ... }  ← do-while",n:59;
        put_str:(hs_p_d + 277),src:"",n:1;
        ls_bit64 _bv43 = cur_line:p;
        ls_bit64 _bv44 = cur_col:p;
        set_error_ex:p,line:_bv43,col:_bv44,msg_ptr:"loop 括号内分号数不对",msg_len:29,hint_ptr:hs_p_d,hint_len:hs_len_d;
        return 0;
    };
    advance:p;

    };

    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;

    ls_bit64 body = parse_block:p;
    or (body == 0){ return 0; };

    // ★ 2026-12-06：loop 语句必须以 ';' 结尾（与 C 版一致）
    or ((cur_kind:p)!= TOK_SEMI){
        ls_bit64 hs_len_s = 97;
        ls_mem *hs_mb_s = ls_ar_alloc_t:(hs_len_s + 1);
        ls_bit64 hs_p_s = hs_mb_s;
        put_str:(hs_p_s + 0),src:"loop 是完整语句，必须以 ';' 结尾：\n",n:47;
        put_str:(hs_p_s + 47),src:"  ✗ loop (...) { ... }\n",n:25;
        put_str:(hs_p_s + 72),src:"  ✓ loop (...) { ... };",n:25;
        put_str:(hs_p_s + 97),src:"",n:1;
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
    put_str:(hi_p + 16),src:"  if (C){ A } else { B } ",n:26;
    put_str:(hi_p + 42),src:"  → or (C){ A } ",n:19;
    put_str:(hi_p + 61),src:"    or (1){ B }; ",n:18;
    put_str:(hi_p + 79),src:" ",n:1;
    put_str:(hi_p + 80),src:"else if 链： ",n:15;
    put_str:(hi_p + 95),src:"  if (C1){ A1 } else if (C2){ A2 } else { A3 }\n",n:49;
    put_str:(hi_p + 144),src:"  → or (C1){ A1 }\n",n:21;
    put_str:(hi_p + 165),src:"    or (C2){ A2 } ",n:19;
    put_str:(hi_p + 184),src:"    or (1){ A3 };",n:19;
    put_str:(hi_p + 203),src:"",n:1;
    set_error_ex:p,line:line,col:col,msg_ptr:"if 已废弃，请用 or 链（if(C){A}else{B} → or(C){A}or(1){B};）",msg_len:71,hint_ptr:hi_p,hint_len:hi_len;
    return 0;
}
open ls_bit64 parse_or_chain:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    ls_bit64 chain = ast_new:p,kind:AST_OR_CHAIN,line:line,col:col;
    loop (; (cur_kind:p)== TOK_KW_OR ; ; ;){
        advance:p;
        expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;
        ls_bit64 cond = parse_expr:p;
        or (cond == 0){ return 0; };
        expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;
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
        loop (; i < n ; ; ;) {
            ls_bit64 _ch = ast_child:p,id:body,i:i;
            ls_bit64 r = or_body_has_stop_or:p,body:_ch;
            or (r == 1){ return 1; };
            i = i + 1;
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
        loop (; ir < nr ; ; ;) {
            ls_bit64 b = ast_child:p,id:body,i:ir;
            or (b != 0){
                ls_bit64 _ob = get_ast_child2:p,id:b;
                ls_bit64 ro = or_body_has_stop_or:p,body:_ob;
                or (ro == 1){ return 1; };
            };
            ir = ir + 1;
        };
        return 0;
    };
    return 0;
}

ls_bit64 mark_or_chain_dispatch:(Parser *)p,chain:(ls_bit64)chain{
    ls_bit64 n = ast_child_count:p,id:chain;
    or (n < 3){ return 0; };
    ls_bit64 i = 0;
    loop (; i < n ; ; ;) {
        ls_bit64 b = ast_child:p,id:chain,i:i;
        or (b == 0){ return 0; };
        ls_bit64 cond = get_ast_child1:p,id:b;
        ls_bit64 eqc = or_cond_is_eq_ident_int:p,cond:cond;
        or (eqc == 0){ return 0; };
        ls_bit64 body = get_ast_child2:p,id:b;
        ls_bit64 hs = or_body_has_stop_or:p,body:body;
        or (hs == 1){ return 0; };
        i = i + 1;
    };
    ls_bit64 _cf = get_ast_flags:p,id:chain;
    ast_set_flags:p,id:chain,v:(_cf + 256);
    ls_bit64 unreachable = 0;
    i = 0;
    loop (; i < n ; ; ;) {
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
        i = i + 1;
    };
    return 0;
}

// 单遍解析 + 事后降级：单臂 or 链 → BLOCK{IF}，对齐 C 版 ls_ast_chain_as_single_statement
ls_bit64 or_chain_to_if:(Parser *)p{
    ls_bit64 chain = parse_or_chain:p;
    or (chain == 0){ return 0; };
    or ((ast_child_count:p,id:chain)== 1){
        ls_bit64 br = ast_child:p,id:chain,i:0;
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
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
    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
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
    or (k == TOK_LBRACE){ return parse_block:p; };

    /* loopStop */
    or (k == TOK_KW_BREAK){
        ls_bit64 line = cur_line:p;
        ls_bit64 col = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        ls_bit64 nid = ast_new:p,kind:AST_BREAK,line:line,col:col;
        return nid;
    };

    /* stop_or */
    or (k == TOK_KW_OR_NEXT){
        ls_bit64 line_2 = cur_line:p;
        ls_bit64 col_2 = cur_col:p;
        advance:p;
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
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
        set_error:p,line:_bv53,col:_bv54,msg_ptr:"expected variable name",msg_len:22;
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

    loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
        advance:p;
        or ((cur_kind:p)== TOK_RBRACKET){
            advance:p;
            d_is_dynamic = 1;
            loopStop;
        };
        or ((cur_kind:p)== TOK_INT_LIT){
            ls_bit64 sz = cur_int:p;
            advance:p;
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
            or (d_n_dims < 8){
                d_dims[d_n_dims] = sz;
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
        loop (; k < d_n_dims ; ; ;){
            ast_set_array_dim:p,id:type,k:k,v:(d_dims[k]);
            k = k + 1;
        };
        ast_set_n_dims:p,id:type,n:d_n_dims;
        ast_set_array_size:p,id:type,sz:total;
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

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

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
        set_error:p,line:_bv55,col:_bv56,msg_ptr:"expected variable name",msg_len:22;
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
            expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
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
        set_error:p,line:_bv57,col:_bv58,msg_ptr:"expected function name",msg_len:21;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    /* 新语法：函数名后紧跟 ':' → 双份形参声明 */
    or ((cur_kind:p)== TOK_COLON){
        return parse_func_colon:p,ret_type:ret_type,name_ptr:name_ptr,name_len:name_len,is_static:is_static,is_extern:is_extern,is_open:is_open,ensure_id:ensure_id;
    };

    expect:p,kind:TOK_LPAREN,msg:"expected '('",msglen:10;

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
            set_error:p,line:_bv69,col:_bv70,msg_ptr:"expected parameter name",msg_len:23;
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
    expect:p,kind:TOK_RPAREN,msg:"expected ')'",msglen:10;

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
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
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

    /* 括号内（或形态一裸类型）读类型名 */
    ls_bit64 have_ty = 0;
    or ((have_lp != 0 || f1 != 0) && (cur_kind:p)== TOK_IDENT){ have_ty = 1; };
    or (have_ty != 0){ type_ptr = cur_str_ptr:p; };
    or (have_ty != 0){ type_len = cur_str_len:p; };
    or (have_ty != 0){ advance:p; };

    /* 读 '*' */
    ls_bit64 star = 0;
    or (have_ty != 0 && (cur_kind:p)== TOK_STAR){ star = 1; };
    loop (; (have_ty != 0) && (cur_kind:p)== TOK_STAR ; ; ;){
        advance:p;
        t_ptr = t_ptr + 1;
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
        set_error:p,line:_bv85,col:_bv86,msg_ptr:"expected parameter name",msg_len:23;
        return 0;
    };
    ls_bit64 pline = cur_line:p;
    ls_bit64 pcol = cur_col:p;
    ls_bit64 pp = cur_str_ptr:p;
    ls_bit64 pl = cur_str_len:p;
    advance:p;
    loop (; (cur_kind:p)== TOK_STAR ; ; ;){ advance:p; t_ptr = t_ptr + 1; };

    ls_bit64 ptype = ast_new:p,kind:AST_TYPE,line:pline,col:pcol;
    ast_set_name:p,id:ptype,ptr:type_ptr,len:type_len;
    ast_set_flags:p,id:ptype,v:t_ptr;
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

ls_bit64 parse_func_colon:(Parser *)p,ret_type:(ls_bit64)ret_type,name_ptr:(ls_bit64)name_ptr,name_len:(ls_bit64)name_len,is_static:(ls_bit64)is_static,is_extern:(ls_bit64)is_extern,is_open:(ls_bit64)is_open,ensure_id:(ls_bit64)ensure_id{

    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;

    expect:p,kind:TOK_COLON,msg:"expected ':'",msglen:10;
    or ((p.status)!= 0){ return 0; };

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

    /* 形参循环（最多 64 个，同 C 版 guard） */
    or ((cur_kind:p)!= TOK_RPAREN && (cur_kind:p)!= TOK_LBRACE){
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
        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;
        or ((p.status)!= 0){ return 0; };
        return fid;
    };
    or ((cur_kind:p)== TOK_SEMI){
        advance:p;
        ls_bit64 ff = get_ast_flags:p,id:fid;
        ast_set_flags:p,id:fid,v:(ff + AST_FLAG_FUNC_IS_FORWARD);
        return fid;
    };
    ls_bit64 body = parse_block:p;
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
        set_error:p,line:_bv87,col:_bv88,msg_ptr:"expected bitGroup name",msg_len:22;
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

    expect:p,kind:TOK_LBRACE,msg:"expected '{'",msglen:10;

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
            set_error:p,line:_bv89,col:_bv90,msg_ptr:"expected field name",msg_len:19;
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
        loop (; fdi < 8 ;; ;){
            fdims[fdi] = 0;
            fdi = fdi + 1;
        };
        ls_bit64 fn_dims = 0;
        ls_bit64 farray_size = 0;
        ls_bit64 is_dynamic = 0;

        loop (; (cur_kind:p)== TOK_LBRACKET ; ; ;){
            advance:p;
            or ((cur_kind:p)== TOK_RBRACKET){
                advance:p;
                // 动态数组 []：struct 字段不支持
                ls_bit8 * _al38 = "struct 字段不支持动态数组 '[]'，请用定长 '[N]'";
                ls_bit64 _bv91 = cur_line:p;
                ls_bit64 _bv92 = cur_col:p;
                set_error:p,line:_bv91,col:_bv92,msg_ptr:_al38,msg_len:60;
                return 0;
            };
            or ((cur_kind:p)== TOK_INT_LIT){
                ls_bit64 sz = cur_int:p;
                advance:p;
                expect:p,kind:TOK_RBRACKET,msg:"expected ']'",msglen:10;
                or (fn_dims < 8){
                    fdims[fn_dims] = sz;
                    fn_dims = fn_dims + 1;
                };
            };
        };

        // 计算 array_size
        or (fn_dims > 0){
            ls_bit64 total = 1;
            ls_bit64 k = 0;
            loop (; k < fn_dims ; ; ;){
                total = total * fdims[k];
                k = k + 1;
            };
            farray_size = total;
        };

        // 写 ftype 的数组维度（如果 ftype 不是数组，fn_dims=0，ast_set_array_dims 清零）
        ast_set_n_dims:p,id:ftype,n:0;
        ast_set_array_size:p,id:ftype,sz:0;
        or (fn_dims > 0){
            ls_bit64 fk = 0;
            loop (; fk < fn_dims ;; ;){
                ast_set_array_dim:p,id:ftype,k:fk,v:(fdims[fk]);
                fk = fk + 1;
            };
            ast_set_n_dims:p,id:ftype,n:fn_dims;
            ast_set_array_size:p,id:ftype,sz:farray_size;
        };

        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

        ls_bit64 fid = ast_new:p,kind:AST_VAR_DECL,line:fline,col:fcol;
        ast_set_name:p,id:fid,ptr:fptr,len:flen;
        ast_set_child1:p,id:fid,c:ftype;
        ast_add_child:p,id:sid_2,child:fid;
    };




    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    return sid_2;
}

ls_bit64 parse_enum:(Parser *)p{
    ls_bit64 line = cur_line:p;
    ls_bit64 col = cur_col:p;
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv93 = cur_line:p;
        ls_bit64 _bv94 = cur_col:p;
        set_error:p,line:_bv93,col:_bv94,msg_ptr:"expected bitSort name",msg_len:21;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_LBRACE,msg:"expected '{'",msglen:10;

    ls_bit64 eid = ast_new:p,kind:AST_ENUM_DECL,line:line,col:col;
    ast_set_name:p,id:eid,ptr:name_ptr,len:name_len;
    tns_add_ls:p,name_ptr:name_ptr,len:name_len;

    ls_bit64 enum_next_val = 0;
    loop (; (cur_kind:p)!= TOK_RBRACE && (cur_kind:p)!= TOK_EOF ; ; ;){
        or ((cur_kind:p)!= TOK_IDENT){
            ls_bit64 _bv95 = cur_line:p;
            ls_bit64 _bv96 = cur_col:p;
            set_error:p,line:_bv95,col:_bv96,msg_ptr:"expected bitSort value name",msg_len:27;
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
    expect:p,kind:TOK_RBRACE,msg:"expected '}'",msglen:10;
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
    loop (; di < nd ; ; ;){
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
        di = di + 1;
    };
    return best;
}

// 遍历 module AST，校验绑定式调用数量/名称（chk=1 时校验自身，所有节点都下钻子节点）
ls_bit64 check_call_rec:(Parser *)p,node:(ls_bit64)node,chk:(ls_bit64)chk{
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
                or (fn != 0){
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
                        loop (; pi < actual ; ; ;){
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
                            pi = pi + 1;
                        };
                    };
                };
            };
        };
    };

    or (k == AST_MODULE || k == AST_BLOCK || k == AST_OR_CHAIN || k == AST_CALL || k == AST_MEMBER_ACCESS){
        ls_bit64 n = ast_child_count:p,id:node;
        ls_bit64 i = 0;
        loop (; i < n ; ; ;){
            ls_bit64 ch = ast_child:p,id:node,i:i;
            check_call_rec:p,node:ch,chk:chk;
            or (p.status != 0){ return 0; };
            i = i + 1;
        };
        return 0;
    };
    or (k == AST_FUNC_DECL || k == AST_VAR_DECL){
        ls_bit64 _recur2_1 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_1,chk:chk;
        return 0;
    };
    or (k == AST_ASSIGN || k == AST_BINARY || k == AST_ARRAY_SUBSCRIPT){
        ls_bit64 _recur1_2 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_2,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_3 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_3,chk:chk;
        return 0;
    };
    or (k == AST_IF){
        ls_bit64 _recur1_4 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_4,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_5 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_5,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_6 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_6,chk:chk;
        return 0;
    };
    or (k == AST_FOR){
        ls_bit64 _recur1_7 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_7,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_8 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_8,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur3_9 = get_ast_child3:p,id:node;
        check_call_rec:p,node:_recur3_9,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur4_10 = get_ast_child4:p,id:node;
        check_call_rec:p,node:_recur4_10,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur5_11 = get_ast_child5:p,id:node;
        check_call_rec:p,node:_recur5_11,chk:chk;
        return 0;
    };
    or (k == AST_OR_BRANCH){
        ls_bit64 _recur1_12 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_12,chk:chk;
        or (p.status != 0){ return 0; };
        ls_bit64 _recur2_13 = get_ast_child2:p,id:node;
        check_call_rec:p,node:_recur2_13,chk:chk;
        return 0;
    };
    or (k == AST_RETURN || k == AST_EXPR_STMT || k == AST_CAST || k == AST_UNARY || k == AST_DEREF || k == AST_ADDR){
        ls_bit64 _recur1_14 = get_ast_child1:p,id:node;
        check_call_rec:p,node:_recur1_14,chk:chk;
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
        set_error:p,line:_bv97,col:_bv98,msg_ptr:"expected bitNickName alias name",msg_len:31;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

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
        set_error:p,line:line,col:col,msg_ptr:"expected 'module'",msg_len:16;
        return 0;
    };
    advance:p;

    or ((cur_kind:p)!= TOK_IDENT){
        ls_bit64 _bv99 = cur_line:p;
        ls_bit64 _bv100 = cur_col:p;
        set_error:p,line:_bv99,col:_bv100,msg_ptr:"expected module name",msg_len:20;
        return 0;
    };
    ls_bit64 name_ptr = cur_str_ptr:p;
    ls_bit64_size name_len = cur_str_len:p;
    advance:p;

    expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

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
            set_error:p,line:_bv101,col:_bv102,msg_ptr:"expected module name",msg_len:20;
            return 0;
        };
        ls_bit64 mptr = cur_str_ptr:p;
        ls_bit64 mlen = cur_str_len:p;
        advance:p;

        expect:p,kind:TOK_SEMI,msg:"expected ';'",msglen:10;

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
                set_error:p,line:_bv103,col:_bv104,msg_ptr:_al39,msg_len:58;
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
    check_call_rec:p,node:mid,chk:1;
    p.call_chk_module = 0;
    or (p.status != 0){ return 0; };
    return mid;
}

// ============================================================
// dump_ast（对齐 C 版 ls_ast_dump）
// ============================================================
ls_bit64 dump_indent:(ls_bit64)n{
    ls_bit64 i = 0;
    loop (; i < n ; ; ;){
        ls_emit_print_str:"  ";
        i = i + 1;
    };
    return 0;
}

ls_bit64 print_name:(Parser *)p,id:(ls_bit64)id{
    ls_bit64 ptr = get_ast_name_ptr:p,id:id;
    ls_bit64 len = get_ast_name_len:p,id:id;
    ls_bit64 i = 0;
    loop (; i < len ; ; ;){
        ls_print_str:(ptr + i),len:1;
        i = i + 1;
    };
    return 0;
}

// ============================================================
// op 名字（对齐 C 版 ls_ast_op_name）
// ============================================================
ls_bit64 print_op_name:(ls_bit64)op{
    or (op == AST_OP_ADD)     { ls_emit_print_str:"+"; return 0; };
    or (op == AST_OP_SUB)     { ls_emit_print_str:"-"; return 0; };
    or (op == AST_OP_MUL)     { ls_emit_print_str:"*"; return 0; };
    or (op == AST_OP_DIV)     { ls_emit_print_str:"/"; return 0; };
    or (op == AST_OP_MOD)     { ls_emit_print_str:"%"; return 0; };
    or (op == AST_OP_NEG)     { ls_emit_print_str:"-"; return 0; };
    or (op == AST_OP_AND)     { ls_emit_print_str:"&"; return 0; };
    or (op == AST_OP_OR)      { ls_emit_print_str:"|"; return 0; };
    or (op == AST_OP_XOR)     { ls_emit_print_str:"^"; return 0; };
    or (op == AST_OP_NOT)     { ls_emit_print_str:"~"; return 0; };
    or (op == AST_OP_SHL)     { ls_emit_print_str:"<<"; return 0; };
    or (op == AST_OP_SHR)     { ls_emit_print_str:">>"; return 0; };
    or (op == AST_OP_LAND)    { ls_emit_print_str:"&&"; return 0; };
    or (op == AST_OP_LOR)     { ls_emit_print_str:"||"; return 0; };
    or (op == AST_OP_LNOT)    { ls_emit_print_str:"!"; return 0; };
    or (op == AST_OP_EQ)      { ls_emit_print_str:"=="; return 0; };
    or (op == AST_OP_NE)      { ls_emit_print_str:"!="; return 0; };
    or (op == AST_OP_LT)      { ls_emit_print_str:"<"; return 0; };
    or (op == AST_OP_GT)      { ls_emit_print_str:">"; return 0; };
    or (op == AST_OP_LE)      { ls_emit_print_str:"<="; return 0; };
    or (op == AST_OP_GE)      { ls_emit_print_str:">="; return 0; };
    or (op == AST_OP_ASSIGN)  { ls_emit_print_str:"="; return 0; };
    or (op == AST_OP_ADD_ASSIGN){ ls_emit_print_str:"+="; return 0; };
    or (op == AST_OP_SUB_ASSIGN){ ls_emit_print_str:"-="; return 0; };
    or (op == AST_OP_MUL_ASSIGN){ ls_emit_print_str:"*="; return 0; };
    or (op == AST_OP_DIV_ASSIGN){ ls_emit_print_str:"/="; return 0; };
    or (op == AST_OP_MOD_ASSIGN){ ls_emit_print_str:"%="; return 0; };
    or (op == AST_OP_AND_ASSIGN){ ls_emit_print_str:"&="; return 0; };
    or (op == AST_OP_OR_ASSIGN){ ls_emit_print_str:"|="; return 0; };
    or (op == AST_OP_XOR_ASSIGN){ ls_emit_print_str:"^="; return 0; };
    or (op == AST_OP_SHL_ASSIGN){ ls_emit_print_str:"<<="; return 0; };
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
        ls_print_ln();
        return 0;
    };
    ls_bit64 kind = get_ast_kind:p,id:id;
    or (kind != AST_MODULE){ dump_indent:base; };

    // ---------- 模块 ----------
    or (kind == AST_MODULE){
        ls_emit_print_str:"MODULE ";
        print_name:p,id:id;
        ls_print_ln();
        ls_bit64 n = ast_child_count:p,id:id;
        ls_bit64 i = 0;
        loop (; i < n ; ; ;){
            ls_bit64 child_L4152 = ast_child:p,id:id,i:i;
            dump_ast:p,id:child_L4152,indent:1;
            i = i + 1;
        };
        return 0;
    };

    // ---------- import ----------
    or (kind == AST_IMPORT){
        ls_emit_print_str:"IMPORT ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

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
        ls_print_ln();
        ls_bit64 n_2 = ast_child_count:p,id:id;
        ls_bit64 i_2 = 0;
        loop (; i_2 < nparam && i_2 < n_2 ; ; ;){
            ls_bit64 p_L4182 = ast_child:p,id:id,i:i_2;
            dump_child:p,id:p_L4182,indent:indent;
            i_2 = i_2 + 1;
        };
        // 参数之后剩下的是函数体
        ls_bit64 init_expr_L4187 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4187,indent:indent;
        return 0;
    };

    or (kind == AST_PARAM){
        ls_emit_print_str:"PARAM ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    // ---------- 变量声明 ----------
    or (kind == AST_VAR_DECL){
        ls_emit_print_str:"VAR ";
        print_name:p,id:id;
        ls_print_ln();
        // child1 = 类型（C 版不打印），child2 = 初始化表达式
        ls_bit64 init_expr_L4205 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4205,indent:indent;
        return 0;
    };

    or (kind == AST_TYPE){
        ls_emit_print_str:"TYPE ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    // ---------- 语句 ----------
    or (kind == AST_BLOCK){
        ls_emit_print_str:"BLOCK (";
        ls_bit64 child_L4220 = ast_child_count:p,id:id;
        ls_print_int:child_L4220;
        ls_emit_print_str:" stmts)";
        ls_print_ln();
        ls_bit64 n_3 = ast_child_count:p,id:id;
        ls_bit64 i_3 = 0;
        loop (; i_3 < n_3 ; ; ;){
            ls_bit64 p_L4227 = ast_child:p,id:id,i:i_3;
            dump_child:p,id:p_L4227,indent:indent;
            i_3 = i_3 + 1;
        };
        return 0;
    };

    or (kind == AST_RETURN){
        ls_emit_print_str:"RETURN";
        ls_print_ln();
        ls_bit64 child1_L4237 = get_ast_child1:p,id:id;
        dump_child:p,id:child1_L4237,indent:indent;
        return 0;
    };

    or (kind == AST_IF){
        ls_emit_print_str:"IF";
        ls_print_ln();
        dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln();
        ls_bit64 p1_L4246 = get_ast_child1:p,id:id;
        dump_child_extra:p,id:p1_L4246,indent:indent;
        dump_indent:indent; ls_emit_print_str:"then:"; ls_print_ln();
        ls_bit64 _gc2 = get_ast_child2:p,id:id;
        dump_child_extra:p,id:_gc2,indent:indent;
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"else:"; ls_print_ln();
            ls_bit64 _gc3 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:_gc3,indent:indent;
        };
        return 0;
    };

    or (kind == AST_FOR){
        ls_emit_print_str:"FOR";
        ls_print_ln();
        or ((get_ast_child1:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"init:"; ls_print_ln();
            ls_bit64 p2_L4264 = get_ast_child1:p,id:id;
            dump_child_extra:p,id:p2_L4264,indent:indent;
        };
        or ((get_ast_child2:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"cond:"; ls_print_ln();
            ls_bit64 p3_L4269 = get_ast_child2:p,id:id;
            dump_child_extra:p,id:p3_L4269,indent:indent;
        };
        or ((get_ast_child3:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"step:"; ls_print_ln();
            ls_bit64 p4_L4274 = get_ast_child3:p,id:id;
            dump_child_extra:p,id:p4_L4274,indent:indent;
        };
        or ((get_ast_child5:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"extra:"; ls_print_ln();
            ls_bit64 p5 = get_ast_child5:p,id:id;
            dump_child_extra:p,id:p5,indent:indent;
        };
        or ((get_ast_child4:p,id:id)!= 0){
            dump_indent:indent; ls_emit_print_str:"body:"; ls_print_ln();
            ls_bit64 p6 = get_ast_child4:p,id:id;
            dump_child_extra:p,id:p6,indent:indent;
        };
        return 0;
    };

    or (kind == AST_ASSIGN){
        ls_emit_print_str:"ASSIGN ";
        ls_bit64 op1 = get_ast_op:p,id:id;
        print_op_name:op1;
        ls_print_ln();
        ls_bit64 child2_L4295 = get_ast_child1:p,id:id;
        dump_child:p,id:child2_L4295,indent:indent;
        ls_bit64 init_expr_L4297 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4297,indent:indent;
        return 0;
    };

    or (kind == AST_EXPR_STMT){
        ls_emit_print_str:"EXPR_STMT";
        ls_print_ln();
        ls_bit64 child3_L4305 = get_ast_child1:p,id:id;
        dump_child:p,id:child3_L4305,indent:indent;
        return 0;
    };

    or (kind == AST_BREAK){
        ls_emit_print_str:"(BREAK)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_STOP_OR){
        ls_emit_print_str:"STOP_OR_CHAIN";
        ls_print_ln();
        return 0;
    };

    // ---------- 声明 ----------
    or (kind == AST_STRUCT_DECL){
        ls_emit_print_str:"STRUCT ";
        print_name:p,id:id;
        ls_emit_print_str:" (";
        ls_bit64 child_L4327 = ast_child_count:p,id:id;
        ls_print_int:child_L4327;
        ls_emit_print_str:" fields)";
        ls_print_ln();
        ls_bit64 n_4 = ast_child_count:p,id:id;
        ls_bit64 i_4 = 0;
        loop (; i_4 < n_4 ; ; ;){
            ls_bit64 p_L4334 = ast_child:p,id:id,i:i_4;
            dump_child:p,id:p_L4334,indent:indent;
            i_4 = i_4 + 1;
        };
        return 0;
    };

    or (kind == AST_ENUM_DECL){
        ls_emit_print_str:"(ENUM_DECL)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_TYPEDEF_DECL){
        ls_emit_print_str:"(TYPEDEF_DECL)";
        ls_print_ln();
        return 0;
    };

    // ---------- 表达式 ----------
    or (kind == AST_MEMBER_ACCESS){
        ls_emit_print_str:"MEMBER";
        ls_print_ln();
        ls_bit64 child4 = get_ast_child1:p,id:id;
        dump_child:p,id:child4,indent:indent;
        ls_emit_print_str:"  .";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_ADDR){
        ls_emit_print_str:"ADDR";
        ls_print_ln();
        ls_bit64 child5 = get_ast_child1:p,id:id;
        dump_child:p,id:child5,indent:indent;
        return 0;
    };

    or (kind == AST_DEREF){
        ls_emit_print_str:"DEREF";
        ls_print_ln();
        ls_bit64 child6 = get_ast_child1:p,id:id;
        dump_child:p,id:child6,indent:indent;
        return 0;
    };

    or (kind == AST_ARRAY_SUBSCRIPT){
        ls_emit_print_str:"SUBSCRIPT";
        ls_print_ln();
        ls_bit64 child7 = get_ast_child1:p,id:id;
        dump_child:p,id:child7,indent:indent;
        ls_bit64 init_expr_L4386 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4386,indent:indent;
        return 0;
    };

    or (kind == AST_BINARY){
        ls_emit_print_str:"BINARY ";
        ls_bit64 op2 = get_ast_op:p,id:id;
        print_op_name:op2;
        ls_print_ln();
        ls_bit64 child8 = get_ast_child1:p,id:id;
        dump_child:p,id:child8,indent:indent;
        ls_bit64 init_expr_L4398 = get_ast_child2:p,id:id;
        dump_child:p,id:init_expr_L4398,indent:indent;
        return 0;
    };

    or (kind == AST_UNARY){
        ls_emit_print_str:"UNARY ";
        ls_bit64 op3 = get_ast_op:p,id:id;
        print_op_name:op3;
        ls_print_ln();
        ls_bit64 child9 = get_ast_child1:p,id:id;
        dump_child:p,id:child9,indent:indent;
        return 0;
    };

    or (kind == AST_CALL){
        ls_emit_print_str:"CALL (";
        ls_bit64 child_L4415 = ast_child_count:p,id:id;
        ls_print_int:child_L4415;
        ls_emit_print_str:" args)";
        ls_print_ln();
        // 实参存在 children（callee 在 child1，不在 children 里）
        ls_bit64 child10 = get_ast_child1:p,id:id;
        dump_child:p,id:child10,indent:indent;
        ls_bit64 n_5 = ast_child_count:p,id:id;
        ls_bit64 i_5 = 0;
        loop (; i_5 < n_5 ; ; ;){
            ls_bit64 p2_L4425 = ast_child:p,id:id,i:i_5;
            dump_child:p,id:p2_L4425,indent:indent;
            i_5 = i_5 + 1;
        };
        return 0;
    };

    or (kind == AST_IDENT){
        ls_emit_print_str:"IDENT ";
        print_name:p,id:id;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_INT_LIT){
        ls_emit_print_str:"INT ";
        ls_bit64 v1 = get_ast_int:p,id:id;
        ls_print_int:v1;
        ls_print_ln();
        return 0;
    };

    or (kind == AST_FLOAT_LIT){
        ls_emit_print_str:"(FLOAT_LIT)";
        ls_print_ln();
        return 0;
    };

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
                or (nc == 110){ ls_print_ln(); i_6 = i_6 + 2; handled = 1; };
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
        ls_print_ln();
        return 0;
    };

    // ---------- or 链 ----------
    or (kind == AST_OR_CHAIN){
        ls_emit_print_str:"(OR_CHAIN)";
        ls_print_ln();
        return 0;
    };

    or (kind == AST_OR_BRANCH){
        ls_emit_print_str:"(OR_BRANCH)";
        ls_print_ln();
        return 0;
    };

    // ---------- 契约 ----------
    or (kind == AST_REQUIRES) { ls_emit_print_str:"REQUIRES"; ls_print_ln(); return 0; };
    or (kind == AST_ENSURES)  { ls_emit_print_str:"ENSURES"; ls_print_ln(); return 0; };
    or (kind == AST_CALL_CONTRACT){ ls_emit_print_str:"(CALL_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_RETURN_CONTRACT){ ls_emit_print_str:"(RETURN_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_VAR_CONTRACT){ ls_emit_print_str:"(VAR_CONTRACT)"; ls_print_ln(); return 0; };
    or (kind == AST_SIZE_OF)  { ls_emit_print_str:"SIZEOF"; ls_print_ln(); return 0; };
    or (kind == AST_CAST)     { ls_emit_print_str:"(CAST)"; ls_print_ln(); return 0; };

    // ---------- 兜底 ----------
    ls_emit_print_str:"(";
    ls_print_int:kind;
    ls_emit_print_str:")";
    ls_print_ln();
    return 0;
}


ls_bit64 tns_has_ls:(Parser *)p,name_ptr:(ls_bit64)name_ptr,len:(ls_bit64)len{

    ls_bit64 i = 0;
    loop (; i < p.n_type_names ; ; ;){
        ls_bit64 ptrs[] = p.type_name_ptrs;
        ls_bit64 lens[] = p.type_name_lens;

//        or (ptrs[i] == 0){ i = i + 1; };   // ← 跳过空槽
//        or (lens[i] == len && str_eq(ptrs[i], lens, name_ptr, len)== 1){
//ls_emit_print_str("HIT i=");
//ls_print_int(i);
//ls_print_ln();
//            return 1;
//        };




        ls_bit64 pi = ptrs[i];
        ls_bit64 li = lens[i];
        or (li == len){
            or ((str_eq:pi,len:li,lit:name_ptr,lit_len:len)== 1){
                return 1;
            };
        };



        i = i + 1;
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


open Loader *loader_new(){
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

    // ★ 2026-12-10：模块搜索目录
    m = ls_alloc:bytes; l.module_dirs      = m;
    m = ls_alloc:bytes; l.module_dir_lens  = m;
    l.n_module_dirs = 0;
    l.cap_module_dirs = cap;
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
    loop (; i < len ; ; ;){
        or ((ls_char_at:path,i:i)== 47){ last = i + 1; };   // '/' = 47
        i = i + 1;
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

// 第一遍：收集模块名 + 重名检测 + 循环 import
open ls_bit64 collect_modules:(Loader *)l,path:(ls_bit64)path,path_len:(ls_bit64)path_len{

    // 1. 读文件
    ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
    or (fd < 0){
        ls_emit_print_str:"error: cannot open file: ";
        ls_bit64 i = 0;
        loop (; i < path_len ; ;){ ls_print_str:(path + i),len:1; i = i + 1; };
        ls_print_ln();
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
        ls_emit_print_str:"error: expected 'module' in: ";
        ls_bit64 i_err = 0;
        loop (; i_err < path_len ; ;){ ls_print_str:(path + i_err),len:1; i_err = i_err + 1; };
        ls_print_ln();
        return 0;
    };
    advance:p;
    or ((cur_kind:p)!= TOK_IDENT){   // IDENT
        ls_emit_print_str:"error: expected module name\n";
        return 0;
    };
    ls_bit64 mod_name_ptr = cur_str_ptr:p;
    ls_bit64_size mod_name_len = cur_str_len:p;
    advance:p;
    // 跳过 ';'
    or ((cur_kind:p)== TOK_SEMI){ advance:p; };
    // 4. 查 visited（重名 / 循环 import）
    ls_bit64 i_3 = 0;
    loop (; i_3 < l.n_visited ; ; ;){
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
                // 不同文件 → 重名报错
                ls_emit_print_str:"error: module name '";
                ls_bit64 k = 0;
                loop (; k < mod_name_len ; ;){ ls_print_str:(mod_name_ptr + k),len:1; k = k + 1; };
                ls_emit_print_str:"' defined in two files\n";
                return 0;
            };
        };
        i_3 = i_3 + 1;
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
            ls_emit_print_str:"error: expected import name\n";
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
        loop (; found == 0 && mdi < nmd ; ; ;){
            // 用模块搜索目录作 dir，拼 <module-dir>/<name>.ls
            ls_bit64 cand_ptr = make_import_path:mdv[mdi],dir_len:mdl[mdi],name_ptr:imp_ptr,name_len:imp_len;
            ls_bit64_size cand_len = mdl[mdi] + imp_len + 3;
            or (ls_file_exists:cand_ptr,len:cand_len){
                found = 1;
                collect_modules:l,path:cand_ptr,path_len:cand_len;
            };
            mdi = mdi + 1;
        };
        // ③ 当前目录兜底（与旧行为一致：让 collect_modules 打印友好错误）
        or (found == 0){
            collect_modules:l,path:full_ptr,path_len:full_len;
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
    loop (; i < l.n_mods ; ; ;){
        ls_bit64 mp[] = l.mod_paths;
        ls_bit64 ml[] = l.mod_path_lens;
        ls_bit64 path = mp[i];
        ls_bit64_size path_len = ml[i];

        ls_bit64_symbol fd = ls_open:path,flags:0,mode:0;
        or (fd < 0){
            ls_emit_print_str:"error: cannot open file\n";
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
            ls_emit_print_str:"error in: ";
            ls_bit64 k = 0;
            loop (; k < path_len ; ;){ ls_print_str:(path + k),len:1; k = k + 1; };
            ls_print_ln();
            return 0;
        };

        // 存 Parser* 和 AST
        ls_bit64 ps[] = l.parsers;
        ls_bit64 ma[] = l.mod_asts;
        ps[i] = p;
        ma[i] = ast_id;
        i = i + 1;
    };

    // 2. dump 每个模块（按 mod_asts 顺序）
    i = 0;
    loop (; i < l.n_mods ; ; ;){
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
        i = i + 1;
    };

    return 0;
}



// ============================================================
// main
// ============================================================
open ls_bit64 parser_run:(ls_bit64)argc,argv:(ls_bit64)argv{
    ls_arena_init:67108864;   // 64MB

    Loader *l = loader_new();

    // 解析参数：<input.ls> [--module-dir <dir>]...
    ls_bit64 md_tag = as_lit("--module-dir");
    ls_bit64 path = 0;
    ls_bit64 i = 1;
    loop (; i < argc ; ; ;){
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
        i = i + 1;
    };
    ls_bit64_size path_len = ls_strlen:path;

    // 第一遍：收集模块名 + 重名检测
    collect_modules:l,path:path,path_len:path_len;
    // 第二遍：parse + dump
    parse_and_dump:l;

    return 0;
}
