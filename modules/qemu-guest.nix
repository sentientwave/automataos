{ config, lib, pkgs, ... }:

{
  boot.initrd.availableKernelModules = [ "ahci" "xhci_pci" "virtio_pci" "sr_mod" "virtio_blk" ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  boot.loader.grub.device = lib.mkDefault "/dev/sda";
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;
  boot.loader.grub.configurationLimit = 5;

  systemd.services.automata-import = {
    wantedBy = [ "multi-user.target" ];
    after = [ "k3s.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      set -e
      if ! k3s ctr images ls 2>/dev/null | grep -q "automata:local"; then
        if [ -f /var/lib/automata/automata-local.tar ]; then
          k3s ctr images import /var/lib/automata/automata-local.tar
        fi
      fi
    '';
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/automata 0755 root root -"
  ];
}
