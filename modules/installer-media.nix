{ lib, pkgs, ... }:

{
  system.nixos.distroName = lib.mkForce "SentientWave AutomataOS Installer";
  system.nixos.label = lib.mkForce "";
  isoImage.edition = "installer";
  isoImage.appendToMenuLabel = lib.mkForce "";

  boot.loader.grub = {
    enable = true;
    device = "nodev";
    efiSupport = true;
    efiInstallAsRemovable = true;
  };

  environment.systemPackages = with pkgs; [
    bashInteractive
    dialog
    dosfstools
    e2fsprogs
    gptfdisk
    gnugrep
    gnused
    python3
    rsync
    util-linux
  ];

  services.getty.helpLine = "SentientWave AutomataOS installer";

  systemd.services.automata-installer = {
    description = "SentientWave AutomataOS installer";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-user-sessions.service" ];
    conflicts = [ "getty@tty1.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.bashInteractive}/bin/bash /etc/automataos/source/scripts/install-automataos.sh";
      Restart = "no";
      StandardInput = "tty-force";
      StandardOutput = "inherit";
      StandardError = "inherit";
      TTYPath = "/dev/tty1";
      TTYReset = true;
      TTYVHangup = true;
      TTYVTDisallocate = true;
    };
  };
}
