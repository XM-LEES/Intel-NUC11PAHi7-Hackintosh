#!/usr/bin/env python3
"""Offline integrity and NUC11PAHi7 red-line checker for EFI/OC/config.plist."""
import pathlib
import plistlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
OC = ROOT / "EFI" / "OC"
PLIST = OC / "config.plist"

errors = []
warnings = []


def check(cond, msg):
    if not cond:
        errors.append(msg)


def warn(cond, msg):
    if not cond:
        warnings.append(msg)


def main():
    if not PLIST.is_file():
        print(f"FAIL: missing {PLIST}")
        return 1

    try:
        cfg = plistlib.loads(PLIST.read_bytes())
    except Exception as exc:
        print(f"FAIL: invalid plist: {exc}")
        return 1

    # 1. Core binaries
    for rel in ("BOOT/BOOTx64.efi", "OC/OpenCore.efi"):
        check((ROOT / "EFI" / rel).is_file(), f"Missing EFI/{rel}")

    # 2. Enabled ACPI tables exist and carry _OSI("Darwin") guard
    for item in cfg.get("ACPI", {}).get("Add", []):
        if not item.get("Enabled"):
            continue
        p = OC / "ACPI" / item["Path"]
        check(p.is_file(), f"Missing enabled ACPI: {item['Path']}")
        if p.is_file() and b"Darwin" not in p.read_bytes():
            warnings.append(f"ACPI {item['Path']} lacks Darwin OSI guard (dual-boot check)")

    # 3. Enabled Drivers exist
    for item in cfg.get("UEFI", {}).get("Drivers", []):
        if not item.get("Enabled"):
            continue
        p = OC / "Drivers" / item["Path"]
        check(p.is_file(), f"Missing enabled Driver: {item['Path']}")

    # 4. Enabled Kexts exist (bundle + Info.plist + executable)
    enabled_kexts = set()
    for item in cfg.get("Kernel", {}).get("Add", []):
        if not item.get("Enabled"):
            continue
        bp = item["BundlePath"]
        enabled_kexts.add(bp)
        kdir = OC / "Kexts" / bp
        check(kdir.is_dir(), f"Missing enabled Kext dir: {bp}")
        if item.get("PlistPath"):
            check((kdir / item["PlistPath"]).is_file(), f"Missing Plist for {bp}")
        if item.get("ExecutablePath"):
            check((kdir / item["ExecutablePath"]).is_file(), f"Missing Executable for {bp}")

    for req_kext in ("Lilu.kext", "WhateverXe.kext", "RestrictEvents.kext", "SimpleHDA.kext", "AppleALC.kext"):
        check(req_kext in enabled_kexts, f"Required kext not enabled: {req_kext}")

    # 5. NUC11PAHi7 boot / dual-boot / safety invariants
    booter_q = cfg.get("Booter", {}).get("Quirks", {})
    kernel_q = cfg.get("Kernel", {}).get("Quirks", {})
    platform = cfg.get("PlatformInfo", {})
    nvram_add = cfg.get("NVRAM", {}).get("Add", {}).get("7C436110-AB2A-4BBB-A880-FE41995C9F82", {})
    boot_args = nvram_add.get("boot-args", "").split()

    check(booter_q.get("SetupVirtualMap") is False, "Booter.Quirks.SetupVirtualMap must be False on NUC11")
    check(kernel_q.get("AppleXcpmExtraMsrs") is True, "Kernel.Quirks.AppleXcpmExtraMsrs must be True on NUC11")
    check(kernel_q.get("CustomSMBIOSGuid") is True, "Kernel.Quirks.CustomSMBIOSGuid must be True for Windows dual-boot")
    check(platform.get("UpdateSMBIOSMode") == "Custom", "PlatformInfo.UpdateSMBIOSMode must be Custom for Windows dual-boot")
    check(platform.get("Generic", {}).get("SystemProductName") == "MacPro7,1", "Expected SMBIOS MacPro7,1")

    for req_arg in ("keepsyms=1", "-allow3d", "-disablegfxfirmware", "-wex-no-edp", "slide=95", "revpatch=sbvmm"):
        check(req_arg in boot_args, f"Missing required boot-arg: {req_arg}")
    for bad_arg in ("-wex-display-trace",):
        check(bad_arg not in boot_args, f"Forbidden boot-arg present (causes NUC11 panic): {bad_arg}")
    warn("-v" not in boot_args, "Verbose boot-arg -v is currently enabled")

    # 6. Forbidden Tiger Lake DeviceProperties
    igpu_props = cfg.get("DeviceProperties", {}).get("Add", {}).get("PciRoot(0x0)/Pci(0x2,0x0)", {})
    check("AAPL,GfxYTile" not in igpu_props, "Forbidden property AAPL,GfxYTile causes Tiger Lake GPU hang")
    check("tgl-tc-wiring" in igpu_props, "Missing tgl-tc-wiring on IGPU DeviceProperties")

    # 7. Patch file exists
    patch = ROOT / "patches" / "whateverxe-0.8.7-nuc11-vt-boardid.patch"
    check(patch.is_file(), f"Missing reproducible source patch: {patch.name}")

    if warnings:
        for w in warnings:
            print(f"WARN: {w}")
    if errors:
        for e in errors:
            print(f"FAIL: {e}")
        return 1

    print(f"OK: EFI/OC/config.plist verified ({len(enabled_kexts)} enabled kexts, all NUC11 invariants satisfied)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
