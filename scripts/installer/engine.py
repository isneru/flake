"""Everything the installer does to a disk or to a copy of the flake."""

import json
import os
import re
import shutil
import subprocess
import tempfile
import tomllib
from pathlib import Path

LOG = Path(os.environ.get("INSTALL_LOG", "/tmp/install.log"))
TARGET = Path("/mnt")
WORK = Path("/tmp/install")
SECTORS = 1 << 20
MIN_ROOT = 30 << 30
BOOT_SIZE = 1 << 30
ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
XBOOTLDR = "bc13c2ff-59e6-4262-a352-b275fd6f7172"
MSR = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
RESERVED = {
    "root", "nobody", "nixos", "users", "wheel", "home", "sddm", "greeter",
    "assert", "else", "if", "in", "inherit", "let", "or", "rec", "then", "with",
}  # fmt: skip


class Failure(Exception):
    pass


def log(text):
    with LOG.open("a") as out:
        out.write(text.rstrip("\n") + "\n")


def run(*command, stdin=None, secret=False, env=None):
    log("$ " + " ".join(map(str, command)))
    done = subprocess.run(
        list(map(str, command)),
        input=stdin,
        text=True,
        capture_output=True,
        env={**os.environ, **(env or {})},
    )
    if not secret:
        log(done.stdout + done.stderr)
    if done.returncode:
        lines = (done.stderr or done.stdout).strip().splitlines()
        raise Failure(f"{command[0]} failed: {lines[-1] if lines else done.returncode}")
    return done.stdout


def stream(*command, env=None):
    """Runs a long command, logging each line as it comes."""
    log("$ " + " ".join(map(str, command)))
    with subprocess.Popen(
        list(map(str, command)),
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        errors="replace",
        env={**os.environ, **(env or {})},
    ) as process:
        for line in process.stdout:
            log(line)
    if process.returncode:
        raise Failure(f"{command[0]} stopped with an error")


def catalogue(path):
    return tomllib.loads(Path(path).read_text())


def check_user(name):
    if not re.fullmatch(r"[a-z][a-z0-9_-]{0,30}", name):
        return "Use lowercase letters, digits, - and _, starting with a letter"
    if name in RESERVED or shutil.which(name):
        return f"{name} is already the name of something in the system"


def check_host(name):
    if not re.fullmatch(r"[a-z]([a-z0-9-]{0,61}[a-z0-9])?", name):
        return "Use lowercase letters, digits and -, starting with a letter"
    if name in RESERVED or name == "installer":
        return f"{name} is a reserved word"


def check_full_name(name):
    if not name or re.search(r"[:\n]", name):
        return "Type a name, without :"


def firmware():
    """How this computer boots: uefi, and whether it will take new Secure Boot keys."""

    def flag(name):
        found = list(Path("/sys/firmware/efi/efivars").glob(f"{name}-8be4df61-*"))
        return bool(found and found[0].read_bytes()[-1])

    return {
        "uefi": Path("/sys/firmware/efi").is_dir(),
        "setup_mode": flag("SetupMode"),
        "secure_boot": flag("SecureBoot"),
    }


def bus_id(slot):
    domain, bus, rest = (
        slot.rsplit(":", 2) if slot.count(":") == 2 else ("0", *slot.split(":"))
    )
    device, function = rest.split(".")
    number = int(bus, 16)
    if int(domain, 16):
        return f"PCI:{number}@{int(domain, 16)}:{int(device, 16)}:{int(function, 16)}"
    return f"PCI:{number}:{int(device, 16)}:{int(function, 16)}"


def graphics(listing=None):
    """Bus IDs of the graphics cards by maker, from `lspci -Dn`, without NVIDIA cards older than Turing."""
    makers = {"10de": "nvidia", "8086": "intel", "1002": "amdgpu"}
    found = {}
    for line in (listing or run("lspci", "-Dn")).splitlines():
        slot, kind, ident = line.split()[:3]
        vendor, device = ident.split(":")
        maker = makers.get(vendor)
        if maker == "nvidia" and int(device, 16) < 0x1E00:
            continue
        if kind.startswith("03") and maker:
            found.setdefault(maker, bus_id(slot))
    return found


def hybrid(cards):
    return "nvidia" in cards and ("intel" in cards or "amdgpu" in cards)


def table(disk):
    done = subprocess.run(
        ["sfdisk", "--json", disk], capture_output=True, text=True, check=False
    )
    return json.loads(done.stdout)["partitiontable"] if done.returncode == 0 else {}


def gaps(disk):
    """Free (start, end) sector ranges of a disk, aligned to 1 MiB."""
    sector = int(run("blockdev", "--getss", disk))
    align = SECTORS // sector
    out = []
    for line in run("parted", "-sm", disk, "unit", "s", "print", "free").splitlines():
        fields = line.rstrip(";").split(":")
        if len(fields) >= 5 and fields[4] == "free":
            start, end = (int(f.rstrip("s")) for f in fields[1:3])
            start = -(-start // align) * align
            end = (end + 1) // align * align - 1
            if end > start:
                out.append((start, end, (end - start + 1) * sector))
    return out


def disks():
    """Disks an install can use, each with its partitions and its free space."""
    columns = (
        "NAME,PATH,SIZE,TYPE,MODEL,FSTYPE,LABEL,PARTTYPE,PARTLABEL,MOUNTPOINTS,RO,TRAN"
    )
    tree = json.loads(run("lsblk", "--json", "--bytes", "-o", columns))

    def busy(node):
        return any(node["mountpoints"]) or any(map(busy, node.get("children", [])))

    out = []
    for node in tree["blockdevices"]:
        if node["type"] != "disk" or node["ro"] or busy(node):
            continue
        if node["path"].startswith(("/dev/zram", "/dev/fd")) or node["size"] < MIN_ROOT:
            continue
        layout = table(node["path"])
        gpt = layout.get("label") == "gpt"
        out.append(
            {
                "path": node["path"],
                "size": node["size"],
                "model": (node["model"] or "Disk").strip(),
                "gpt": gpt,
                "partitions": [
                    {
                        "path": part["path"],
                        "size": part["size"],
                        "fstype": part["fstype"] or "",
                        "label": part["label"] or part["partlabel"] or "",
                        "type": (part["parttype"] or "").lower(),
                    }
                    for part in node.get("children", [])
                ],
                "gaps": [g for g in gaps(node["path"]) if g[2] >= MIN_ROOT + BOOT_SIZE]
                if gpt
                else [],
            }
        )
    return out


def describe(part):
    names = {ESP: "Boot files", XBOOTLDR: "Boot files", MSR: "Reserved by Windows"}
    kinds = {
        "ntfs": "Windows",
        "BitLocker": "Windows, BitLocker",
        "crypto_LUKS": "Encrypted",
    }
    return (
        names.get(part["type"])
        or kinds.get(part["fstype"])
        or part["fstype"]
        or "Unknown"
    )


def replaceable(part):
    return (
        part["type"] not in (ESP, XBOOTLDR, MSR)
        and part["size"] >= MIN_ROOT + BOOT_SIZE
    )


def add_partition(disk, start, end, code, name):
    before = {p["node"] for p in table(disk).get("partitions", [])}
    run(
        "sgdisk",
        "-a",
        "1",
        "-n",
        f"0:{start}:{end}",
        "-t",
        f"0:{code}",
        "-c",
        f"0:{name}",
        disk,
    )
    run("partprobe", disk)
    run("udevadm", "settle")
    [node] = {p["node"] for p in table(disk)["partitions"]} - before
    run("wipefs", "-a", node)
    return node


def shared_esp(disk):
    """The boot partition another system left on this disk, if we can add our menu to it."""
    parts = disk["partitions"]
    esps = [p for p in parts if p["type"] == ESP]
    if len(esps) != 1 or any(p["type"] == XBOOTLDR for p in parts):
        return None
    with tempfile.TemporaryDirectory() as spot:
        try:
            run("mount", "-o", "ro", esps[0]["path"], spot)
        except Failure:
            return None
        try:
            ours = (Path(spot) / "EFI/systemd").exists()
            room = shutil.disk_usage(spot).free
        finally:
            run("umount", spot)
    return None if ours or room < 4 << 20 else esps[0]["path"]


def partition(answers):
    """Lays out the disk, returning the root and boot partitions and a shared ESP."""
    path, mode = answers["disk"], answers["mode"]
    disk = next((d for d in disks() if d["path"] == path), None)
    if not disk:
        raise Failure(f"{path} is no longer available")
    esp = None
    if mode == "erase":
        for part in disk["partitions"]:
            run("wipefs", "-a", part["path"])
        run("wipefs", "-a", path)
        run("sgdisk", "--zap-all", path)
        run("sgdisk", "--clear", path)
        run("partprobe", path)
        run("udevadm", "settle")
        start, end, _ = max(gaps(path), key=lambda g: g[2])
    else:
        if not answers["secure_boot"]:
            esp = shared_esp(disk)
        if mode == "replace":
            entry = next(
                p
                for p in table(path)["partitions"]
                if p["node"] == answers["partition"]
            )
            number = re.search(r"(\d+)$", answers["partition"])[1]
            run("wipefs", "-a", answers["partition"])
            run("sgdisk", "-d", number, path)
            run("partprobe", path)
            run("udevadm", "settle")
            inside = entry["start"]
            start, end = next(
                g[:2] for g in gaps(path) if g[0] - 2048 <= inside <= g[1]
            )
            start, end = max(start, inside), min(end, inside + entry["size"] - 1)
        else:
            start, end = answers["gap"]
            if not any(g[0] <= start and end <= g[1] for g in gaps(path)):
                raise Failure("the free space on the disk has changed")
    sector = int(run("blockdev", "--getss", path))
    split = start + BOOT_SIZE // sector
    boot = add_partition(
        path, start, split - 1, "ea00" if esp else "ef00", "nixos-boot"
    )
    root = add_partition(
        path, split, end, "8309" if answers["encrypt"] else "8304", "nixos-root"
    )
    return root, boot, esp


def unmount():
    subprocess.run(["umount", "-R", str(TARGET)], capture_output=True, check=False)
    subprocess.run(["cryptsetup", "close", "root"], capture_output=True, check=False)


def format_and_mount(answers, root, boot, esp):
    if answers["encrypt"]:
        secret = answers["disk_password"]
        run(
            "cryptsetup",
            "luksFormat",
            "--batch-mode",
            "--key-file=-",
            root,
            stdin=secret,
        )
        run("cryptsetup", "open", "--key-file=-", root, "root", stdin=secret)
        root = "/dev/mapper/root"
    run("mkfs.ext4", "-F", "-L", "nixos", root)
    run("mkfs.vfat", "-F", "32", "-n", "NIXBOOT", boot)
    TARGET.mkdir(exist_ok=True)
    run("mount", root, TARGET)
    run("mount", "--mkdir", "-o", "umask=0077", boot, TARGET / "boot")
    if esp:
        run("mount", "--mkdir", "-o", "umask=0077", esp, TARGET / "efi")
    run("udevadm", "settle")


def quote(text):
    escaped = text.replace("\\", "\\\\").replace('"', '\\"').replace("${", "\\${")
    return f'"{escaped}"'


def host_config(answers, cards, shared):
    lines = [
        "{ pkgs, ... }:",
        "{",
        "  imports = [ ./hardware.nix ];",
        "",
        f"  users.users.{answers['user']} = {{",
        "    isNormalUser = true;",
        f"    description = {quote(answers['full_name'])};",
        "    extraGroups = [",
        '      "networkmanager"',
        '      "wheel"',
        "    ];",
        "    shell = pkgs.zsh;",
        "  };",
        "",
        f"  networking.hostName = {quote(answers['host'])};",
        "",
        f"  time.timeZone = {quote(answers['timezone'])};",
        f"  services.xserver.xkb.layout = {quote(answers['keyboard'])};",
        "  console.useXkbConfig = true;",
        "",
    ]
    if shared:
        lines += [
            '  boot.loader.efi.efiSysMountPoint = "/efi";',
            '  boot.loader.systemd-boot.xbootldrMountPoint = "/boot";',
            "",
        ]
    if hybrid(cards):
        lines.append("  hardware.nvidia.prime = {")
        lines += [
            f"    {maker}BusId = {quote(ident)};"
            for maker, ident in sorted(cards.items())
        ]
        lines += ["  };", ""]
    elif "nvidia" in cards:
        lines += [
            '  services.xserver.videoDrivers = [ "nvidia" ];',
            "  hardware.nvidia.open = true;",
            "  hardware.nvidia.modesetting.enable = true;",
            "",
        ]
    return "\n".join([*lines, '  system.stateVersion = "25.11";', "}", ""])


def remove(path):
    if path.is_dir():
        shutil.rmtree(path)
    else:
        path.unlink(missing_ok=True)


def rename(tree, answers):
    user, host, layout = answers["user"], answers["host"], answers["keyboard"]
    rules = [
        (r"\busers\.neru\b", f"users.{user}"),
        (r'(?<!require\()"neru"', f'"{user}"'),
        (r"/home/neru\b", f"/home/{user}"),
        (r"\bneru users\b", f"{user} users"),
        (r"\bvictus\b", host),
    ]
    for path in [
        tree / "flake.nix",
        *(tree / "modules").rglob("*"),
        *(tree / "scripts").rglob("*"),
    ]:
        if not path.is_file():
            continue
        try:
            before = path.read_text()
        except UnicodeDecodeError:
            continue
        after = before
        for pattern, new in rules:
            after = re.sub(pattern, new, after)
        if after != before:
            path.write_text(after)
    for name, key in (
        ("driftwm/config.toml.tmpl", "layout"),
        ("hyprland/hyprland.lua", "kb_layout"),
    ):
        path = tree / "modules" / name
        if path.exists():
            text, count = re.subn(
                rf'(?m)^(\s*{key} = )"pt"', rf'\1"{layout}"', path.read_text()
            )
            if count != 1:
                raise Failure(f"no keyboard layout to change in {name}")
            path.write_text(text)


def personalise(tree, listing, answers, cards):
    """Turns a copy of the flake into the one that belongs to the new user."""
    optional = [m["name"] for m in listing["module"]] + listing["hardware"]
    kept = [*answers["modules"], *(["secureboot"] if answers["secure_boot"] else [])]
    kept += ["nvidia"] if hybrid(cards) else []
    for name in [
        *listing["personal"],
        *(m for m in optional if m not in kept),
    ]:
        remove(tree / "modules" / name)
    remove(tree / "secrets")
    remove(tree / ".sops.yaml")
    remove(tree / "hosts" / "victus")
    used = "\n".join(p.read_text() for p in (tree / "modules").rglob("*.nix"))
    for folder in (tree / "scripts").iterdir():
        if folder.is_dir() and f"scripts/{folder.name}/" not in used:
            remove(folder)
    rename(tree, answers)
    host = tree / "hosts" / answers["host"]
    host.mkdir(parents=True)
    (host / "default.nix").write_text(host_config(answers, cards, False))


def copy_source(source, tree):
    remove(tree)
    tree.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(source, tree, symlinks=True)
    for path in [tree, *tree.rglob("*")]:
        if not path.is_symlink():
            path.chmod(path.stat().st_mode | 0o200)


def prepare(source, listing, answers):
    """Builds the new user's flake in memory and evaluates it, before any disk is touched."""
    tree = WORK / "flake"
    copy_source(source, tree)
    cards = graphics()
    personalise(tree, listing, answers, cards)
    hardware = run(
        "nixos-generate-config", "--no-filesystems", "--show-hardware-config"
    )
    draft = hardware.rstrip().removesuffix("}") + (
        '  fileSystems."/" = { device = "/dev/disk/by-label/nixos"; fsType = "ext4"; };\n}\n'
    )
    (tree / "hosts" / answers["host"] / "hardware.nix").write_text(draft)
    attr = f"nixosConfigurations.{answers['host']}.config.system.build.toplevel.drvPath"
    stream("nix", "eval", "--raw", f"path:{tree}#{attr}")
    return tree, cards


def place(answers, tree, cards, shared):
    """Puts the flake in the new home, as a git repository of its own."""
    home = TARGET / "home" / answers["user"]
    flake = home / "flake"
    home.mkdir(parents=True)
    host = tree / "hosts" / answers["host"]
    (host / "default.nix").write_text(host_config(answers, cards, shared))
    (host / "hardware.nix").write_text(
        run("nixos-generate-config", "--root", TARGET, "--show-hardware-config")
    )
    run("nixfmt", host / "default.nix", host / "hardware.nix")
    shutil.copytree(tree, flake, symlinks=True)
    engine = home / ".config" / "theme-engine"
    engine.mkdir(parents=True)
    (engine / "current").write_text(answers["theme"] + "\n")
    run("git", "init", "-q", "-b", "main", flake)
    run("git", "-C", flake, "add", "-A")
    run(
        "git", "-C", flake,
        "-c", f"user.name={answers['full_name']}",
        "-c", f"user.email={answers['user']}@{answers['host']}",
        "commit", "-q", "-m", "first install",
    )  # fmt: skip
    return flake


def make_keys():
    run("sbctl", "create-keys")
    shutil.copytree("/var/lib/sbctl", TARGET / "var/lib/sbctl", dirs_exist_ok=True)


def add_to_firmware(disk, boot):
    """Lists the new system in the firmware's boot menu, first. Lanzaboote does not."""
    run(
        "efibootmgr",
        "--create",
        f"--disk={disk}",
        f"--part={re.search(r'[0-9]+$', boot)[0]}",
        "--label=Linux Boot Manager",
        r"--loader=\EFI\systemd\systemd-bootx64.efi",
    )


def link_other_systems(esp):
    """Adds the Linux systems already on a shared ESP to the boot menu."""
    for folder in sorted((esp / "EFI").iterdir()):
        name = folder.name.lower()
        if name in ("boot", "microsoft", "systemd", "linux", "nixos"):
            continue
        loaders = {f.name.lower(): f.name for f in folder.iterdir()}
        loader = loaders.get("shimx64.efi") or loaders.get("grubx64.efi")
        if loader:
            entry = esp / "loader" / "entries" / f"{name}.conf"
            entry.parent.mkdir(parents=True, exist_ok=True)
            entry.write_text(
                f"title {folder.name.capitalize()}\nefi /EFI/{folder.name}/{loader}\n"
            )


def finish(answers):
    user, home = answers["user"], f"/home/{answers['user']}"
    run(
        "nixos-enter",
        "--root",
        TARGET,
        "--",
        "chpasswd",
        stdin=f"{user}:{answers['password']}\n",
    )
    run("nixos-enter", "--root", TARGET, "--", "chown", "-R", f"{user}:users", home)
    (TARGET / home[1:]).chmod(0o700)
    networks = Path("/etc/NetworkManager/system-connections")
    if networks.is_dir() and any(networks.iterdir()):
        shutil.copytree(
            networks,
            TARGET / "etc/NetworkManager/system-connections",
            dirs_exist_ok=True,
        )


def install(source, listing, answers, step):
    """Runs the whole installation, calling step(title) as each part begins."""
    unmount()
    try:
        steps(source, listing, answers, step)
    finally:
        run("sync")
        unmount()


def steps(source, listing, answers, step):
    step("Preparing your system")
    tree, cards = prepare(source, listing, answers)
    step("Preparing the disk")
    root, boot, esp = partition(answers)
    format_and_mount(answers, root, boot, esp)
    step("Writing your configuration")
    flake = place(answers, tree, cards, bool(esp))
    if answers["secure_boot"]:
        make_keys()
    step("Installing")
    stream(
        "nixos-install", "--root", TARGET, "--flake", f"{flake}#{answers['host']}",
        "--no-root-password", "--no-channel-copy",
    )  # fmt: skip
    step("Finishing")
    if esp:
        link_other_systems(TARGET / "efi")
    finish(answers)
    if answers["secure_boot"]:
        add_to_firmware(answers["disk"], boot)
        old = Path("/sys/firmware/efi/efivars")
        for path in [*old.glob("PK-*"), *old.glob("KEK-*"), *old.glob("db-*")]:
            run("chattr", "-i", path)
        run("sbctl", "enroll-keys", "--microsoft")
