#!/usr/bin/env bash
# Read-only diagnostics for Acer Aspire 3 A315-24P built-in webcam on macOS.
# Optional --reset-permissions resets macOS Camera permission for all apps.
set -u

reset_permissions=false
case "${1:-}" in
    "") ;;
    --reset-permissions) reset_permissions=true ;;
    *)
        printf 'Использование: %s [--reset-permissions]\n' "$0" >&2
        exit 2
        ;;
esac

section() {
    printf '\n=== %s ===\n' "$1"
}

section 'Камеры, которые видит macOS'
camera_output="$(system_profiler SPCameraDataType 2>/dev/null || true)"
if printf '%s' "$camera_output" | grep -q '[^[:space:]]'; then
    printf '%s\n' "$camera_output"
else
    printf '%s\n' 'Не найдено.'
fi

section 'USB-устройство камеры'
usb_output="$(system_profiler SPUSBDataType 2>/dev/null || true)"
registry_output="$(ioreg -p IOUSB -w0 -l 2>/dev/null || true)"

usb_matches="$(
    printf '%s\n' "$usb_output" | grep -iE -A4 -B4 \
        '0x0408|0x403a|VID_0408.*PID_403A|VID_0408&PID_403A|ACER HD User Facing|User Facing HD' || true
)"
if [[ -n "$usb_matches" ]]; then
    printf '%s\n' "$usb_matches"
else
    printf '%s\n' 'ACER HD User Facing / 0x0408:0x403a не найдено.'
fi

section 'Обнаруженные USB-устройства'
printf '%s\n' "$usb_output" | grep -iE -A5 -B2 \
    'Camera|Webcam|USB Camera|User Facing|0x0408|0x403a|0x1bcf|0x08a0|Composite Device' || true

camera_ready=false
if printf '%s' "$camera_output" | grep -q '[^[:space:]]'; then
    camera_ready=true
fi

camera_usb=false
combined_usb="$usb_output
$registry_output"
if printf '%s' "$usb_output" | grep -qiE \
    'ACER HD User Facing|User Facing HD|0x0408.*0x403a|VID_0408.*PID_403A'; then
    camera_usb=true
fi
if [[ "$combined_usb" == *'USB\VID_0408&PID_403A'* ]]; then
    camera_usb=true
fi
if [[ "$combined_usb" == *'VID_0408&PID_403A'* ]]; then
    camera_usb=true
fi
if [[ "$registry_output" == *'"idVendor" = 1032'* && "$registry_output" == *'"idProduct" = 16442'* ]]; then
    camera_usb=true
fi

if [[ "$reset_permissions" == true ]]; then
    section 'Сброс разрешения macOS на камеру'
    if command -v tccutil >/dev/null 2>&1; then
        if tccutil reset Camera; then
            printf '%s\n' 'Разрешения сброшены. Откройте Photo Booth / Camera заново и разрешите доступ.'
        else
            printf '%s\n' 'Не удалось сбросить разрешения.'
        fi
    else
        printf '%s\n' 'tccutil не найден.'
    fi
fi

section 'Вывод'
if [[ "$camera_ready" == true ]]; then
    printf '%s\n' 'Камера видна macOS. Проверьте: System Settings → Privacy & Security → Camera.'
    printf '%s\n' 'Откройте Photo Booth и выберите нужную камеру.'
elif [[ "$camera_usb" == true ]]; then
    printf '%s\n' 'USB-камера найдена, но macOS не создала видеоустройство.'
    printf '%s\n' 'Проверьте USB-карту OpenCore, конфликты kexts, режим BIOS и журнал CoreMediaIO.'
else
    printf '%s\n' 'Камера не подключена к macOS на аппаратном уровне.'
    printf '%s\n' 'Проверьте BIOS, затвор / заклеенный объектив, соединение модуля, затем протестируйте Windows.'
    printf '\n%s\n' 'BIOS (Acer logo → F2):'
    printf '%s\n' '  Main / Advanced / Onboard Devices / Security → Camera'
    printf '%s\n' '  Front Camera 0/1 = Enabled'
    printf '%s\n' '  USB Camera = Enabled'
    printf '%s\n' '  Built-in Camera / Integrated Camera / Webcam = Enabled (если есть)'
    printf '%s\n' '  F10 → сохранить и выйти'
    printf '\n%s\n' 'Ожидаемое устройство камеры A315-24P:'
    printf '%s\n' '  ACER HD User Facing'
    printf '%s\n' '  USB VID_0408 / PID_403A'
    printf '%s\n' '  video interface MI_00; SunplusIT privacy interface MI_02 может быть дополнительно'
fi

printf '\n%s\n' 'Повторная проверка:'
printf '%s\n' '  bash webcam-doctor.sh'
printf '%s\n' '  system_profiler SPCameraDataType'
printf '%s\n' '  system_profiler SPUSBDataType'
