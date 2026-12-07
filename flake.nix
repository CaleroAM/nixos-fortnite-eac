{
  description = "Run Fortnite with Easy Anti-Cheat (EAC) Linux v2 on NixOS via Canonical-signed kernel & bootloader specialisation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  };

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      canonical = pkgs.callPackage ./pkgs/canonical-kernel.nix { };
    in
    {
      packages.${system} = {
        canonical-kernel = canonical.kernel;
        canonical-nvidia-open-modules = canonical.nvidiaOpenModules;
        canonical-signed-bootloader = canonical.signedBootloader;
        epic-games-launcher = pkgs.callPackage ./pkgs/epic-games-launcher.nix { };
        nixos-eac-check = pkgs.callPackage ./pkgs/eac-check.nix { };
        default = self.packages.${system}.epic-games-launcher;
      };

      nixosModules = {
        # Import inside `specialisation.fortnite-eac.configuration`
        fortnite-eac = import ./modules/fortnite-eac.nix;
        # Import in your top-level host configuration to install Microsoft/Canonical-signed
        # shimx64.efi + grubx64.efi onto your GRUB ESP (/boot)
        signed-bootloader = import ./modules/signed-bootloader.nix;
        default = self.nixosModules.fortnite-eac;
      };
    };
}
