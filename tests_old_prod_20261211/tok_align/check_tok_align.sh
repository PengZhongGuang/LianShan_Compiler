#!/usr/bin/env bash
# check_tok_align.sh —— 跨侧 TokenKind 数值对拍（生产版 vs C 侧）
#
# 目的：TD-1（TOK_AT 37↔38 错位）修复后锁死枚举数值，防未来漂移。
# 两侧 token 数值必须逐项一致；任何侧改枚举值而另一侧没跟，本脚本即 FAIL。
#
# 关键约定（两侧有意不同、不算错位的槽位）：
#   - slot 6：C 侧 TOK_KW_VOID（"void"），生产版 TOK_KW_LS_VOID（"ls_void"）。
#             生产版保留 ls_void 关键字；语义等价，槽位相同（都是 6），视为对齐。
#   - slot 7：两侧都空出，不补位。
#   - slot 71/72：C 侧 TOK_INC/TOK_DEC（自增自减，2026-11-21 新增）；
#             生产版 TOK_KW_REQUIRE/TOK_KW_ENSURE（契约关键字 v2）。
#             两边末段含义不同，不参与「同值同义」对拍，按「尾部差异」提示。
#
# 对拍口径：结构性区间（0..70）逐项严格一致；71..72 与 COUNT 单独核对。
#
# 用法：bash tests/tok_align/check_tok_align.sh
# 环境：PROD_MAIN 可覆盖生产版 main.ls 路径；C_TOKEN_H 可覆盖 C 侧 token.h 路径

set -u
cd "$(dirname "$0")/../.." || exit 2
ROOT="$(pwd)"

PROD_MAIN="${PROD_MAIN:-$ROOT/src/main.ls}"
C_TOKEN_H="${C_TOKEN_H:-/Users/zihua/Desktop/LianShan_GCC/src/lexer/token.h}"

if [ ! -f "$PROD_MAIN" ]; then echo "error: 缺 $PROD_MAIN"; exit 2; fi
if [ ! -f "$C_TOKEN_H" ]; then echo "error: 缺 C 侧 $C_TOKEN_H（跳过对拍）"; exit 2; fi

# 从文件里取 `TOK_xxx = N` 的实现行（去注释、去 _Static_assert）
extract() {
    grep -E '^[[:space:]]+TOK_[A-Z0-9_]+[[:space:]]+=[[:space:]]+[0-9]+' "$1" \
        | sed -E 's/^[[:space:]]+//; s/[[:space:]]+=[[:space:]]+/=/; s/,.*//; s/[[:space:]]*\/.*$//' \
        | sort -t= -k2 -n
}

P=$(extract "$PROD_MAIN")
C=$(extract "$C_TOKEN_H")

if [ -z "$P" ]; then echo "error: 生产版未解析到任何 TOK 枚举"; exit 2; fi
if [ -z "$C" ]; then echo "error: C 侧未解析到任何 TOK 枚举"; exit 2; fi

FAIL=0

# ---------- 结构性区间 0..70：逐项严格一致 ----------
echo "=== [区间 0..70] 结构性 token 逐项对拍 ==="
while IFS= read -r line; do
    name="${line%%=*}"
    cval="${line#*=}"
    [ "$cval" -ge 71 ] && continue
    # slot 6 是「void vs ls_void」，语义等价，只校对槽位号
    if [ "$cval" -eq 6 ]; then
        pval6="$(echo "$P" | grep -E "^TOK_KW_LS_VOID=" | head -1 | cut -d= -f2)"
        if [ "$pval6" = "6" ]; then
            echo "  OK(slot6) 生产版 TOK_KW_LS_VOID=6  C侧 TOK_KW_VOID=6（语义等价，槽位对齐）"
        else
            echo "  DIFF     slot 6  生产版 TOK_KW_LS_VOID=${pval6:-缺}  C侧 TOK_KW_VOID=6"
            FAIL=1
        fi
        continue
    fi
    pval="$(echo "$P" | grep -E "^${name}=" | head -1 | cut -d= -f2)"
    if [ -z "$pval" ]; then
        echo "  MISSING  生产版缺 $name（C 侧=$cval）"
        FAIL=1
    elif [ "$pval" != "$cval" ]; then
        echo "  DIFF     $name  生产版=$pval  C侧=$cval"
        FAIL=1
    fi
done <<< "$C"

# ---------- 尾部 71/72 与 COUNT：按各自约定核对 ----------
echo "=== [区间 71..72 + 哨兵] 尾部差异约定核对 ==="
P_INC="$(echo "$P" | grep -E '^TOK_INC=' | head -1 | cut -d= -f2)"
C_INC="$(echo "$C" | grep -E '^TOK_INC=' | head -1 | cut -d= -f2)"
P_DEC="$(echo "$P" | grep -E '^TOK_DEC=' | head -1 | cut -d= -f2)"
C_DEC="$(echo "$C" | grep -E '^TOK_DEC=' | head -1 | cut -d= -f2)"
P_KW_RQ="$(echo "$P" | grep -E '^TOK_KW_REQUIRE=' | head -1 | cut -d= -f2)"
P_KW_EN="$(echo "$P" | grep -E '^TOK_KW_ENSURE=' | head -1 | cut -d= -f2)"
P_CNT="$(echo "$P" | grep -E '^TOK_KIND_COUNT=' | head -1 | cut -d= -f2)"
C_CNT="$(echo "$C" | grep -E '^TOK_KIND_COUNT=' | head -1 | cut -d= -f2)"

echo "  C侧   TOK_INC=${C_INC:-缺} TOK_DEC=${C_DEC:-缺} TOK_KIND_COUNT=${C_CNT:-缺}"
echo "  生产版 TOK_KW_REQUIRE=${P_KW_RQ:-缺} TOK_KW_ENSURE=${P_KW_EN:-缺} TOK_KIND_COUNT=${P_CNT:-缺}"

# 约定：C 侧 INC/DEC 占 71/72；生产版 REQUIRE/ENSURE 占 71/72；两侧 COUNT 都是 73
if [ "${C_INC:-x}" != "71" ] || [ "${C_DEC:-x}" != "72" ]; then
    echo "  FAIL  C 侧 TOK_INC/TOK_DEC 不是 71/72（约定被打破）"; FAIL=1
fi
if [ "${P_KW_RQ:-x}" != "71" ] || [ "${P_KW_EN:-x}" != "72" ]; then
    echo "  FAIL  生产版 TOK_KW_REQUIRE/TOK_KW_ENSURE 不是 71/72（约定被打破）"; FAIL=1
fi
if [ "${P_CNT:-x}" != "73" ] || [ "${C_CNT:-x}" != "73" ]; then
    echo "  FAIL  两侧 TOK_KIND_COUNT 不是 73（P=${P_CNT:-缺} C=${C_CNT:-缺}）"; FAIL=1
else
    echo "  OK    两侧 TOK_KIND_COUNT=73 一致"
fi

# ---------- 反向：生产版 0..70 内有无 C 侧没有的项 ----------
echo "=== [反向检查] 生产版 0..70 内是否含 C 侧无对应项 ==="
while IFS= read -r line; do
    name="${line%%=*}"
    pval="${line#*=}"
    [ "$pval" -gt 70 ] && continue
    [ "$name" = "TOK_KW_LS_VOID" ] && continue
    if ! echo "$C" | grep -qE "^${name}="; then
        echo "  EXTRA    生产版独有 $name=$pval（C 侧无）"
        FAIL=1
    fi
done <<< "$P"

if [ "$FAIL" -eq 0 ]; then
    echo "PASS  两侧 TokenKind 结构性区间完全一致，尾部差异符合约定 ✅"
    exit 0
else
    echo "FAIL  存在数值错位或约定被打破 ❌"
    exit 1
fi
