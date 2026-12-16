#!/bin/sh
# OpenWrt musl kullanır; glibc'nin kabul ettiği bazı düzenli ifadeleri musl reddeder
# (ör. {m,n} üst sınırı 255). Backend'i musl ile derlenmiş ucode'da derleyerek sınar.
# Kullanım: UCODE_MUSL=/tmp/ucode-musl sh test/musl-check.sh
U=${UCODE_MUSL:-/tmp/ucode-musl}
F="$(dirname "$0")/../root/usr/share/rpcd/ucode/hx21.uc"
T=$(mktemp)
# modüller (fs/uci/ubus) derleme anında çözülemediği için import satırlarını boş tanıma çevir
sed -E 's/^import \{ ([^}]*) \} from .*$/let \1;/' "$F" > "$T"
# betiği çalıştır: sözdizimi hatası ayrıştırmada çıkar; sonraki çalışma zamanı hataları önemsiz
# (modüller boş olduğu için beklenir)
OUT=$("$U" "$T" 2>&1 </dev/null); rm -f "$T"
if echo "$OUT" | grep -q "Syntax error"; then echo "$OUT" | head -8; echo "musl: SÖZDİZİMİ HATASI"; exit 1; fi
echo "musl: ayrıştırma temiz"
