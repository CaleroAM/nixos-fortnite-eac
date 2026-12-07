# Official Microsoft/Canonical-signed Ubuntu 24.04 HWE 7.0 kernel, modules,
# NVIDIA 580.196.07 open kernel modules, and UEFI shim + GRUB bootloader.
#
# IMPORTANT: No binary (.efi, vmlinuz, .ko, .ko.zst) is modified, stripped,
# patched, or re-signed. All UEFI PE/COFF and kernel PKCS#7 signatures from
# Microsoft and Canonical remain 100% intact for Easy Anti-Cheat Linux v2.
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  linux,
}:

let
  kver = "7.0.0-44-generic";

  linuxImageDeb = fetchurl {
    url = "http://security.ubuntu.com/ubuntu/pool/main/l/linux-signed-hwe-7.0/linux-image-7.0.0-44-generic_7.0.0-44.44~24.04.1_amd64.deb";
    sha256 = "7abe2cbea8e7e6db8ced62cfe9917a8f2e781b8aeb83d5d08d0cfc298e4cc014";
  };

  linuxModulesDeb = fetchurl {
    url = "http://security.ubuntu.com/ubuntu/pool/main/l/linux-hwe-7.0/linux-modules-7.0.0-44-generic_7.0.0-44.44~24.04.1_amd64.deb";
    sha256 = "17c1f3a8d3f8e8b0a7fac53939fb90066e2f7a8cd576413e6264d99fa1152683";
  };

  nvidiaOpenDeb = fetchurl {
    url = "http://security.ubuntu.com/ubuntu/pool/restricted/l/linux-restricted-signatures-hwe-7.0/linux-modules-nvidia-580-open-7.0.0-44-generic_7.0.0-44.44~24.04.1+1_amd64.deb";
    sha256 = "b82f8ea185864f57520c0710f4d99c143acd63adc5ad7f16dd83713b604c1db6";
  };

  shimSignedDeb = fetchurl {
    url = "http://archive.ubuntu.com/ubuntu/pool/main/s/shim-signed/shim-signed_1.58+15.8-0ubuntu1_amd64.deb";
    sha256 = "ba9b5d80e5d886c30664f2bebfb5c2fcce3b9b40f16fc46cba49c19a91c8059c";
  };

  grubSignedDeb = fetchurl {
    url = "http://security.ubuntu.com/ubuntu/pool/main/g/grub2-signed/grub-efi-amd64-signed_1.202.5+2.12-1ubuntu7.3_amd64.deb";
    sha256 = "8bd5cd99c3af82aab23af0f15f54c91799f343416412e122df661ef36a44a511";
  };

  kernelConfigfile = stdenvNoCC.mkDerivation {
    pname = "linux-ubuntu-signed-config";
    version = kver;
    dontUnpack = true;
    dontFixup = true;
    nativeBuildInputs = [ dpkg ];
    installPhase = ''
      mkdir -p work
      dpkg-deb -x ${linuxModulesDeb} work
      cp work/boot/config-${kver} $out
    '';
  };

  # lib.makeOverridable allows nixos/modules/system/boot/kernel.nix to call
  # `super.kernel.override { inherit randstructSeed kernelPatches features; }`
  # without trying to rebuild or alter the signed Canonical binary.
  mkKernel = lib.makeOverridable (
    {
      randstructSeed ? "",
      kernelPatches ? [ ],
      features ? { },
    }:
    stdenvNoCC.mkDerivation {
      pname = "linux-ubuntu-signed";
      version = kver;

      dontUnpack = true;
      dontConfigure = true;
      dontBuild = true;
      dontStrip = true;
      dontPatchELF = true;
      dontPatchShebangs = true;
      dontFixup = true;

      nativeBuildInputs = [ dpkg ];

      installPhase = ''
        mkdir -p work $out
        dpkg-deb -x ${linuxImageDeb} work
        dpkg-deb -x ${linuxModulesDeb} work

        cp -a work/boot/vmlinuz-${kver} $out/bzImage
        if [ -f work/boot/System.map-${kver} ]; then
          cp -a work/boot/System.map-${kver} $out/System.map
        fi
        if [ -f work/boot/config-${kver} ]; then
          cp -a work/boot/config-${kver} $out/config
        fi

        mkdir -p $out/lib/modules
        if [ -d work/usr/lib/modules/${kver} ]; then
          cp -a work/usr/lib/modules/${kver} $out/lib/modules/${kver}
        elif [ -d work/lib/modules/${kver} ]; then
          cp -a work/lib/modules/${kver} $out/lib/modules/${kver}
        else
          echo "ERROR: /lib/modules/${kver} not found in linux-modules .deb" >&2
          exit 1
        fi
      '';

      passthru = {
        modDirVersion = kver;
        baseVersion = "7.0.0";
        isLTS = false;
        isZen = false;
        config = linux.config;
        configfile = kernelConfigfile;
        kernelAtLeast = lib.versionAtLeast "7.0.0";
        kernelOlder = lib.versionOlder "7.0.0";
        features = {
          efiBootStub = true;
          ia32Emulation = true;
          netfilterRPFilter = true;
          iwmmxt = false;
        } // features;
      };

      meta = {
        description = "Canonical-signed Ubuntu HWE kernel ${kver} for Easy Anti-Cheat Linux v2";
        platforms = [ "x86_64-linux" ];
      };
    }
  );

  nvidiaOpenModules = stdenvNoCC.mkDerivation {
    pname = "linux-modules-nvidia-580-open-canonical";
    version = "580.196.07-${kver}";

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    dontPatchELF = true;
    dontPatchShebangs = true;
    dontFixup = true;

    nativeBuildInputs = [ dpkg ];

    installPhase = ''
      mkdir -p work $out/lib/modules
      dpkg-deb -x ${nvidiaOpenDeb} work

      if [ -d work/usr/lib/modules/${kver} ]; then
        cp -a work/usr/lib/modules/${kver} $out/lib/modules/${kver}
      elif [ -d work/lib/modules/${kver} ]; then
        cp -a work/lib/modules/${kver} $out/lib/modules/${kver}
      else
        echo "ERROR: /lib/modules/${kver} not found in linux-modules-nvidia-580-open .deb" >&2
        exit 1
      fi
    '';

    meta = {
      description = "Canonical PKCS#7-signed NVIDIA 580.196.07 open kernel modules for ${kver}";
      platforms = [ "x86_64-linux" ];
    };
  };

  signedBootloader = stdenvNoCC.mkDerivation {
    pname = "ubuntu-signed-shim-grub";
    version = "1.58-2.12";

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    dontPatchELF = true;
    dontPatchShebangs = true;
    dontFixup = true;

    nativeBuildInputs = [ dpkg ];

    installPhase = ''
      mkdir -p work $out
      dpkg-deb -x ${shimSignedDeb} work
      dpkg-deb -x ${grubSignedDeb} work

      # shimx64.efi.signed.latest (signed by Microsoft Corporation UEFI CA 2011)
      cp -a work/usr/lib/shim/shimx64.efi.signed.latest $out/shimx64.efi
      cp -a work/usr/lib/shim/mmx64.efi $out/mmx64.efi
      cp -a work/usr/lib/grub/x86_64-efi-signed/grubx64.efi.signed $out/grubx64.efi
    '';

    meta = {
      description = "Microsoft-signed shimx64.efi and Canonical-signed grubx64.efi";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  kernel = mkKernel { };
  inherit nvidiaOpenModules signedBootloader;
}
