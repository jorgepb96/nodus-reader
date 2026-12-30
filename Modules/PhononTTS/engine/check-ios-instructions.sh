#!/bin/bash
# Fail if an iOS static library contains instructions an A12 cannot run (illegal instruction),
# other than in the routines that ask the CPU first: xn's `sdot` kernels, called only when
# `xn::quantized::neon::dotprod()` says so. The FP16/FCMA routines of gemm and half, which an
# A10 lacks, are chosen the same way and pass because an A12 has them.
# Usage: check-ios-instructions.sh libptts_ffi.a
set -euo pipefail
CHECKED_AT_RUN_TIME='neon..Sdot|with_sdot|run_sdot'
OBJDUMP="$(xcrun -f llvm-objdump)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
"$OBJDUMP" -d --no-show-raw-insn --mcpu=apple-a12 "$1" > "$WORK/a12"
"$OBJDUMP" -d --no-show-raw-insn "$1" > "$WORK/any"
# Both listings have the same lines; an instruction only the second one knows is too new.
LC_ALL=C awk -v allowed="$CHECKED_AT_RUN_TIME" -v other="$WORK/any" '
  { if ((getline any < other) <= 0) { print "error: listings differ" > "/dev/stderr"; bad = 1; exit 1 } }
  any ~ /^[0-9a-f]+ <.*>:$/ { name = any; next }
  /<unknown>/ && any !~ /<unknown>/ && name !~ allowed { count[name]++; total++ }
  END {
    if (bad) exit 1
    for (n in count) print "  " count[n] " in " n > "/dev/stderr"
    if (total) { print "error: " total " instructions need a chip newer than the A12" > "/dev/stderr"; exit 1 }
    print "ok: nothing needs a chip newer than the A12"
  }' "$WORK/a12"
