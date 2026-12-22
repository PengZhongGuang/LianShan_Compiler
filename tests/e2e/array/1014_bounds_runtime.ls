// 测试：定长数组运行期下标越界（A-10，2026-11-28 定）
// 期望退出码：134
//
// 覆盖：
//   - 合法下标正常读（不误杀）
//   - 变量下标越界 → 运行期 abort（SIGABRT = 134），不读到垃圾
//   - 全局数组同样检查
//
// 说明：静态能判的越界（字面量/常量）由 sema 拦下报「越界」，
//       这里专门验证运行期兜底。越界前的合法访问会先执行完。

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 g[4];

ls_bit64 main:(){
    ls_arena_init:8388608;

    ls_bit64 arr[5];
    ls_bit64 i = 0;
    loop (i = 0; i < 5; i = i + 1; ;) { arr[i] = i * 10; };

    // 合法边界：最后一个元素
    or (arr[4] == 40) { } or (1) { return 1; };

    // 变量下标但在范围内
    ls_bit64 k = 2;
    or (arr[k] == 20) { } or (1) { return 2; };

    // 全局数组合法访问
    g[3] = 7;
    or (g[3] == 7) { } or (1) { return 3; };

    // 越界：到这里必须 abort（exit 134），不会走到下面
    ls_bit64 bad = 5;
    ls_print_int:arr[bad];
    return 42;
}
