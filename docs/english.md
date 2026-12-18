# B760M Tahoe reference kit

This is an independent, non-commercial reconstruction of one Intel desktop configuration. It pairs JGINYUE B760M GAMING WIFI V1.0 (B760VDK01), Core i5-12600KF, 32 GiB DDR4-3200, GeForce RTX 5060, Intel AX201, Realtek RTL8111 and ALC897. The target is Tahoe 26.7.4 build 25G429, Darwin 25.6.0.

## Download

Get the **B760M-Tahoe-Kit-1.0.0.zip** asset from [Releases](https://github.com/superman2003/b760m-12600kf-rtx5060-tahoe/releases/latest). Extract the entire folder. Run `Start-Windows.cmd`, `./tahoe-kit-mac -interactive` or `./tahoe-kit-linux -interactive` on an x86-64 host. You can inspect the source and build with Go instead of using the unsigned binaries. Do not turn off OS security checks.

The first choice is 1 for full or 2 for base. The network choice is 1 to use your environment, 2 for HTTP proxy 127.0.0.1:7890 or 3 for offline cache. Press Return for a new identity, or provide your own previous MacPro7,1 XML config. Confirm with YES only if you understand and accept the risks and applicable licensing terms.

```sh
./tahoe-kit-linux -full -accept -out MyBuild
./tahoe-kit-linux -verify MyBuild
```

Both modes create all three independent profiles, Windows 1401 3.4.1, the 1401 Mac companion, the matching driver archive, HeliPort, checks and local memory tools. Full also downloads the 620.70.06 firmware source and upstream source archives. Total pinned data is about 876 MiB in full mode or 313 MiB in base mode. The release already includes roughly 32 MiB of wireless artifacts with their source. Allow at least 3 GiB free. Further builds can use the verified cache with `-offline`.

## Profiles

1. **01-HeliPort** is the previous working combination. Start with this, using itlwm and HeliPort.
2. **02-Native-WiFi** tests the system menu with the older Bluetooth combination.
3. **03-AX201-25G429-PR176** is the locally compiled build actually written to the reference EFI. The two experimental extensions target Darwin 25.6.0 exactly. AirDrop, AirPlay, boot reliability and sleep remain subject to hardware validation.

All profiles in a build share a single new local identity. Never publish your Output directory. The program does not write firmware variables, partition disks, install drivers, edit system settings or mount EFI volumes. It downloads source material, verifies hashes, extracts a strict file allowlist and runs the locked macserial and ocvalidate tools. A successful check proves integrity, not hardware compatibility.

The original research configuration has debugging enabled, reduced platform security settings and unsigned drivers. Do not use it for sensitive systems. Keep a separate verified boot path and a backup of your own EFI before testing. Use only one profile per test medium. Never overwrite the Windows EFI. Changing profiles cannot uninstall system-level drivers.

## Licensing

Read [THIRD_PARTY.md](../THIRD_PARTY.md) and the included notices. The build utility is MIT-licensed. 1401 and major portions of the GPU stack are source-available under PolyForm Noncommercial. The experimental wireless bundle includes GPL sources and separate firmware terms. Apple's software license restricts macOS use to Apple-branded hardware. No Apple installer, recovery image, private identity, device-specific rollback tool or user logs are shipped.
