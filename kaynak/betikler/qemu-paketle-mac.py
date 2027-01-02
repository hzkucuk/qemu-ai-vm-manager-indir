#!/usr/bin/env python3
"""Homebrew'daki QEMU'yu, Homebrew'suz da çalışan tek klasöre toplar.

Kullanım: qemu-paketle-mac.py <boş çıkış klasörü> [<qemu klasörü> <ek kitaplık>...]   ->   <çıkış>/qemu-<sürüm>-macos-aarch64.tar.gz
İkinci biçim kendi derlediğimiz 3B destekli QEMU içindir (qemu-3b-mac.sh); ek kitaplıklar çalışırken yüklenenlerdir.
İkinci biçimde sanal TPM (brew'daki swtpm; SWTPM=<program> başkasını seçer) ve Güvenli Önyükleme dosyaları da girer.
WIMLIB=<program> Windows'u kendiliğinden kurmak için kurulum dosyalarını açan wimlib-imagex'tir; uygulama onun varlığına bakar.
EK_PROGRAM=<program> QEMU'nun kendisinin çalıştırdığı programdır (3B çizim sunucusu), libexec içine konur.
"""
import base64, bz2, hashlib, io, json, os, pathlib, re, shutil, subprocess, sys, tarfile, urllib.request

PROGRAMLAR = ["qemu-system-aarch64", "qemu-system-x86_64", "qemu-img"]
# Yalnız bu iki işlemci türünün gerektirdiği dosyalar.
VERI = r"^(edk2-(aarch64|arm|x86_64|i386)-.*|edk2-licenses\.txt|bios.*|vgabios.*|efi-.*\.rom|pxe-.*\.rom|kvmvapic\.bin|linuxboot.*|multiboot.*|pvh\.bin|qboot\.rom|keymaps)$"
# Yazısız açılan, logosu uygulamadan değişen UEFI (betikler/uefi.sh); QEMU'nunkilerin yerine geçer. Yeniden derlenirse
# yeni numarayla `qemu` sürümüne yüklenir, özeti burada ve qemu-paketle-windows.sh içinde değişir.
SESSIZ_UEFI = "https://github.com/hzkucuk/qemu-ai-vm-manager-indir/releases/download/qemu/uefi-2.tar.xz"
SESSIZ_UEFI_OZET = "d3c592e40803b0dc55df5f0ad6b0c8d2294bf6b6607536a5aaac4af5a15a0add"
# Microsoft anahtarları (2011 ve 2023) yüklü değişken şablonu: UTM'nin QEMU deposundan. Ad: indirilen .bz2'nin sha256'sı.
UEFI_KAYNAK = "https://raw.githubusercontent.com/utmapp/qemu/e1c6ce427a74066d6af263c4fcb04cb87c0bd036/pc-bios/"
UEFI = {
    "edk2-arm-secure-vars.fd": "4dba10d7c7169b52a7b7bb8e0cef1c0b630312ff13725eff10d4711f21d9f373",
}
# PC (x86_64) UEFI'sinin boş değişken dosyası (edk2). QEMU 11.2 kendi klasörüne koymuyor; onsuz PC makinesi eklenemez.
PC_DEGISKEN = "QlpoOTFBWSZTWaqt0BIAAAL3/f3ExAgArUnlwViGQAHORgoXEeA4gEAIAUAAKAugAIQhTUepkeoAAwgGgxGnqNGQ8k8oyCSUjQAADQAAAAAAAhaoNZAoJYEQDOYzb5QCmwR1si2CueTuzyfJj9zeo9lSLxK+eOKBrhuhWhC+S5kKOtEiZ5eKk0oQmhnK5B9V+rdGSCIgACAQfbnzw59ZAgQB2YEgQB1ZJAIA/JIEAFVgAb+LuSKcKEhVVugJAA=="
YETKI = """<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.hypervisor</key><true/></dict></plist>"""


def indir(url, ozet):
    with urllib.request.urlopen(url, timeout=120) as c:
        veri = c.read()
    if hashlib.sha256(veri).hexdigest() != ozet:
        raise SystemExit(f"Dosyanın özeti tutmuyor: {url}")
    return veri


def calis(*a):
    return subprocess.run([str(x) for x in a], check=True, capture_output=True, text=True).stdout


def bagli(dosya):
    """Dosyanın istediği, sistemde olmayan kütüphaneler."""
    # İki işlemci türü taşıyan dosyada her tür için ayrı başlık satırı çıkar; başlıklar boşlukla başlamaz.
    satirlar = [s for s in calis("otool", "-arch", "arm64", "-L", dosya).splitlines()[1:] if s[:1].isspace()]
    return [s.split(" (")[0].strip() for s in satirlar if not re.match(r"\s+(/usr/lib/|/System/)", s)]


def bul(ad, kaynak, brew):
    if ad.startswith(("@rpath/", "@loader_path/", "@executable_path/")):
        kuyruk = ad.split("/", 1)[1]
        for aday in [kaynak.parent / kuyruk, brew / "lib" / pathlib.Path(ad).name]:
            if aday.exists():
                return aday.resolve()
        raise SystemExit(f"Kütüphane bulunamadı: {ad} ({kaynak})")
    return pathlib.Path(ad).resolve()


def main():
    cikis = pathlib.Path(sys.argv[1]).resolve()
    cikis.mkdir(parents=True, exist_ok=True)
    brew = pathlib.Path(calis("brew", "--prefix").strip())
    kendi = len(sys.argv) > 2
    qemu = pathlib.Path(sys.argv[2]).resolve() if kendi else pathlib.Path(calis("brew", "--prefix", "qemu").strip()).resolve()
    surum = re.search(r"version ([\d.]*\d)", calis(qemu / "bin/qemu-img", "--version"))[1]
    kok = cikis / f"qemu-{surum}"
    for alt in ["bin", "lib", "share/qemu"]:
        (kok / alt).mkdir(parents=True)

    # swtpm yalnız TPM açılış hatası giderilmiş kendi derlememize konur; uygulama TPM'i onun varlığından anlar.
    if kendi and b"virtio-ramfb" not in (qemu / "bin/qemu-system-aarch64").read_bytes():
        raise SystemExit("QEMU'da virtio-ramfb yok; güvenli UEFI görüntü veremez")
    ek_program = {"swtpm": pathlib.Path(os.environ.get("SWTPM") or brew / "opt/swtpm/bin/swtpm").resolve()} if kendi else {}
    programlar = {p: qemu / "bin" / p for p in PROGRAMLAR} | ek_program
    if os.environ.get("WIMLIB"):
        programlar["wimlib-imagex"] = pathlib.Path(os.environ["WIMLIB"]).resolve()
    sira, kutuphane = [], {}
    for p, kaynak in programlar.items():
        shutil.copy(kaynak, kok / "bin" / p)
        sira.append((kaynak, kok / "bin" / p))
    yardimci = [kok / "libexec" / pathlib.Path(p).name for p in filter(None, [os.environ.get("EK_PROGRAM")])]
    for y in yardimci:
        y.parent.mkdir(exist_ok=True)
        shutil.copy(os.environ["EK_PROGRAM"], y)
        sira.append((pathlib.Path(os.environ["EK_PROGRAM"]).resolve(), y))
    for ek in map(pathlib.Path, sys.argv[3:]):
        kutuphane[ek.name] = ek.resolve()
        # İki işlemci türünü birden taşıyorsa yalnız Apple çipininki kalsın.
        if subprocess.run(["lipo", ek, "-thin", "arm64", "-output", kok / "lib" / ek.name], capture_output=True).returncode:
            shutil.copy(ek, kok / "lib" / ek.name)
        sira.append((kok / "lib" / ek.name, kok / "lib" / ek.name))
    while sira:
        kaynak, hedef = sira.pop()
        hedef.chmod(0o755)
        for ad in bagli(kaynak):
            isim = pathlib.Path(ad).name
            if isim == hedef.name:
                continue
            asil = bul(ad, kaynak, brew)
            if asil == kaynak.resolve():
                continue
            if isim not in kutuphane:
                kutuphane[isim] = asil
                shutil.copy(asil, kok / "lib" / isim)
                sira.append((asil, kok / "lib" / isim))
            calis("install_name_tool", "-change", ad, ("@loader_path/" if hedef.parent.name == "lib" else "@loader_path/../lib/") + isim, hedef)
        if hedef.parent.name == "lib":
            calis("install_name_tool", "-id", f"@loader_path/{hedef.name}", hedef)
    yetki = cikis / "yetki.plist"
    yetki.write_text(YETKI)
    for d in [*(kok / "lib").iterdir(), *yardimci]:
        calis("codesign", "-f", "-s", "-", d)
    for p in programlar:
        calis("codesign", "-f", "-s", "-", *(["--entitlements", yetki] if p in PROGRAMLAR else []), kok / "bin" / p)

    for d in (qemu / "share/qemu").iterdir():
        if re.match(VERI, d.name):
            hedef = kok / "share/qemu" / d.name
            shutil.copytree(d, hedef) if d.is_dir() else shutil.copy(d, hedef)

    with tarfile.open(fileobj=io.BytesIO(indir(SESSIZ_UEFI, SESSIZ_UEFI_OZET))) as t:
        t.extractall(kok / "share/qemu", filter="data")
    if kendi:
        for ad, ozet in UEFI.items():
            (kok / "share/qemu" / ad).write_bytes(bz2.decompress(indir(f"{UEFI_KAYNAK}{ad}.bz2", ozet)))

    if not any((kok / "share/qemu" / ad).exists() for ad in ["edk2-x86_64-vars.fd", "edk2-i386-vars.fd"]):
        (kok / "share/qemu/edk2-i386-vars.fd").write_bytes(bz2.decompress(base64.b64decode(PC_DEGISKEN)))

    # Lisans metinleri ve her parçanın kaynağı.
    paketler = sorted({p.parts[p.parts.index("Cellar") + 1] for p in kutuphane.values() if "Cellar" in p.parts} | {"qemu"} | set(ek_program))
    bilgi = json.loads(calis("brew", "info", "--json=v2", *paketler))["formulae"]
    satir = ["Bu paketteki programlar ve kaynak kodları", ""]
    for f in bilgi:
        satir.append(f"{f['name']} {f['versions']['stable']}  {f['license']}\n    {f['urls']['stable']['url']}")
        kaynak = pathlib.Path(calis("brew", "--prefix", f["name"]).strip()).resolve()
        if not kaynak.exists():
            print(f"UYARI: {f['name']} brew'da kurulu değil, lisans metni eklenmedi", file=sys.stderr)
            continue
        for d in kaynak.iterdir():
            if d.is_file() and re.match(r"(COPYING|LICEN[SC]E|NOTICE|AUTHORS)", d.name, re.I):
                (kok / "lisanslar" / f["name"]).mkdir(parents=True, exist_ok=True)
                shutil.copy(d, kok / "lisanslar" / f["name"] / d.name)
    satir += ["", "UEFI (edk2, BSD-2-Clause-Patent; metin share/qemu/edk2-licenses.txt), QEMU'nun kaynağından betikler/edk2-acilis.patch ile:", f"    {SESSIZ_UEFI}"]
    if kendi:
        satir += ["", "Güvenli Önyükleme'nin değişken şablonu (edk2, BSD-2-Clause-Patent):", *(f"    {UEFI_KAYNAK}{ad}.bz2" for ad in UEFI)]
    satir += ["", "Derleme tarifleri: https://github.com/Homebrew/homebrew-core"]
    (kok / "KAYNAKLAR.txt").write_text("\n".join(satir) + "\n")

    kalan = [(d.name, a) for d in [*(kok / "bin").iterdir(), *(kok / "lib").iterdir(), *yardimci] for a in bagli(d) if not a.startswith("@loader_path/")]
    if kalan:
        raise SystemExit(f"Dışarıya bağlı kaldı: {kalan}")
    paket = cikis / f"qemu-{surum}-macos-aarch64.tar.gz"
    with tarfile.open(paket, "w:gz", compresslevel=9, dereference=True) as t:
        for d in sorted(kok.iterdir()):
            t.add(d, d.name)
    print(f"{paket}  {paket.stat().st_size >> 20} MB, {len(kutuphane)} kütüphane")


main()
