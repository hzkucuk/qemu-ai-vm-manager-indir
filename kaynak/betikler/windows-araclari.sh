#!/bin/zsh
# Windows araçları CD'sini toplar. Kullanım: windows-araclari.sh <sürüm> <parça klasörü> <virtio sürücü klasörü> <çıkış.iso>
# Parça klasörü (depoya girmez): viogpu3d-arm64x-signed.zip, neptune_umd_arm64.dll, mesazink-x64.dll, mesazink-onkapi-x64.dll, vdagent.exe, vdservice.exe, lisanslar/
# Sürücü klasörü: uygulamanın virtio-win'den indirdikleri (NetKVM, vioserial, viogpudo, lisans).
set -eu
kok=${0:A:h}/.. surum=$1 parca=${2:a} surucu=${3:a} cikis=${4:a}
k=$(mktemp -d); trap 'rm -rf $k' EXIT
(cd $parca && shasum -a 256 -c) <<'S'
723131a1d0a8b7f01037b7efe3b6ac7b90f034734460885fba0edd7d8c75425f  viogpu3d-arm64x-signed.zip
98cc990b7348bb4547d974edb2aa49b9769ec03b95c805b61b7e27a992a036fc  mesazink-x64.dll
4bf67cb77cbd28d596d2c387d550b150530c4e749d13f87523f023cd9d9b749d  mesazink-onkapi-x64.dll
S
cp $kok/araclar/windows/* $kok/cekirdek/src/windows/ekran.{cmd,cs} $kok/cekirdek/src/pencereler/pencereler.cs $k/
mkdir -p $k/{surucu,opengl,pano}
cp -R $surucu/{NetKVM,vioserial,viogpudo} $k/surucu/
unzip -qj $parca/viogpu3d-arm64x-signed.zip -d $k/viogpu3d
cp $parca/neptune_umd_arm64.dll $k/
cp $parca/mesazink-{x64,onkapi-x64}.dll $k/opengl/
cp $parca/{vdagent,vdservice}.exe $k/pano/
cp -R $parca/lisanslar $k/lisanslar; cp $surucu/lisans/* $k/lisanslar/
print -n $surum > $k/surum.txt
rm -f $cikis
hdiutil makehybrid -quiet -iso -joliet -udf -default-volume-name QEMUARACLARI -o $cikis $k
shasum -a 256 $cikis; du -h $cikis
