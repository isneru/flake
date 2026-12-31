
## This machine

These notes override the rest of this skill, its Install section included.

- **Never run `install.sh`, `blood update` or `blood toolchain install`.** Blood is a Nix package
  from `~/flake/modules/blood/blood.nix`. Those commands put a second, unmanaged copy in
  `~/.blood`. To upgrade, change `version` and `hash` in that module, run `just build`, then ask
  the user to run `just switch`.
- **`blood` and Clang are ready to use.** `BLOOD_CC` already points at Clang, so do not install one.
- **Not installed:** `wasm-ld` (WebAssembly builds) and what the native `ui` package needs
  (`wgpu-native` and the Wayland, XCB, xkbcommon, FreeType, HarfBuzz and
  Fontconfig development files). Add them to the project's own devShell, not to the system.
- **Early pre-alpha:** the syntax can change in any release, with no compatibility before 1.0.
  Trust the installed compiler and `blood guide` over memory, and tell the user before choosing
  Blood for anything that must last.
- **Blood's own crypto and TLS are unaudited.** For anything real use `crypto.awslc` and
  `tls.awslc`, never `crypto.Unaudited` or `tls.Unaudited`.
