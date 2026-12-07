# nixos-fortnite-eac

Ejecuta **Fortnite** de forma nativa en **NixOS** con **Easy Anti-Cheat (EAC) Linux v2** (`código 301`), sin dual-boot diario ni cambiar de distribución.

> 🇺🇸 [Read English README](./README.md)

**Verificado entrando a partida real** en **NixOS 26.05 + Hyprland** (Intel Core i5-12500H, Intel Iris Xe + NVIDIA GeForce RTX 3050 Mobile, TPM 2.0, UEFI Secure Boot activado, `GE-Proton11-14`, `easyanticheat_eos` v`0.1.7`).

---

## ¿Por qué funciona aunque NixOS NO esté en la lista blanca de Epic?

Cuando Epic Games lanzó la beta de Fortnite en Linux, solo listó distros como Ubuntu, Fedora, Bazzite, CachyOS, Nobara y Omarchy — **NixOS no está en la lista blanca oficial**.

**Lo que demostramos experimentalmente en hardware real:**
1. **EAC Linux v2 NO rechaza el espacio de usuario de NixOS:** No bloquea `/etc/os-release` (`ID=nixos`), ni `/nix/store`, ni Hyprland, ni un `initrd` generado por NixOS.
2. **Lo que EAC Linux v2 realmente valida** es la cadena criptográfica de hardware y kernel: certificados oficiales de Microsoft en UEFI `db`, CA de distro aprobada en `MOKList` (Canonical), `shim` → `grub` firmado → `vmlinuz` firmado → módulos `.ko` firmados con PKCS#7 (incluyendo `nvidia-580-open` y `ntsync`) bajo `lockdown=integrity`, TPM 2.0 (`PCR7`), `kexec` deshabilitado, IOMMU sin passthrough y `BPF LSM` activo.
3. Al cumplir **genuinamente al 100% todos esos requisitos criptográficos** usando los binarios oficiales intactos de Microsoft y Canonical debajo del rootfs de NixOS (dentro de una **`specialisation`** `fortnite-eac`), **EAC Linux v2 responde código `301` (`Easy Anti-Cheat successfully loaded in-game`) y deja entrar a partida real en NixOS** — sin falsificar el anti-cheat, sin tocar tu arranque normal y sin necesitar Ubuntu instalado.

**No necesitas tener Ubuntu instalado:** Nix descarga directamente los `.deb` oficiales firmados desde `security.ubuntu.com` / `archive.ubuntu.com`, el userspace NVIDIA `580.196.07` oficial desde `download.nvidia.com` y `EpicGamesLauncher` desde Epic Games.

### Diferencia frente a `samos667/eacnix`
[samos667/eacnix](https://github.com/samos667/eacnix) usa kernels firmados de Fedora/Bazzite. **`nixos-fortnite-eac`** usa **Ubuntu 24.04 HWE 7.0 (`7.0.0-44-generic`)** de Canonical con ventajas específicas para **NVIDIA / NVIDIA Optimus (laptops híbridas) + Hyprland/Wayland**:
- Incluye los módulos **`nvidia-580-open` (`580.196.07`) pre-firmados (PKCS#7) por Canonical** emparejados con el userspace exacto `580.196.07` en NixOS (cero DKMS ni MOKs locales).
- Empaqueta **`EpicGamesLauncher` (`0.130.0`) en `buildFHSEnv`** ya parcheado contra todos los problemas reales en NixOS/Hyprland/Optimus (`GIO_EXTRA_MODULES` TLS, EGL Mesa hardware en iGPU para la UI + Vulkan exclusivo en NVIDIA `VK_DRIVER_FILES` para Fortnite, `ulimit -n 524288`, caché NVIDIA de 4 GB, `VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains`, `ntsync`).
- También soporta GPUs **AMD** e **Intel** (usando `amdgpu`/`i915` firmados dentro del kernel de Canonical).

---

## Requisitos previos

1. **Claves UEFI limpias (`db` y `MOKList`):**
   - `db` debe tener solo certificados oficiales de Microsoft (`Microsoft UEFI CA 2011/2023`) y **cero claves locales** (sin Lanzaboote/`sbctl` en `db`, ni MOKs viejos de DKMS en `MOKList`).
   - *(Si tu BIOS OEM no trae las CAs de Microsoft de fábrica y da error EAC `206`, revisa la sección OEM BIOS en [README.md](./README.md#oem-bios-missing-microsoft-uefi-ca-eac-error-206)).*
2. **BIOS:** TPM 2.0 y IOMMU (VT-d / AMD-Vi) activados; **Secure Boot: `Enabled`** tras hacer `nixos-rebuild switch`.
3. **GRUB EFI** en NixOS (`boot.loader.grub.enable = true; boot.loader.grub.efiSupport = true;`).
4. **Binario oficial `easyanticheat_eos` (sin redistribución):**
   - Por licencia de Epic Games, este repositorio **no incluye** el binario propietario `easyanticheat_eos`.
   - Coloca el binario oficial sin modificar (`v0.1.7+`, **sin `patchelf`**) en `/var/lib/easyanticheat_eos/bin/easyanticheat_eos` (`chmod 0755`) o indica su ruta en `programs.fortnite-eac.eacBinaryPath`.

---

## Uso rápido

Revisa el ejemplo completo de `flake.nix` en [README.md](./README.md#quick-start):
1. Importa `nixosModules.signed-bootloader` en tu host principal configurando `boot.fortniteEacSignedBootloader.espUuid` (el UUID FAT32 de `/boot` según `lsblk -f`).
2. Importa `nixosModules.fortnite-eac` dentro de `specialisation.fortnite-eac.configuration` eligiendo tu `cpuVendor`, `gpu` y `authorizedUsers`.
3. Ejecuta `sudo nixos-rebuild switch --flake .#<host>`.
4. Reinicia → activa **Secure Boot** en BIOS → elige **`NixOS - (fortnite-eac)`** en GRUB.
5. Verifica con `nixos-eac-check` y lanza `EpicGamesLauncher`.

---

## Consejos de rendimiento y estabilidad

- **No cierres `EpicGamesLauncher` mientras juegas** (déjalo en otro workspace): si lo cierras se cae el servicio local `EOSH` (`localhost:36783`) y Fortnite reintenta la conexión cada pocos segundos causando congelamientos periódicos de `~600 ms`.
- **Activa *Pre-download Streamed Assets*** en el Epic Games Launcher (`Fortnite` → `⋯` → **Opciones**) para evitar descargas de texturas/skins y tirones de disco en medio de la partida.
- **Evita `direct_scanout` en laptops híbridas NVIDIA Optimus + Wayland** (p. ej. `render.direct_scanout = 0` en Hyprland): activarlo con XWayland + modificadores de buffer de NVIDIA provoca glitches visuales (`Unsupported modifier, resource creation failed`).

---

## Licencia

MIT — ver [LICENSE](./LICENSE).
