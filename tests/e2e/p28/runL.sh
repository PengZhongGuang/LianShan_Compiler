#!/bin/bash
cd /Users/zihua/Desktop/LianShan_GCC
for i in $(seq 1 28); do
  f=/tmp/t28/L$i.ls; o=/tmp/t28/L$i.out; rm -f "$o"
  msg=$(./GCC_ls_bin "$f" -o "$o" 2>&1 | grep -v "ld: warning" | head -2)
  if [ -f "$o" ]; then
    out=$("$o" 2>&1); rc=$?
    echo "#$i OK run_rc=$rc out=[$out]"
  else
    echo "#$i FAIL $(echo "$msg" | head -1)"
  fi
done
