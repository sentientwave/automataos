{
  description = "AutomataOS - NixOS image with Automata k8s deployment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    automata = {
      url = "github:sentientwave/automata?ref=v0.2.12-ce";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, ... }@inputs:
    let
      lib = nixpkgs.lib;
      targetSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      hostSystems = targetSystems ++ [
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      imageProfile = nixpkgs + "/nixos/modules/image/images.nix";
      qemuProfile = import (nixpkgs + "/nixos/modules/profiles/qemu-guest.nix");

      targetSystemForHost = hostSystem:
        if lib.hasSuffix "-linux" hostSystem then
          hostSystem
        else if lib.hasPrefix "x86_64-" hostSystem then
          "x86_64-linux"
        else
          "aarch64-linux";

      makeConfiguration = system:
        lib.nixosSystem {
          inherit system;
          modules = [
            ./modules/automata.nix
            ./modules/qemu-guest.nix
            imageProfile
            qemuProfile
            ({ ... }: {
              nixpkgs.overlays = [
                (final: prev: {
                  vmTools = prev.vmTools // {
                    runInLinuxVM = drv:
                      prev.lib.overrideDerivation (prev.vmTools.runInLinuxVM drv) (_: {
                        requiredSystemFeatures = [ ];
                      });
                  };
                })
              ];

              environment.etc."automata/source".source = inputs.automata.outPath;
              nixpkgs.hostPlatform = system;
            })
          ];
        };

      linuxConfigurations = lib.genAttrs targetSystems makeConfiguration;

      linuxPackages = lib.mapAttrs (_: nixosSystem:
        let
          build = nixosSystem.config.system.build;
          vm = build.vm;
        in
        {
          automata-image = vm;
          automata-vm = vm;
          automata-iso = build.images.iso;
          automata-qcow-efi = build.images."qemu-efi";
          automata-raw-efi = build.images."raw-efi";
          default = vm;
        }) linuxConfigurations;

      hostPackages = lib.genAttrs (lib.subtractLists targetSystems hostSystems) (system:
        linuxPackages.${targetSystemForHost system});

      mkVmApps = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          image = linuxPackages.${system}.automata-image;
        in
        {
          run-vm = {
            type = "app";
            program = "${image}/bin/run-nixos-vm";
          };
          test-vm = {
            type = "app";
            program = lib.getExe (pkgs.writeShellApplication {
              name = "run-automata-vm";
              runtimeInputs = [ pkgs.coreutils ];
              text = ''
                set -euo pipefail
                VM_DIR=$(mktemp -d)
                export NIX_DISK_IMAGE="$VM_DIR/nixos.qcow2"
                trap 'rm -rf "$VM_DIR"' EXIT
                echo "Starting AutomataOS VM (${system})..."
                echo "VM dir: $VM_DIR"
                "${image}/bin/run-nixos-vm" "$@"
              '';
            });
          };
          run-vm-host = {
            type = "app";
            program = lib.getExe (pkgs.writeShellApplication {
              name = "run-automata-vm-host";
              runtimeInputs = [ pkgs.coreutils pkgs.qemu ];
              text = ''
                set -euo pipefail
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
                "${image}/bin/run-nixos-vm" \
                  -cpu host \
                  -m 2048 \
                  -nographic \
                  "$@"
              '';
            });
          };
        };

      mkDevShell = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          qemuPackage = if pkgs.stdenv.isLinux then pkgs.qemu_kvm else pkgs.qemu;
        in
        pkgs.mkShell {
          buildInputs = [
            pkgs.nix
            pkgs.nixpkgs-fmt
            qemuPackage
          ] ++ lib.optionals pkgs.stdenv.isLinux [ pkgs.ovmf ];

          shellHook = ''
            echo "AutomataOS Dev Shell"
            echo "-------------------"
            echo "Default build target: ${targetSystemForHost system}"
            echo "Build image: nix build"
            echo "Build x86_64 image: nix build .#packages.x86_64-linux.automata-image"
            echo "Build aarch64 image: nix build .#packages.aarch64-linux.automata-image"
            echo "Run VM:      nix run .#run-vm"
            echo "Run VM (host CPU): nix run .#run-vm-host"
            echo "Test VM:     nix run .#test-vm"
            echo ""
          '';
        };
    in
      {
        packages = linuxPackages // hostPackages;
        nixosConfigurations = linuxConfigurations;
        apps = lib.genAttrs targetSystems mkVmApps;
        devShells = lib.genAttrs hostSystems (system: {
          default = mkDevShell system;
      });
      formatter = lib.genAttrs hostSystems (system: nixpkgs.legacyPackages.${system}.nixpkgs-fmt);
    };
}
