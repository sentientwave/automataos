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

# Default target
.PHONY: help
help:
	@echo "AutomataOS - Build and Run Commands"
	@echo "=================================="
	@echo ""
	@echo "Build Commands:"
	@echo "  make build              Build VM image (x86_64)"
	@echo "  make build-aarch64      Build VM image (aarch64)"
	@echo "  make show               Show available flake outputs"
	@echo "  make update             Update flake inputs"
	@echo ""
	@echo "Run Commands:"
	@echo "  make run               Run VM with default settings"
	@echo "  make run-host          Run VM with host CPU (recommended)"
	@echo "  make run-test          Run VM with temporary disk"
	@echo "  make run-nographic     Run VM in nographic mode"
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
	@echo "  VM_DIR=$(VM_DIR)"
	@echo "  DISK_IMAGE=$(DISK_IMAGE)"
	@echo ""
	@echo "Examples:"
	@echo "  make run-host CPU=4 MEMORY=4096"
	@echo "  make create-disk SIZE=20G"
	@echo "  DISK_IMAGE=/path/to/disk.img make run"

# Build commands
.PHONY: build
build: ## Build VM image for x86_64
	@echo "Building AutomataOS VM image (x86_64)..."
	$(NIX) build $(FLAKE)#packages.x86_64-linux.automata-image
	@echo "Build complete: $(PROJECT_DIR)result"

.PHONY: build-aarch64
build-aarch64: ## Build VM image for aarch64
	@echo "Building AutomataOS VM image (aarch64)..."
	$(NIX) build $(FLAKE)#packages.aarch64-linux.automata-image

.PHONY: show
show: ## Show available flake outputs
	$(NIX) flake show $(FLAKE)

.PHONY: update
update: ## Update flake inputs
	$(NIX) flake update $(FLAKE)

.PHONY: dry-run
dry-run: ## Dry run build
	$(NIX) build $(FLAKE)#packages.x86_64-linux.automata-image --dry-run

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

# Docker/Image commands
.PHONY: build-image
build-image: ## Build Automata Docker image (requires automata repo)
	@cd ../automata && docker build -t automata:local -f Dockerfile.build .
	@docker save automata:local -o $(PROJECT_DIR)var/lib/automata/automata-local.tar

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
