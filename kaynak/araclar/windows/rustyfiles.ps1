# RustyFiles dosya yöneticisini resmî sayfasından indirip kurar. Yarım kalırsa sonraki oturumda yeniden dener.
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$ozet = 'CCF721DDE36EA1439A7E3CED134186744CE6F2509A11329C6BAA7E9617746599'
$kayit = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; $ad = 'RustyFilesKurulumu'
$f = "$env:LOCALAPPDATA\rustyfiles-Setup.exe"
if (Test-Path "$env:LOCALAPPDATA\rustyfiles\current") { Remove-ItemProperty $kayit $ad -EA 0; exit 0 }
Set-ItemProperty $kayit $ad "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
# Yavaş bağlantıda da kaldığı yerden sürsün. Sonraki sürümleri program kendisi indirir.
foreach ($i in 1..20) {
  & "$env:windir\System32\curl.exe" -sSfL -C - --speed-limit 500 --speed-time 60 -o $f 'https://github.com/gelenmedya/rustyfiles/releases/download/v1.3.5/rustyfiles-win-arm64-Setup.exe'
  if ((Test-Path $f) -and (Get-FileHash $f).Hash -eq $ozet) { break }
  if ($LASTEXITCODE -eq 0) { Remove-Item $f -EA 0 }
  Start-Sleep 10
}
if (-not (Test-Path $f) -or (Get-FileHash $f).Hash -ne $ozet) { Write-Host '   RustyFiles inmedi; sonraki oturumda yeniden denenecek.'; exit 1 }
# -Wait, kurulumun açtığı programı da beklerdi.
$s = Start-Process $f -ArgumentList '--silent' -PassThru; $h = $s.Handle
if (-not $s.WaitForExit(300000)) { exit 1 }
Remove-Item $f -EA 0; Remove-ItemProperty $kayit $ad -EA 0
exit $s.ExitCode
