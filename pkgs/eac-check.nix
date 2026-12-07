# Diagnostic CLI (`nixos-eac-check`) to verify every Easy Anti-Cheat Linux v2
# requirement on NixOS before launching Fortnite.
{
  writeShellApplication,
  mokutil,
  procps,
  systemd,
  coreutils,
  gnugrep,
}:

writeShellApplication {
  name = "nixos-eac-check";
  runtimeInputs = [
    mokutil
    procps
    systemd
    coreutils
    gnugrep
  ];
  text = ''
    pass=0
    fail=0

    ok()   { printf '\033[32m[OK]\033[0m   %s\n' "$1"; pass=$((pass + 1)); }
    bad()  { printf '\033[31m[FAIL]\033[0m %s\n' "$1"; fail=$((fail + 1)); }
    info() { printf '\033[36m[INFO]\033[0m %s\n' "$1"; }

    echo "=== NixOS Easy Anti-Cheat Linux v2 Readiness Check ==="
    info "Kernel: $(uname -r)"

    if mokutil --sb-state 2>/dev/null | grep -q "SecureBoot enabled"; then
      ok "UEFI Secure Boot is enabled"
    else
      bad "UEFI Secure Boot is NOT enabled ($(mokutil --sb-state 2>&1 || true))"
    fi

    if grep -q '\[integrity\]' /sys/kernel/security/lockdown 2>/dev/null; then
      ok "Kernel lockdown mode is [integrity]"
    else
      bad "Kernel lockdown is NOT [integrity] ($(cat /sys/kernel/security/lockdown 2>&1 || echo missing))"
    fi

    if grep -qw 'bpf' /sys/kernel/security/lsm 2>/dev/null; then
      ok "BPF LSM is active ($(cat /sys/kernel/security/lsm))"
    else
      bad "BPF LSM is NOT active ($(cat /sys/kernel/security/lsm 2>&1 || echo missing))"
    fi

    if [ "$(sysctl -n kernel.kexec_load_disabled 2>/dev/null || echo 0)" = "1" ]; then
      ok "kexec is disabled (kernel.kexec_load_disabled = 1)"
    else
      bad "kexec is NOT disabled (need sysctl.kernel.kexec_load_disabled=1)"
    fi

    if [ -e /dev/tpmrm0 ]; then
      ok "TPM 2.0 device present (/dev/tpmrm0)"
    else
      bad "TPM 2.0 device missing (/dev/tpmrm0)"
    fi

    if [ -e /dev/ntsync ]; then
      ok "ntsync kernel driver active (/dev/ntsync)"
    else
      info "ntsync not loaded (optional, recommended for Proton/UE5 stability)"
    fi

    if [ -x /usr/local/bin/easyanticheat_eos ]; then
      ok "EAC daemon binary found (/usr/local/bin/easyanticheat_eos)"
    else
      bad "EAC daemon binary missing at /usr/local/bin/easyanticheat_eos"
    fi

    if systemctl is-active --quiet easyanticheat_eos.socket; then
      ok "easyanticheat_eos.socket is active (listening)"
    else
      bad "easyanticheat_eos.socket is NOT listening"
    fi

    uid="$(id -u)"
    if [ -f "/var/lib/easyanticheat_eos/authorizedusers/$uid" ]; then
      ok "Current UID ($uid) is authorized in /var/lib/easyanticheat_eos/authorizedusers/"
    else
      bad "Current UID ($uid) missing from /var/lib/easyanticheat_eos/authorizedusers/"
    fi

    echo ""
    echo "--- Enrolled MOKs (must ONLY contain trusted distro CAs, no local DKMS keys) ---"
    mokutil --list-enrolled 2>/dev/null | grep -E 'Subject:|Issuer:' || echo "(none or mokutil unavailable)"

    echo ""
    echo "Summary: $pass passed, $fail failed."
    exit "$fail"
  '';
}
