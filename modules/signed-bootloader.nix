# Top-level NixOS module to install Microsoft-signed `shimx64.efi` and
# Canonical-signed `grubx64.efi` onto your GRUB EFI System Partition (`/boot`).
#
# Import this in your TOP-LEVEL host configuration (NOT inside the specialisation),
# because NixOS runs bootloader installation from the base system configuration.
{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.boot.fortniteEacSignedBootloader;
  signedBootloader = (pkgs.callPackage ../pkgs/canonical-kernel.nix { }).signedBootloader;
in
{
  options.boot.fortniteEacSignedBootloader = {
    enable = lib.mkEnableOption "Install Microsoft-signed shimx64.efi + Canonical-signed grubx64.efi onto GRUB ESP";

    espMountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/boot";
      description = "Mount point of your EFI System Partition (ESP).";
    };

    espUuid = lib.mkOption {
      type = lib.types.str;
      example = "BAC7-BD68";
      description = "FAT32 filesystem UUID of your EFI System Partition (`lsblk -f` / `blkid`).";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.boot.loader.grub.enable && config.boot.loader.grub.efiSupport;
        message = "`boot.fortniteEacSignedBootloader` requires `boot.loader.grub.enable = true` and `boot.loader.grub.efiSupport = true`.";
      }
      {
        assertion = cfg.espUuid != "";
        message = "Set `boot.fortniteEacSignedBootloader.espUuid` to the FAT32 UUID of your ESP (check with `lsblk -f`).";
      }
    ];

    # Avoid `insmod png` in NixOS's generated grub.cfg (png.mod is not built into
    # Canonical's signed grubx64.efi and would trigger a Secure Boot warning).
    boot.loader.grub.splashImage = lib.mkDefault null;

    boot.loader.grub.extraInstallCommands = ''
      ESP="${cfg.espMountPoint}"
      if [ -f "$ESP/EFI/BOOT/BOOTX64.EFI" ] && [ ! -f "$ESP/EFI/BOOT/BOOTX64.EFI.nixos-unsigned" ]; then
        ${pkgs.coreutils}/bin/cp -a "$ESP/EFI/BOOT/BOOTX64.EFI" "$ESP/EFI/BOOT/BOOTX64.EFI.nixos-unsigned"
      fi
      ${pkgs.coreutils}/bin/install -Dm644 ${signedBootloader}/shimx64.efi "$ESP/EFI/BOOT/BOOTX64.EFI"
      ${pkgs.coreutils}/bin/install -Dm644 ${signedBootloader}/mmx64.efi "$ESP/EFI/BOOT/mmx64.efi"
      ${pkgs.coreutils}/bin/install -Dm644 ${signedBootloader}/grubx64.efi "$ESP/EFI/BOOT/grubx64.efi"
      ${pkgs.coreutils}/bin/mkdir -p "$ESP/EFI/ubuntu"
      ${pkgs.coreutils}/bin/cat > "$ESP/EFI/ubuntu/grub.cfg" <<'EOF'
      search --no-floppy --fs-uuid --set=root ${cfg.espUuid}
      set prefix=($root)/grub
      configfile ($root)/grub/grub.cfg
      EOF
    '';
  };
}
