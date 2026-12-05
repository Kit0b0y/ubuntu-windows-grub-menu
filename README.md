# Ubuntu + Windows: two-entry GRUB menu

A small Ubuntu helper for a clean UEFI dual-boot menu with exactly two choices:

- **Ubuntu**
- **Windows**

Windows is the default selection after five seconds. The menu uses a minimal dark theme with the two choices centered on screen.

## What the installer changes

`install.sh` detects the root filesystem, `/boot`, and the mounted EFI System Partition. It checks that Windows Boot Manager is present, saves the current GRUB files under `/root/ubuntu-windows-grub-backup-*`, then:

- writes two GRUB entries using the current `/boot/vmlinuz` and `/boot/initrd.img` symlinks;
- makes Windows the default menu selection with a five-second timeout;
- disables other `/etc/grub.d` menu generators so the visible menu contains only those two entries;
- installs a text-only centered GRUB theme and runs `update-grub`.

The old kernels and recovery files remain installed, but their menu entries are hidden. The installer does not repartition disks, change UEFI NVRAM boot order, or edit Windows files.

## Requirements and scope

- Ubuntu with GRUB, booted in UEFI mode.
- The active kernel and initrd are available as `/boot/vmlinuz` and `/boot/initrd.img` (or as `/vmlinuz` and `/initrd.img` when `/boot` is a separate filesystem).
- The EFI System Partition is mounted at `/boot/efi` and contains `EFI/Microsoft/Boot/bootmgfw.efi`.
- Root and EFI filesystems expose UUIDs through `blkid`.

This targets a straightforward Ubuntu + Windows setup. The installer disables executable menu generators outside the GRUB header, Debian theme, and custom menu; this can also hide entries added by other tools, and the backup allows restoration. Review the script before using it on encrypted, unusual, or vendor-managed boot configurations. Keep a recovery USB available if you rely on old-kernel or recovery menu entries.

## Install

```bash
git clone https://github.com/Kit0b0y/ubuntu-windows-grub-menu.git
cd ubuntu-windows-grub-menu
chmod +x install.sh restore.sh
./install.sh
```

The script asks before changing GRUB. It prints the backup location and the two generated menu entries at the end. Confirm that the output shows `Ubuntu` and `Windows` before rebooting.

If the computer currently starts Windows directly, set the Ubuntu UEFI entry ahead of Windows Boot Manager in firmware setup. The installer deliberately leaves firmware boot order unchanged.

## Restore

Use the backup path printed by the installer:

```bash
sudo ./restore.sh /root/ubuntu-windows-grub-backup-YYYYMMDD-HHMMSS
```

This restores the saved GRUB defaults, custom menu, and generator scripts, then regenerates `grub.cfg`.

## Русский

Скрипт настраивает в GRUB ровно два пункта — **Ubuntu** и **Windows**. Windows выбирается по умолчанию через 5 секунд. Меню оформлено минималистичной темой с пунктами по центру.

Перед изменением скрипт сохраняет копию конфигурации в `/root/ubuntu-windows-grub-backup-*` и спрашивает подтверждение. Старые ядра и файлы восстановления остаются установленными, но их пункты меню скрываются. Порядок загрузки UEFI не меняется.

Требуется Ubuntu с загрузкой UEFI, смонтированный в `/boot/efi` EFI-раздел с `EFI/Microsoft/Boot/bootmgfw.efi`, а также ссылки на активные ядро и initrd. Для шифрованных или нестандартных схем загрузки сначала внимательно проверьте скрипт.

Установка: `chmod +x install.sh restore.sh && ./install.sh`.
Откат: `sudo ./restore.sh /root/ubuntu-windows-grub-backup-YYYYMMDD-HHMMSS`.
