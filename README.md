# nixos-fortnite-eac

Run **Fortnite** natively on **NixOS** with **Easy Anti-Cheat (EAC) Linux v2** (`code 301`) — without dual-booting or switching distributions.

> 🇪🇸 [Leer versión en español](./README.es.md)

**Verified working in live matches** on **NixOS 26.05 + Hyprland** (Intel Core i5-12500H, Intel Iris Xe + NVIDIA GeForce RTX 3050 Mobile, TPM 2.0, UEFI Secure Boot enabled, `GE-Proton11-14`, `easyanticheat_eos` v`0.1.7`).

---

## Why does this exist?

Epic Games' **Easy Anti-Cheat (EAC) Linux v2** does not install a proprietary kernel driver. Instead, it enforces a strict hardware-to-kernel chain of trust:

- **UEFI Secure Boot enabled** with recognized "well-known" signing keys (Microsoft UEFI CA + whitelisted distro CAs such as Canonical/Ubuntu, Fedora, Bazzite, CachyOS).
- **TPM 2.0 + Measured Boot** (`PCR7`).
- **Signed kernel and signed kernel modules** (`PKCS#7`) — local DKMS modules and user-generated Secure Boot keys (such as **Lanzaboote** / `sbctl` keys in `db` or local MOKs) fail with **EAC error `206`**.
- **`lockdown=integrity`**, **`kexec` disabled**, **IOMMU enabled** (`iommu.passthrough=0`), and **BPF LSM active**.
- Native `easyanticheat_eos` systemd socket/service (`@easyanticheat_eos`).

### Why This Works Even Though NixOS Is NOT on Epic's Whitelist

When Epic Games launched the Fortnite Linux beta, official support only listed distributions like Ubuntu, Fedora, Bazzite, CachyOS, Nobara, and Omarchy — leaving NixOS off the whitelist.

**What we proved experimentally on real hardware:**
1. **EAC Linux v2 does NOT reject NixOS's userspace:** It does **not** fail on `/etc/os-release` (`ID=nixos`), `/nix/store` paths, Hyprland, or a NixOS-generated `initrd`.
2. **What EAC Linux v2 actually attests** is the hardware-to-kernel chain of trust: official Microsoft CAs in UEFI `db`, a whitelisted distro CA in `MOKList` (Canonical), `shim` → signed `grub` → signed `vmlinuz` → PKCS#7-signed kernel modules (including `nvidia-580-open` and `ntsync`) under `lockdown=integrity`, TPM 2.0 (`PCR7`), `kexec` disabled, IOMMU enabled, and `BPF LSM` active.
3. Because we satisfy **every single cryptographic and kernel requirement genuinely** using unmodified Microsoft/Canonical-signed boot & kernel binaries underneath your NixOS rootfs, **EAC Linux v2 returns code `301` (`Easy Anti-Cheat successfully loaded in-game`) and lets you play real matches on NixOS** — without bypassing EAC, without patching the kernel, and without having Ubuntu installed.

### How this flake solves it (without bypassing or tampering with EAC)

Instead of trying to trick or patch the anti-cheat, this flake satisfies **every cryptographic and kernel requirement genuinely** while keeping 100% of your **NixOS userspace** (rootfs, `/home`, Hyprland/KDE/GNOME, apps):

```text
UEFI (Secure Boot ON — Microsoft CAs in db, Canonical CA in MOKList)
  └─► shimx64.efi (Microsoft UEFI CA 2011)
        └─► grubx64.efi (Canonical Secure Boot Signing 2022 v1)
              └─► /boot/EFI/ubuntu/grub.cfg ──► NixOS /boot/grub/grub.cfg
                    └─► NixOS specialisation: "fortnite-eac"
                          ├─► Canonical-signed vmlinuz-7.0.0-44-generic (untouched)
                          ├─► Canonical-signed kernel modules + ntsync + nvidia-580-open (580.196.07, PKCS#7)
                          └─► Your NixOS rootfs + NVIDIA 580.196.07 userspace + easyanticheat_eos + EpicGamesLauncher FHS
```

Your regular NixOS boot entry remains completely untouched. You do **not** need Ubuntu installed on your machine — Nix fetches the official signed `.deb` packages directly from Ubuntu's repositories (`security.ubuntu.com` / `archive.ubuntu.com`).

### Comparison with `samos667/eacnix`

Another great community project is [samos667/eacnix](https://github.com/samos667/eacnix), which uses Fedora/Bazzite signed kernels. **`nixos-fortnite-eac`** takes a complementary Canonical/Ubuntu HWE 7.0 approach with specific advantages for **NVIDIA & NVIDIA Optimus (hybrid laptop) + Hyprland/Wayland** setups:

- Uses Canonical's official **PKCS#7-signed NVIDIA `580.196.07-open` kernel modules** paired with exact `580.196.07` NixOS userspace (`mkDriver` + 32-bit libs + GSP firmware) — zero DKMS or local MOKs.
- Includes a ready-to-use **`EpicGamesLauncher` (`0.129.0`) FHS wrapper** with every NixOS/Wayland/Optimus fix baked in (`GIO_EXTRA_MODULES` TLS, Intel Mesa EGL for WebKitGTK UI + NVIDIA-only Vulkan ICDs for Fortnite, `ulimit -n 524288`, `ntsync`).
- Also supports **AMD** and **Intel** GPUs out of the box (using signed in-tree `amdgpu` / `i915` modules without building NVIDIA).

---

## Prerequisites

1. **UEFI Secure Boot keys (`db` and `MOKList`):**
   - Your UEFI `db` must contain official **Microsoft UEFI CA 2011 / 2023** certificates and **NO** local/custom keys (remove Lanzaboote / `sbctl` keys from `db` and any old local DKMS MOKs from `MOKList` via `mokutil --delete`).
   - *(Most PCs already ship with Microsoft CAs in `db`. If your OEM BIOS is missing them and throws EAC error `206`, see the [OEM BIOS Troubleshooting](#oem-bios-missing-microsoft-uefi-ca-eac-error-206) section below.)*
2. **BIOS settings:**
   - **TPM 2.0** (Intel PTT / AMD fTPM): `Enabled`
   - **IOMMU** (Intel VT-d / AMD-Vi): `Enabled`
   - **Secure Boot:** `Enabled` (turn on after running `nixos-rebuild switch`)
3. **GRUB EFI bootloader** on your NixOS host (`boot.loader.grub.enable = true; boot.loader.grub.efiSupport = true;`).
4. **Official `easyanticheat_eos` Linux daemon binary:**
   - This repository **does not redistribute** Epic Games' proprietary `easyanticheat_eos` binary.
   - Place the unmodified official `easyanticheat_eos` binary (v`0.1.7`+) at `/var/lib/easyanticheat_eos/bin/easyanticheat_eos` (chmod `0755`), or point `programs.fortnite-eac.eacBinaryPath` to its path. **Do not run `patchelf` on it** — this module runs it unmodified via `nix-ld` + `LD_LIBRARY_PATH`.

---

## Quick Start

### 1. Add the flake input

In your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixos-fortnite-eac = {
      url = "github:YOUR_USER/nixos-fortnite-eac";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, nixos-fortnite-eac, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./configuration.nix

        # 1. Top-level: install Microsoft/Canonical-signed shim + GRUB onto /boot
        nixos-fortnite-eac.nixosModules.signed-bootloader
        {
          boot.fortniteEacSignedBootloader = {
            enable = true;
            espMountPoint = "/boot";
            espUuid = "XXXX-XXXX"; # Find with: lsblk -f
          };
        }

        # 2. Specialisation: keeps your normal NixOS kernel & modules untouched
        {
          specialisation.fortnite-eac.configuration = {
            imports = [ nixos-fortnite-eac.nixosModules.fortnite-eac ];
            programs.fortnite-eac = {
              enable = true;
              cpuVendor = "intel";         # "intel" | "amd"
              gpu = "nvidia-optimus";      # "nvidia-optimus" | "nvidia" | "amd" | "intel"
              authorizedUsers = [ 1000 ];  # your numeric UID (`id -u`)
              # eacBinaryPath = ./path/to/easyanticheat_eos; # optional
            };
          };
        }
      ];
    };
  };
}
```

### 2. Rebuild NixOS

```bash
sudo nixos-rebuild switch --flake .#myhost
```

*(Your original unsigned `/boot/EFI/BOOT/BOOTX64.EFI` is automatically backed up as `/boot/EFI/BOOT/BOOTX64.EFI.nixos-unsigned`.)*

### 3. Enable Secure Boot & boot into `fortnite-eac`

1. Reboot → enter BIOS/UEFI → set **Secure Boot: `Enabled`** (do not clear/reset keys) → save and exit.
2. In your NixOS GRUB menu, choose **`NixOS - (fortnite-eac - ...)`**.
3. Once inside NixOS, run the built-in readiness checker:

```bash
nixos-eac-check
```

All checks (`Secure Boot`, `[integrity]`, `bpf` LSM, `kexec_load_disabled = 1`, `/dev/tpmrm0`, `/dev/ntsync`, `easyanticheat_eos.socket`, and `authorizedusers/<UID>`) should print **`[OK]`**.

### 4. Launch Epic Games Launcher & play Fortnite

```bash
EpicGamesLauncher
```

To return to your normal NixOS kernel (`6.x` + custom out-of-tree modules), disable Secure Boot in BIOS and pick your default `NixOS` entry in GRUB.

---

## Key Gotchas Solved by This Flake

| Issue on NixOS | Root Cause | Built-in Fix |
|---|---|---|
| `lsm=` duplicated in cmdline | NixOS emits `lsm=landlock,yama,bpf` via `security.lsm` | Forces `security.lsm` directly instead of duplicating in `boot.kernelParams` |
| WebKitGTK blank UI (`TLS support is not available`) | Missing `glib-networking` path inside `buildFHSEnv` | Exports `GIO_EXTRA_MODULES` + `SSL_CERT_FILE` |
| Launcher flickers / disappears on Hyprland | `cpuRendering=true` + `WEBKIT_DISABLE_DMABUF_RENDERER=1` breaks WebKitGTK's X11 compositing hole | Routes EGL to Mesa hardware (`50_mesa.json`, iGPU) while isolating Vulkan to NVIDIA |
| Fortnite crashes on `Intel D3D12` (Optimus laptops) | `vkd3d-proton` picks Intel Vulkan ICD over discrete NVIDIA | Pins `VK_DRIVER_FILES` / `VK_ICD_FILENAMES` strictly to 64/32-bit `nvidia_icd.json` |
| EAC rejects connection (`User 1000 not found`) | Missing `/var/lib/easyanticheat_eos/authorizedusers/<UID>` | Managed declaratively via `systemd.tmpfiles.rules` |
| Recursive `SIGSEGV` in `ntdll.so` (`save_context`) entering lobby | NixOS default soft `ulimit -n` is `1024` + `ntsync` unloaded | Raises `ulimit -n 524288` in wrapper and loads Canonical-signed `ntsync` |
| Periodic ~600 ms freezes / shader eviction on NVIDIA | Default 1 GB shader cache cap + `VK_NV_raw_access_chains` in `vkd3d-proton` | Sets `__GL_SHADER_DISK_CACHE_SIZE=4294967296` (4 GB) and `VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains` |

### Runtime Tips for Stutter-Free Gameplay

- **Keep `EpicGamesLauncher` open while playing** (e.g., on another workspace): closing it drops the local `EOSH` endpoint (`localhost:36783`), causing Fortnite to retry every few seconds and trigger periodic `~600 ms` stalls.
- **Enable *Pre-download Streamed Assets*** in Epic Games Launcher (`Fortnite` → `⋯` → **Options**) to avoid mid-match texture/cosmetic downloads and disk I/O hitches.
- **Keep `direct_scanout` disabled on hybrid NVIDIA Optimus + Wayland** (e.g., `render.direct_scanout = 0` on Hyprland): enabling direct scanout with XWayland + NVIDIA tiled buffer modifiers causes visual glitches (`Unsupported modifier, resource creation failed`).

---

## OEM BIOS Missing Microsoft UEFI CA (EAC Error `206`)

Some OEM laptops (e.g., **Acer Nitro AN515-58**, Insyde BIOS V2.19 with OEM `CN=linpus.com`) ship **without** `Microsoft Corporation UEFI CA 2011` or `Microsoft UEFI CA 2023` in UEFI `db`, causing **EAC error `206`** (*"This system's boot keys are not among them"*) even with official signed bootloaders.

Confirmed working fix (via `Setup Mode` + `efitools`):
1. Enter BIOS → clear/reset Secure Boot keys to enter **`Setup Mode`**.
2. Enroll in strict order **`db` → `KEK` → `PK`**:
   - **`db`**: ONLY the 5 official Microsoft certificates from [`microsoft/secureboot_objects`](https://github.com/microsoft/secureboot_objects/tree/main/PreSignedObjects/DB/Certificates) using Microsoft's official owner GUID (`77fa9abd-0359-4d32-bd60-28f4e78f784b`). **Zero local keys and zero manual hashes in `db`.**
   - **`KEK`**: `Microsoft Corporation KEK CA 2011` + `Microsoft Corporation KEK 2K CA 2023`.
   - **`PK`**: A local Platform Key solely to exit `Setup Mode` (**never** add `PK` to `db`). EAC v2 accepts a local `PK` as long as `db` and `MOKList` contain only official CAs.
3. Re-enable **Secure Boot** in BIOS.

---

## Disclaimer

This project is an independent community flake and is not affiliated with Epic Games, Canonical, or NixOS. It does **not** bypass, modify, or weaken Easy Anti-Cheat or Secure Boot — it runs unmodified, officially signed binaries under genuine hardware Secure Boot and kernel lockdown integrity mode.

## License

MIT — see [LICENSE](./LICENSE).
