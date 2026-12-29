# Oturum açılınca, uygulamada yazıcı paylaşımı açıksa Mac'in yazıcılarını ekler.
# Mac'ten yalnız yazıcı listesi alınır; gelen metin çalıştırılmaz.
$ErrorActionPreference = 'SilentlyContinue'
try { $m = (Invoke-WebRequest 'http://10.0.2.101:631/.kur.ps1' -UseBasicParsing -TimeoutSec 8 -EA Stop).Content } catch { exit }
if ($m -is [byte[]]) { $m = [Text.Encoding]::UTF8.GetString($m) }
# Türkçe Windows, harf ayırmayan karşılaştırmada I'yı ı sayar; [A-Z] onu tanımaz.
if ($m -cnotmatch "FromBase64String\('([A-Za-z0-9+/=]*)'\)") { exit }
foreach ($s in [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Matches[1])) -split "`n" | ? { $_ }) {
  $kuyruk, $bilgi = $s -split "`t"; $ad = "$bilgi (Mac)"
  if (-not $bilgi -or (Get-Printer -Name $ad)) { continue }
  # Windows yeni yazıcıya Mac'teki adı verir; aynı adlı eski yazıcının adı ekleme bitene kadar değişir.
  $eski = [bool](Get-Printer -Name $bilgi)
  if ($eski) { Rename-Printer -Name $bilgi -NewName "$bilgi (eski)" }
  $once = @(Get-Printer | % Name)
  Add-Printer -IppURL "http://10.0.2.101:631/printers/$([Uri]::EscapeDataString($kuyruk))"
  $yeni = Get-Printer | ? Name -NotIn $once | select -First 1
  if ($yeni -and $yeni.Name -ne $ad) { Rename-Printer -Name $yeni.Name -NewName $ad }
  if ($eski) { Rename-Printer -Name "$bilgi (eski)" -NewName $bilgi }
}
