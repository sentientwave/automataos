# Contributing

Thanks for your interest in AutomataOS.

## Development Setup

```bash
# Enter development shell
nix develop

# Or use flakes directly
nix build
nix run .#run-vm-host
```

## Quality Checks

Run before opening a PR:

```bash
# Format code
nix fmt

# Check flake
nix flake check

# Build
nix build

# Shell script syntax
bash -n scripts/*.sh
```

## Pull Request Guidelines

- Keep PRs focused and small when possible.
- Include a clear problem statement and proposed solution.
- Update docs when behavior, APIs, or operations change.
- Add or update tests for the changed behavior.
- Do not include secrets or credentials in code, docs, or screenshots.

## Commit Message Suggestions

Use concise, imperative commit messages, for example:
- `add k3s configuration module`
- `fix qemu guest profile`
- `update flake for aarch64 support`
- `add vm disk management to makefile`

## Reporting Vulnerabilities

Do not open public issues for security vulnerabilities.

Please follow [SECURITY.md](SECURITY.md).
