# Contributing

Thanks for improving PasteClone. This project is currently a native macOS prototype; before submitting, please read [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Bugs and feature requests

When opening an issue, please include as much of the following as possible:

- macOS version and architecture (Apple Silicon / Intel)
- `swift --version` and Xcode Command Line Tools version
- Reproduction steps, expected result, and actual result
- Relevant screenshots (do not include real passwords, tokens, or sensitive clipboard contents)
- If the issue only occurs with `--data-dir`, mention it; do not upload your default database

## Pull requests

1. Fork the repository and create a topic branch.
2. Keep changes focused; do not mix refactoring and feature fixes in one oversized PR.
3. Run `./scripts/build.sh` and make sure it prints `SELF TEST PASSED`.
4. For UI changes, include before/after screenshots; for paste, keyboard, or permission changes, explain how you verified them.
5. For database changes, add a migration and self-test, and update [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
6. Update the relevant docs (README, CHANGELOG, ROADMAP).
7. Do not commit `dist/`, `.build/`, `.DS_Store`, build artifacts, user data, or any keys/certificates.

## Code style

- 4-space indentation; follow the existing Swift 5 language mode style.
- Do not introduce third-party dependencies or network calls unless their necessity is explained in an issue.
- Access the database through its serial queue; do not call public methods inside `queue.sync` again, which would deadlock.
- New settings keys use the `PasteClone.` prefix; add defaults in `AppSettings` and change notifications.
- User-facing copy is currently in Chinese; keep it readable and avoid excessive technical jargon.

## License

This project is licensed under the [MIT License](LICENSE). Submitting a PR means you agree to license your contribution under the MIT License and confirm you have the right to submit it.
