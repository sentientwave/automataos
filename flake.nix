{
  description = "AutomataOS - NixOS image with Automata k8s deployment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    automata.url = "github:sentientwave/automata";
    automata.flake = false;
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      automata-repo = if builtins.pathExists /root/automata then /root/automata else inputs.automata.outPath;
      lib = nixpkgs.lib;
      qemuProfile = import (nixpkgs + "/nixos/modules/profiles/qemu-guest.nix");
      
      makeImage = system: 
        let
          nixosSystem = lib.nixosSystem {
            inherit system;
            modules = [
              ./modules/automata.nix
              ./modules/qemu-guest.nix
              qemuProfile
              ({ config, lib, pkgs, ... }: {
                environment.etc."automata/source".source = automata-repo;
                nixpkgs.hostPlatform = system;
              })
            ];
          };
        in
        nixosSystem.config.system.build.vm;
    in
    {
      packages.x86_64-linux = {
        automata-image = makeImage "x86_64-linux";
      };

      defaultPackage.x86_64-linux = self.packages.x86_64-linux.automata-image;

      apps.x86_64-linux = {
        run-vm = {
          type = "app";
          program = "${self.packages.x86_64-linux.automata-image}/bin/run-nixos-vm";
        };
        test-vm = {
          type = "app";
          program = lib.getExe (nixpkgs.legacyPackages.x86_64-linux.writeScriptBin "run-automata-vm" ''
            #!${nixpkgs.legacyPackages.x86_64-linux.bash}/bin/bash
            set -e
            VM_DIR=$(mktemp -d)
            export NIX_DISK_IMAGE="$VM_DIR/nixos.qcow2"
            echo "Starting AutomataOS VM (x86_64)..."
            echo "VM dir: $VM_DIR"
            "${self.packages.x86_64-linux.automata-image}/bin/run-nixos-vm" "$@"
            rm -rf "$VM_DIR"
          '');
        };
        run-vm-host = {
          type = "app";
          program = lib.getExe (nixpkgs.legacyPackages.x86_64-linux.writeScriptBin "run-automata-vm-host" ''
            #!${nixpkgs.legacyPackages.x86_64-linux.bash}/bin/bash
            set -e
            VM_DIR="''${VM_DIR:-./vm-disk}"
            export NIX_DISK_IMAGE="''${NIX_DISK_IMAGE:-$VM_DIR/nixos.qcow2}"
            mkdir -p "$(dirname "$NIX_DISK_IMAGE")"
            if [ ! -f "$NIX_DISK_IMAGE" ]; then
              echo "Creating disk image at $NIX_DISK_IMAGE..."
              qemu-img create -f qcow2 "$NIX_DISK_IMAGE" 10G
            fi
            echo "Starting AutomataOS VM with host CPU..."
            echo "  CPU: host"
            echo "  Memory: 2048M"
            echo "  Disk: $NIX_DISK_IMAGE"
            "${self.packages.x86_64-linux.automata-image}/bin/run-nixos-vm" \
              -cpu host \
              -m 2048 \
              -nographic \
              "$@"
          '');
        };
      };

      devShells.x86_64-linux.default = nixpkgs.legacyPackages.x86_64-linux.mkShell {
        buildInputs = with nixpkgs.legacyPackages.x86_64-linux; [
          nix
          nixpkgs-fmt
          qemu_kvm
          ovmf
        ];
        shellHook = ''
          echo "AutomataOS Dev Shell"
          echo "-------------------"
          echo "Build image: nix build"
          echo "Run VM:      nix run .#run-vm"
          echo "Run VM (host CPU): nix run .#run-vm-host"
          echo "Test VM:     nix run .#test-vm"
          echo ""
        '';
      };

      formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixpkgs-fmt;
    };
}
