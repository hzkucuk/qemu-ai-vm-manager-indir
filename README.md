# QEMU AI VM Manager

Run Windows 11 and Linux on your Mac, and QEMU virtual machines on Windows and Linux computers.

**[Website](https://hzkucuk.github.io/qemu-ai-vm-manager-indir/)** · **[Download the latest version](https://github.com/hzkucuk/qemu-ai-vm-manager-indir/releases/latest)**

| System | File |
| --- | --- |
| Mac (Apple silicon, macOS 14 or later) | `macos-arm64.dmg` |
| Windows 10/11 (x64) | `windows-x64-setup.exe` |
| Windows 11 24H2 or later (ARM) | `windows-arm64-setup.exe` |
| Linux (x64; Ubuntu 22.04, Debian 12 or later) | `linux-x64.deb` or `linux-x64.AppImage` |
| Linux (ARM; Ubuntu 22.04, Debian 12 or later) | `linux-arm64.deb` or `linux-arm64.AppImage` |

This repository holds the installers, the website and the sources of the open source parts we ship.

## QEMU and other open source parts

QEMU is a separate program under GPL-2.0. The packages the app downloads, together with the QEMU source, are in the [`qemu` release](https://github.com/hzkucuk/qemu-ai-vm-manager-indir/releases/tag/qemu). Our patches and build scripts are in [`kaynak/`](kaynak), and every package lists the source of its other parts in `KAYNAKLAR.txt`.

- `betikler/qemu-3b-mac.sh`: the QEMU package for macOS 26, built from the official source with our patches
- `betikler/uefi.sh`: the UEFI files that show a logo
- `betikler/windows-araclari.sh`, `araclar/`: the Windows tools CD
- `cekirdek/mac/`: the parts loaded into QEMU's Mac window

## Türkçe

Kurulum dosyaları, tanıtım sayfası ve birlikte dağıtılan açık kaynak parçaların kaynakları buradadır. İndirmek için [son sürüme](https://github.com/hzkucuk/qemu-ai-vm-manager-indir/releases/latest) bak.
