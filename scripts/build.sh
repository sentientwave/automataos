#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

detect_target_system() {
    if [[ -n "${TARGET_SYSTEM:-}" ]]; then
        case "${TARGET_SYSTEM}" in
            x86_64-linux|aarch64-linux)
                echo "${TARGET_SYSTEM}"
                return
                ;;
            *)
                echo "Unsupported TARGET_SYSTEM: ${TARGET_SYSTEM}" >&2
                echo "Expected one of: x86_64-linux, aarch64-linux" >&2
                exit 1
                ;;
        esac
    fi

    case "$(uname -m)" in
        x86_64|amd64)
            echo "x86_64-linux"
            ;;
        arm64|aarch64)
            echo "aarch64-linux"
            ;;
        *)
            echo "Unsupported host architecture: $(uname -m)" >&2
            exit 1
            ;;
    esac
}

detect_target_package() {
    if [[ -z "${TARGET_PACKAGE:-}" ]]; then
        echo "automata-image"
        return
    fi

    case "${TARGET_PACKAGE}" in
        automata-image|automata-iso|automata-qcow-efi|automata-raw-efi)
            echo "${TARGET_PACKAGE}"
            ;;
        *)
            echo "Unsupported TARGET_PACKAGE: ${TARGET_PACKAGE}" >&2
            echo "Expected one of: automata-image, automata-iso, automata-qcow-efi, automata-raw-efi" >&2
            exit 1
            ;;
    esac
}

TARGET_SYSTEM="$(detect_target_system)"
TARGET_PACKAGE="$(detect_target_package)"

cd "$PROJECT_DIR"

echo "Building SentientWave AutomataOS package (${TARGET_SYSTEM}/${TARGET_PACKAGE})..."
nix --extra-experimental-features 'nix-command flakes' build ".#packages.${TARGET_SYSTEM}.${TARGET_PACKAGE}"

echo ""
echo "Build complete!"
echo "Build output: $PROJECT_DIR/result"
echo ""
echo "To run the appliance VM:"
echo "  nix run .#run-vm"
echo ""
echo "Or build installable / appliance media:"
echo "  TARGET_PACKAGE=automata-iso ./scripts/build.sh      # guided installer ISO"
echo "  TARGET_PACKAGE=automata-qcow-efi ./scripts/build.sh"
echo "  TARGET_PACKAGE=automata-raw-efi ./scripts/build.sh"
