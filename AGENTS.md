# Patto

## Build

- `swift build -c release` checks that it compiles. `scripts/install.sh` also bundles and signs the app, installs it to `~/Applications/Patto.app` and relaunches it
- The project must build with the Command Line Tools alone, without Xcode. That is also why there is no test target: neither XCTest nor Swift Testing is available there
- Sign with a fixed code signing identity (`Patto Dev` by default, see README). Do not switch to ad-hoc signing: it drops the Accessibility permission on every rebuild

## Design constraints

- Keep the app small: no third-party dependencies and no settings UI
- Never write the clipboard history to disk
