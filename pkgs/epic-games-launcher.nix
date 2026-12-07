# Epic Games Launcher (Linux beta 0.130.0) wrapped in buildFHSEnv for NixOS
# with 64-bit + 32-bit Proton/Wine/Vulkan libraries, WebKitGTK TLS support,
# elevated file descriptor limit (ulimit -n), and optional Optimus GPU routing.
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  buildFHSEnv,
  writeShellScript,
  symlinkJoin,
  glib-networking,
  gpuMode ? "nvidia-optimus", # "nvidia-optimus" | "nvidia" | "amd" | "intel"
  eacBinaryPath ? "/var/lib/easyanticheat_eos/bin/easyanticheat_eos",
}:

let
  version = "0.130.0+ge0f031e";

  eglDeb = fetchurl {
    url = "https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncher-x86_64.deb";
    hash = "sha256-ilimo/owJikImMHfAaNKUYNTMN2gSjExcMs0e9DrxkY=";
  };

  eglUnpacked = stdenvNoCC.mkDerivation {
    pname = "epic-games-launcher-unpacked";
    inherit version;

    dontUnpack = true;
    dontStrip = true;
    dontPatchELF = true;
    dontFixup = true;

    nativeBuildInputs = [ dpkg ];

    installPhase = ''
      mkdir -p $out
      dpkg-deb -x ${eglDeb} $out
    '';
  };

  gpuEnv =
    if gpuMode == "nvidia-optimus" then
      ''
        # Route WebKitGTK EGL to Mesa hardware (iGPU) to avoid NVIDIA DRI2 freezes
        # and software-GL compositing glitches, while forcing Vulkan (Proton/Fortnite)
        # exclusively to the discrete NVIDIA GPU.
        export __EGL_VENDOR_LIBRARY_FILENAMES="/usr/share/glvnd/egl_vendor.d/50_mesa.json"
        export VK_DRIVER_FILES="/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json:/run/opengl-driver-32/share/vulkan/icd.d/nvidia_icd.json"
        export VK_ICD_FILENAMES="$VK_DRIVER_FILES"
        export __NV_PRIME_RENDER_OFFLOAD="''${__NV_PRIME_RENDER_OFFLOAD:-1}"
        export __VK_LAYER_NV_optimus="''${__VK_LAYER_NV_optimus:-NVIDIA_only}"
        export __GL_SHADER_DISK_CACHE=1
        export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1
        export __GL_SHADER_DISK_CACHE_SIZE=4294967296
        export VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains
      ''
    else if gpuMode == "nvidia" then
      ''
        export VK_DRIVER_FILES="/run/opengl-driver/share/vulkan/icd.d/nvidia_icd.json:/run/opengl-driver-32/share/vulkan/icd.d/nvidia_icd.json"
        export VK_ICD_FILENAMES="$VK_DRIVER_FILES"
        export __GL_SHADER_DISK_CACHE=1
        export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1
        export __GL_SHADER_DISK_CACHE_SIZE=4294967296
        export VKD3D_DISABLE_EXTENSIONS=VK_NV_raw_access_chains
      ''
    else
      "";

  launchScript = writeShellScript "epic-games-launcher-run" ''
    set -euo pipefail

    # Raise open file descriptors limit (NixOS default soft limit of 1024 causes
    # Unreal Engine 5 / Fortnite + Proton crashes when loading the lobby) and
    # disable Wine/Fortnite coredumps (avoids multi-GB SSD writes on game exit).
    ulimit -n 524288 2>/dev/null || true
    ulimit -c 0 2>/dev/null || true

    # Enable GnuTLS backend for WebKitGTK / libsoup inside buildFHSEnv
    export GIO_EXTRA_MODULES="${glib-networking}/lib/gio/modules"
    export SSL_CERT_FILE="/etc/ssl/certs/ca-certificates.crt"

    ${gpuEnv}

    exec "${eglUnpacked}/usr/bin/EpicGamesLauncher" "$@"
  '';

  eglFhs = buildFHSEnv {
    name = "EpicGamesLauncher";
    runScript = launchScript;

    # Expose /usr/local/bin/easyanticheat_eos inside the FHS rootfs pointing to the
    # host binary path (so the launcher detects the installed EAC service without
    # redistributing Epic's proprietary binary inside this flake).
    extraBuildCommands = lib.optionalString (eacBinaryPath != null) ''
      mkdir -p $out/usr/local/bin
      ln -s ${eacBinaryPath} $out/usr/local/bin/easyanticheat_eos
    '';

    targetPkgs =
      pkgs: with pkgs; [
        webkitgtk_4_1
        gtk3
        glib
        glib-networking
        gsettings-desktop-schemas
        libsoup_3
        libsecret
        dbus
        cairo
        gdk-pixbuf
        pango
        atk
        at-spi2-atk
        at-spi2-core
        harfbuzz
        librsvg
        adwaita-icon-theme
        hicolor-icon-theme

        mesa
        libglvnd
        vulkan-loader
        vulkan-tools
        libdrm
        libva
        ocl-icd
        alsa-lib
        libpulseaudio
        pipewire
        wayland
        libxkbcommon
        libx11
        libxext
        libxrandr
        libxi
        libxcursor
        libxfixes
        libxrender
        libxscrnsaver
        libxtst
        libxcomposite
        libxdamage
        libxcb
        libxcb-wm
        libxcb-image
        libxcb-keysyms
        libxcb-render-util

        nss
        nspr
        openssl
        curl
        zlib
        zstd
        bzip2
        xz
        libpng
        libjpeg
        freetype
        fontconfig
        systemd
        udev
        stdenv.cc.cc.lib
        python3
        cabextract
        p7zip
        unzip
        xdg-utils
        gamemode
        mangohud
        SDL2
        gst_all_1.gstreamer
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
        gst_all_1.gst-plugins-bad
        gst_all_1.gst-plugins-ugly
      ];

    multiPkgs =
      pkgs: with pkgs; [
        glibc
        stdenv.cc.cc.lib
        zlib
        zstd
        bzip2
        libglvnd
        vulkan-loader
        mesa
        libdrm
        libva
        alsa-lib
        libpulseaudio
        pipewire
        dbus
        udev
        openssl
        gnutls
        openldap
        libxml2
        libpng
        libjpeg
        freetype
        fontconfig
        SDL2
        libx11
        libxext
        libxrandr
        libxi
        libxcursor
        libxfixes
        libxrender
        libxcomposite
        libxdamage
        libxcb
        gst_all_1.gstreamer
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
      ];
  };
in
symlinkJoin {
  name = "epic-games-launcher-${version}";
  paths = [ eglFhs ];
  postBuild = ''
    ln -s EpicGamesLauncher $out/bin/epic-games-launcher
    mkdir -p $out/share/applications $out/share/icons
    cp -r ${eglUnpacked}/usr/share/icons/* $out/share/icons/
    cp ${eglUnpacked}/usr/share/applications/epic-games-launcher.desktop $out/share/applications/
    substituteInPlace $out/share/applications/epic-games-launcher.desktop \
      --replace-warn 'Exec=/usr/bin/EpicGamesLauncher' "Exec=$out/bin/EpicGamesLauncher" \
      --replace-warn 'Exec=EpicGamesLauncher' "Exec=$out/bin/EpicGamesLauncher"
  '';

  meta = {
    description = "Epic Games Launcher (Linux beta) wrapped in FHS for Proton + EAC Linux v2";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
