# flake

A complete Linux desktop that you can install from a USB stick. All your windows
sit on one endless canvas that you zoom in and out of, one command recolours
everything, and one search box opens the rest.

**[Install it step by step at flake.neru.sh](https://flake.neru.sh)**

<a href="https://flake.neru.sh"><img src="site/public/canvas.jpg" width="480" alt="The whole canvas zoomed out: calendar, chat, browser, mail, terminals and a whiteboard side by side"></a>

It runs on NixOS, a Linux system described entirely by the files in this
repository. The installer asks who you are, which apps you want and which theme
you like, then writes a copy of these files that belongs to you. So far it has
only been tested in virtual machines, so back up anything you care about first.

## The desktop

The default session is [driftwm](https://github.com/malbiruk/driftwm), an
infinite canvas with zoom instead of workspaces, with Hyprland under UWSM as the
fallback on the login screen. Both run the same desktop: SDDM wearing the same
face as the lock screen, and a Quickshell shell that owns the desktop's
notifications, lock screen, polkit prompts, credential prompts, screen-share
picker and tray. It is deliberately plain: one status line along the bottom,
one fuzzy palette for every choice, and flat cards only where something needs
an answer. The Omen key switches the whole desktop between a **flat** look
(square, translucent, blurred, still layers) and a **solid** one (square,
opaque, animated layers). Colours are runtime, not build-time: `neru theme
<name>` repaints almost everything without a rebuild.

## Structure

NixOS + Home Manager configuration for `victus`, structured as a **dendritic
flake-parts tree**: every `.nix` file under `modules/` is a self-contained,
self-registering module, auto-discovered by `import-tree` - there's no manual
`imports = [ ... ]` list anywhere in `modules/`. A feature that spans both
layers (e.g. Hyprland: compositor enable at the NixOS level, config +
theme registration at the Home Manager level) declares both in one file
instead of being split across a system/user directory boundary.

```
flake.nix                                      # entry point: inputs + flake-parts + import-tree ./modules
hosts/victus/                                  # host identity + hardware - not a pooled aspect
  default.nix                                  # hostName, networking, users, GPU workarounds
  hardware.nix                                 # nixos-generate-config output
modules/                                       # one directory per aspect: <name>/<name>.nix
                                               # plus whatever files it reads or symlinks
  flake/                                       # the flake's own assembly, not aspects
    system.nix                                 # nixosConfigurations.victus assembly
    checks.nix                                 # theme-render check
    formatter.nix                              # treefmt (nixfmt, nib, stylua, shfmt, keep-sorted)
    apps.nix, lib.nix                          # nix run .#<app> standalone previews
  installer/                                   # the USB installer and the list of modules it
                                               # offers
  boot/, locales/, nix/, coredump/, secrets/   # nixos-only aspects
  desktop/                                     # portals, power, bluetooth
  networking/                                  # NetworkManager, BBR, wireshark
  virtualisation/                              # libvirt + virt-manager (the Proxmox lab VM)
  sddm/                                        # SDDM (Xorg-hosted greeter) wearing a theme
                                               # built from the lock screen's own QML
  auth/                                        # bare-askpass: ssh, git and sudo prompts
                                               # routed into the shell (nixos + homeManager)
  screencast/                                  # bare-share-picker: the screen-share
                                               # picker the portal raises
  driftwm/                                     # the main compositor: an infinite canvas, its
                                               # keys, rules and our patches to it
  hyprland/                                    # the fallback compositor: nixos enable +
                                               # homeManager config (Lua, live-edited)
  system-manager/                              # the one command on PATH, named after
                                               # your user: `neru <command>` here
                                               # (`neru help`); scripts call it
                                               # `system-manager`
  theme-engine/                                # runtime theming system - neru theme,
                                               # theme_engine.py, themes/*.toml
  quickshell/                                  # the shell (QML) - see below, plus its
                                               # lock screen's PAM service and hypridle
  bare/                                        # neru look (flat / solid), neru note,
                                               # the palette's wallpaper thumbnails
  gaming/                                      # Steam, gamescope, game mode, any graphics card
                                               # and gamescope, the gamerun wrapper
  calendar/                                    # Google Calendar sync (neru cal + timer)
                                               # feeding the agenda, and course deadlines
                                               # pushed from Markdown files on save
  audio/, files/, localsend/                   # remaining service aspects
  cli/, packages/, appearance/, cursor/,
  icons/, scripts/                             # shell/fonts/cursor/icons/ad-hoc packages,
                                               # writeShellApplication wrappers
  neovim/                                      # nixvim, and the $EDITOR/$VISUAL contract
  music/                                       # YouTube Music daemon for the palette
  kitty/, vela/, gtk/, qt/, starship/,
  vesktop/                                     # remaining homeManager-only aspects
  utils/                                       # exposes `utils` module arg
                                               # (dotfiles path + symlink helper)
scripts/                                       # every shell and Python script, as
                                               # scripts/<name>/, read by modules/<name>/
```

## The shell

`modules/quickshell/` is a Quickshell/QML shell with one status line along the
bottom: workspaces (on Hyprland), the focused app (or Vela's and yazi's own status
line while they have focus), and on the right whatever is going on - a
recording, a transfer, a download, the next event, the timer, muted, do not
disturb, night light - then weather, battery, network and the
clock. Every segment is clickable. It owns the desktop's notification server,
lock screen, polkit agent, screen-share picker and system tray, and every part
of it is backed by a real service - PipeWire, MPRIS, UPower, NetworkManager,
bluez, cliphist, StatusNotifier, open-meteo, PAM, polkit, xdg-desktop-portal,
the IPC of driftwm or Hyprland - with nothing mocked.

- **Choices live in one palette.** `SUPER+space` opens a fuzzy command palette
  with aliases ("dnd" finds do not disturb): windows, clipboard, wallpaper,
  theme (previewed live), media, power and profiles, Wi-Fi, Bluetooth, audio,
  displays, calendar, notes, the timer, the files shelf, LocalSend, the tray (an
  app, then its own right-click menu), the app launcher and
  a calculator with variables. Each menu also has its own key, and toggles sit
  inside the menu they belong to.
- **Things that need an answer are flat cards**: password prompts, the
  screen-share picker and incoming files. The lock screen has its own face.
  Notifications and OSDs draw above fullscreen windows; there is no
  notification history.
- **Things with nothing to pick are popups** above the bar: the clock, the
  weather, battery details, the system monitor, network stats. `SUPER+?` opens
  a cheatsheet card.

```
shell.qml       # ShellRoot: the bar per screen, the OSD and cards, the session lock, every IPC target
singletons/     # state, theme tokens, and the service wrappers
bare/           # the surfaces: bar, OSD, popup, prompt cards, cheatsheet
lock/           # the session lock surface and its face (also the SDDM greeter's)
components/     # the icon glyph the Moodle app shares
```

Driven by keybinds or over IPC:

| Keys                        | Action                          |
| --------------------------- | ------------------------------- |
| `SUPER+space`               | every menu                      |
| `SUPER+B`                   | launcher, or `?query` to search |
| `Calculator`                | calculator                      |
| `SUPER+V`                   | clipboard                       |
| `SUPER+S`                   | files shelf, send to a device   |
| `SUPER+A`                   | wallpaper                       |
| `SUPER+T`                   | timer                           |
| `SUPER+M` / `SUPER+TAB`     | media controls / windows        |
| `SUPER+O`                   | every window at once            |
| `SUPER+Escape`              | power and profiles              |
| `SUPER+?`                   | keybinding cheatsheet           |
| `SUPER+ALT+Escape`          | lock                            |
| `Omen`                      | the flat look and the solid one |
| `SUPER+D`                   | Discord and music pad           |

```sh
quickshell ipc call palette open wifi
quickshell ipc call bare osd vol
quickshell ipc call look toggle
quickshell ipc call timer start 300
```

QML is symlinked from the repo, so edits apply on save with no rebuild.

## Theming

The theme engine (`neru theme <name>`) renders each app's config from a
template and reloads it in place. driftwm, Hyprland, kitty, Neovim, vesktop,
GTK, Qt, SDDM and the shell all follow it without a rebuild.

A theme is a palette and a font, nothing else - no wallpaper, no radius, no
light/dark flag. The wallpaper is your own pick (`neru theme wallpaper <path>`,
or the wallpaper menu) and persists across theme switches, re-tinted
to each theme's accent unless you pass `--no-recolor`. The wallpaper menu also
lists Gustave Doré's engravings, which are always dithered to two tones of the
current theme.

Adding a theme means dropping a `.toml` into `modules/theme-engine/themes/`;
`just check` renders every theme against every template and fails on a missing
key or a leftover `{{token}}`.

## Taking one piece

You do not have to install the whole system to use part of it. These run straight
from GitHub with this config, with no checkout and nothing written to your `$HOME`
(`--theme <name>` works for kitty and the shell):

```sh
nix run github:isneru/flake#kitty -- --theme gruvbox
```

| Name          | What it is                                       |
| ------------- | ------------------------------------------------ |
| `kitty`       | the terminal with its themed config              |
| `quickshell`  | the shell (bar, palette, cards)                  |
| `shell`       | zsh with the prompt and CLI tools                |
| `btop`        | the themed system monitor                        |
| `vela`        | the browser                                      |
| `screenshot`, `record`, `colorpicker`, `ocr` | the capture tools |
| `ns`          | search nixpkgs from the terminal                 |

To copy a piece into your own flake, take its directory under `modules/` (and its
`scripts/` folder, if it has one). Every directory registers itself, so with
[flake-parts](https://flake.parts) and
[import-tree](https://github.com/vic/import-tree) it needs no import list. What each
of the reusable ones leans on:

- **`theme-engine`** needs `utils` (the symlink helper) and `system-manager` (the
  command it registers as `theme`). Anything themed (`kitty`, `gtk`, `qt`, `neovim`…)
  needs `theme-engine` in turn.
- **`kitty`** needs only `theme-engine`.
- **`quickshell`** needs `theme-engine`, `utils` and the `quickshell` flake input, and
  at runtime calls many `system-manager` commands that other directories provide, so
  it is the hardest piece to take alone.
- **`neovim`** and **`emacs`** need `theme-engine`, `utils` and, for Neovim, the
  `nixvim` input.

## The installer

A USB drive that installs this system on another computer, for someone who has never
installed NixOS. It asks who you are, where to put the system and what to put in it,
and does the rest.

| | |
| --- | --- |
| ![Choosing where on the disk](assets/installer/disk.png) | ![Choosing what to install](assets/installer/modules.png) |
| ![Choosing a theme, shown as you move](assets/installer/theme.png) | ![Checking the answers](assets/installer/summary.png) |
| ![Installing](assets/installer/progress.png) | ![The installed system](assets/installer/desktop.png) |

From Windows, macOS or any Linux, without Nix:

1. Download `flake-installer.iso` from the newest
   [release](https://github.com/isneru/flake/releases). It is a pre-release until someone
   has installed it on a real PC.
2. Write it to a USB drive of 4 GB or more with [balenaEtcher](https://etcher.balena.io).
   This erases the drive.
3. On the computer you are installing on, turn Secure Boot off in the firmware settings
   (the drive is not signed by Microsoft) and start from the USB drive. If that computer has
   Windows with BitLocker, save its recovery key first, because Windows can ask for it after
   this change.

It runs on PCs with an Intel or AMD processor, not on Macs with an Apple chip.

With Nix, build the image yourself: `nix build github:isneru/flake#installer`, then write
`result/iso/flake-installer.iso` to the drive.

- **On the disk** it takes free space, one partition or the whole disk, with or without
  encryption. It never shrinks a partition, so to keep Windows, make 31 GB or more of
  free space in Windows first. Windows and most Linux systems on the same disk show up in the
  boot menu (tried with Debian 13).
- **Beside Windows, back up first.** It was tested in a virtual machine with a real Windows 11
  and BitLocker: the Windows partitions stayed byte for byte the same, and both systems start.
  Not on a real PC yet.
- **BitLocker asks for its recovery key** the first time Windows starts after the install, and
  then unlocks by itself again. It asks once more each time you change how you start it, so
  always start Windows from the same menu, either this system's or the firmware's.
- **Before touching the disk** it builds the configuration in memory and evaluates it, so
  a mistake there costs nothing.
- **Secure Boot** is offered when the firmware is in setup mode (its Secure Boot keys
  cleared). With it, the new system gets a boot partition of its own, and Windows starts
  from the firmware's boot menu. If the firmware still says Secure Boot is off after the
  install, turn it on there.
- **What it leaves out** is everything that belongs to one person here (`personal` in
  `modules/installer/catalogue.toml`), and every module you do not pick.
- **The result is yours**: `~/flake` on the new computer is a new git repository with
  your names in it and no link to this one.
- **It needs** UEFI, 4 GB of memory, 31 GB of disk and the internet. The NVIDIA
  driver is added by itself for a GTX 16 or newer, and was not tested on a real card.

## Installing on a new machine

What the installer does, by hand. The flake describes one machine (`victus`) and one user
(`neru`). To install it somewhere else, rename those and delete the parts that only make
sense here.

1. Boot the NixOS installer, partition, and mount the target at `/mnt`.
2. Clone into the new user's home - **it has to be `~/flake`**, because the shell,
   Hyprland and the other live-edited configs are symlinks into that checkout:
   ```sh
   git clone https://github.com/isneru/flake /mnt/home/<user>/flake
   cd /mnt/home/<user>/flake
   ```
3. Delete what is personal to this machine's owner - each is one directory, plus its
   scripts under `scripts/`:
   ```sh
   git rm -r modules/{assistant,calendar,deadlines,isep-site,phone,moodle,sc,sessions,vela-phone,mic,wireguard} modules/packages/personal.nix scripts/{assistant,calendar,deadlines,isep-site,phone,moodle,sc,sessions,vela-phone,mic,packages} hosts/victus/hp-wmi.nix
   ```
   and, unless you set them up, `modules/secureboot` (needs `sbctl create-keys` and the
   keys enrolled in firmware) and `modules/nvidia` (the driver, for laptops with
   an NVIDIA card beside an Intel or AMD one). `modules/gaming` works without it.
   Without `calendar`, `isep-site` and `sc` nothing reads `secrets/`, so no sops key is needed.
   `modules/whatsapp` (a WhatsApp client you link to your own account) and
   `modules/claude` (Claude Code skills) are optional - delete them if you do not use them.
   `modules/packages/optional.nix` is tools nothing else in the flake calls - keep,
   trim or empty it to taste; `core.nix` beside it is what the shell and scripts need.
4. Rename the user and the host. Every place that needs it:
   ```sh
   git mv hosts/victus hosts/<host>
   sed -i 's/\bneru\b/<user>/g' hosts/<host>/default.nix modules/flake/system.nix \
     modules/sddm/sddm.nix modules/virtualisation/virtualisation.nix \
     modules/nix/nix.nix modules/gaming/gaming.nix
   sed -i 's/\bvictus\b/<host>/g' hosts/<host>/default.nix modules/flake/system.nix \
     modules/neovim/neovim.nix modules/emacs/emacs.nix
   sed -i '/hp-wmi/d; s/Diogo Nogueira/<full name>/' hosts/<host>/default.nix
   ```
   If you kept `calendar`, `isep-site` or `phone`, rename in `modules/calendar/calendar.nix`,
   `modules/isep-site/isep-site.nix` and `modules/phone/phone.nix` too. Other matches
   for `neru` (`lua/neru/` in Neovim, the `neru-*` Emacs packages, `--neru-surface` in
   the Vesktop theme) are internal names - leave them. `just check` runs this step and
   the one above on a copy of the tree and fails if a user or host name survives them. The command named `neru` everywhere above is not one of
   them: it follows the username on its own, so it becomes `<user>`.
5. Replace the hardware file, and edit `hosts/<host>/default.nix`: timezone, keyboard
   layout, and drop what belongs to this laptop (the `hardware.nvidia.prime` bus IDs,
   the `i915` initrd module, the `nouveau` blacklist). The compositors keep their own
   keyboard layout, `pt` in `modules/driftwm/config.toml.tmpl` and
   `modules/hyprland/hyprland.lua`:
   ```sh
   nixos-generate-config --root /mnt --show-hardware-config > hosts/<host>/hardware.nix
   ```
6. `git add -A` (the flake cannot see untracked files), then install and give the
   user a password (SDDM logs in automatically, but the lock screen and `sudo` ask for
   it):
   ```sh
   nixos-install --flake .#<host>
   nixos-enter --root /mnt -c 'passwd <user>'
   nixos-enter --root /mnt -c 'chown -R <user>:users /home/<user>/flake'
   ```

## Commands

```sh
just switch          # nixos-rebuild switch --flake . (needs a password - run it yourself)
just build           # nixos-rebuild build (no activation) - safe to verify a change
just check           # nix flake check
just fmt             # format all files (treefmt)
just update          # update flake inputs, commit the lockfile
just clean           # gc generations older than 7 days, optimise the store
just repair          # verify and repair the Nix store (alias: just fix)
just deploy <host>   # switch a remote host over SSH
just secrets         # decrypt/edit secrets/secrets.yaml with sops
just rotate          # rotate SOPS secrets (secrets/*.yaml)
```

Run `just` with no arguments to list all recipes.

## Notes

- Source files carry no comments at all.
- App configs are symlinked directly from the repo via `mkOutOfStoreSymlink`
  (`utils.create_symlink`), so structural edits take effect immediately;
  Nix-generated and templated files still need a rebuild or `neru theme reapply`.
- The dGPU is opt-in per launcher: prefix a game with `gamerun` (or
  `gamerun %command%` in Steam). Nothing infers "this is a game", and the
  launcher deliberately wraps nothing.
- Screen sharing is the shell's too: the portal (`xdg-desktop-portal-wlr` on
  driftwm, `xdg-desktop-portal-hyprland` on Hyprland) is pointed at a picker that
  draws in the shell. It also absorbs the burst - a Chromium app
  opens two or three portal sessions for one share, so picking a source used to
  mean answering the picker two or three times over.
- Vesktop uses a custom Vencord build patched at build time with userplugins
  pulled from the `vesktop-plugins` flake input
  ([isneru/vesktop-custom-plugins](https://github.com/isneru/vesktop-custom-plugins)).
- The Umber, Vellum, Orpiment and Cinnabar themes and the dithered Doré plates
  are modelled on [athanor](https://github.com/script-wizards/athanor) by Script
  Wizards (MIT). The plates (public domain, sources in `plates.toml`) are in
  `modules/theme-engine/plates/`.
- Secrets are SOPS-encrypted in `secrets/`. Rotate with `just rotate`.
