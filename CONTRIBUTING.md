# Contributing to MeshDrop

Thank you for your interest in contributing to **MeshDrop**!

## Development Workflow

1. Fork the repository and create a feature branch (`git checkout -b feat/your-feature`).
2. Follow the setup instructions in [docs/development/SETUP.md](docs/development/SETUP.md).
3. Keep business logic, networking, and cryptography outside Flutter widgets.
4. Add unit, widget, or two-peer integration tests for your changes.
5. Verify formatting, static analysis, and tests before opening a pull request:
   ```bash
   dart format --output=none --set-exit-if-changed .
   flutter analyze
   flutter test
   ```

## Engineering Guidelines

- **No cloud dependencies**: MeshDrop must work completely offline over a local network.
- **Security first**: Never weaken TLS pinning, skip filename sanitization, or write files before receiver consent.
- **Minimal dependencies**: Only add packages that solve a genuine engineering problem and have compatible open-source licenses.
- **Keep docs synchronized**: Update `docs/protocol/PROTOCOL_V1.md`, ADRs, or `PROJECT_STATUS.md` when changing protocol behavior or architecture.
