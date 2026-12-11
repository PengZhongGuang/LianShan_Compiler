// tests/repro/member_cross_module_main.ls — 债 ⑤ 第一复现（跨模块单字段读取）
// import 上面的 def；在一个函数里读 Probe* 的字段，再由 main 调用。
// 预期：多模块合编报 IB_ERR_BUILD_MEMBER（债 ⑤ 观察对象，不进 CI）。
module member_cross_module_main;

import member_cross_module_def;

ls_bit64 probe_cap(Probe *p){
    return p.cap;
}

ls_bit64 main(){
    ls_bit64 blk[2];
    Probe *p = blk;
    p.cap = 7;
    return probe_cap(p);
}
