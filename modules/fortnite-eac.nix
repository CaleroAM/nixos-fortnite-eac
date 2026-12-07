# NixOS specialisation module for Fortnite + Easy Anti-Cheat (EAC) Linux v2.
#
# Designed to be imported inside `specialisation.fortnite-eac.configuration` so
# your regular NixOS boot entry remains completely untouched.
{
  config,
  pkgs,
  lib,
  ...
}:

let
  cfg = config.programs.fortnite-eac;
  isNvidia = cfg.gpu == "nvidia" || cfg.gpu == "nvidia-optimus";

  canonical = pkgs.callPackage ../pkgs/canonical-kernel.nix { };
  eacCheck = pkgs.callPackage ../pkgs/eac-check.nix { };

  # Exact NVIDIA 580.196.07 userspace (64-bit + 32-bit + GSP firmware) matching
  # Canonical's PKCS#7-signed `linux-modules-nvidia-580-open-7.0.0-44-generic`.
  nvidia580Canonical =
    (pkgs.linuxPackages.nvidiaPackages.mkDriver {
      version = "580.196.07";
      sha256_64bit = "sha256-CqsFGNtTz3PEEtx/MrvIUMqV6DnYkj0N5L/0LByRac4=";
      # Non-null openSha256 enables the `firmware` output in nixpkgs generic.nix;
      # it is never fetched because `.open` is overridden below with Canonical's .ko files.
      openSha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
      useSettings = false;
      usePersistenced = false;
    })
    // {
      open = canonical.nvidiaOpenModules;
    };

  eacBinaryTarget =
    if cfg.eacBinaryPath != null then toString cfg.eacBinaryPath else "/var/lib/easyanticheat_eos/bin/easyanticheat_eos";

  epicGamesLauncher = pkgs.callPackage ../pkgs/epic-games-launcher.nix {
    gpuMode = cfg.gpu;
    eacBinaryPath = "/usr/local/bin/easyanticheat_eos";
  };
in
{
  options.programs.fortnite-eac = {
    enable = lib.mkEnableOption "Fortnite + Easy Anti-Cheat (EAC) Linux v2 environment using Canonical-signed kernel";

    cpuVendor = lib.mkOption {
      type = lib.types.enum [
        "intel"
        "amd"
      ];
      default = "intel";
      description = "CPU vendor used to select the IOMMU kernel parameter (`intel_iommu=on` vs `amd_iommu=on`) and KVM module.";
    };

    gpu = lib.mkOption {
      type = lib.types.enum [
        "nvidia-optimus"
        "nvidia"
        "amd"
        "intel"
      ];
      default = "nvidia-optimus";
      description = ''
        GPU setup:
        - `nvidia-optimus`: hybrid iGPU + discrete NVIDIA (routes launcher UI EGL to Mesa iGPU, Fortnite Vulkan to NVIDIA).
        - `nvidia`: discrete NVIDIA only (uses Canonical-signed nvidia-580-open + matching 580.196.07 userspace).
        - `amd` / `intel`: uses mainline signed `amdgpu` / `i915` modules included in Canonical's kernel (no NVIDIA driver needed).
      '';
    };

    authorizedUsers = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ 1000 ];
      description = "List of numeric UIDs authorized in `/var/lib/easyanticheat_eos/authorizedusers/<UID>`.";
    };

    eacBinaryPath = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Optional path to the unmodified official `easyanticheat_eos` Linux daemon binary.
        If `null`, `/usr/local/bin/easyanticheat_eos` symlinks to `/var/lib/easyanticheat_eos/bin/easyanticheat_eos`
        where you place the official unmodified binary (this flake does NOT redistribute Epic's proprietary binary).
      '';
    };

    enableNtsync = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Load Canonical's signed `ntsync` kernel module for Wine 11 / GE-Proton stability and performance.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        # --- 1. Canonical-signed 7.0.0-44-generic kernel ---
        boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor canonical.kernel);

        # Drop any unsigned out-of-tree modules from your normal NixOS config
        boot.extraModulePackages = lib.mkForce (lib.optional isNvidia canonical.nvidiaOpenModules);
        boot.blacklistedKernelModules = lib.mkForce [ ];
        boot.kernelModules = lib.mkForce (
          [ (if cfg.cpuVendor == "intel" then "kvm-intel" else "kvm-amd") ]
          ++ lib.optional cfg.enableNtsync "ntsync"
          ++ lib.optionals isNvidia [
            "nvidia"
            "nvidia_modeset"
            "nvidia_drm"
            "nvidia_uvm"
          ]
        );

        # --- 2. Mandatory EAC Linux v2 kernel parameters ---
        # Override NixOS's `security.lsm` directly to avoid duplicate `lsm=` flags.
        security.lsm = lib.mkForce [
          "landlock"
          "lockdown"
          "yama"
          "integrity"
          "apparmor"
          "bpf"
        ];

        boot.kernelParams = [
          "sysctl.kernel.kexec_load_disabled=1"
          "iommu.passthrough=0"
          (if cfg.cpuVendor == "intel" then "intel_iommu=on" else "amd_iommu=on")
          "lockdown=integrity"
        ];

        # --- 3. 32-bit graphics support for Proton/Wine ---
        hardware.graphics.enable32Bit = true;

        # --- 4. Unmodified easyanticheat_eos systemd socket + service ---
        # Runs the official binary unmodified (no patchelf) via nix-ld + LD_LIBRARY_PATH.
        programs.nix-ld.enable = true;
        programs.nix-ld.libraries = [
          pkgs.systemd
          pkgs.stdenv.cc.cc.lib
        ];

        systemd.tmpfiles.rules =
          [
            "d /usr/local/bin 0755 root root -"
            "d /var/lib/easyanticheat_eos 0755 root root -"
            "d /var/lib/easyanticheat_eos/bin 0755 root root -"
            "d /var/lib/easyanticheat_eos/authorizedusers 0755 root root -"
            "L+ /usr/local/bin/easyanticheat_eos - - - - ${eacBinaryTarget}"
          ]
          ++ map (
            uid: "f /var/lib/easyanticheat_eos/authorizedusers/${toString uid} 0644 root root -"
          ) cfg.authorizedUsers;

        systemd.sockets.easyanticheat_eos = {
          description = "Easy Anti-Cheat (Epic Online Services) - starts the anti-cheat service when a protected game launches";
          documentation = [ "https://easy.ac" ];
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenSequentialPacket = "@easyanticheat_eos";
          };
        };

        systemd.targets.sockets.unitConfig.Upholds = "easyanticheat_eos.socket";

        systemd.services.easyanticheat_eos = {
          description = "Easy Anti-Cheat (Epic Online Services)";
          documentation = [ "https://easy.ac" ];
          requires = [ "easyanticheat_eos.socket" ];
          unitConfig = {
            StartLimitIntervalSec = 10;
            StartLimitBurst = 20;
          };
          serviceConfig = {
            ExecStart = "/usr/local/bin/easyanticheat_eos";
            Type = "notify";
            NotifyAccess = "main";
            NonBlocking = true;
            TimeoutStartSec = 10;
            Environment = [
              "EAC_MODE_SERVICE=1"
              "LD_LIBRARY_PATH=${pkgs.systemd}/lib:${pkgs.stdenv.cc.cc.lib}/lib"
            ];
          };
        };

        # --- 5. Epic Games Launcher + diagnostic tools ---
        programs.gamemode.enable = true;
        environment.systemPackages = [
          epicGamesLauncher
          eacCheck
          pkgs.mokutil
          pkgs.efibootmgr
          pkgs.tpm2-tools
        ];
      }

      # NVIDIA-specific matching userspace 580.196.07
      (lib.mkIf isNvidia {
        hardware.nvidia = {
          package = lib.mkForce nvidia580Canonical;
          open = lib.mkForce true;
          nvidiaSettings = lib.mkForce false;
          nvidiaPersistenced = lib.mkForce false;
          powerManagement.kernelSuspendNotifier = lib.mkForce false;
        };
      })
    ]
  );
}
