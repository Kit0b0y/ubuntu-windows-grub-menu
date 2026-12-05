#!/usr/bin/env bash
set -Eeuo pipefail

if [[ ${EUID} -ne 0 ]]; then
    exec sudo -- "$0" "$@"
fi

backup_dir=${1:-}
[[ -n "$backup_dir" && -d "$backup_dir" ]] || {
    echo 'Укажите каталог резервной копии, который install.sh напечатал в конце.' >&2
    exit 2
}
[[ -f "$backup_dir/default-grub" && -f "$backup_dir/40_custom" ]] || {
    echo 'В каталоге не найдены резервные копии конфигурации.' >&2
    exit 2
}

cp -a "$backup_dir/default-grub" /etc/default/grub
cp -a "$backup_dir/40_custom" /etc/grub.d/40_custom
if [[ -f "$backup_dir/disabled-generators.txt" ]]; then
    while IFS= read -r name; do
        [[ -n "$name" && -f "$backup_dir/grub.d/$name" ]] || continue
        cp -a "$backup_dir/grub.d/$name" "/etc/grub.d/$name"
    done < "$backup_dir/disabled-generators.txt"
fi

if [[ -d "$backup_dir/centered-theme" ]]; then
    rm -rf /boot/grub/themes/centered-dualboot
    cp -a "$backup_dir/centered-theme" /boot/grub/themes/centered-dualboot
else
    rm -rf /boot/grub/themes/centered-dualboot
fi

update-grub
if command -v grub-script-check >/dev/null; then
    grub-script-check /boot/grub/grub.cfg
fi
printf 'Настройки восстановлены из %s\n' "$backup_dir"
