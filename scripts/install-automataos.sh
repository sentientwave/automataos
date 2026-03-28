#!/usr/bin/env bash
set -euo pipefail

BACKTITLE="SentientWave AutomataOS Installer"
TARGET_ROOT=/mnt
SOURCE_DIR="${AUTOMATAOS_SOURCE_DIR:-/etc/automataos/source}"
AUTOMATA_SOURCE_DIR="${AUTOMATA_SOURCE_DIR:-/etc/automata/source}"
WORK_DIR="$(mktemp -d /tmp/automataos-installer.XXXXXX)"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

dialog_cmd() {
  dialog \
    --backtitle "$BACKTITLE" \
    --clear \
    "$@"
}

msg() {
  dialog_cmd --msgbox "$1" 12 72
}

fail() {
  local message="$1"
  clear
  echo "Installer error: $message" >&2
  exit 1
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || fail "Missing required command: $cmd"
}

nix_quote() {
  python3 - "$1" <<'PY'
import json
import sys
print(json.dumps(sys.argv[1]))
PY
}

detect_target_system() {
  case "$(uname -m)" in
    x86_64|amd64) echo "x86_64-linux" ;;
    aarch64|arm64) echo "aarch64-linux" ;;
    *) fail "Unsupported installer architecture: $(uname -m)" ;;
  esac
}

detect_state_version() {
  local version
  version="$(nixos-version 2>/dev/null | grep -oE '^[0-9]+\.[0-9]+' | head -n1 || true)"
  if [ -z "$version" ]; then
    version="26.05"
  fi
  echo "$version"
}

list_installable_disks() {
  while IFS= read -r line; do
    eval "$line"
    [ "${TYPE:-}" = "disk" ] || continue
    [ "${RM:-0}" = "0" ] || continue
    case "${NAME:-}" in
      loop*|ram*|sr*|fd*|md*) continue ;;
    esac
    case "${TRAN:-}" in
      sata|nvme|ata|virtio|"") ;;
      *) continue ;;
    esac
    printf '%s\t%s (%s, %s)\n' "/dev/${NAME}" "${MODEL:-Unknown disk}" "${SIZE:-unknown size}" "${TRAN:-disk}"
  done < <(lsblk -dnP -o NAME,TYPE,RM,SIZE,TRAN,MODEL)
}

prompt_target_disk() {
  local options=()
  local disk desc
  while IFS=$'\t' read -r disk desc; do
    options+=("$disk" "$desc")
  done < <(list_installable_disks)

  [ "${#options[@]}" -gt 0 ] || fail "No installable target disks were found."

  dialog_cmd --stdout --menu \
    "Select the target SATA/NVMe disk to wipe and install SentientWave AutomataOS onto." \
    18 80 8 \
    "${options[@]}"
}

prompt_required_text() {
  local title="$1"
  local prompt="$2"
  local default_value="${3:-}"
  local value
  while true; do
    value="$(
      dialog_cmd --stdout --title "$title" --inputbox "$prompt" 12 72 "$default_value"
    )" || exit 1
    if [ -n "$value" ]; then
      printf '%s' "$value"
      return 0
    fi
    msg "A value is required for $title."
  done
}

prompt_optional_text() {
  local title="$1"
  local prompt="$2"
  local default_value="${3:-}"
  dialog_cmd --stdout --title "$title" --inputbox "$prompt" 12 72 "$default_value" || exit 1
}

prompt_timezone() {
  local value
  while true; do
    value="$(
      dialog_cmd --stdout --title "Timezone" --inputbox \
        "Enter the system timezone (for example: UTC, Europe/Berlin, America/Los_Angeles)." \
        12 72 "UTC"
    )" || exit 1
    if timedatectl list-timezones | grep -Fxq "$value"; then
      printf '%s' "$value"
      return 0
    fi
    msg "Timezone '$value' is not valid."
  done
}

prompt_password() {
  local title="$1"
  local prompt="$2"
  local first second
  while true; do
    first="$(
      dialog_cmd --stdout --title "$title" --passwordbox "$prompt" 12 72
    )" || exit 1
    second="$(
      dialog_cmd --stdout --title "$title" --passwordbox "Confirm password for $title." 12 72
    )" || exit 1
    if [ -z "$first" ]; then
      msg "A password is required for $title."
      continue
    fi
    if [ "$first" != "$second" ]; then
      msg "Passwords for $title did not match."
      continue
    fi
    printf '%s' "$first"
    return 0
  done
}

write_disko_config() {
  local disk="$1"
  cat > "$WORK_DIR/disko.nix" <<EOF
{
  disko.devices = {
    disk.main = {
      device = $(nix_quote "$disk");
      type = "disk";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/mnt/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          root = {
            size = "100%";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/mnt";
            };
          };
        };
      };
    };
  };
}
EOF
}

copy_install_sources() {
  mkdir -p "$TARGET_ROOT/etc/nixos/automataos"
  rsync -a --delete "$SOURCE_DIR/modules/" "$TARGET_ROOT/etc/nixos/automataos/modules/"
  rsync -a --delete "$AUTOMATA_SOURCE_DIR/" "$TARGET_ROOT/etc/nixos/automataos/automata-source/"
}

write_generated_settings() {
  local timezone="$1"
  local community_name="$2"
  local admin_password="$3"
  local matrix_password="$4"
  local admin_domain="$5"
  local matrix_domain="$6"

  local admin_domain_nix="null"
  local matrix_domain_nix="null"

  if [ -n "$admin_domain" ]; then
    admin_domain_nix="$(nix_quote "$admin_domain")"
  fi
  if [ -n "$matrix_domain" ]; then
    matrix_domain_nix="$(nix_quote "$matrix_domain")"
  fi

  cat > "$TARGET_ROOT/etc/nixos/automataos/generated-settings.nix" <<EOF
{
  sentientwave.automataos = {
    timeZone = $(nix_quote "$timezone");
    companyName = $(nix_quote "$community_name");
    groupName = $(nix_quote "$community_name");
    localAdmin = {
      userName = "automata";
      password = "automata";
    };
    admin = {
      password = $(nix_quote "$admin_password");
      domain = $admin_domain_nix;
      nodePort = 32080;
    };
    matrix = {
      enabled = true;
      adminPassword = $(nix_quote "$matrix_password");
      domain = $matrix_domain_nix;
      nodePort = 32008;
    };
  };
}
EOF
  chmod 600 "$TARGET_ROOT/etc/nixos/automataos/generated-settings.nix"
}

write_configuration() {
  local target_system="$1"
  local state_version="$2"

  cat > "$TARGET_ROOT/etc/nixos/configuration.nix" <<EOF
{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./automataos/modules/automata.nix
    ./automataos/generated-settings.nix
  ];

  sentientwave.automataos = {
    sourcePath = ./automataos/automata-source;
    hostName = "automataos";
    productName = "SentientWave AutomataOS";
  };

  nixpkgs.hostPlatform = "$target_system";
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  system.stateVersion = "$state_version";
}
EOF
  chmod 600 "$TARGET_ROOT/etc/nixos/configuration.nix"
}

run_install() {
  local disk="$1"
  local timezone="$2"
  local community_name="$3"
  local admin_password="$4"
  local matrix_password="$5"
  local admin_domain="$6"
  local matrix_domain="$7"
  local target_system="$8"

  clear
  echo "Installing SentientWave AutomataOS to $disk..."
  echo

  umount -R "$TARGET_ROOT" >/dev/null 2>&1 || true
  write_disko_config "$disk"
  disko --mode destroy,format,mount "$WORK_DIR/disko.nix"

  nixos-generate-config --root "$TARGET_ROOT"
  copy_install_sources
  write_generated_settings \
    "$timezone" \
    "$community_name" \
    "$admin_password" \
    "$matrix_password" \
    "$admin_domain" \
    "$matrix_domain"
  write_configuration "$target_system" "$(detect_state_version)"

  nixos-install --root "$TARGET_ROOT" --no-root-password
}

main() {
  require_command dialog
  require_command disko
  require_command nixos-generate-config
  require_command nixos-install
  require_command python3
  require_command timedatectl
  require_command rsync

  local target_system
  local disk
  local timezone
  local community_name
  local admin_password
  local matrix_password
  local admin_domain
  local matrix_domain

  target_system="$(detect_target_system)"

  msg "Welcome to the SentientWave AutomataOS installer. This wizard will erase one target disk and install a configured system."

  disk="$(prompt_target_disk)"
  timezone="$(prompt_timezone)"
  community_name="$(prompt_required_text "Company / Community Name" "Enter the company or community name to use for the installed system." "SentientWave")"
  admin_password="$(prompt_password "Admin UI Password" "Enter the password for the Automata admin UI.")"
  matrix_password="$(prompt_password "Matrix Admin Password" "Enter the password for the Matrix admin account.")"
  admin_domain="$(prompt_optional_text "Admin UI Domain" "Optional: enter a custom domain for the admin UI, or leave blank for direct IP access.")"
  matrix_domain="$(prompt_optional_text "Matrix Domain" "Optional: enter a custom Matrix homeserver domain, or leave blank for best-effort direct IP mode.")"

  dialog_cmd --title "Install Summary" --yes-label "Install" --no-label "Cancel" --yesno \
    "Target disk: $disk\nTimezone: $timezone\nCompany / Community: $community_name\nAdmin UI domain: ${admin_domain:-<direct IP>}\nMatrix domain: ${matrix_domain:-<direct IP>}\n\nThis will destroy all data on $disk." \
    16 76 || exit 1

  run_install \
    "$disk" \
    "$timezone" \
    "$community_name" \
    "$admin_password" \
    "$matrix_password" \
    "$admin_domain" \
    "$matrix_domain" \
    "$target_system"

  msg "Installation complete.\n\nYou can now reboot into SentientWave AutomataOS.\n\nLocal admin user: automata\nLocal admin password: automata"
}

main "$@"
