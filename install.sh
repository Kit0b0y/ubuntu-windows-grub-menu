#!/usr/bin/env bash
set -Eeuo pipefail

if [[ ${EUID} -ne 0 ]]; then
    exec sudo -- "$0" "$@"
fi

fail() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }

[[ -d /sys/firmware/efi ]] || fail 'Загрузка не в режиме UEFI.'
command -v update-grub >/dev/null || fail 'Команда update-grub не найдена; нужен GRUB в Ubuntu.'
command -v findmnt >/dev/null || fail 'Не найдена команда findmnt.'
command -v blkid >/dev/null || fail 'Не найдена команда blkid.'
[[ -f /etc/default/grub && -f /etc/grub.d/40_custom ]] || fail 'Не найдены стандартные файлы GRUB.'

boot_target=$(findmnt -n -o TARGET -T /boot) || fail 'Не удалось определить раздел /boot.'
if [[ "$boot_target" == /boot ]]; then
    [[ -e /vmlinuz && -e /initrd.img ]] || fail 'Отдельный /boot найден, но ссылки /vmlinuz и /initrd.img отсутствуют.'
else
    [[ -e /boot/vmlinuz && -e /boot/initrd.img ]] || fail 'Не найдены /boot/vmlinuz и /boot/initrd.img.'
fi

root_source=$(findmnt -n -o SOURCE /) || fail 'Не удалось определить корневой раздел.'
root_uuid=$(blkid -s UUID -o value "$root_source" 2>/dev/null || true)
[[ -n "$root_uuid" ]] || fail 'Не удалось определить UUID корневого раздела.'

if [[ "$boot_target" == /boot ]]; then
    boot_source=$(findmnt -n -o SOURCE /boot)
    boot_uuid=$(blkid -s UUID -o value "$boot_source" 2>/dev/null || true)
    [[ -n "$boot_uuid" ]] || fail 'Не удалось определить UUID отдельного раздела /boot.'
    grub_boot_uuid=$boot_uuid
    kernel_path=/vmlinuz
    initrd_path=/initrd.img
else
    grub_boot_uuid=$root_uuid
    kernel_path=/boot/vmlinuz
    initrd_path=/boot/initrd.img
fi

esp_target=$(findmnt -n -o TARGET -T /boot/efi) || fail 'Не удалось найти EFI-раздел, смонтированный в /boot/efi.'
[[ "$esp_target" == /boot/efi ]] || fail '/boot/efi не является отдельной точкой монтирования.'
esp_source=$(findmnt -n -o SOURCE /boot/efi)
esp_uuid=$(blkid -s UUID -o value "$esp_source" 2>/dev/null || true)
[[ -n "$esp_uuid" ]] || fail 'Не удалось определить UUID EFI-раздела.'
[[ -f /boot/efi/EFI/Microsoft/Boot/bootmgfw.efi ]] || fail 'Windows Boot Manager не найден на /boot/efi.'

printf 'Корневой раздел: UUID %s\n' "$root_uuid"
printf 'Раздел с ядром: UUID %s (%s)\n' "$grub_boot_uuid" "$kernel_path"
printf 'EFI-раздел: UUID %s\n' "$esp_uuid"
printf '\nБудут настроены два пункта GRUB: Ubuntu и Windows. Windows станет выбором по умолчанию с ожиданием 5 секунд.\n'
printf 'Старые ядра и recovery останутся установленными, но их пункты в меню будут скрыты.\n'
read -r -p 'Продолжить? [y/N] ' answer
[[ "$answer" =~ ^[YyДд]$ ]] || { echo 'Отменено.'; exit 0; }

backup_dir="/root/ubuntu-windows-grub-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup_dir/grub.d"
cp -a /etc/default/grub "$backup_dir/default-grub"
cp -a /etc/grub.d/40_custom "$backup_dir/40_custom"
: > "$backup_dir/disabled-generators.txt"

for path in /etc/grub.d/*; do
    [[ -f "$path" && -x "$path" ]] || continue
    name=${path##*/}
    case "$name" in
        00_header|05_debian_theme|40_custom) continue ;;
    esac
    cp -a "$path" "$backup_dir/grub.d/$name"
    printf '%s\n' "$name" >> "$backup_dir/disabled-generators.txt"
done

theme_dir=/boot/grub/themes/centered-dualboot
if [[ -e "$theme_dir" ]]; then
    cp -a "$theme_dir" "$backup_dir/centered-theme"
    touch "$backup_dir/had-centered-theme"
fi

python3 - <<'PY'
from pathlib import Path
import re

path = Path('/etc/default/grub')
text = path.read_text()
settings = {
    'GRUB_DEFAULT': 'windows',
    'GRUB_TIMEOUT_STYLE': 'menu',
    'GRUB_TIMEOUT': '5',
    'GRUB_DISABLE_OS_PROBER': 'true',
    'GRUB_DISABLE_RECOVERY': 'true',
    'GRUB_THEME': '"/boot/grub/themes/centered-dualboot/theme.txt"',
    'GRUB_GFXMODE': 'auto',
}
for key, value in settings.items():
    line = f'{key}={value}'
    pattern = rf'(?m)^\s*#?\s*{re.escape(key)}=.*$'
    if re.search(pattern, text):
        text = re.sub(pattern, line, text, count=1)
    else:
        text += f'\n{line}\n'
path.write_text(text)
PY

cat > /etc/grub.d/40_custom <<EOF
#!/bin/sh
exec tail -n +3 \$0

menuentry 'Ubuntu' --id ubuntu {
    search --no-floppy --fs-uuid --set=root $grub_boot_uuid
    linux $kernel_path root=UUID=$root_uuid ro quiet splash
    initrd $initrd_path
}

menuentry 'Windows' --id windows {
    search --no-floppy --fs-uuid --set=root $esp_uuid
    chainloader /EFI/Microsoft/Boot/bootmgfw.efi
}
EOF
chmod 0755 /etc/grub.d/40_custom

while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    chmod a-x "/etc/grub.d/$name"
done < "$backup_dir/disabled-generators.txt"

mkdir -p "$theme_dir"
cat > "$theme_dir/theme.txt" <<'THEME'
title-text: ""
desktop-color: "#000000"
terminal-font: "Unifont Regular 16"
terminal-left: "0"
terminal-top: "0"
terminal-width: "100%"
terminal-height: "100%"

+ boot_menu {
    left = 47%
    top = 50%-41
    width = 18%
    height = 82
    item_font = "Unifont Regular 16"
    selected_item_font = "Unifont Regular 16"
    item_color = "#b8c0cc"
    selected_item_color = "#ffffff"
    item_height = 36
    item_spacing = 10
    item_padding = 0
    item_icon_space = 0
    icon_width = 0
    scrollbar = false
}
THEME

update-grub
if command -v grub-script-check >/dev/null; then
    grub-script-check /boot/grub/grub.cfg
fi

printf '\nРезервная копия: %s\n' "$backup_dir"
printf '\n--- Сформированные пункты меню ---\n'
grep -E '^(menuentry|submenu) ' /boot/grub/grub.cfg || true
entry_count=$(grep -Ec '^(menuentry|submenu) ' /boot/grub/grub.cfg || true)
if [[ "$entry_count" -ne 2 ]]; then
    printf '\nОжидалось ровно два пункта, получено: %s. Не перезагружайтесь; для отката используйте резервную копию ниже.\n' "$entry_count" >&2
    exit 1
fi
printf 'Для отката: sudo ./restore.sh %q\n' "$backup_dir"
