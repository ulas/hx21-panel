#!/bin/sh
# Tüm testler: backend API + tarayıcı (iki adres) + erişilebilirlik + kurulum/kaldırma (busybox)
set -e
H="$(cd "$(dirname "$0")" && pwd)"
(cd "$H/../web" && npx vite build >/dev/null)
[ -x "${UCODE_MUSL:-/tmp/ucode-musl}" ] && sh "$H/musl-check.sh"
sh "$H/up.sh" >/dev/null && python3 -I "$H/api_test.py" | tail -1
sh "$H/up.sh" >/dev/null && python3 -I "$H/api_test2.py" | tail -1
sh "$H/up.sh" >/dev/null && python3 "$H/e2e.py" /tmp/shots | tail -1
sh "$H/up.sh" >/dev/null && HX21_BASE=http://127.0.0.1:8080/hx21/ python3 "$H/e2e.py" /tmp/shots2 | tail -1
sh "$H/update-docs.sh" >/dev/null && echo "README görüntüleri yenilendi"
