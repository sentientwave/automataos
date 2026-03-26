{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  buildInputs = with pkgs; [
    git
    nix-output-health
    gnumake
  ];

  # Allow building from /root/automata
  AutomataRepo = /root/automata;
}
