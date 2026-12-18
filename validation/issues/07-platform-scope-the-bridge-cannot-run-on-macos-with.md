# Platform scope: the bridge cannot run on macOS with this PoB checkout

The PoB PoE2 checkout ships only Windows runtime files, so the bridge cannot run on macOS from this repo. The host itself installs and serves tools on macOS.

Options:
1. Keep Windows-only and state it in the README.
2. Scope an investigation into Wine or Docker for PoB.

Decide whether a non-Windows path is wanted.
