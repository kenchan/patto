# Clipstack

## Build

- `scripts/install.sh` builds the app, installs it to `~/Applications/Clipstack.app` and relaunches it. Use `swift build -c release` alone to only check that it compiles
- Sign with the self-signed certificate `Clipstack Dev` in the login keychain. Do not go back to ad-hoc signing: it drops the Accessibility permission on every rebuild
- There is no test target: only the Command Line Tools are installed, and neither XCTest nor Swift Testing is available with them

## Design constraints

- Keep the app small: no third-party dependencies and no settings UI
- Never write the clipboard history to disk
