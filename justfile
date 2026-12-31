flake := env('FLAKE', justfile_directory())
rebuild := "nixos-rebuild"
system-args := "--sudo --no-reexec"

[private]
default:
    @just --list

[group('rebuild')]
[private]
builder goal *args:
    {{ rebuild }} {{ goal }} \
      --flake {{ flake }} \
      {{ system-args }} \
      {{ args }}

[group('rebuild')]
switch *args:
    nh os switch {{ flake }} {{ args }}

[group('rebuild')]
check:
    nix flake check {{ flake }}

[group('rebuild')]
build:
    nixos-rebuild build --flake {{ flake }}

[group('rebuild')]
deploy host *args: (builder "switch" "--target-host " + host + " --use-substitutes " + args)

[group('utils')]
clean:
    nix-collect-garbage --delete-older-than 7d
    nix store optimise

[group('utils')]
secrets:
  sops secrets/secrets.yaml

[group('utils')]
rotate:
  find secrets/ -name "*.yaml" | xargs -I {} sops rotate -i {}
  find secrets/ -name "*.yaml" | xargs -I {} sops updatekeys -y {}

[group('utils')]
update:
  nix flake update \
    --commit-lock-file \
    --commit-lockfile-summary "flake: update inputs" \
    --flake {{ flake }}

alias fix := repair

[group('utils')]
repair:
  nix-store --verify --check-contents --repair

[group('utils')]
release-installer tag:
  nix build "git+file://{{ flake }}?rev=$(git -C {{ flake }} rev-parse HEAD)#installer" --out-link /tmp/flake-installer
  gh release create {{ tag }} /tmp/flake-installer/iso/flake-installer.iso \
    --target "$(git -C {{ flake }} rev-parse HEAD)" \
    --prerelease \
    --title "Installer {{ tag }}" \
    --notes "USB installer. How to use it: https://github.com/isneru/flake#the-installer"

[group('utils')]
site:
  nix shell nixpkgs#wrangler -c wrangler deploy --config {{ flake }}/site/wrangler.json

[group('utils')]
fmt:
  nix fmt
