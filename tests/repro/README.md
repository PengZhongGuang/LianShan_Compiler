# tests/repro/ — 技术债最小复现（观察对象，不进 CI）

本目录存放「已知红、等触发条件升级」的最小复现，**不加入 `run_tests.sh` 自动跑列表**
（`tests/e2e/run_tests.sh` 只 glob `tests/e2e/*.ls`，本目录天然排除）。

## member_cross_module_*（债 ⑤ 第一复现）

- **复现现象**：多模块合编（`import` 结构体定义模块 + 在另一模块的函数里读该结构体单字段）
  报 `IB_ERR_BUILD_MEMBER`。
- **归因**：债 ⑤「发现 B」——合成函数 + 跨模块 `open bitGroup` 单字段读取，路径 2，不走 `build_member_addr`。
- **用法**：
  ```bash
  ./main_ls_bin3 tests/repro/member_cross_module_main.ls -o /tmp/x
  # 观察报错 / 退出码：预期 IB_ERR_BUILD_MEMBER
  ```
- **文件**：`member_cross_module_def.ls`（仅结构体定义）+ `member_cross_module_main.ls`（读取函数 + main）。
- **状态**：当前预期报错，属债 ⑤ 观察对象；等第二复现出现再升级「成员访问统一入口」专项。
