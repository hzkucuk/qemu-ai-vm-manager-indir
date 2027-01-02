#!/usr/bin/env bash
# MSYS2'deki QEMU'yu, MSYS2'siz de çalışan tek klasöre toplar (Intel ve AMD için UCRT64, ARM için CLANGARM64 kabuğunda çalışır).
# Kullanım: qemu-paketle-windows.sh <boş çıkış klasörü>
set -euo pipefail
cikis=$(mkdir -p "$1" && cd "$1" && pwd)
gecici=$(mktemp -d)
on=$MINGW_PREFIX
mimari=$MSYSTEM_CARCH
surum=$("$on/bin/qemu-img.exe" --version | sed -n 's/.*version \([0-9.]*[0-9]\).*/\1/p')
kok=$cikis/qemu-$surum
mkdir "$kok"
mkdir -p "$kok/bin" "$kok/share/qemu" "$kok/lib" "$kok/lisanslar"

cp "$on"/bin/qemu-{system-aarch64,system-x86_64,img}.exe "$kok/bin/"
# QEMU'nun ayrı duran parçaları (ses, ekran) varsa. Alttaki plugins klasörü QEMU geliştiricileri içindir, girmez.
mkdir -p "$kok/lib/qemu"
find "$on/lib/qemu" -maxdepth 1 -name '*.dll' -exec cp -t "$kok/lib/qemu/" {} + || true
# GTK penceresinin simgeleri ve ayar tanımları.
cp -r "$on/lib/gdk-pixbuf-2.0" "$kok/lib/"
mkdir -p "$kok/share/glib-2.0/schemas"
cp "$on/share/glib-2.0/schemas/gschemas.compiled" "$kok/share/glib-2.0/schemas/"

# Kullanılan bütün DLL'ler: her dosyanın istediği adlar kendi içinden okunur, bulunanlar da aynı yoldan geçer.
: > "$gecici/dll.txt"
# SDL2.dll, SDL3.dll'i çalışırken açar; içe aktarma tablosunda görünmez.
cp "$on/bin/SDL3.dll" "$kok/bin/"
echo "$on/bin/SDL3.dll" >> "$gecici/dll.txt"
mapfile -t sira < <(find "$kok" \( -name '*.exe' -o -name '*.dll' \))
while [ ${#sira[@]} -gt 0 ]; do
  yeni=()
  while read -r ad; do
    if [ -f "$on/bin/$ad" ] && [ ! -f "$kok/bin/$ad" ]; then
      cp "$on/bin/$ad" "$kok/bin/"
      echo "$on/bin/$ad" >> "$gecici/dll.txt"
      yeni+=("$kok/bin/$ad")
    elif [ ! -f "$kok/bin/$ad" ] && [ ! -f "/c/Windows/System32/$ad" ] && [[ "$ad" != api-ms-* ]]; then
      echo "Bulunamadı: $ad"
      echo "$ad" >> "$gecici/eksik.txt"
    fi
  done < <("$on/bin/llvm-objdump.exe" -p "${sira[@]}" | sed -n 's/^[[:space:]]*DLL Name: //p' | tr -d '\r' | sort -u)
  sira=("${yeni[@]}")
done
echo "$(wc -l < "$gecici/dll.txt") DLL"
# Tek eksik DLL ile QEMU hiç açılmaz.
if [ -s "$gecici/eksik.txt" ]; then exit 1; fi

# Yalnız iki işlemci türünün gerektirdiği dosyalar.
(cd "$on/share/qemu" && find . -type f \( -name 'edk2-aarch64-*' -o -name 'edk2-arm-*' -o -name 'edk2-x86_64-*' -o -name 'edk2-i386-*' \
  -o -name 'edk2-licenses.txt' -o -name 'bios*' -o -name 'vgabios*' -o -name 'efi-*.rom' -o -name 'pxe-*.rom' -o -name 'kvmvapic.bin' \
  -o -name 'linuxboot*' -o -name 'multiboot*' -o -name 'pvh.bin' -o -name 'qboot.rom' -o -path '*/keymaps/*' \) -print0 |
  xargs -0 cp --parents -t "$kok/share/qemu/")

# Yazısız açılan, logosu uygulamadan değişen UEFI (betikler/uefi.sh); QEMU'nunkilerin yerine geçer.
uefi=https://github.com/hzkucuk/qemu-ai-vm-manager-indir/releases/download/qemu/uefi-2.tar.xz
curl -fsSL "$uefi" -o "$gecici/uefi.tar.xz"
echo "d3c592e40803b0dc55df5f0ad6b0c8d2294bf6b6607536a5aaac4af5a15a0add  $gecici/uefi.tar.xz" | sha256sum -c --quiet
tar -xJf "$gecici/uefi.tar.xz" -C "$kok/share/qemu" --no-same-owner

# Lisans metinleri ve her parçanın kaynağı.
{ cat "$gecici/dll.txt"; echo "$on/bin/qemu-img.exe"; echo "$on/bin/qemu-system-x86_64.exe"; } | xargs pacman -Qqo | sort -u > "$gecici/paket.txt"
{
  echo "Bu paketteki programlar ve kaynak kodları"; echo
  echo "UEFI (edk2, BSD-2-Clause-Patent), QEMU'nun kaynağından betikler/edk2-acilis.patch ile: $uefi"
  while read -r p; do
    pacman -Qi "$p" | awk -F' : ' '/^(Name|Version|Licenses|URL) /{printf "%s  ", $2} END {print ""}'
    l=$on/share/licenses/${p#"$MINGW_PACKAGE_PREFIX"-}
    if [ -d "$l" ]; then cp -r "$l" "$kok/lisanslar/"; fi
  done < "$gecici/paket.txt"
  echo; echo "Kaynak paketleri: https://repo.msys2.org/mingw/sources/"
  echo "Derleme tarifleri: https://github.com/msys2/MINGW-packages"
} > "$kok/KAYNAKLAR.txt"
# Sembolik bağ Windows'ta yetki ister; dosyanın kendisi girsin.
tar -C "$kok" -chzf "$cikis/qemu-$surum-windows-$mimari.tar.gz" .
ls -l "$cikis"
