// 301_module_multi_file — 多文件 = 一个逻辑模块（module §1.2.5）
//
// 约定（S1）：多个文件都写 `module mf;`，import 方只写 `import mf;`，
//   编译器按 `mf_*.ls` 把它们全部找到并合并成一个逻辑模块。
//
// 验证点：
//   1) mf_part1.ls / mf_part2.ls 都写 `module mf;` → 自动合并
//   2) 合并后符号前缀统一是 _mf_*（S2）
//   3) 分部文件之间互相调用私有函数 helper() 无需 open（S3：模块内全可见）
// 期望退出码：15（half1() = helper() = 5；half2() = helper()*2 = 10）

module main;

import mf;

ls_bit64 main:(){
    return (half1:) + half2:;
}
