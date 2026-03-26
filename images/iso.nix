{ pkgs, module, system, automata-repo }:

pkgs.nixosSystem {
  inherit system;
  modules = [
    module
    ({ config, lib, ... }: {
      imports = [ <nixpkgs/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix> ];

      # Automata source
      environment.etc."automata/source".source = "${automata-repo}";

      # Boot config
      boot.loader.grub.device = "nodev";
      boot.loader.efi.canTouchEfiVariables = true;
    })
  ];
}
