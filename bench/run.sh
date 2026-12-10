#!/bin/sh
# Time one authority check. Run from anywhere.
set -eu
cd "$(dirname "$0")/.."

echo "library,version,ns_per_op"
zig build bench -Doptimize=ReleaseFast

prefix=""
if command -v brew >/dev/null 2>&1; then
  prefix=$(brew --prefix openssl 2>/dev/null || true)
fi
if [ -z "$prefix" ] || [ ! -f "$prefix/include/openssl/x509.h" ]; then
  echo "OpenSSL headers not found" >&2
  exit 1
fi
cc -std=c11 -O3 -DNDEBUG -I"$prefix/include" -L"$prefix/lib" -Wl,-rpath,"$prefix/lib" \
  -o bench/c/check bench/c/check.c -lcrypto
./bench/c/check

(cd bench/go && go run .)

node bench/js/check.mjs

if [ ! -x bench/py/.venv/bin/python ]; then
  python3 -m venv bench/py/.venv
fi
bench/py/.venv/bin/pip install --quiet --disable-pip-version-check -r bench/py/requirements.txt
bench/py/.venv/bin/python bench/py/check.py
