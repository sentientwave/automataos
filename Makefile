# AutomataOS Makefile
# Build and run AutomataOS VM images

.SHELLFLAGS := -eu -o pipefail -c

# Configuration
PROJECT_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
FLAKE := .
NIX := nix --extra-experimental-features 'nix-command flakes'
VM_DIR := $(PROJECT_DIR)vm-disk
DISK_IMAGE := $(VM_DIR)/nixos.qcow2
VM_PORT ?= 2222
HOST_ARCH_RAW := $(shell uname -m)
HOST_ARCH := $(if $(filter $(HOST_ARCH_RAW),x86_64 amd64),x86_64,$(if $(filter $(HOST_ARCH_RAW),arm64 aarch64),aarch64,unknown))
HOST_OS := $(shell uname -s)
HOST_TARGET_SYSTEM := $(HOST_ARCH)-linux
TARGET_SYSTEM ?= $(HOST_TARGET_SYSTEM)
TARGET_PACKAGE ?= automata-image
VERSION := $(shell cat VERSION)
BUILD_CONTAINER_FILE ?= Containerfile.build
BUILD_IMAGE_TAG ?= automataos-build:$(TARGET_SYSTEM)-$(TARGET_PACKAGE)-$(VERSION)
CONTAINER_RUNTIME ?= docker
CONTAINER_PLATFORM ?= $(if $(filter $(TARGET_SYSTEM),x86_64-linux),linux/amd64,$(if $(filter $(TARGET_SYSTEM),aarch64-linux),linux/arm64,unsupported))
CONTAINER_EXTRA_ARGS ?=
PODMAN_BUILD_ARGS ?= $(if $(filter $(TARGET_SYSTEM),$(HOST_TARGET_SYSTEM)),,--security-opt seccomp=unconfined)
PODMAN_IMAGE_REF = localhost/$(BUILD_IMAGE_TAG)
DIST_DIR ?= $(PROJECT_DIR)dist
ARTIFACT_OUTPUT_DIR ?= $(DIST_DIR)/$(TARGET_SYSTEM)/$(TARGET_PACKAGE)-$(VERSION)
QEMU_RUN_PACKAGE ?= $(if $(filter $(TARGET_SYSTEM),x86_64-linux),automata-iso,automata-raw-efi)
QEMU_ARTIFACT_DIR ?= $(DIST_DIR)/$(TARGET_SYSTEM)/$(QEMU_RUN_PACKAGE)-$(VERSION)
QEMU_IMAGE ?=
QEMU_INSTALL_DISK ?= $(VM_DIR)/installer-$(TARGET_SYSTEM).qcow2
QEMU_INSTALL_DISK_SIZE ?= 40G
QEMU_SYSTEM_BIN ?= $(if $(filter $(TARGET_SYSTEM),x86_64-linux),qemu-system-x86_64,$(if $(filter $(TARGET_SYSTEM),aarch64-linux),qemu-system-aarch64,))
QEMU_MACHINE ?= $(if $(filter $(TARGET_SYSTEM),x86_64-linux),q35,virt)
QEMU_ACCEL ?= $(if $(filter $(TARGET_SYSTEM),$(HOST_TARGET_SYSTEM)),$(if $(filter $(HOST_OS),Darwin),hvf,$(if $(filter $(HOST_OS),Linux),kvm,tcg)),tcg)
QEMU_CPU ?= $(if $(filter $(QEMU_ACCEL),hvf kvm),host,max)
QEMU_MEMORY ?= 2048
QEMU_CPUS ?= 2
QEMU_HEADLESS ?= $(if $(filter $(QEMU_RUN_PACKAGE),automata-iso),0,1)
QEMU_SNAPSHOT ?= 1
QEMU_BOOT_TIMEOUT ?= 25
QEMU_EXTRA_ARGS ?=
QEMU_FIRMWARE_DIR ?= $(shell for dir in /opt/homebrew/share/qemu /usr/local/share/qemu /usr/share/qemu; do if [ -d "$$dir" ]; then printf %s "$$dir"; break; fi; done)
QEMU_AARCH64_BIOS ?= $(QEMU_FIRMWARE_DIR)/edk2-aarch64-code.fd
QEMU_X86_64_UEFI_CODE ?= $(QEMU_FIRMWARE_DIR)/edk2-x86_64-code.fd

# Default target
.PHONY: help
help:
	@echo "AutomataOS - Build and Run Commands"
	@echo "=================================="
	@echo ""
	@echo "Build Commands:"
	@echo "  make build              Build VM image for host arch ($(TARGET_SYSTEM))"
	@echo "  make build-x86_64       Build VM image (x86_64-linux)"
	@echo "  make build-aarch64      Build VM image (aarch64-linux)"
	@echo "  make build-iso          Build guided installer ISO"
	@echo "  make build-qcow-efi     Build QEMU-ready qcow2 image"
	@echo "  make build-raw-efi      Build USB-flashable raw EFI image"
	@echo "  make build-container    Build VM image in container"
	@echo "  make build-docker       Build VM image in Docker"
	@echo "  make build-podman       Build VM image in Podman"
	@echo "  make export-podman      Build package in Podman and copy artifacts to dist/"
	@echo "  make export-podman-iso       Build/export ISO image to dist/"
	@echo "  make export-podman-qcow-efi  Build/export qcow2 image to dist/"
	@echo "  make export-podman-raw-efi   Build/export raw EFI image to dist/"
	@echo "  make show               Show available flake outputs"
	@echo "  make update             Update flake inputs"
	@echo ""
	@echo "Run Commands:"
	@echo "  make run               Run VM with default settings"
	@echo "  make run-host          Run VM with host CPU (recommended)"
	@echo "  make run-test          Run VM with temporary disk"
	@echo "  make run-nographic     Run VM in nographic mode"
	@echo "  make run-qemu          Run exported image with host QEMU"
	@echo "  make run-qemu-iso      Run exported installer ISO with host QEMU"
	@echo "  make run-qemu-disk     Run exported disk image with host QEMU"
	@echo "  make test-qemu         Boot exported image with host QEMU for $(QEMU_BOOT_TIMEOUT)s"
	@echo ""
	@echo "VM Management:"
	@echo "  make stop              Stop running VM"
	@echo "  make status            Check VM status"
	@echo "  make console           Connect to VM serial console"
	@echo ""
	@echo "Disk Management:"
	@echo "  make create-disk       Create disk image"
	@echo "  make clean-disk        Remove disk images"
	@echo "  make clean             Remove build artifacts"
	@echo "  make clean-all         Remove everything"
	@echo ""
	@echo "Development:"
	@echo "  make shell             Enter development shell"
	@echo "  make format            Format Nix files"
	@echo "  make dry-run           Dry run build"
	@echo ""
	@echo "Variables:"
	@echo "  TARGET_SYSTEM=$(TARGET_SYSTEM)"
	@echo "  TARGET_PACKAGE=$(TARGET_PACKAGE)"
	@echo "  CONTAINER_RUNTIME=$(CONTAINER_RUNTIME)"
	@echo "  CONTAINER_PLATFORM=$(CONTAINER_PLATFORM)"
	@echo "  CONTAINER_EXTRA_ARGS=$(CONTAINER_EXTRA_ARGS)"
	@echo "  DIST_DIR=$(DIST_DIR)"
	@echo "  VM_DIR=$(VM_DIR)"
	@echo "  DISK_IMAGE=$(DISK_IMAGE)"
	@echo "  QEMU_RUN_PACKAGE=$(QEMU_RUN_PACKAGE)"
	@echo "  QEMU_IMAGE=$(QEMU_IMAGE)"
	@echo "  QEMU_INSTALL_DISK=$(QEMU_INSTALL_DISK)"
	@echo "  QEMU_INSTALL_DISK_SIZE=$(QEMU_INSTALL_DISK_SIZE)"
	@echo "  QEMU_SYSTEM_BIN=$(QEMU_SYSTEM_BIN)"
	@echo "  QEMU_ACCEL=$(QEMU_ACCEL)"
	@echo ""
	@echo "Examples:"
	@echo "  make build TARGET_SYSTEM=aarch64-linux"
	@echo "  make build TARGET_PACKAGE=automata-iso"
	@echo "  make build-docker TARGET_SYSTEM=x86_64-linux TARGET_PACKAGE=automata-raw-efi"
	@echo "  make export-podman-qcow-efi TARGET_SYSTEM=aarch64-linux"
	@echo "  make run-qemu TARGET_SYSTEM=aarch64-linux"
	@echo "  make run-qemu-iso TARGET_SYSTEM=aarch64-linux QEMU_INSTALL_DISK=$(VM_DIR)/installer-aarch64.qcow2"
	@echo "  make run-qemu-disk TARGET_SYSTEM=x86_64-linux QEMU_IMAGE=/path/to/image.qcow2"
	@echo "  make test-qemu TARGET_SYSTEM=x86_64-linux QEMU_RUN_PACKAGE=automata-iso"
	@echo "  make run-host CPU=4 MEMORY=4096"
	@echo "  make create-disk SIZE=20G"
	@echo "  DISK_IMAGE=/path/to/disk.img make run"

# Build commands
.PHONY: validate-target-system
validate-target-system:
	@if [ "$(HOST_ARCH)" = "unknown" ] && [ -z "$(TARGET_SYSTEM)" ]; then \
		echo "Unsupported host architecture: $(HOST_ARCH_RAW)"; \
		exit 1; \
	fi
	@if [ "$(TARGET_SYSTEM)" != "x86_64-linux" ] && [ "$(TARGET_SYSTEM)" != "aarch64-linux" ]; then \
		echo "Unsupported TARGET_SYSTEM: $(TARGET_SYSTEM)"; \
		echo "Expected one of: x86_64-linux, aarch64-linux"; \
		exit 1; \
	fi

.PHONY: validate-target-package
validate-target-package:
	@if [ "$(TARGET_PACKAGE)" != "automata-image" ] && [ "$(TARGET_PACKAGE)" != "automata-iso" ] && [ "$(TARGET_PACKAGE)" != "automata-qcow-efi" ] && [ "$(TARGET_PACKAGE)" != "automata-raw-efi" ]; then \
		echo "Unsupported TARGET_PACKAGE: $(TARGET_PACKAGE)"; \
		echo "Expected one of: automata-image, automata-iso, automata-qcow-efi, automata-raw-efi"; \
		exit 1; \
	fi

.PHONY: build
build: validate-target-system validate-target-package ## Build AutomataOS package for host architecture
	@echo "Building AutomataOS package ($(TARGET_SYSTEM)/$(TARGET_PACKAGE))..."
	$(NIX) build $(FLAKE)#packages.$(TARGET_SYSTEM).$(TARGET_PACKAGE)
	@echo "Build complete: $(PROJECT_DIR)result"

.PHONY: build-x86_64
build-x86_64: ## Build VM image for x86_64-linux
	@$(MAKE) build TARGET_SYSTEM=x86_64-linux

.PHONY: build-aarch64
build-aarch64: ## Build VM image for aarch64
	@$(MAKE) build TARGET_SYSTEM=aarch64-linux

.PHONY: build-qcow-efi
build-qcow-efi: ## Build QEMU-ready qcow2 image
	@$(MAKE) build TARGET_PACKAGE=automata-qcow-efi TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: build-iso
build-iso: ## Build guided installer ISO
	@$(MAKE) build TARGET_PACKAGE=automata-iso TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: build-raw-efi
build-raw-efi: ## Build USB-flashable raw EFI image
	@$(MAKE) build TARGET_PACKAGE=automata-raw-efi TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: build-container
build-container: validate-target-system validate-target-package ## Build AutomataOS package inside a container runtime
	@if [ "$(CONTAINER_PLATFORM)" = "unsupported" ]; then \
		echo "Unsupported TARGET_SYSTEM for container build: $(TARGET_SYSTEM)"; \
		exit 1; \
	fi
	@echo "Building AutomataOS package ($(TARGET_SYSTEM)/$(TARGET_PACKAGE)) with $(CONTAINER_RUNTIME) on $(CONTAINER_PLATFORM)..."
	$(CONTAINER_RUNTIME) build \
		--platform $(CONTAINER_PLATFORM) \
		--build-arg TARGET_SYSTEM=$(TARGET_SYSTEM) \
		--build-arg TARGET_PACKAGE=$(TARGET_PACKAGE) \
		$(CONTAINER_EXTRA_ARGS) \
		-f $(BUILD_CONTAINER_FILE) \
		-t $(BUILD_IMAGE_TAG) \
		$(PROJECT_DIR)
	@echo "Container build complete: $(BUILD_IMAGE_TAG)"

.PHONY: build-docker
build-docker: ## Build VM image in Docker
	@$(MAKE) build-container CONTAINER_RUNTIME=docker TARGET_SYSTEM=$(TARGET_SYSTEM) TARGET_PACKAGE=$(TARGET_PACKAGE)

.PHONY: build-podman
build-podman: ## Build VM image in Podman
	@$(MAKE) build-container CONTAINER_RUNTIME=podman CONTAINER_EXTRA_ARGS="$(PODMAN_BUILD_ARGS)" TARGET_SYSTEM=$(TARGET_SYSTEM) TARGET_PACKAGE=$(TARGET_PACKAGE)

.PHONY: export-podman
export-podman: build-podman ## Build package in Podman and copy artifacts to dist/
	@echo "Exporting $(TARGET_SYSTEM)/$(TARGET_PACKAGE) to $(ARTIFACT_OUTPUT_DIR)..."
	@rm -rf "$(ARTIFACT_OUTPUT_DIR)"
	@mkdir -p "$(ARTIFACT_OUTPUT_DIR)"
	@podman run --rm -v "$(DIST_DIR):/out" "$(PODMAN_IMAGE_REF)" sh -lc '\
		set -eu; \
		src=$$(readlink -f /work/result); \
		dest="/out/$(TARGET_SYSTEM)/$(TARGET_PACKAGE)-$(VERSION)"; \
		mkdir -p "$$dest"; \
		if [ -d "$$src" ]; then \
			cp -R "$$src"/. "$$dest"/; \
		else \
			cp "$$src" "$$dest"/; \
		fi'
	@find "$(ARTIFACT_OUTPUT_DIR)" -type f \( -name '*.qcow2' -o -name '*.img' \) -exec chmod u+w {} +
	@(cd "$(ARTIFACT_OUTPUT_DIR)" && find . -type f ! -name SHA256SUMS -print | LC_ALL=C sort | xargs shasum -a 256 > SHA256SUMS)
	@echo "Artifacts exported to $(ARTIFACT_OUTPUT_DIR)"

.PHONY: export-podman-qcow-efi
export-podman-qcow-efi: ## Build/export qcow2 image to dist/
	@$(MAKE) export-podman TARGET_PACKAGE=automata-qcow-efi TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: export-podman-iso
export-podman-iso: ## Build/export ISO image to dist/
	@$(MAKE) export-podman TARGET_PACKAGE=automata-iso TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: export-podman-raw-efi
export-podman-raw-efi: ## Build/export raw EFI image to dist/
	@$(MAKE) export-podman TARGET_PACKAGE=automata-raw-efi TARGET_SYSTEM=$(TARGET_SYSTEM)

.PHONY: show
show: ## Show available flake outputs
	$(NIX) flake show $(FLAKE)

.PHONY: update
update: ## Update flake inputs
	$(NIX) flake update $(FLAKE)

.PHONY: dry-run
dry-run: validate-target-system validate-target-package ## Dry run build
	$(NIX) build $(FLAKE)#packages.$(TARGET_SYSTEM).$(TARGET_PACKAGE) --dry-run

.PHONY: validate-qemu-run-package
validate-qemu-run-package:
	@if [ "$(QEMU_RUN_PACKAGE)" != "automata-iso" ] && [ "$(QEMU_RUN_PACKAGE)" != "automata-qcow-efi" ] && [ "$(QEMU_RUN_PACKAGE)" != "automata-raw-efi" ]; then \
		echo "Unsupported QEMU_RUN_PACKAGE: $(QEMU_RUN_PACKAGE)"; \
		echo "Expected one of: automata-iso, automata-qcow-efi, automata-raw-efi"; \
		exit 1; \
	fi

.PHONY: validate-qemu
validate-qemu: validate-target-system validate-qemu-run-package
	@if [ -z "$(QEMU_SYSTEM_BIN)" ]; then \
		echo "No QEMU system binary configured for TARGET_SYSTEM=$(TARGET_SYSTEM)"; \
		exit 1; \
	fi
	@if ! command -v "$(QEMU_SYSTEM_BIN)" >/dev/null 2>&1; then \
		echo "Missing QEMU binary: $(QEMU_SYSTEM_BIN)"; \
		exit 1; \
	fi
	@if [ "$(TARGET_SYSTEM)" = "aarch64-linux" ] && [ ! -f "$(QEMU_AARCH64_BIOS)" ]; then \
		echo "Missing aarch64 EFI firmware: $(QEMU_AARCH64_BIOS)"; \
		echo "Set QEMU_AARCH64_BIOS=/path/to/edk2-aarch64-code.fd if your QEMU installation uses a different path."; \
		exit 1; \
	fi
	@if [ "$(TARGET_SYSTEM)" = "x86_64-linux" ] && [ "$(QEMU_RUN_PACKAGE)" != "automata-iso" ] && [ ! -f "$(QEMU_X86_64_UEFI_CODE)" ]; then \
		echo "Missing x86_64 EFI firmware: $(QEMU_X86_64_UEFI_CODE)"; \
		echo "Set QEMU_X86_64_UEFI_CODE=/path/to/edk2-x86_64-code.fd if your QEMU installation uses a different path."; \
		exit 1; \
	fi
	@artifact="$(QEMU_IMAGE)"; \
	if [ -n "$$artifact" ] && [ ! -f "$$artifact" ]; then \
		echo "Specified QEMU_IMAGE does not exist: $$artifact"; \
		exit 1; \
	fi; \
	if [ -z "$$artifact" ]; then \
		artifact=$$(find "$(QEMU_ARTIFACT_DIR)" -type f \( -name '*.iso' -o -name '*.qcow2' -o -name '*.img' \) | LC_ALL=C sort | head -n 1); \
	fi; \
	if [ -z "$$artifact" ]; then \
		echo "No bootable artifact found in $(QEMU_ARTIFACT_DIR)"; \
		echo "Build or export it first, for example: make export-podman TARGET_SYSTEM=$(TARGET_SYSTEM) TARGET_PACKAGE=$(QEMU_RUN_PACKAGE)"; \
		echo "Or pass QEMU_IMAGE=/path/to/image.qcow2"; \
		exit 1; \
	fi

# Host QEMU commands
.PHONY: run-qemu
run-qemu: validate-qemu ## Run exported image with host QEMU
	@artifact="$(QEMU_IMAGE)"; \
	if [ -z "$$artifact" ]; then \
		artifact=$$(find "$(QEMU_ARTIFACT_DIR)" -type f \( -name '*.iso' -o -name '*.qcow2' -o -name '*.img' \) | LC_ALL=C sort | head -n 1); \
	fi; \
	artifact_name=$$(basename "$$artifact"); \
	case "$$artifact_name" in \
		*.iso) artifact_kind=iso ;; \
		*.qcow2) artifact_kind=qcow2 ;; \
		*.img) artifact_kind=raw ;; \
		*) echo "Unsupported artifact: $$artifact_name"; exit 1 ;; \
	esac; \
	echo "Starting QEMU..."; \
	echo "  Host OS: $(HOST_OS)"; \
	echo "  Target: $(TARGET_SYSTEM)"; \
	echo "  Artifact: $$artifact"; \
	echo "  QEMU: $(QEMU_SYSTEM_BIN)"; \
	echo "  Machine: $(QEMU_MACHINE)"; \
	echo "  Accel: $(QEMU_ACCEL)"; \
	echo "  CPU: $(QEMU_CPU)"; \
	echo "  Memory: $(QEMU_MEMORY)M"; \
	echo "  CPUs: $(QEMU_CPUS)"; \
	set -- "$(QEMU_SYSTEM_BIN)" -machine "$(QEMU_MACHINE),accel=$(QEMU_ACCEL)" -cpu "$(QEMU_CPU)" -m "$(QEMU_MEMORY)" -smp "$(QEMU_CPUS)"; \
	if [ "$$artifact_kind" = "iso" ]; then \
		if [ "$(QEMU_HEADLESS)" = "1" ]; then \
			echo "Installer ISO runs on tty1 and requires a graphical QEMU console."; \
			echo "Re-run with QEMU_HEADLESS=0 (the default for automata-iso)."; \
			exit 1; \
		fi; \
		install_disk="$(QEMU_INSTALL_DISK)"; \
		mkdir -p "$$(dirname "$$install_disk")"; \
		if [ ! -f "$$install_disk" ]; then \
			if ! command -v qemu-img >/dev/null 2>&1; then \
				echo "Missing qemu-img; required to create installer target disk $$install_disk"; \
				exit 1; \
			fi; \
			echo "Creating installer target disk: $$install_disk ($(QEMU_INSTALL_DISK_SIZE))"; \
			qemu-img create -f qcow2 "$$install_disk" "$(QEMU_INSTALL_DISK_SIZE)" >/dev/null; \
		fi; \
		if [ "$(TARGET_SYSTEM)" = "aarch64-linux" ]; then \
			set -- "$$@" -bios "$(QEMU_AARCH64_BIOS)"; \
		fi; \
		set -- "$$@" -cdrom "$$artifact" -boot d -drive "if=virtio,format=qcow2,file=$$install_disk"; \
	else \
		if [ "$(TARGET_SYSTEM)" = "aarch64-linux" ]; then \
			set -- "$$@" -bios "$(QEMU_AARCH64_BIOS)"; \
		elif [ "$(TARGET_SYSTEM)" = "x86_64-linux" ]; then \
			set -- "$$@" -drive "if=pflash,format=raw,readonly=on,file=$(QEMU_X86_64_UEFI_CODE)"; \
		fi; \
		if [ "$(QEMU_SNAPSHOT)" = "1" ]; then \
			set -- "$$@" -snapshot; \
		fi; \
		set -- "$$@" -drive "if=virtio,format=$$artifact_kind,file=$$artifact"; \
	fi; \
	if [ "$(QEMU_HEADLESS)" = "1" ]; then \
		set -- "$$@" -nographic; \
	fi; \
	if [ -n "$(QEMU_EXTRA_ARGS)" ]; then \
		set -- "$$@" $(QEMU_EXTRA_ARGS); \
	fi; \
	exec "$$@"

.PHONY: run-qemu-iso
run-qemu-iso: ## Run exported installer ISO with host QEMU
	@$(MAKE) run-qemu TARGET_SYSTEM=$(TARGET_SYSTEM) QEMU_RUN_PACKAGE=automata-iso

.PHONY: run-qemu-disk
run-qemu-disk: ## Run exported disk image with host QEMU
	@$(MAKE) run-qemu TARGET_SYSTEM=$(TARGET_SYSTEM) QEMU_RUN_PACKAGE=$(if $(filter $(TARGET_SYSTEM),x86_64-linux),automata-qcow-efi,automata-raw-efi)

.PHONY: test-qemu
test-qemu: validate-qemu ## Boot exported image with host QEMU for a short smoke test
	@log_file=$$(mktemp); \
	artifact="$(QEMU_IMAGE)"; \
	if [ -z "$$artifact" ]; then \
		artifact=$$(find "$(QEMU_ARTIFACT_DIR)" -type f \( -name '*.iso' -o -name '*.qcow2' -o -name '*.img' \) | LC_ALL=C sort | head -n 1); \
	fi; \
	artifact_name=$$(basename "$$artifact"); \
	case "$$artifact_name" in \
		*.iso) artifact_kind=iso ;; \
		*.qcow2) artifact_kind=qcow2; boot_marker='BdsDxe|Boot0001|SentientWave|NixOS' ;; \
		*.img) artifact_kind=raw; boot_marker='ttyAMA0|Login Prompts|Reached target' ;; \
		*) echo "Unsupported artifact: $$artifact_name"; rm -f "$$log_file"; exit 1 ;; \
	esac; \
	if [ "$$artifact_kind" = "iso" ]; then \
		if ! command -v bsdtar >/dev/null 2>&1; then \
			echo "Missing bsdtar; required for installer ISO validation"; \
			rm -f "$$log_file"; \
			exit 1; \
		fi; \
		if [ "$(TARGET_SYSTEM)" = "x86_64-linux" ]; then \
			boot_cfg_path="isolinux/isolinux.cfg"; \
			timeout_pattern='^TIMEOUT[[:space:]]+(0|1|10)$$'; \
		else \
			boot_cfg_path="EFI/BOOT/grub.cfg"; \
			timeout_pattern='set timeout=(0|1)'; \
		fi; \
		boot_cfg_file=$$(mktemp); \
		if ! bsdtar -xOf "$$artifact" "$$boot_cfg_path" >"$$boot_cfg_file" 2>/dev/null; then \
			echo "Failed to read $$boot_cfg_path from $$artifact"; \
			rm -f "$$boot_cfg_file" "$$log_file"; \
			exit 1; \
		fi; \
		if grep -Eq 'boot\.shell_on_fail' "$$boot_cfg_file"; then \
			echo "Installer ISO still enables boot.shell_on_fail: $$artifact"; \
			rm -f "$$boot_cfg_file" "$$log_file"; \
			exit 1; \
		fi; \
		for required in 'quiet' 'rd\.systemd\.show_status=false' 'systemd\.show_status=false' 'udev\.log_level=3' 'vt\.global_cursor_default=0'; do \
			if ! grep -Eq "$$required" "$$boot_cfg_file"; then \
				echo "Installer ISO is missing required quiet boot flag '$$required': $$artifact"; \
				rm -f "$$boot_cfg_file" "$$log_file"; \
				exit 1; \
			fi; \
		done; \
		if ! grep -Eq "$$timeout_pattern" "$$boot_cfg_file"; then \
			echo "Installer ISO does not autoboot quickly enough: $$artifact"; \
			rm -f "$$boot_cfg_file" "$$log_file"; \
			exit 1; \
		fi; \
		echo "Installer ISO boot config validation passed for $$artifact"; \
		rm -f "$$boot_cfg_file" "$$log_file"; \
		exit 0; \
	fi; \
	set -- "$(QEMU_SYSTEM_BIN)" -machine "$(QEMU_MACHINE),accel=$(QEMU_ACCEL)" -cpu "$(QEMU_CPU)" -m "$(QEMU_MEMORY)" -smp "$(QEMU_CPUS)"; \
	if [ "$$artifact_kind" = "iso" ]; then \
		if [ "$(TARGET_SYSTEM)" = "aarch64-linux" ]; then \
			set -- "$$@" -bios "$(QEMU_AARCH64_BIOS)"; \
		fi; \
		set -- "$$@" -cdrom "$$artifact" -boot d; \
	else \
		if [ "$(TARGET_SYSTEM)" = "aarch64-linux" ]; then \
			set -- "$$@" -bios "$(QEMU_AARCH64_BIOS)"; \
		elif [ "$(TARGET_SYSTEM)" = "x86_64-linux" ]; then \
			set -- "$$@" -drive "if=pflash,format=raw,readonly=on,file=$(QEMU_X86_64_UEFI_CODE)"; \
		fi; \
		set -- "$$@" -snapshot -drive "if=virtio,format=$$artifact_kind,file=$$artifact"; \
	fi; \
	set -- "$$@" -nographic; \
	echo "Smoke testing $$artifact_name with $(QEMU_SYSTEM_BIN) for $(QEMU_BOOT_TIMEOUT)s..."; \
	"$$@" >"$$log_file" 2>&1 & pid=$$!; \
	sleep "$(QEMU_BOOT_TIMEOUT)"; \
	kill "$$pid" >/dev/null 2>&1 || true; \
	wait "$$pid" >/dev/null 2>&1 || true; \
	if ! grep -E "$$boot_marker" "$$log_file" >/dev/null 2>&1; then \
		echo "QEMU boot test failed for $$artifact"; \
		echo "Log tail:"; \
		tail -n 80 "$$log_file"; \
		rm -f "$$log_file"; \
		exit 1; \
	fi; \
	echo "QEMU boot test passed for $$artifact"; \
	tail -n 20 "$$log_file"; \
	rm -f "$$log_file"

# Run commands
.PHONY: run
run: ## Run VM with default settings
	@if [ ! -f "$(DISK_IMAGE)" ]; then $(MAKE) create-disk; fi
	@echo "Starting AutomataOS VM..."
	@echo "  Disk: $(DISK_IMAGE)"
	@echo "  CPU: max"
	@echo "  Memory: 1024M"
	$(PROJECT_DIR)result/bin/run-nixos-vm

.PHONY: run-host
run-host: ## Run VM with host CPU (recommended)
	@if [ ! -f "$(DISK_IMAGE)" ]; then $(MAKE) create-disk; fi
	@echo "Starting AutomataOS VM with host CPU..."
	@echo "  Disk: $(DISK_IMAGE)"
	@echo "  CPU: host"
	@echo "  Memory: $(or $(MEMORY),2048)M"
	@echo "  CPUs: $(or $(CPU),1)"
	$(PROJECT_DIR)result/bin/run-nixos-vm \
		-cpu host \
		-m $(or $(MEMORY),2048) \
		-smp $(or $(CPU),1) \
		-nographic \
		$(EXTRA_ARGS)

.PHONY: run-test
run-test: ## Run VM with temporary disk (for testing)
	@echo "Starting AutomataOS VM (test mode)..."
	$(NIX) run $(FLAKE)#test-vm

.PHONY: run-nographic
run-nographic: ## Run VM in nographic mode
	@if [ ! -f "$(DISK_IMAGE)" ]; then $(MAKE) create-disk; fi
	$(PROJECT_DIR)result/bin/run-nixos-vm -nographic

.PHONY: run-with-display
run-with-display: ## Run VM with graphical display
	@if [ ! -f "$(DISK_IMAGE)" ]; then $(MAKE) create-disk; fi
	$(PROJECT_DIR)result/bin/run-nixos-vm -vga virtio

# VM Management
.PHONY: stop
stop: ## Stop running VM
	@echo "Stopping VM..."
	@pkill -f "qemu-system-x86_64.*nixos" 2>/dev/null && echo "VM stopped" || echo "No VM running"

.PHONY: status
status: ## Check VM status
	@if pgrep -f "qemu-system-x86_64.*nixos" > /dev/null; then \
		echo "VM is RUNNING"; \
		ps aux | grep qemu-system-x86_64 | grep -v grep | head -1; \
	else \
		echo "VM is NOT running"; \
	fi

.PHONY: console
console: ## Connect to VM serial console
	@echo "Connecting to serial console..."
	@echo "Press Ctrl+A then X to exit"
	@socat - FILE:$(DISK_IMAGE).serial,raw,echo=0,icanon=0 2>/dev/null || \
		echo "Serial file not found. Make sure VM is running with -nographic"

# Disk Management
.PHONY: create-disk
create-disk: ## Create disk image
	@mkdir -p $(VM_DIR)
	@if [ -f "$(DISK_IMAGE)" ]; then \
		echo "Disk already exists: $(DISK_IMAGE)"; \
	else \
		echo "Creating disk image: $(DISK_IMAGE)"; \
		$(MAKE) _create_disk SIZE=$(or $(SIZE),10G); \
	fi

.PHONY: _create_disk
_create_disk:
	@echo "Size: $(SIZE)"
	@qemu-img create -f qcow2 $(DISK_IMAGE) $(SIZE)
	@echo "Disk created: $(DISK_IMAGE)"

.PHONY: clean-disk
clean-disk: ## Remove disk images
	@echo "Removing disk images..."
	@rm -rf $(VM_DIR)
	@rm -f $(PROJECT_DIR)nixos.qcow2
	@echo "Disk images removed"

.PHONY: clean
clean: ## Remove build artifacts
	@echo "Removing build artifacts..."
	@rm -f $(PROJECT_DIR)result
	@rm -rf $(PROJECT_DIR).nix-* \
	       $(PROJECT_DIR).flake-* \
	       $(PROJECT_DIR)result-* 2>/dev/null || true
	@echo "Build artifacts removed"

.PHONY: clean-all
clean-all: clean clean-disk ## Remove everything
	@echo "Removing all generated files..."
	@rm -rf $(PROJECT_DIR)vm-disk
	@echo "All cleaned"

# Development
.PHONY: shell
shell: ## Enter development shell
	$(NIX) develop $(FLAKE)

.PHONY: format
format: ## Format Nix files
	$(NIX) fmt $(PROJECT_DIR)
	@echo "Code formatted"

# Image import commands
.PHONY: import-image
import-image: ## Import Automata image into k3s (run from inside VM)
	@echo "Importing Automata image into k3s..."
	@k3s ctr images import /var/lib/automata/automata-local.tar

# Info
.PHONY: info
info: ## Show build info
	@echo "Project: AutomataOS"
	@echo "Directory: $(PROJECT_DIR)"
	@echo "VM Directory: $(VM_DIR)"
	@echo "Disk Image: $(DISK_IMAGE)"
	@echo "Result: $(PROJECT_DIR)result"
	@if [ -L "$(PROJECT_DIR)result" ]; then \
		echo "Build Output: $$(readlink -f $(PROJECT_DIR)result)"; \
	fi
	@if [ -f "$(DISK_IMAGE)" ]; then \
		echo "Disk Size: $$(du -h $(DISK_IMAGE) | cut -f1)"; \
	fi
