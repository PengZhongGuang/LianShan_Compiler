#!/usr/bin/env python3
"""自举收敛判定：bin2 与 bin3 除 LC_UUID（16 字节）外应逐字节一致。

macOS 链接器每次链接都会随机生成 LC_UUID，所以这是唯一允许的差异。
"""
import sys

def norm(path):
    d = bytearray(open(path, 'rb').read())
    if len(d) > 1064:
        d[1048:1064] = b'\0' * 16   # LC_UUID 载荷
    return d

def main():
    a_path, b_path = sys.argv[1], sys.argv[2]
    a, b = norm(a_path), norm(b_path)

    if len(a) != len(b):
        print(f"  ❌ 大小不同：{len(a)} vs {len(b)}")
        return 1

    diff = sum(1 for x, y in zip(a, b) if x != y)
    if diff == 0:
        print(f"  ✅ 去掉 LC_UUID 后逐字节一致（{len(a)} 字节，自举收敛）")
        return 0
    print(f"  ❌ 除 UUID 外仍有 {diff} 字节差异")
    return 1

if __name__ == '__main__':
    sys.exit(main())
