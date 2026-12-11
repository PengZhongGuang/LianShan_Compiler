#!/bin/bash
# tests/lexer_ls/run_diff.sh
#
# 连山自举 lexer 对照测试
#
# 用法：
#   bash tests/lexer_ls/run_diff.sh
#
# 流程：
#   1. 编译 src/lexer.ls → /tmp/lexer_ls_bin
#   2. 对每个 .ls 文件，跑 lexer.ls 和 lsc --dump-tokens
#   3. 比对 kind / line / col 三列
#   4. 输出通过/失败数

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
# ★ 对拍基准必须是「有 --dump-tokens 实现」的编译器。
#   生产侧 lsc / 自举侧 main_ls_bin3 都**没有**实现 --dump-tokens（静默空输出），
#   全工程只有 C 侧编译器有 → 基准用 C 版 GCC_ls_bin（2026-12-01 起 ls_clang 弃用）。
LSC="$ROOT_DIR/GCC_ls_bin"
if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}（对拍基准需要 C 侧编译器）"
    exit 1
fi
LEXER_LS="$ROOT_DIR/src/lexer.ls"
LEXER_BIN="$ROOT_DIR/build/lexer_ls/lexer_ls_bin"
# ★ 2026-12-08：删除外壳 main_lexer.ls。lexer 纯库，入口在 build/ 临时生成（make lexer-ls 完成）。
LEXER_MODULE_DIR="$ROOT_DIR/src/lexer_ls"
TMP_DIR="/tmp/lexer_ls_diff"
mkdir -p "$TMP_DIR"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

if [ ! -f "$LEXER_LS" ]; then
    echo "error: 找不到 $LEXER_LS"
    exit 1
fi

# 编译 lexer（纯库 lexer.ls + build/ 临时入口；-o 直链有 runtime 硬编码 bug，改 -c + clang）
echo "=== 编译 lexer ==="
if [ -n "${LEXER_BIN_OVERRIDE:-}" ] && [ -f "$LEXER_BIN_OVERRIDE" ]; then
    cp "$LEXER_BIN_OVERRIDE" "$LEXER_BIN"
    echo "  → 使用预编译 bin: $LEXER_BIN_OVERRIDE"
elif [ ! -x "$LEXER_BIN" ]; then
    BL="/Users/zihua/Desktop/LianShan_BaseLibrary"
    mkdir -p "$ROOT_DIR/build/lexer_ls"
    printf 'module lexer_entry;\nimport lexer;\nopen ls_bit64 main:argc:(ls_bit64)argc,argv:(ls_bit64)argv{ return lexer_run:argc,argv:argv; }\n' > "$ROOT_DIR/build/lexer_ls/entry.ls"
    "$LSC" "$ROOT_DIR/build/lexer_ls/entry.ls" \
        --module-dir "$ROOT_DIR/src" \
        -c -o "$ROOT_DIR/build/lexer_ls/lexer_ls.o" || { echo "error: lexer 编译失败"; exit 1; }
    clang -o "$LEXER_BIN" -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
        -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
        "$BL/runtime/ctors_begin.o" "$ROOT_DIR/build/lexer_ls/lexer_ls.o" "$BL/runtime/start.o" \
        "$ROOT_DIR/libls_baselib.lslib" "$ROOT_DIR/libls_platform.lslib" \
        -Wl,-rpath,"$ROOT_DIR" -Wl,-rpath,"$BL" "$BL/runtime/ctors_end.o" || { echo "error: lexer 链接失败"; exit 1; }
fi
echo "  → $LEXER_BIN"
echo ""

# kind 名 → 数字映射（与 token.h 枚举对齐）
kind_to_num() {
    # 与 src/lexer/token.h 逐项对齐（2026-11-18 校）。
    # ⚠️ 6 = TOK_KW_VOID（C 侧 "void"），连山侧打印 ls_void 但数值同为 6；
    #    7 空出（原 TOK_KW_LS_VOID，已删不补位）。
    case "$1" in
        EOF) echo 0 ;;
        ERROR) echo 1 ;;
        IDENT) echo 2 ;;
        INT_LIT) echo 3 ;;
        STRING_LIT) echo 4 ;;
        FLOAT_LIT) echo 5 ;;
        ls_void|void) echo 6 ;;
        ls_mem) echo 8 ;;
        bitGroup) echo 9 ;;
        bitSort) echo 10 ;;
        reserved) echo 11 ;;
        bitNickName) echo 12 ;;
        const) echo 13 ;;
        loopStop) echo 14 ;;
        return) echo 15 ;;
        sizeof) echo 16 ;;
        extern) echo 17 ;;
        inline) echo 18 ;;
        if) echo 19 ;;
        else) echo 20 ;;
        loop) echo 21 ;;
        or) echo 22 ;;
        orNext) echo 23 ;;
        module) echo 24 ;;
        import) echo 25 ;;
        open) echo 26 ;;
        "(") echo 27 ;;
        ")") echo 28 ;;
        "{") echo 29 ;;
        "}") echo 30 ;;
        "[") echo 31 ;;
        "]") echo 32 ;;
        ";") echo 33 ;;
        ",") echo 34 ;;
        ".") echo 35 ;;
        "->") echo 36 ;;
        ":") echo 37 ;;
        "@") echo 38 ;;
        "+") echo 39 ;;
        "-") echo 40 ;;
        "*") echo 41 ;;
        "/") echo 42 ;;
        "%") echo 43 ;;
        "=") echo 44 ;;
        "==") echo 45 ;;
        "!=") echo 46 ;;
        "<") echo 47 ;;
        ">") echo 48 ;;
        "<=") echo 49 ;;
        ">=") echo 50 ;;
        "&") echo 51 ;;
        "|") echo 52 ;;
        "^") echo 53 ;;
        "~") echo 54 ;;
        "<<") echo 55 ;;
        ">>") echo 56 ;;
        "&&") echo 57 ;;
        "||") echo 58 ;;
        "!") echo 59 ;;
        "?") echo 60 ;;
        "+=") echo 61 ;;
        "-=") echo 62 ;;
        "*=") echo 63 ;;
        "/=") echo 64 ;;
        "%=") echo 65 ;;
        "&=") echo 66 ;;
        "|=") echo 67 ;;
        "^=") echo 68 ;;
        "<<=") echo 69 ;;
        ">>=") echo 70 ;;
    esac
}

# 取源文件 line:col 处、长度 len 的字节（全 ASCII 场景；col 为 1-based 字节列）
# 用途：C 侧把 ls_void 当 IDENT（2），连山侧当关键字（6）——
#       这是既定设计差异（C 侧 void 才是关键字，ls_void 只在语法层做别名）。
#       比对 kind 时必须回源文件确认该位置确实是 "ls_void"，才放过。
tok_text() {
    local file="$1" line="$2" col="$3" len="$4"
    [ -f "$file" ] || return 1
    local text
    text=$(sed -n "${line}p" "$file")
    printf '%s' "$text" | cut -c"${col}-$((col + len - 1))"
}

# 别名特判：C 侧 IDENT(2) ↔ 连山侧 ls_void(6)，且源文本确为 ls_void → 视为一致
is_void_alias_pair() {
    local c_kind="$1" ls_kind="$2" line="$3" col="$4" file="$5"
    [ "$c_kind" = "2" ] || return 1
    [ "$ls_kind" = "6" ] || return 1
    [ "$(tok_text "$file" "$line" "$col" 7)" = "ls_void" ] || return 1
    return 0
}

pass=0
fail=0
skip=0
alias_hits=0

# 遍历所有测试文件
for ls_file in "$ROOT_DIR"/tests/e2e/*.ls "$ROOT_DIR"/tests/probe/*.ls; do
    [ -f "$ls_file" ] || continue
    base="$(basename "$ls_file" .ls)"

    # 含 import 的文件跳过（C 版会 dump 依赖模块，lexer.ls 只扫本文件）
    if grep -q "^import " "$ls_file"; then
        skip=$((skip + 1))
        continue
    fi

    # 跑 C 版 --dump-tokens（可能因 parse 失败中止，但能 dump 部分）
    : > "$TMP_DIR/c_raw.txt"
    if ! "$LSC" "$ls_file" -S -o /dev/null --dump-tokens > "$TMP_DIR/c_raw.txt" 2>&1; then
        # parse 失败，跳过
        skip=$((skip + 1))
        continue
    fi

    # 解析 C 版输出：跳过 "=== TOKENS ===" 行和空行
    # 格式 "行:列: kind" 或 "行:列: kind 值"
    # 解析 C 版输出：跳过 "=== TOKENS ===" 行和空行
    # 格式 "行:列: kind" 或 "行:列: kind 值"
    # 注意：kind 名可能是 ":"，不能用 -F: 分割
    awk '
        /^===/ { next }
        /^[[:space:]]*$/ { next }
        {
            idx = index($0, ": ")
            if (idx == 0) next
            pos = substr($0, 1, idx - 1)
            split(pos, p, ":")
            line = p[1] + 0
            col = p[2] + 0
            rest = substr($0, idx + 2)
            sub(/ +$/, "", rest)
            n = split(rest, parts, " ")
            kind = parts[1]
            print line, col, kind
        }
    ' "$TMP_DIR/c_raw.txt" > "$TMP_DIR/c_tokens.txt"

    # 跑 lexer.ls（读同一文件，路径从 argv[1] 传）
    "$LEXER_BIN" "$ls_file" > "$TMP_DIR/v_tokens.txt" 2>&1
    


    # 比对
    c_n=$(wc -l < "$TMP_DIR/c_tokens.txt" | tr -d ' ')
    v_n=$(wc -l < "$TMP_DIR/v_tokens.txt" | tr -d ' ')

    if [ "$c_n" != "$v_n" ]; then
        echo "FAIL  $base (C=$c_n, v=$v_n)"
        fail=$((fail + 1))
        continue
    fi

    # 逐行比对 kind / line / col
    diff_found=0
    i=0
    while IFS= read -r cline; do
        i=$((i + 1))
        c_line=$(echo "$cline" | awk '{print $1}')
        c_col=$(echo "$cline" | awk '{print $2}')
        c_kind_name=$(echo "$cline" | awk '{print $3}')
        c_kind=$(kind_to_num "$c_kind_name")

        vline=$(sed -n "${i}p" "$TMP_DIR/v_tokens.txt")
        v_kind=$(echo "$vline" | awk '{print $1}')
        v_off=$(echo "$vline" | awk '{print $2}')
        v_line=$(echo "$vline" | awk '{print $3}')
        v_col=$(echo "$vline" | awk '{print $4}')

        # kind 不同时先查别名（C IDENT ↔ LS ls_void）；行/列必须完全相等
        kind_ok=0
        if [ "$c_kind" = "$v_kind" ]; then
            kind_ok=1
        elif is_void_alias_pair "$c_kind" "$v_kind" "$c_line" "$c_col" "$ls_file"; then
            kind_ok=1
            alias_hits=$((alias_hits + 1))
        fi

        if [ "$kind_ok" != "1" ] || [ "$c_line" != "$v_line" ] || [ "$c_col" != "$v_col" ]; then
            if [ $diff_found -lt 5 ]; then
                echo "  diff[$i]: C=($c_line,$c_col,$c_kind/$c_kind_name) v=($v_line,$v_col,$v_kind)"
            fi
            diff_found=$((diff_found + 1))
        fi
    done < "$TMP_DIR/c_tokens.txt"



    if [ "$diff_found" -eq 0 ]; then
        echo "PASS  $base ($c_n tokens)"
        pass=$((pass + 1))
    else
        echo "FAIL  $base ($diff_found diffs / $c_n)"
        fail=$((fail + 1))
    fi
done

echo ""
echo "=== 结果 ==="
echo "通过: $pass"
echo "失败: $fail"
echo "跳过: $skip"
if [ "$alias_hits" -gt 0 ]; then
    echo "（其中 ls_void 别名差异放过: $alias_hits token）"
fi

if [ "$fail" -gt 0 ]; then
    exit 1
fi
exit 0