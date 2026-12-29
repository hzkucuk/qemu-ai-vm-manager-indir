#!/usr/bin/env bash
# Paketteki QEMU kendi dosyalarını bulup açılıyor mu? Kullanım: qemu-dene.sh <bin klasörü>
set -euo pipefail
b=$1
# Windows'ta yüklenemeyen DLL görünmeyen bir hata penceresi açıp bekletebilir.
surum() {
  "$1" --version & local p=$!
  for _ in $(seq 60); do kill -0 $p 2>/dev/null || { wait $p; return; }; sleep 0.5; done
  echo "Cevap yok: $1"
  if command -v powershell >/dev/null || [ -d /c/Windows ]; then
    # Hata penceresinin içindeki yazı.
    cat > pencere.ps1 <<'PS'
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr a, IntPtr b, string c, string d);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int SendMessage(IntPtr a, int m, IntPtr n, StringBuilder b);
}
'@
foreach ($p in Get-Process qemu-system-*) {
  "Pencere: $($p.MainWindowTitle)"
  $c = [IntPtr]::Zero
  while (($c = [W]::FindWindowEx($p.MainWindowHandle, $c, [NullString]::Value, [NullString]::Value)) -ne [IntPtr]::Zero) {
    $b = New-Object Text.StringBuilder 4000
    [void][W]::SendMessage($c, 13, [IntPtr]4000, $b)
    $b.ToString()
  }
}
PS
    /c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -ExecutionPolicy Bypass -File pencere.ps1 || true
  fi
  kill $p; return 1
}
# Monitör cevap veriyorsa makine kurulmuş, ekran kartı ve ağ ROM'ları bulunmuş demektir.
# Windows'taki QEMU borudan komut okuyamaz; soketle konuşulur. Kullanım: makine <mimari> <tür> <ekran> <seçenek…>
makine() {
  local mimari=$1 tur=$2 ekran=$3 kapi=$((20000 + RANDOM % 20000)) p c= satir
  shift 3
  "$b/qemu-system-$mimari" -machine "$tur" -accel tcg -cpu max -m 256 -display "$ekran" \
    -nic user,model=virtio-net-pci -device qemu-xhci "$@" -monitor "tcp:127.0.0.1:$kapi,server=on,wait=off" &
  p=$!
  for _ in $(seq 60); do
    sleep 0.5
    kill -0 $p 2>/dev/null || { echo "QEMU kapandı ($mimari, $ekran)"; exit 1; }
    if { exec 3<>"/dev/tcp/127.0.0.1/$kapi"; } 2>/dev/null; then
      printf 'info status\n' >&3
      while IFS= read -r -t 10 satir <&3; do
        c=$satir
        case $c in *"VM status"*) break ;; esac
      done
      if [ -n "${RESIM:-}" ] && [ "$ekran" != none ]; then sleep 6; resim "$RESIM/${ekran%%,*}.png"; fi
      printf 'quit\n' >&3
      break
    fi
  done
  echo "$mimari $ekran: $c"
  grep -q "VM status" <<<"$c" || { kill $p; exit 1; }
  wait $p
  exec 3>&-
}
resim() {
  mkdir -p "$RESIM"
  HEDEF=$(cygpath -w "$1") /c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -Command '
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $r = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    [System.Drawing.Graphics]::FromImage($r).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $r.Save($env:HEDEF)'
}
"$b/qemu-img" --version
for m in aarch64:virt x86_64:q35; do
  mimari=${m%:*}
  surum "$b/qemu-system-$mimari" || {
    k=$?
    # Windows eksik DLL'nin adını yazmaz.
    if command -v ldd >/dev/null; then ldd "$b/qemu-system-$mimari.exe" | grep -viE '/(windows|system32)/' || true; fi
    exit $k
  }
  makine "$mimari" "${m#*:}" none -device virtio-gpu-pci
  "$b/qemu-system-$mimari" -display help
  "$b/qemu-system-$mimari" -accel help
done
# Uygulamanın makineyi açtığı pencere; paketin simgeleri ve ayar tanımları da burada denenir.
if [ -d /c/Windows ]; then
  for e in gtk,zoom-to-fit=on sdl; do makine x86_64 q35 "$e" -vga none -device virtio-vga -audiodev none,id=ses -device usb-audio,audiodev=ses; done
fi
