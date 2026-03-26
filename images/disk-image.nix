{ pkgs ? import <nixpkgs> {}
, automata-repo ? /root/automata
}:

let
  system = "x86_64-linux";
  # Import nixpkgs with NixOS support
  nixpkgs' = import pkgs.path {
    inherit system;
    config = {};
  };
in

nixpkgs'.nixosSystem {
  inherit system;
  modules = [
    (import ./modules/automata.nix { pkgs = nixpkgs'; inherit automata-repo; })
    (pkgs.path + "/nixos/modules/profiles/qemu-guest.nix")
    ({ config, lib, ... }: {
      # Automata source
      environment.etc."automata/source".source = automata-repo;

      # Boot config
      boot.loader.grub.device = lib.mkDefault "/dev/sda";
      boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

      # Systemd service to import automata image
      systemd.services.automata-import = {
        wantedBy = [ "multi-user.target" ];
        after = [ "k3s.service" ];
        serviceConfig.Type = "oneshot";
        script = ''
          set -e
          if ! k3s ctr images ls | grep -q "automata:local"; then
            if [ -f /var/lib/automata/automata-local.tar ]; then
              k3s ctr images import /var/lib/automata/automata-local.tar
            fi
          fi
        '';
      };
    })
  ];
}
