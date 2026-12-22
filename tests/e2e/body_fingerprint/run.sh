#!/usr/bin/env bash
# body_fingerprint 专项（需要 --module-dir；2026-12-19 新增）
#
# 目的：为「重名问题」的函数体指纹（__TEXT,__lsfinger 段）做固化测试，
#   方便后期工程（自举版等）跟踪同步。
#
# 背景：
#   docs/立项_重名问题_架构级设计_2026-12-18.md 指出：import 全量搬导致
#   「同名符号在多个 .o 重复」；编译侧已给每个函数算「函数体指纹」(
#   IrFunc.body_hash, FNV-1a 64 over 规范化 IR) 并写进 .o 的 __TEXT,__lsfinger 段；
#   链接器侧（LianShan_Linker）将按「同名 + 指纹」判真副本 / 真撞名。
#
# 用例（夹具在同目录）：
#   fp_shared.ls  fp_shared_add(x) = x + 7
#   fp_m1.ls      import fp_shared; fp_m1_val(x) = fp_shared_add(x)
#   fp_m2.ls      import fp_shared; fp_m2_val(x) = fp_shared_add(x)
#
# 断言（缺一不可）：
#   A. 两个 .o 都含 __TEXT,__lsfinger 段，且魔数 = "LSFINGER1"（段结构约定）
#   B. 同源同指纹：两份 .o 里 fp_shared_fp_shared_add 的 body_hash 完全相等
#   C. 同名不同体 → 不同指纹（构造两个不同体同名函数，编译对比）
#   D. 同结构不同名 → 同指纹（验证「vreg 规范化」确实去掉了编号差异）
#
# 用法：LSC_OVERRIDE=... bash tests/e2e/body_fingerprint/run.sh
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

fail() { echo "FAIL body_fingerprint ($1)"; exit 1; }

# 从 .o 的 __TEXT,__lsfinger 段里取 (name, hash)。
# 段格式（小端）：
#   "LSFINGER1"(9) | ver(4) | n(4) | 每条: name_len(2) | name | hash(8) | ... | "LSFINGERE"
# 用 otool -s 拿 hex 字节（每行第一列是地址），交给 python 解。
dump_fingerprint() {  # $1=.o  → 输出「name<TAB>hash」每行一条
    otool -s __TEXT __lsfinger "$1" 2>/dev/null | python3 -c '
import sys
lines = sys.stdin.read().splitlines()
if len(lines) < 3:
    sys.exit(0)
hexs = ""
for l in lines[2:]:
    parts = l.split()
    hexs += "".join(parts[1:])
try:
    data = bytes.fromhex(hexs)
except Exception:
    print("BADMAGIC"); sys.exit(0)
if not data.startswith(b"LSFINGER1"):
    print("BADMAGIC"); sys.exit(0)
n = int.from_bytes(data[13:17], "little")   # 9 字节魔数之后是 ver(4)
off = 17
for _ in range(n):
    ln = int.from_bytes(data[off:off+2], "little"); off += 2
    name = data[off:off+ln].decode("utf-8", "replace"); off += ln
    h = int.from_bytes(data[off:off+8], "little")
    off += 8
    print("%s\t%d" % (name, h))
'
}

# ---- A + B. 编两个 .o，看 __lsfinger 段 & 同源指纹一致 ----
"$LSC" -c "$SCRIPT_DIR/fp_m1.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/m1.o" > "$OUT/m1.log" 2>&1 \
    || { sed -n 1,3p "$OUT/m1.log"; fail "fp_m1 编译失败"; }
"$LSC" -c "$SCRIPT_DIR/fp_m2.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/m2.o" > "$OUT/m2.log" 2>&1 \
    || { sed -n 1,3p "$OUT/m2.log"; fail "fp_m2 编译失败"; }

dump_fingerprint "$OUT/m1.o" > "$OUT/m1.fp"
dump_fingerprint "$OUT/m2.o" > "$OUT/m2.fp"

if grep -q BADMAGIC "$OUT/m1.fp" || grep -q BADMAGIC "$OUT/m2.fp" || [ ! -s "$OUT/m1.fp" ]; then
    sed -n 1,3p "$OUT/m1.fp"; sed -n 1,3p "$OUT/m2.fp"
    fail "缺少 __TEXT,__lsfinger 段或魔数不对"
fi
echo "PASS body_fingerprint: __lsfinger 段存在，m1 有 $(wc -l < "$OUT/m1.fp" | tr -d ' ') 条, m2 有 $(wc -l < "$OUT/m2.fp" | tr -d ' ') 条"

h1=$(awk -F'\t' '$1=="fp_shared_fp_shared_add"{print $2}' "$OUT/m1.fp" | head -1)
h2=$(awk -F'\t' '$1=="fp_shared_fp_shared_add"{print $2}' "$OUT/m2.fp" | head -1)
if [ -z "$h1" ] || [ -z "$h2" ]; then
    fail "共享函数 fp_shared_fp_shared_add 的指纹缺失: m1='$h1' m2='$h2'"
fi
if [ "$h1" != "$h2" ]; then
    fail "同源拷贝指纹不一致: m1=$h1 m2=$h2（规范化问题？）"
fi
echo "PASS body_fingerprint: 同源指纹一致 fp_shared_fp_shared_add hash=$h1"

# ---- C. 同名不同体 → 不同指纹 ----
cat > "$OUT/p_a.ls" <<'EOF'
module p_a;
open ls_bit64 f:(ls_bit64)x { return x + 1; }
EOF
cat > "$OUT/p_b.ls" <<'EOF'
module p_b;
open ls_bit64 f:(ls_bit64)x { return x + 2; }
EOF
"$LSC" -S "$OUT/p_a.ls" -o "$OUT/p_a.s" > "$OUT/p_a.log" 2>&1 || fail "p_a 编译失败"
"$LSC" -S "$OUT/p_b.ls" -o "$OUT/p_b.s" > "$OUT/p_b.log" 2>&1 || fail "p_b 编译失败"
ha=$(awk '/__lsfinger/{f=1} f' "$OUT/p_a.s" | grep -A1 '\.ascii "p_a_f"' | tail -1 | awk '{print $2}')
hb=$(awk '/__lsfinger/{f=1} f' "$OUT/p_b.s" | grep -A1 '\.ascii "p_b_f"' | tail -1 | awk '{print $2}')
if [ -z "$ha" ] || [ -z "$hb" ]; then fail "p_a/p_b 的指纹没写出来（ha='$ha' hb='$hb'）"; fi
if [ "$ha" = "$hb" ]; then fail "同名不同体却得到同指纹: $ha"; fi
echo "PASS body_fingerprint: 同名不同体指纹不同 ($ha vs $hb)"

# ---- D. 同结构不同名 → 同指纹（vreg 规范化）----
cat > "$OUT/q_a.ls" <<'EOF'
module q_a;
open ls_bit64 f:(ls_bit64)y { ls_bit64 t; t = y + 1; return t; }
EOF
cat > "$OUT/q_b.ls" <<'EOF'
module q_b;
open ls_bit64 g:(ls_bit64)z { ls_bit64 q; q = z + 1; return q; }
EOF
"$LSC" -S "$OUT/q_a.ls" -o "$OUT/q_a.s" > /dev/null 2>&1 || fail "q_a 编译失败"
"$LSC" -S "$OUT/q_b.ls" -o "$OUT/q_b.s" > /dev/null 2>&1 || fail "q_b 编译失败"
qa=$(awk '/__lsfinger/{f=1} f' "$OUT/q_a.s" | grep -A1 '\.ascii "q_a_f"' | tail -1 | awk '{print $2}')
qb=$(awk '/__lsfinger/{f=1} f' "$OUT/q_b.s" | grep -A1 '\.ascii "q_b_g"' | tail -1 | awk '{print $2}')
if [ -z "$qa" ] || [ -z "$qb" ]; then fail "q_a/q_b 的指纹没写出来（qa='$qa' qb='$qb'）"; fi
if [ "$qa" != "$qb" ]; then fail "同结构不同名指纹本应相同（规范化）: $qa vs $qb"; fi
echo "PASS body_fingerprint: 同结构不同名归一化一致 ($qa)"

exit 0
