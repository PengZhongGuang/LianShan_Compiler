#!/bin/bash
# scripts/cmp_exe_ignore_uuid.sh
#
# 比较两个 Mach-O 可执行文件，忽略 LC_UUID（ld 每次链接随机生成）。
#
# 为什么需要：
#   ld 会给每个产物生成随机 UUID（位于 header 偏移 0x418，16 字节），
#   导致「同源码同编译器」两次链接的产物 SHA 不同。
#   自举不动点的正确判据是：除 UUID 外全部字节一致。
#
# 用法：
#   bash scripts/cmp_exe_ignore_uuid.sh a.out b.out
#
# 返回：0 = 等价，1 = 不等价

set -u

a="$1"
b="$2"

if [ ! -f "$a" ] || [ ! -f "$b" ]; then
    echo "error: 文件不存在"
    exit 1
fi

python3 - "$a" "$b" <<'PY'
import sys, struct, hashlib

def load(p):
    return open(p, 'rb').read()

def uuid_range(buf):
    """返回 LC_UUID 数据在文件中的 (off, len)；找不到返回 None"""
    magic = struct.unpack_from('<I', buf, 0)[0]
    if magic != 0xfeedfacf:
        return None
    off = 32
    for _ in range(64):
        if off + 8 > len(buf):
            return None
        cmd, size = struct.unpack_from('<II', buf, off)
        if cmd == 0x1b:                      # LC_UUID
            return (off + 8, size - 8)
        if size == 0:
            return None
        off += size
    return None

a, b = load(sys.argv[1]), load(sys.argv[2])

if len(a) != len(b):
    print("FAIL  大小不同: %d vs %d" % (len(a), len(b)))
    sys.exit(1)

ua, ub = uuid_range(a), uuid_range(b)
if ua is None or ub is None:
    print("WARN  未找到 LC_UUID，改为全文件比较")
    ua = ub = (0, 0)

def stripped(buf, r):
    off, n = r
    return buf[:off] + buf[off+n:]

sa, sb = stripped(a, ua), stripped(b, ub)
if sa == sb:
    print("PASS  除 LC_UUID 外完全一致 ✅  (size=%d, uuid_a=%s, uuid_b=%s)"
          % (len(a), a[ua[0]:ua[0]+16].hex(), b[ub[0]:ub[0]+16].hex()))
    sys.exit(0)

# 找出前几个差异位置
diffs = [i for i in range(min(len(sa), len(sb))) if sa[i] != sb[i]][:10]
print("FAIL  除 LC_UUID 外仍有 %d 处差异，前几处偏移: %s"
      % (sum(1 for i in range(min(len(sa),len(sb))) if sa[i]!=sb[i]),
         [hex(x) for x in diffs]))
sys.exit(1)
PY
