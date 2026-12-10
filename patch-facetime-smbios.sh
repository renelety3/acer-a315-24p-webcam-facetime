#!/usr/bin/env bash
# Fill empty Hackintosh SMBIOS fields for FaceTime/APNs on iMacPro1,1.
# Run: sudo MACSERIAL=/path/to/macserial bash patch-facetime-smbios.sh /Volumes/SYSTEM
set -euo pipefail

EFI_VOLUME="${1:-/Volumes/SYSTEM}"
CONFIG="$EFI_VOLUME/EFI/OC/config.plist"
MACSERIAL="${MACSERIAL:-$(command -v macserial || true)}"

if [[ "$(id -u)" -ne 0 ]]; then
    printf '%s\n' 'Нужны права root. Пример: sudo MACSERIAL=/path/to/macserial bash patch-facetime-smbios.sh /Volumes/SYSTEM' >&2
    exit 1
fi

if [[ ! -f "$CONFIG" ]]; then
    printf 'Не найден config.plist: %s\n' "$CONFIG" >&2
    exit 1
fi

if [[ -z "$MACSERIAL" || ! -x "$MACSERIAL" ]]; then
    printf '%s\n' 'macserial не найден. Укажите MACSERIAL=/path/to/macserial.' >&2
    printf '%s\n' 'macserial входит в OpenCorePkg: Utilities/macserial/macserial' >&2
    exit 1
fi

if ! (touch "$EFI_VOLUME/.facetime-smbios-write-test" && rm -f "$EFI_VOLUME/.facetime-smbios-write-test"); then
    mount -uw "$EFI_VOLUME"
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$EFI_VOLUME/EFI/OC/Backups/FaceTime-SMBIOS-$STAMP"
mkdir -p "$BACKUP_DIR"
cp "$CONFIG" "$BACKUP_DIR/config.plist"

GENERATED="$("$MACSERIAL" -m iMacPro1,1 -n 1)"

python3 - "$CONFIG" "$GENERATED" <<'PY'
import plistlib
import re
import secrets
import subprocess
import sys
import uuid

config_path = sys.argv[1]
generated = sys.argv[2]

if '|' not in generated:
    raise SystemExit('macserial did not return serial | MLB')

serial_part, mlb_part = generated.split('|', 1)
serial = serial_part.strip()
mlb = mlb_part.strip()

if not re.fullmatch(r'[A-Z0-9]{11,12}', serial):
    raise SystemExit('macserial returned an unexpected serial format')
if not re.fullmatch(r'[A-Z0-9]{17}', mlb):
    raise SystemExit('macserial returned an unexpected MLB format')

with open(config_path, 'rb') as handle:
    config = plistlib.load(handle)

platform = config.setdefault('PlatformInfo', {})
platform['Automatic'] = platform.get('Automatic', True)
generic = platform.setdefault('Generic', {})

model = generic.get('SystemProductName') or 'iMacPro1,1'
if model != 'iMacPro1,1':
    raise SystemExit(f'Unexpected SystemProductName: {model}')
generic['SystemProductName'] = model

for key in ('SystemSerialNumber', 'SystemUUID', 'MLB'):
    if generic.get(key):
        raise SystemExit(f'Refusing to overwrite non-empty PlatformInfo.Generic.{key}')

rom_value = generic.get('ROM', b'')
if isinstance(rom_value, str):
    rom_value = bytes.fromhex(rom_value.strip('0x').replace(' ', '')) if rom_value else b''
if rom_value and any(rom_value):
    raise SystemExit('Refusing to overwrite non-zero PlatformInfo.Generic.ROM')

mac = b''
try:
    output = subprocess.run(['ifconfig', 'en0'], capture_output=True, text=True, check=False).stdout
    match = re.search(r'\bether\s+([0-9A-Fa-f:]{17})\b', output)
    if match:
        mac = bytes.fromhex(match.group(1).replace(':', ''))
except Exception:
    mac = b''

if len(mac) != 6 or not any(mac):
    # Locally administered, unicast fallback if en0 MAC cannot be read.
    mac = bytearray(secrets.token_bytes(6))
    mac[0] = (mac[0] | 0x02) & 0xFE
    mac = bytes(mac)

generic['SystemSerialNumber'] = serial
generic['SystemUUID'] = str(uuid.uuid4()).upper()
generic['MLB'] = mlb
generic['ROM'] = mac

# Required for OpenCore SMBIOS/NVRAM injection; these are already enabled on this machine.
platform['UpdateSMBIOS'] = True
platform['UpdateNVRAM'] = True
platform['UpdateDataHub'] = platform.get('UpdateDataHub', True)
platform['UpdateSMBIOSMode'] = platform.get('UpdateSMBIOSMode') or 'Create'

with open(config_path, 'wb') as handle:
    plistlib.dump(config, handle, fmt=plistlib.FMT_XML, sort_keys=False)

print('Filled PlatformInfo.Generic: SystemSerialNumber, SystemUUID, MLB, ROM')
print('Left unrelated OpenCore settings unchanged; webcam UTBMap is untouched.')
PY

plutil -lint "$CONFIG"

if command -v ocvalidate >/dev/null 2>&1; then
    ocvalidate "$CONFIG"
else
    printf '%s\n' 'ocvalidate не найден; выполнена plutil -lint и проверка формата macserial.'
fi

printf '\nBackup: %s\n' "$BACKUP_DIR"
printf '%s\n' 'После проверки полностью перезагрузитесь и заново проверьте FaceTime.'
printf '%s\n' 'Откат: восстановите config.plist из backup; UTBMap.kext не менялся.'
