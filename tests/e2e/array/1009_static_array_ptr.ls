// 测试：静态数组的指针支持与传参
// 期望退出码：55
//
// 覆盖：
//   - 数组名赋给指针（T *p = arr）
//   - 数组作为函数实参（各元素宽度 8/4/2/1）
//   - 函数内写穿（传地址不是拷贝）
//   - 指针算术 arr + i 按 sizeof(T) 缩放
//   - 全局数组传参

module main;

extern ls_void ls_print_int:(ls_bit64)x;
extern ls_bit64 ls_arena_init:(ls_bit64)size;

ls_bit64 g64[3];

ls_bit64 sum64:(ls_bit64*)p,(ls_bit64)n{
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < n; i = i + 1; ;) { s = s + p[i]; };
    return s;
}
ls_bit64 sum32:(ls_bit32*)p,(ls_bit64)n{
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < n; i = i + 1; ;) { s = s + p[i]; };
    return s;
}
ls_bit64 sum16:(ls_bit16*)p,(ls_bit64)n{
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < n; i = i + 1; ;) { s = s + p[i]; };
    return s;
}
ls_bit64 sum8:(ls_bit8*)p,(ls_bit64)n{
    ls_bit64 s = 0;
    ls_bit64 i = 0;
    loop (; i < n; i = i + 1; ;) { s = s + p[i]; };
    return s;
}
ls_void fill8:(ls_bit8*)p,(ls_bit64)n,(ls_bit8)v{
    ls_bit64 i = 0;
    loop (; i < n; i = i + 1; ;) { p[i] = v; };
}

ls_bit64 main:(){
    ls_arena_init:8388608;
    ls_bit64 ok = 1;

    // ---- 1. 数组名不再能赋给指针（2026-11-28 定：一个地址不能有两个指针）----
    //   原写法 `ls_bit64 *p = a64;` 已按 A-01 规则禁止（编译报错），
    //   等价行为改用 &arr[i] 取元素地址验证。
    ls_bit64 a64[4];
    a64[0]=10; a64[1]=20; a64[2]=30; a64[3]=40;
    {
        ls_bit64 *p = &a64[0];
        or (p[1] == 20) { } or (1) { ok = 0; };
        or (p[3] == 40) { } or (1) { ok = 0; };
    }

    // ---- 2. 各宽度传参 ----
    or ((sum64:a64,4) == 100) { } or (1) { ok = 0; };

    ls_bit32 a32[3];
    a32[0]=1000; a32[1]=2000; a32[2]=3000;
    or ((sum32:a32,3) == 6000) { } or (1) { ok = 0; };
    or (a32[1] == 2000) { } or (1) { ok = 0; };     // 未被写坏

    ls_bit16 a16[3];
    a16[0]=100; a16[1]=200; a16[2]=300;
    or ((sum16:a16,3) == 600) { } or (1) { ok = 0; };
    or (a16[2] == 300) { } or (1) { ok = 0; };

    ls_bit8 a8[5];
    {
        ls_bit64 i = 0;
        loop (; i < 5; i = i + 1; ;) { a8[i] = 1; };
    }
    or ((sum8:a8,5) == 5) { } or (1) { ok = 0; };

    // ---- 3. 函数内写穿 ----
    fill8:a8,5,3;
    or (a8[0] == 3) { } or (1) { ok = 0; };
    or (a8[4] == 3) { } or (1) { ok = 0; };
    or ((sum8:a8,5) == 15) { } or (1) { ok = 0; };

    // ---- 4. 指针算术按元素宽度缩放 ----
    {
        ls_bit64 *q = &a64[2];          // 应为 &a64[2]，即 30（a64+2 已禁止）
        or (q[0] == 30) { } or (1) { ok = 0; };
        or (q[1] == 40) { } or (1) { ok = 0; };
    }

    // ---- 4b. &arr[i] 取元素地址 ----
    {
        ls_bit64 *r = &a64[2];          // 等价 a64 + 2
        or (r[0] == 30) { } or (1) { ok = 0; };
        or (r[1] == 40) { } or (1) { ok = 0; };
    }
    {
        ls_bit16 *r16 = &a16[1];
        or (r16[0] == 200) { } or (1) { ok = 0; };
        or (r16[1] == 300) { } or (1) { ok = 0; };
    }

    // ---- 5. 全局数组传参 ----
    g64[0]=7; g64[1]=8; g64[2]=9;
    or ((sum64:g64,3) == 24) { } or (1) { ok = 0; };

    or (ok == 1) { return 55; } or (1) { return 0; };
}
