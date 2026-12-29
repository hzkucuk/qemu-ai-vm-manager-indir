#!/bin/zsh
# Mac için 3B destekli QEMU'yu kaynaktan derler ve tek klasöre toplar.
# Kullanım: qemu-3b-mac.sh <boş çalışma klasörü>   ->   <klasör>/paket/qemu-<sürüm>
# Gerekenler: Xcode (Metal için), brew install cmake glib pixman libslirp gnutls capstone dtc jpeg-turbo libpng libusb usbredir libssh zstd pkgconf swtpm
set -eu
BETIK=${0:A:h} S=${1:a}
mkdir -p $S && cd $S
export PATH=$S/arac/bin:/opt/homebrew/bin:$PATH K=$S/kur
export PKG_CONFIG_PATH=$K/lib/pkgconfig:$K/share/pkgconfig

python3 -m venv arac && arac/bin/pip -q install meson==1.13.1 ninja pyyaml mako

indir() {   # adres, sha256
  local f=${1:t}
  [ -f $f ] || curl -fL --retry 3 -o $f $1
  echo "$2  $f" | shasum -a 256 -c
}
indir https://download.qemu.org/qemu-11.2.0.tar.xz baae6eac4a6dbeffaff194e23f0fe7f72514480071bb2d0f0e9b70c3b4aaded5 &
q=$!
# Windows kurulum dosyalarını açar (tek tıkla kurulum).
indir https://wimlib.net/downloads/wimlib-1.14.5.tar.gz 84221a3abd5b91228f15f8e6065c335a336237b5738197b75bf419eea561a194
# ANGLE (OpenGL ES -> Metal): derlenmiş hâli Electron'un resmî paketinde.
indir https://github.com/electron/electron/releases/download/v43.8.13/electron-v43.8.13-darwin-arm64.zip 82ed76b2e3e1c8c670e135e081aa6e3b72015e72b3829cc88427c272e5489d5e &
e=$!
# DXMT (Windows'un Direct3D 11'i -> Metal): derlenmiş ve imzalı hâli UTM'nin resmî paketinde. Kaynağı utmapp/dxmt 1fe2e752.
indir https://github.com/utmapp/UTM/releases/download/v5.0.9-2/UTM.dmg 1a76ddcf61ab424a5ae1d1b68a16a9b2e84b748716afce905ee77740d8e86127
wait $q; wait $e

depo() {   # adres, commit, klasör
  [ -d $3/.git ] && return
  git init -q $3 && git -C $3 fetch -q --depth 1 $1 $2 && git -C $3 checkout -q FETCH_HEAD
}
depo https://github.com/anholt/libepoxy.git d1f952c4565c389d82fd1657153e84e050f35b27 epoxy
# UTM'nin dalı: Windows'un Direct3D çağrılarını (Neptune) da taşır. Yama: içeriği sonradan gelen "değişmez" kaynaklar.
depo https://github.com/utmapp/virglrenderer.git dd0652b13e589c4c124ea79123a3adcd85173f4f virgl
[ -f virgl/.yamali ] || { git -C virgl apply $BETIK/virglrenderer-3b-mac.patch && touch virgl/.yamali; }
(cd virgl && $S/arac/bin/meson subprojects download directx-native)
depo https://github.com/utmapp/dxmt.git 1fe2e752c98207518a99c9322482f63ebb9f0232 dxmt
# Windows'un OpenGL'i: konuktaki Mesa Vulkan'a, virglrenderer (Venus) buraya, MoltenVK Metal'e çevirir. UTM'nin dalları.
# Yamalar: Metal'in kendi yapamadığı geometri gölgelendiricisinin eksikleri ve OpenGL'in istediği derinlik ayarları.
depo https://github.com/utmapp/MoltenVK.git b5680e33d7dca891667adea0b4c35ffe905d1a66 moltenvk
depo https://github.com/utmapp/SPIRV-Cross.git 84173e8d2ba913b65276062d90e8c19dcbc0136d spirv-cross
depo https://github.com/KhronosGroup/Vulkan-Headers.git 6aefb8eb95c8e170d0805fd0f2d02832ec1e099a vulkan-headers
depo https://github.com/USCiLab/cereal.git a56bad8bbb770ee266e930c95d37fff2a5be7fea cereal
for d in moltenvk spirv-cross; do [ -f $d/.yamali ] || { git -C $d apply $BETIK/$d-3b-mac.patch && touch $d/.yamali; }; done
depo https://gitlab.freedesktop.org/spice/spice-protocol.git 499cc8326a672e9e5747efc017319b19e1594b42 spice

mkdir -p $K/lib $K/include
unzip -oqj electron-*.zip '*/libEGL.dylib' '*/libGLESv2.dylib' -d $K/lib
if [ ! -f $K/lib/libdxmt-native.dylib ]; then
  mkdir -p utm && hdiutil attach -nobrowse -readonly -mountpoint $S/utm UTM.dmg >/dev/null
  codesign --verify --strict utm/UTM.app && cp -L utm/UTM.app/Contents/Frameworks/dxmt-native.framework/dxmt-native $K/lib/libdxmt-native.dylib
  hdiutil detach $S/utm >/dev/null
  # Kendi adı kalırsa paketleyici onu dışarıdan bir kitaplık sanır.
  install_name_tool -id @rpath/libdxmt-native.dylib $K/lib/libdxmt-native.dylib
fi
for b in EGL/egl.h EGL/eglext.h EGL/eglplatform.h KHR/khrplatform.h; do
  mkdir -p $K/include/${b:h} && [ -f $K/include/$b ] || curl -fsL -o $K/include/$b https://raw.githubusercontent.com/KhronosGroup/EGL-Registry/main/api/$b
done

# Ekran kitaplıkları, epoxy'nin yanından yüklensin.
sed -i '' -E 's|(#define (EGL\|GLES2)_LIB ")(lib[A-Za-z0-9]+\.dylib")|\1@loader_path/\3|' epoxy/src/dispatch_common.c
kur() { local d=$1; shift; [ -f $d/b/build.ninja ] || meson setup $d/b $d --prefix=$K --libdir=lib --buildtype=release "$@"; ninja -C $d/b install; }
kur epoxy -Degl=yes -Dx11=false -Dglx=no -Dtests=false -Dc_args="-I$K/include"
kur virgl -Dplatforms=egl -Dvenus=true -Dneptune=true -Dtests=false --wrap-mode=nodownload -Dc_args="-I$K/include"
kur spice
# DirectX 12 seçeneği (d3dmetal-ekle.sh): Apple'ın parçası yalnız x86_64'tür, çizim sunucusunun o dili de gerekir.
X=$S/kur-x86
cat > x86.ini <<'M'
[binaries]
c = ['clang', '-arch', 'x86_64']
cpp = ['clang++', '-arch', 'x86_64']
objc = ['clang', '-arch', 'x86_64']
ar = 'ar'
strip = 'strip'
pkg-config = 'pkg-config'
[host_machine]
system = 'darwin'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'
M
[ -f epoxy-x86/build.ninja ] || meson setup epoxy-x86 epoxy --cross-file x86.ini --prefix=$X --libdir=lib --buildtype=release -Degl=yes -Dx11=false -Dglx=no -Dtests=false -Dc_args="-I$K/include"
ninja -C epoxy-x86 install
[ -f virgl-x86/build.ninja ] || PKG_CONFIG_PATH=$X/lib/pkgconfig meson setup virgl-x86 virgl --cross-file x86.ini --prefix=$X --libdir=lib --buildtype=release \
  -Dplatforms=egl -Dvenus=true -Dneptune=true -Dtests=false --wrap-mode=nodownload -Dc_args="-I$K/include"
ninja -C virgl-x86 server/virgl_render_server
cp virgl-x86/server/virgl_render_server $X/ && install_name_tool -add_rpath @executable_path/../lib/d3dmetal $X/virgl_render_server
lipo -create virgl/b/server/virgl_render_server $X/virgl_render_server -output $K/libexec/virgl_render_server && codesign -f -s - $K/libexec/virgl_render_server
[ -f moltenvk/b/build.ninja ] || CPM_SOURCE_CACHE=$S/cpm cmake -S moltenvk -B moltenvk/b -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
  -DBUILD_SHARED_LIBS=ON -DMVK_USE_METAL_PRIVATE_API=ON -DMVK_EXCLUDE_SPIRV_TOOLS=ON -DCPM_SPIRV-Cross_SOURCE=$S/spirv-cross -DCPM_Vulkan-Headers_SOURCE=$S/vulkan-headers -DCPM_cereal_SOURCE=$S/cereal
nice ninja -C moltenvk/b
cp -L $(find moltenvk/b -name libMoltenVK.dylib | head -1) $K/lib/libMoltenVK.dylib
install_name_tool -id @rpath/libMoltenVK.dylib $K/lib/libMoltenVK.dylib

[ -f qemu-11.2.0/.yamali ] || { tar xf qemu-11.2.0.tar.xz && patch -d qemu-11.2.0 -p1 < $BETIK/qemu-3b-mac.patch && touch qemu-11.2.0/.yamali; }
mkdir -p qemu-b && cd qemu-b
[ -f build.ninja ] || ../qemu-11.2.0/configure --prefix=$S/qemu --python=$S/arac/bin/python3 --target-list=aarch64-softmmu,x86_64-softmmu \
  --disable-werror --disable-docs --disable-guest-agent --disable-sdl --disable-gtk --enable-cocoa --enable-coreaudio --enable-hvf --enable-slirp \
  --enable-vmnet --enable-opengl --enable-virglrenderer --enable-spice-protocol --enable-libusb --enable-usb-redir --enable-tools \
  --extra-cflags="-I$K/include" --extra-ldflags="-L$K/lib"
nice ninja install
cd ..
[ -x wimlib-1.14.5/wimlib-imagex ] || { tar xf wimlib-1.14.5.tar.gz && (cd wimlib-1.14.5 && ./configure --without-ntfs-3g --without-fuse --disable-shared --enable-static CFLAGS="-O2 -mmacosx-version-min=14.0" && make -j8); }
mkdir paket
WIMLIB=$S/wimlib-1.14.5/wimlib-imagex EK_PROGRAM=$K/libexec/virgl_render_server python3 $BETIK/qemu-paketle-mac.py paket $S/qemu $K/lib/libEGL.dylib $K/lib/libGLESv2.dylib $K/lib/libdxmt-native.dylib $K/lib/libMoltenVK.dylib
mkdir -p paket/qemu-11.2.0/lisanslar/{dxmt,virglrenderer} && cp dxmt/{LICENSE,LICENSE.OLD,COPYING.LIB} paket/qemu-11.2.0/lisanslar/dxmt/ && cp virgl/COPYING paket/qemu-11.2.0/lisanslar/virglrenderer/
mkdir -p paket/qemu-11.2.0/lisanslar/wimlib && cp wimlib-1.14.5/COPYING* paket/qemu-11.2.0/lisanslar/wimlib/
for d in moltenvk spirv-cross cereal; do mkdir -p paket/qemu-11.2.0/lisanslar/$d && cp $d/LICENSE paket/qemu-11.2.0/lisanslar/$d/; done
cat >> paket/qemu-11.2.0/KAYNAKLAR.txt <<'M'

QEMU 11.2.0 burada Homebrew'dan değil, resmî kaynaktan 3B yamasıyla derlendi: betikler/qemu-3b-mac.sh ve qemu-3b-mac.patch
virglrenderer (MIT), Neptune'lü dal, dd0652b1 + betikler/virglrenderer-3b-mac.patch: https://github.com/utmapp/virglrenderer
DXMT (LGPL-2.1-or-later), 1fe2e752, UTM 5.0.9-2 paketinden: https://github.com/utmapp/dxmt
MoltenVK (Apache-2.0), b5680e33 + betikler/moltenvk-3b-mac.patch: https://github.com/utmapp/MoltenVK
SPIRV-Cross (Apache-2.0), 84173e8d + betikler/spirv-cross-3b-mac.patch: https://github.com/utmapp/SPIRV-Cross
Vulkan-Headers (Apache-2.0 / MIT): https://github.com/KhronosGroup/Vulkan-Headers
cereal (BSD-3-Clause): https://github.com/USCiLab/cereal
wimlib-imagex 1.14.5 (GPL-3.0-or-later): https://wimlib.net/downloads/wimlib-1.14.5.tar.gz
libepoxy (MIT): https://github.com/anholt/libepoxy
ANGLE (BSD-3-Clause), Electron 43.8.13 paketinden: https://chromium.googlesource.com/angle/angle
M
# Lisanslar ve kaynak notu sonradan eklendi; arşivi onlarla yeniden yap.
(cd paket/qemu-11.2.0 && COPYFILE_DISABLE=1 tar czLf ../qemu-11.2.0-macos-aarch64.tar.gz *)
