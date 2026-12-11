// 复现：import 时 collect_modules 的 while 永不退出
module main;
import cases_dep;
ls_bit64 main(ls_bit64 argc, ls_bit64 argv){
    return 0;
}
