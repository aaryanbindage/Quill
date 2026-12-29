#!/bin/sh
# Runs every test normally and under both sanitizers. Fails on any LEAK line,
# sanitizer report, or non-zero exit.
cd "$(dirname "$0")/.." || exit 1
fail=0
# the tests expect default settings, whatever .qlrc the person running them has
export QUILL_RC=none
# Windows (Git Bash) has `python`, not `python3`, and no sanitizers
if command -v python3 >/dev/null 2>&1 && python3 -c "" 2>/dev/null; then PY=python3; else PY=python; fi
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) sans="" ;; *) sans=" address thread" ;; esac
for san in "" $sans; do
  for t in tests/*.ql; do
    if [ -n "$san" ]; then flag="--sanitize $san"; else flag=""; fi
    out=$(ASAN_OPTIONS=detect_leaks=0 $PY quill.py run $flag "$t" 2>&1 </dev/null); code=$?
    if [ $code -ne 0 ] || echo "$out" | grep -qE '^LEAK|ERROR: AddressSanitizer|WARNING: ThreadSanitizer'; then
      echo "FAIL $t [${san:-plain}]"; echo "$out" | head -20; fail=1
    else
      echo "pass $t [${san:-plain}]"
    fi
  done
done

# the built-in memory checker: runs everywhere, and is what Windows uses instead of AddressSanitizer
for t in tests/*.ql; do
  out=$($PY quill.py run --check "$t" 2>&1 </dev/null); code=$?
  if [ $code -ne 0 ] || echo "$out" | grep -qE '^LEAK|^quill check:'; then
    echo "FAIL $t [check]"; echo "$out" | head -20; fail=1
  else
    echo "pass $t [check]"
  fi
done
# the checker must catch a real leak, and `--sanitize address` must map to it on Windows
printf 'class Node:
    other: Node
class Main:
    static def main():
        a = new Node()
        a.other = a
' > "${TMPDIR:-/tmp}/quill_leak.ql"
if $PY quill.py run --check "${TMPDIR:-/tmp}/quill_leak.ql" 2>&1 | grep -q 'quill check: 1 heap object'; then
  echo "pass check detects a leak"
else
  echo "FAIL check detects a leak"; fail=1
fi
rm -f "${TMPDIR:-/tmp}/quill_leak.ql"

# console input: the program reads lines from standard input
out=$(printf 'hello world\r\nsecond\n' | $PY quill.py run tests/stdin/read.ql 2>&1)
if [ "$(echo "$out" | grep -c '^ok')" = 3 ] && ! echo "$out" | grep -q 'FAIL\|LEAK'; then
  echo "pass tests/stdin/read.ql"
else
  echo "FAIL tests/stdin/read.ql"; echo "$out"; fail=1
fi

# the course: every program in docs/course runs and prints what the lesson says
if $PY tests/course_check.py > "${TMPDIR:-/tmp}/quill_course.txt" 2>&1; then
  echo "pass docs/course"
else
  echo "FAIL docs/course"; cat "${TMPDIR:-/tmp}/quill_course.txt"; fail=1
fi

# compile-error tests: each file's first line is "# expect: <message fragment>"
for t in tests/errors/*.ql; do
  want=$(head -1 "$t" | sed 's/^# expect: //')
  out=$($PY quill.py emit "$t" 2>&1 >/dev/null); code=$?
  if [ $code -eq 1 ] && echo "$out" | grep -qF "$want"; then
    echo "pass $t"
  else
    echo "FAIL $t (wanted: $want)"; echo "$out" | head -3; fail=1
  fi
done

# runtime-panic tests: must exit 1 and print the expected message on stderr
for t in tests/panics/*.ql; do
  want=$(head -1 "$t" | sed 's/^# expect: //')
  out=$($PY quill.py run "$t" 2>&1 >/dev/null); code=$?
  if [ $code -eq 1 ] && echo "$out" | grep -qF "$want"; then
    echo "pass $t"
  else
    echo "FAIL $t (wanted exit 1 and: $want; got exit $code)"; echo "$out" | head -3; fail=1
  fi
done
# a project made of three packages: the output must match expected.txt
out=$($PY quill.py run tests/modules/app/src/main.ql 2>&1 | tr -d '\r')
if [ "$out" = "$(tr -d '\r' < tests/modules/app/expected.txt)" ]; then
  echo "pass tests/modules/app"
else
  echo "FAIL tests/modules/app"; echo "$out" | head -5; fail=1
fi

# namespace blocks in a brought module, `use` in all its forms: native and TypeScript output must match
out=$($PY quill.py run tests/modules/nsblock/main.ql 2>&1 | tr -d '\r')
if [ "$out" = "$(tr -d '\r' < tests/modules/nsblock/expected.txt)" ]; then
  echo "pass tests/modules/nsblock"
else
  echo "FAIL tests/modules/nsblock"; echo "$out" | head -5; fail=1
fi
if command -v node >/dev/null 2>&1; then
  out=$($PY quill.py ts tests/modules/nsblock/main.ql --run 2>&1 | tr -d '\r')
  if [ "$out" = "$(tr -d '\r' < tests/modules/nsblock/expected.txt)" ]; then
    echo "pass tests/modules/nsblock (ts)"
  else
    echo "FAIL tests/modules/nsblock (ts)"; echo "$out" | head -5; fail=1
  fi
fi

# modules under different names: the output must match expected.txt
out=$($PY quill.py run tests/modules/ns/main.ql 2>&1 | tr -d '\r')
if [ "$out" = "$(tr -d '\r' < tests/modules/ns/expected.txt)" ]; then
  echo "pass tests/modules/ns"
else
  echo "FAIL tests/modules/ns"; echo "$out" | head -5; fail=1
fi

# native code: wrap a C library and a C++ library with `quill wrap`, then use them.
# The program prints "ok"/"FAIL"/"LEAK" lines like the other tests.
export QUILL_QUIET_NATIVE=1
nat=$(mktemp -d)
native_case() {   # name, library module, program, wrap arguments...
  name=$1; lib=$2; prog=$3; shift 3
  if $PY quill.py wrap "$@" --out "$nat/$lib.ql" --yes >"$nat/$name.log" 2>&1; then
    cp "$prog" "$nat/"
    for san in "" $sans; do
      if [ "$san" = thread ]; then continue; fi        # TSan cannot link the C++ runtime reliably
      if [ -n "$san" ]; then flag="--sanitize $san"; else flag=""; fi
      out=$(ASAN_OPTIONS=detect_leaks=0 $PY quill.py run $flag "$nat/$(basename "$prog")" 2>&1); code=$?
      if [ $code -ne 0 ] || echo "$out" | grep -qE '^FAIL|^LEAK|ERROR: AddressSanitizer' || ! echo "$out" | grep -q 'no leaks'; then
        echo "FAIL tests/native/$name [${san:-plain}]"; echo "$out" | head -12; fail=1
      else
        echo "pass tests/native/$name [${san:-plain}]"
      fi
    done
  else
    echo "FAIL tests/native/$name (quill wrap)"; head -20 "$nat/$name.log"; fail=1
  fi
}
native_case c vec tests/native/main.ql tests/native/vec.h --name Vec --source tests/native/vec.c \
  --prefix vec_ --owns vec=vec_free --free-strings vec_free_string
if command -v clang++ >/dev/null 2>&1 || command -v g++ >/dev/null 2>&1; then
  native_case cpp geo tests/native/main_cpp.ql tests/native/counter.hpp --name Geo --source tests/native/counter.cpp
fi
# a `needs` dependency that contains native code must be refused
out=$(cd tests/native/refused/app && $PY ../../../../quill.py run src/main.ql 2>&1); code=$?
if [ $code -eq 1 ] && echo "$out" | grep -qF 'contains native (C/C++) code'; then
  echo "pass tests/native/refused"
else
  echo "FAIL tests/native/refused (got exit $code)"; echo "$out" | head -3; fail=1
fi
# wrapping needs an explicit acknowledgement of the caveats
if $PY quill.py wrap tests/native/vec.h --out "$nat/x.ql" </dev/null >/dev/null 2>&1; then
  echo "FAIL tests/native/acknowledge (wrapped without --yes)"; fail=1
else
  echo "pass tests/native/acknowledge"
fi
# "Under the hood" runs and explains a native program
if $PY quill.py hood "$nat/main.ql" --only classes,native --no-build 2>&1 | grep -q 'VecRaw.vec_push'; then
  echo "pass tests/native/hood"
else
  echo "FAIL tests/native/hood"; fail=1
fi
rm -rf "$nat"

# bare metal: every test program booted as an x86_64 kernel in QEMU (needs ld.lld and
# qemu-system-x86_64; skipped without them). console.ql reads to end of input, which a
# serial line does not have, so it is left out.
if command -v qemu-system-x86_64 >/dev/null 2>&1 && $PY -c "import quill, sys; sys.exit(0 if quill.find_lld() else 1)"; then
  for t in tests/*.ql tests/bare/*.ql; do
    case "$t" in tests/console.ql) continue ;; esac
    out=$($PY quill.py boot "$t" 2>&1 </dev/null); code=$?
    if [ $code -ne 0 ] || echo "$out" | grep -qE '^FAIL|^LEAK|CPU exception'; then
      echo "FAIL $t [bare]"; echo "$out" | head -20; fail=1
    else
      echo "pass $t [bare]"
    fi
  done
  out=$($PY quill.py boot --check tests/refcount.ql 2>&1 </dev/null); code=$?
  if [ $code -eq 0 ] && ! echo "$out" | grep -qE '^FAIL|quill check:'; then echo "pass tests/refcount.ql [bare check]"; else echo "FAIL tests/refcount.ql [bare check]"; echo "$out" | tail -5; fail=1; fi
  # the kernel's exit code reaches the host: an uncaught exception exits 1, a CPU fault 3
  printf 'class Main:\n    static def main():\n        throw new Error("boom")\n' > "${TMPDIR:-/tmp}/quill_bare_exc.ql"
  out=$($PY quill.py boot "${TMPDIR:-/tmp}/quill_bare_exc.ql" 2>&1 </dev/null); code=$?
  if [ $code -eq 1 ] && echo "$out" | grep -q 'uncaught exception: boom'; then echo "pass bare uncaught exception"; else echo "FAIL bare uncaught exception (exit $code)"; fail=1; fi
  printf 'bring unsafe\nclass Main:\n    static def main():\n        Mem.write64(8, 1)\n' > "${TMPDIR:-/tmp}/quill_bare_null.ql"
  out=$($PY quill.py boot "${TMPDIR:-/tmp}/quill_bare_null.ql" 2>&1 </dev/null); code=$?
  if [ $code -eq 3 ] && echo "$out" | grep -q 'page fault.*null pointer'; then echo "pass bare null pointer fault"; else echo "FAIL bare null pointer fault (exit $code)"; echo "$out" | tail -3; fail=1; fi
  rm -f "${TMPDIR:-/tmp}/quill_bare_exc.ql" "${TMPDIR:-/tmp}/quill_bare_null.ql"
  out=$(printf 'echo hi there\nfib 50\nhalt\n' | $PY quill.py boot examples/kernel/main.ql 2>&1 | tr -d '\r')
  if echo "$out" | grep -q 'quill> hi there' && echo "$out" | grep -q 'fib(50) = 12586269025' && echo "$out" | grep -q 'bye'; then
    echo "pass examples/kernel [bare shell]"
  else
    echo "FAIL examples/kernel [bare shell]"; echo "$out" | tail -8; fail=1
  fi
else
  echo "skip bare metal (needs qemu-system-x86_64 and ld.lld)"
fi

# cross compiling: Quill needs a 64-bit target
if $PY quill.py build --target i686-linux-gnu tests/std.ql -o "${TMPDIR:-/tmp}/quill_x32" 2>&1 | grep -q 'needs a 64-bit CPU'; then
  echo "pass cross rejects 32-bit targets"
else
  echo "FAIL cross rejects 32-bit targets"; fail=1
fi
# with zig, build for other systems and check the file format of each result
if command -v zig >/dev/null 2>&1; then
  xd=$(mktemp -d)
  for spec in "aarch64-linux-gnu:ELF:b7" "x86_64-linux-musl:ELF:3e" "riscv64-linux-musl:ELF:f3" "x86_64-windows-gnu:PE:8664" "aarch64-windows-gnu:PE:aa64"; do
    triple=${spec%%:*}; rest=${spec#*:}; kind=${rest%%:*}; machine=${rest#*:}
    if $PY quill.py build --target "$triple" tests/std.ql -o "$xd/$triple" >"$xd/log" 2>&1 &&
       $PY - "$xd/$triple" "$kind" "$machine" <<'PYEOF'
import os, struct, sys
path, kind, machine = sys.argv[1:]
path = path + ".exe" if kind == "PE" else path
b = open(path, "rb").read()
if kind == "ELF":
    ok = b[:4] == b"\x7fELF" and b[4] == 2 and struct.unpack_from("<H", b, 18)[0] == int(machine, 16)
else:
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    ok = b[:2] == b"MZ" and b[pe:pe + 4] == b"PE\0\0" and struct.unpack_from("<H", b, pe + 4)[0] == int(machine, 16)
sys.exit(0 if ok else 1)
PYEOF
    then echo "pass cross $triple"; else echo "FAIL cross $triple"; tail -5 "$xd/log"; fail=1; fi
  done
  rm -rf "$xd"
else
  echo "skip cross builds for other systems (needs zig)"
fi

# package manager unit tests (they build real git repositories in a temp folder)
if command -v git >/dev/null 2>&1; then
  if $PY -m unittest discover -s tests/pkg >/tmp/quill_pkg_tests.txt 2>&1; then
    echo "pass tests/pkg"
  else
    echo "FAIL tests/pkg"; tail -20 /tmp/quill_pkg_tests.txt; fail=1
  fi
fi

# the TypeScript target: every test program must print the same through `quill ts --run`
if command -v node >/dev/null 2>&1; then
  if $PY tests/ts_check.py > "${TMPDIR:-/tmp}/quill_ts.txt" 2>&1; then
    echo "pass ts target ($(tail -1 "${TMPDIR:-/tmp}/quill_ts.txt"))"
  else
    echo "FAIL ts target"; cat "${TMPDIR:-/tmp}/quill_ts.txt"; fail=1
  fi
  if (cd packages/next-quill && node scripts/test.js) > "${TMPDIR:-/tmp}/quill_next.txt" 2>&1; then
    echo "pass packages/next-quill"
  else
    echo "FAIL packages/next-quill"; cat "${TMPDIR:-/tmp}/quill_next.txt"; fail=1
  fi
  if (cd packages/vite-plugin-quill && node scripts/test.js) > "${TMPDIR:-/tmp}/quill_vite.txt" 2>&1; then
    echo "pass packages/vite-plugin-quill"
  else
    echo "FAIL packages/vite-plugin-quill"; cat "${TMPDIR:-/tmp}/quill_vite.txt"; fail=1
  fi
else
  echo "skip ts target (needs node)"
fi
exit $fail
