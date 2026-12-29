#!/usr/bin/env bash
# QEMU'nun kendi kaynağındaki edk2'den sessiz açılan UEFI dosyalarını derler: yazıları yoktur, uygulamanın logosu
# (acilis-logosu.bmp) ya da -fw_cfg name=opt/org.qemuaivm/logo,file=<BMP> ile verilen logo görünür.
# Linux'ta (Mac'te Docker içinde) çalışır; Debian ve Ubuntu'da gereken paketler:
#   make gcc g++ uuid-dev iasl nasm python3 git gcc-x86-64-linux-gnu gcc-aarch64-linux-gnu
# Kullanım: uefi.sh <qemu kaynak arşivi> <boş iş klasörü>   ->   <iş klasörü>/uefi.tar.xz
set -euo pipefail
betik=$(cd "$(dirname "$0")" && pwd)
arsiv=$(realpath "$1") is=$(mkdir -p "$2" && cd "$2" && pwd)
echo "baae6eac4a6dbeffaff194e23f0fe7f72514480071bb2d0f0e9b70c3b4aaded5  $arsiv" | sha256sum -c --quiet
mkdir "$is/k" "$is/uefi"
tar -xf "$arsiv" -C "$is/k" --strip-components=1 --wildcards '*/roms' '*/pc-bios/edk2-licenses.txt'
cd "$is/k/roms"
patch -d edk2 -p1 --binary -s < "$betik/edk2-acilis.patch"
cp "$betik/acilis-logosu.bmp" edk2/MdeModulePkg/Logo/Logo.bmp
# QEMU'nun tarifinde güvenli önyüklemeli aarch64 yok; öbürlerinin ayarıyla eklenir.
python3 - <<'P'
s = open("edk2-build.config").read()
b = s[s.index("[build.armvirt.aa64]"):]
b = b[:b.index("####")]
y = "\n".join(l for l in b.splitlines() if not l.startswith(("cpy2", "pad2")))
for a, c in [("armvirt.aa64]", "armvirt.aa64.secure]"), ("armvirt.silent", "armvirt.silent\n       armvirt.sb"), ("-code.fd", "-secure-code.fd")]:
    y = y.replace(a, c)
s = s.replace(b, b + y + "\n\n").replace("[pcds.nx.strict]", "[opts.armvirt.sb]\nSECURE_BOOT_ENABLE       = TRUE\n\n[pcds.nx.strict]")
open("edk2-build.config", "w").write(s)
P
make -s -C edk2/BaseTools -j"$(nproc)" > "$is/araclar.log" 2>&1
EDK2_STABLE=$(sed -n "s/^EDK2_STABLE = //p" edk2-version) EDK2_DATE=$(sed -n "s/^EDK2_DATE = //p" edk2-version)
for m in armvirt.aa64 ovmf.x86_64; do
  python3 edk2-build.py --config edk2-build.config --match $m --silent --no-logs --version-override "$EDK2_STABLE-qemuaivm" --release-date "$EDK2_DATE"
done
cd ../pc-bios
mv edk2-aarch64-code.fd edk2-aarch64-secure-code.fd edk2-aarch64-vars.fd edk2-x86_64-code.fd edk2-x86_64-secure-code.fd edk2-licenses.txt "$is/uefi/"
echo "edk2 ($EDK2_STABLE), betikler/edk2-acilis.patch ile. Uygulama logo değiştirebilen UEFI'yi bu dosyadan tanır." > "$is/uefi/edk2-logo.txt"
tar -C "$is/uefi" -cJf "$is/uefi.tar.xz" .
sha256sum "$is/uefi.tar.xz"
