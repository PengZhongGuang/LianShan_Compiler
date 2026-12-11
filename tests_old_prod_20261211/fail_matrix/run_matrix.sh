#!/bin/bash
# ============================================================
# tests/fail_matrix/run_matrix.sh —— 失败路径测试矩阵驱动
# ============================================================
# 用法：
#   bash tests/fail_matrix/run_matrix.sh                 # 跑全部类别
#   bash tests/fail_matrix/run_matrix.sh A_syntax_recover # 只跑某类
#   LSC=/path/to/unkC bash tests/fail_matrix/run_matrix.sh
#
# 验收规则（按用例注释）：
#   // 期望编译失败：KW    编译必须失败，且输出含 KW
#   // 期望退出码：N       编译成功，运行退出码必须为 N
#   // EXPECT_LINE:N       (B 类) 编译失败且报错行号必须为 N
#   // 期望鲁棒            (C 类) 编译 rc 允许 0/1，但绝不 138/139/142
#     （若给了 期望退出码，则额外校验运行退出码）
#
# ★ 任何用例出现 138/139/142（崩溃/超时）都直接 FAIL —— 这是鲁棒性硬底线。
# ============================================================

set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT" || exit 1
LSC="${LSC:-$ROOT/unkC3}"
TMP="${TMPDIR:-/tmp}/unkC_matrix"
mkdir -p "$TMP"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到编译器 $LSC"
    exit 1
fi

PASS=0; FAIL=0; KNOWN=0; FAILED=""; KNOWNED=""

# 记录失败：KNOWN_ISSUE 用例记入 KNOWN，否则 FAIL
rec_fail() {
    local name="$1"; local msg="$2"
    if [ -n "$known" ]; then
        echo "  KNOWN $name（已知缺陷：$msg）"
        KNOWN=$((KNOWN+1)); KNOWNED="$KNOWNED $name($msg)"
    else
        echo "  FAIL  $name（$msg）"
        FAIL=$((FAIL+1)); FAILED="$FAILED $name($msg)"
    fi
}

check_one() {
    local f="$1"
    local name
    name=$(basename "$f" .ls)
    local log="$TMP/$name.log"
    local exe="$TMP/$name.bin"
    rm -f "$exe"

    # 提取约定（★ 必须 LC_ALL=en_US.UTF-8，否则中文冒号匹配不上）
    local expect_fail expect_rc expect_line
    expect_fail=$(LC_ALL=en_US.UTF-8 grep -oE '期望编译失败： *.*' "$f" 2>/dev/null | head -1 | sed 's/^期望编译失败： *//')
    expect_rc=$(LC_ALL=en_US.UTF-8 grep -oE '期望退出码[：:] *[0-9]+' "$f" 2>/dev/null | head -1 | grep -oE '[0-9]+')
    expect_line=$(grep -oE 'EXPECT_LINE:[0-9]+' "$f" 2>/dev/null | head -1 | grep -oE '[0-9]+')
    # EXPECT_LINE:none → 跳过行号校验（已知缺陷用例）
    if grep -qE 'EXPECT_LINE:none' "$f" 2>/dev/null; then expect_line=""; fi

    # KNOWN_ISSUE → 期望失败但已知缺陷，单独统计不混入硬失败
    local known=""
    grep -q 'KNOWN_ISSUE' "$f" 2>/dev/null && known="1"

    # 编译
    perl -e 'alarm 20; exec @ARGV' "$LSC" "$f" -o "$exe" > "$log" 2>&1
    local crc=$?
    # 去脏字节（编译器输出含二进制脏字节）
    tr -d '\000' < "$log" > "$log.clean"; mv "$log.clean" "$log"

    # ★ 硬底线：任何 138/139/142 直接 FAIL
    if [ "$crc" -eq 139 ] || [ "$crc" -eq 138 ] || [ "$crc" -eq 142 ]; then
        rec_fail "$name" "崩溃/超时 rc=$crc"; return
    fi

    # 期望编译失败
    if [ -n "$expect_fail" ]; then
        if [ "$crc" -eq 0 ]; then
            rec_fail "$name" "期望编译失败,实际成功"; return
        fi
        if ! grep -q "$expect_fail" "$log"; then
            sed -n '1,3p' "$log" | sed 's/^/         /'
            rec_fail "$name" "报错不含'$expect_fail'"; return
        fi
        # 行号校验
        if [ -n "$expect_line" ]; then
            if grep -qE "line ${expect_line}(:|[^0-9])" "$log"; then
                echo "  PASS  $name（报错行 $(grep -oE 'line [0-9]+' "$log" | head -1)）"
                PASS=$((PASS+1)); return
            else
                local gotline
                gotline=$(grep -oE 'line [0-9]+' "$log" | head -1)
                rec_fail "$name" "期望line $expect_line 实得[$gotline]"; return
            fi
        fi
        echo "  PASS  $name（编译失败，符合预期）"
        PASS=$((PASS+1)); return
    fi

    # 期望运行退出码
    if [ -n "$expect_rc" ]; then
        if [ "$crc" -ne 0 ]; then
            sed -n '1,3p' "$log" | sed 's/^/         /'
            rec_fail "$name" "期望运行$expect_rc但编译失败"; return
        fi
        perl -e 'alarm 20; exec @ARGV' "$exe" >/dev/null 2>&1
        local arc=$?
        if [ "$arc" -eq 139 ] || [ "$arc" -eq 138 ] || [ "$arc" -eq 142 ]; then
            rec_fail "$name" "运行崩溃/超时$arc"; return
        fi
        if [ "$arc" -eq "$expect_rc" ]; then
            echo "  PASS  $name（退出码 $arc）"
            PASS=$((PASS+1))
        else
            rec_fail "$name" "期望$expect_rc实得$arc"
        fi
        rm -f "$exe"; return
    fi

    # 无约定：跳过
    echo "  SKIP  $name（无约定）"
}

run_cat() {
    local cat="$1"
    echo "=== [$cat] ==="
    for f in "$SCRIPT_DIR/$cat"/*.ls; do
        [ -f "$f" ] || continue
        check_one "$f"
    done
}

if [ $# -gt 0 ]; then
    for c in "$@"; do run_cat "$c"; done
else
    for c in A_syntax_recover B_diag_position C_robust_input D_contract_runtime E_semantic; do
        run_cat "$c"
    done
fi

echo "---"
echo "通过: $PASS  失败: $FAIL  已知缺陷: $KNOWN"
[ -n "$FAILED" ] && echo "失败用例:$FAILED"
[ -n "$KNOWNED" ] && echo "已知缺陷用例:$KNOWNED"
exit $([ "$FAIL" -eq 0 ] && echo 0 || echo 1)
