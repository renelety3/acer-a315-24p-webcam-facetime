#!/usr/bin/env bash
# Install a minimal USBToolBox map for Acer Aspire 3 A315-24P built-in webcam.
# Run on the Hackintosh: sudo bash install-utbmap-xhc2.sh [/Volumes/SYSTEM]
set -euo pipefail

EFI_VOLUME="${1:-/Volumes/SYSTEM}"
OC_DIR="$EFI_VOLUME/EFI/OC"
KEXTS_DIR="$OC_DIR/Kexts"
CONFIG="$OC_DIR/config.plist"
SRC_KEXT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/UTBMap.kext"
DEST_KEXT="$KEXTS_DIR/UTBMap.kext"

if [[ "$(id -u)" -ne 0 ]]; then
    printf '%s\n' 'Нужны права root. Запустите: sudo bash install-utbmap-xhc2.sh /Volumes/SYSTEM' >&2
    exit 1
fi

for required in "$CONFIG" "$SRC_KEXT/Contents/Info.plist"; do
    if [[ ! -e "$required" ]]; then
        printf 'Не найдено: %s\n' "$required" >&2
        exit 1
    fi
done

if [[ ! -d "$KEXTS_DIR" ]]; then
    printf 'Не найдена папка kexts: %s\n' "$KEXTS_DIR" >&2
    exit 1
fi

# Release a read-only FAT EFI mount only when an actual write test fails.
# `mount -uw` can report an error even when the volume is already read-write.
if ! (touch "$OC_DIR/.utbmap-write-test" && rm -f "$OC_DIR/.utbmap-write-test"); then
    mount -uw "$EFI_VOLUME"
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$OC_DIR/Backups/UTBMap-XHC2-$STAMP"
mkdir -p "$BACKUP_DIR"
cp "$CONFIG" "$BACKUP_DIR/config.plist"

if [[ -e "$DEST_KEXT" ]]; then
    mv "$DEST_KEXT" "$BACKUP_DIR/UTBMap.kext"
fi

cp -R "$SRC_KEXT" "$DEST_KEXT"

python3 - "$CONFIG" <<'PY'
import plistlib
import sys

config_path = sys.argv[1]
with open(config_path, "rb") as handle:
    config = plistlib.load(handle)

kernel = config.setdefault("Kernel", {})
kexts = kernel.setdefault("Add", [])

for kext in kexts:
    if kext.get("BundlePath") == "USBToolBox.kext":
        kext["Enabled"] = True

for kext in kexts:
    if kext.get("BundlePath") == "UTBMap.kext":
        kext["Enabled"] = True
        kext["PlistPath"] = "Contents/Info.plist"
        kext["ExecutablePath"] = kext.get("ExecutablePath", "")
        break
else:
    kexts.append(
        {
            "Arch": "Any",
            "BundlePath": "UTBMap.kext",
            "Comment": "Acer A315-24P XHC2 PRT1 webcam",
            "Enabled": True,
            "ExecutablePath": "",
            "MaxKernel": "",
            "MinKernel": "",
            "PlistPath": "Contents/Info.plist",
        }
    )

quirks = kernel.setdefault("Quirks", {})
quirks["XhciPortLimit"] = False

with open(config_path, "wb") as handle:
    plistlib.dump(config, handle, fmt=plistlib.FMT_XML, sort_keys=False)
PY

plutil -lint "$CONFIG"
plutil -lint "$DEST_KEXT/Contents/Info.plist"

if command -v ocvalidate >/dev/null 2>&1; then
    ocvalidate "$CONFIG"
else
    printf '%s\n' 'ocvalidate не найден; выполнены plutil -lint и проверка вставленных ключей, но не полная OpenCore-валидация.'
fi

# Internal assertions after writing.
python3 - "$CONFIG" "$DEST_KEXT/Contents/Info.plist" <<'PY'
import plistlib
import sys

with open(sys.argv[1], "rb") as handle:
    config = plistlib.load(handle)
with open(sys.argv[2], "rb") as handle:
    utb = plistlib.load(handle)

kexts = config["Kernel"]["Add"]
assert any(k.get("BundlePath") == "USBToolBox.kext" and k.get("Enabled") for k in kexts)
assert any(k.get("BundlePath") == "UTBMap.kext" and k.get("Enabled") for k in kexts)
assert config["Kernel"]["Quirks"].get("XhciPortLimit") is False

personality = utb["IOKitPersonalities"]["XHC2"]
merged = personality["IOProviderMergeProperties"]
port = merged["ports"]["HS01"]
assert personality["IONameMatch"] == "XHC2"
assert personality["CFBundleIdentifier"] == "com.dhinakg.USBToolBox.kext"
assert port["port"] == (1).to_bytes(4, "little")
assert merged["port-count"] == (1).to_bytes(4, "little")
PY

printf '\nBackup: %s\n' "$BACKUP_DIR"
printf '%s\n' 'Установлено. Полностью перезагрузитесь и проверьте:'
printf '%s\n' '  system_profiler SPCameraDataType'
printf '%s\n' '  system_profiler SPUSBDataType'
printf '%s\n' '  ./webcam-doctor.sh'
printf '\n%s\n' 'Откат: восстановите config.plist из backup; если UTBMap.kext был ранее, верните сохранённую папку из backup.'
