# Acer Aspire 3 A315-24P webcam + FaceTime for macOS

Sanitized Hackintosh webcam mapping and diagnostic helpers for **Acer Aspire 3 A315-24P** on macOS. No Apple binaries, no OEM firmware, no private serials, no EFI backups, no generated SMBIOS values.

## Built-in webcam

Expected hardware:

```text
Camera name: ACER HD User Facing
USB VID/PID: VID_0408 / PID_403A
Vendor ID:   0x0408 (1032)
Product ID:  0x403a (16442)
USB path:    XHC2 / HS01
Port:        HS01 port=1, port-count=1, UsbConnector=3
```

`UTBMap.kext` contains only `XHC2`, `HS01`, and `port=1`. Requires **USBToolBox.kext**. `XhciPortLimit` is set to `false`.

### Install on OpenCore

Back up `EFI/OC`, verify a rescue boot USB, then:

```sh
sudo bash install-utbmap-xhc2.sh /Volumes/SYSTEM
```

On your system, replace `/Volumes/SYSTEM` with the EFI volume name. Reboot completely, then check:

```sh
system_profiler SPCameraDataType
system_profiler SPUSBDataType
./webcam-doctor.sh
```

`webcam-doctor.sh` is read-only unless `--reset-permissions` is passed. With `--reset-permissions`, it runs `tccutil reset Camera`, which resets macOS Camera permission for **all apps**; only use it intentionally.

## FaceTime

FaceTime registration on a Hackintosh requires valid, unused SMBIOS identity fields. For **iMacPro1,1**, `patch-facetime-smbios.sh` can fill **empty** fields only:

```text
PlatformInfo.Generic.SystemSerialNumber
PlatformInfo.Generic.SystemUUID
PlatformInfo.Generic.MLB
PlatformInfo.Generic.ROM
PlatformInfo.Generic.SystemProductName = iMacPro1,1
```

Run only after backing up `EFI/OC`, and only when those fields are empty; the script refuses to overwrite non-empty `SystemSerialNumber`, `SystemUUID`, `MLB`, or non-zero `ROM`. `macserial` is required but intentionally **not included**. Obtain it separately from OpenCore releases.

```sh
sudo MACSERIAL=/path/to/macserial bash patch-facetime-smbios.sh /Volumes/SYSTEM
```

The script creates a `FaceTime-SMBIOS-*` backup. It does not print generated serials, UUID, MLB, or ROM. **Never commit real generated values.** FaceTime registration also requires working APNs and a clean Apple ID registration state. Reboot, then test FaceTime + webcam.

## Notes

- No `RembrandtGfx`, `RembrandtGfx-New`, `RembrandtGfx-VRAM-Test`, GPU patches, rendering tests, or VRAM experiments are included.
- No OBS or extra camera software.
- FaceTime + webcam on the source machine were confirmed working; test independently on your system.
- Do not commit `EFI`, OpenCore `Backups`, `config.plist` backups, NVRAM dumps, panic logs, `macserial`, generated SMBIOS values, or personal diagnostic output.

## License

MIT. See [`LICENSE`](LICENSE).

## Contributors

- `renelety3`
- `OpenCode`

See [`CONTRIBUTORS.md`](CONTRIBUTORS.md).
