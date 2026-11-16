# 自举起点 `unkC` 的恢复与重建

> 本文件锁定自举起点 `./unkC` 的身份。`unkC` **不入库**，
> 丢失后按本文件重建，严禁「随便找个二进制顶上」。

## 当前起点身份

| 项 | 值 |
|---|---|
| 文件名 | `unknown_Compiler/unkC` |
| 大小 | **1153568 字节** |
| sha256 | **`1f802e9ef702015aee7bd3d7a26ade8e4dd0dd472dc524665e14627d2bea2beb`** |
| 性质 | **真不动点**（编 `main.ls` 得自身同 sha，`make self` 幂等） |

`unknown_Compiler/build/unkC3` 与 `unkC` 除 LC_UUID 外逐字节一致
（`make bin3` 每次链接 LC_UUID 不同，属正常）。

## 真不动点判据

```
./unkC       (1153568)  编 src/main.ls → unkC_new  (1153568)
unkC_new     (1153568)  编 src/main.ls → unkC_new2 (1153568)
cmp(unkC_new2, unkC_new3) PASS  →  1153568 是真不动点
```

`make self` 自动跑 3 层 + `cmp(unkC_new2, unkC_new3)`，PASS 后覆盖 `./unkC` = `unkC_new2`（幂等）。

**为什么是 3 层而不是 2 层**：起点可能是「不动点前一层」。
此时 `p1 ≠ p2` 是**预期**的，不能拿 `cmp(p1,p2)` 当判据；
真正的判据是 `cmp(p2,p3)` —— 从第 2 层起必须收敛。

## 重建命令

```bash
cd /Users/zihua/Desktop/unknown_Compiler

# 1. 确认当前没有 unkC
ls -l unkC 2>/dev/null && echo "已存在，先 mv 走" && exit 1

# 2. 从备份恢复（若有）
#    cp <备份路径>/unkC.bak ./unkC && chmod 700 ./unkC

# 3. 验证 sha256 与上表一致（不一致 = 起点不对，停下）
shasum -a 256 unkC
# 期望 1f802e9ef702015aee7bd3d7a26ade8e4dd0dd472dc524665e14627d2bea2beb

# 4. 复验不动点
make self    # 3 层 cmp(p2,p3) PASS，幂等
make bin3    # 发布产物 build/unkC3
bash tests/smoke.sh
bash tests/run_case.sh
```

## 产物身份对照

| 产物 | 位置 | 大小 | 性质 |
|---|---|---|---|
| 自举起点 | `./unkC` | 1153568 | 自实现（真不动点） |
| 发布产物 | `./unkC3` / `build/unkC3` | 1153568 | `make bin3` 部署产物 |

> **注**：`unkC` 与 `unkC3` 整文件 sha 不同是正常的（LC_UUID 每次链接不同），
> 比较必须用 `scripts/cmp_exe_ignore_uuid.sh`。

## 历史

本项目的源码源自 `QingHeTian_CC 1.0/Lian Shan Compiler/`（2026-11-15 独立成项目）。
历史构建事故、三侧协作记录见 `docs/history/`。
