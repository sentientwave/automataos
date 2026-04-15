{ config, lib, pkgs, ... }:

{
  system.nixos.distroName = lib.mkForce "SentientWave AutomataOS Installer";
  system.nixos.label = lib.mkForce "";
  isoImage.edition = "installer";
  isoImage.appendToMenuLabel = lib.mkForce "";

  boot.consoleLogLevel = lib.mkForce 0;
  boot.initrd.verbose = lib.mkForce false;
  boot.kernelParams = lib.mkForce [
    "root=LABEL=${config.isoImage.volumeID}"
    "nohibernate"
    "lsm=landlock,yama,bpf"
    "quiet"
    "loglevel=3"
    "rd.systemd.show_status=false"
    "systemd.show_status=false"
    "rd.udev.log_level=3"
    "udev.log_level=3"
    "vt.global_cursor_default=0"
  ];
  boot.loader.timeout = lib.mkForce 1;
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

  systemd.suppressedSystemUnits = [
    "autovt@.service"
    "getty.target"
    "getty@tty1.service"
    "serial-getty@hvc0.service"
    "serial-getty@ttyAMA0.service"
    "serial-getty@ttyS0.service"
    "rescue.service"
    "rescue.target"
    "emergency.service"
    "emergency.target"
  ];

  systemd.services.automata-installer = {
    description = "SentientWave AutomataOS installer";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-user-sessions.service" ];
    conflicts = [ "getty@tty1.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.bashInteractive}/bin/bash /etc/automataos/source/scripts/install-automataos.sh";
      Restart = "always";
      RestartSec = 0;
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
