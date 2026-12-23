# sepifetch

A minimal, zero-dependency system information fetch utility written in pure POSIX shell.

It runs on Linux using `/proc` and `/sys`, and on FreeBSD, OpenBSD and NetBSD using
standard base-system tools such as `sysctl`, `uname`, `ifconfig`, `ps`,
`swapinfo`/`swapctl` and `vmstat`. Optional helpers like `lspci`, `xrandr` and package
manager queries are used when present. It uses ASCII logos imported from
[ufetch](https://gitlab.com/jschx/ufetch) (MIT licensed, see `LICENSE-ufetch`). It runs as
a normal user and does not require root.

## Features

Default fields:

- OS name and version
- Kernel version
- Uptime
- Shell
- RAM usage
- Storage (real block devices only; zram, loop, ram and other virtual devices are filtered out)
- Desktop environment
- CPU model
- GPU
- Distro-aware ASCII logo from ufetch

Extra fields with `--all`:

- Window manager and display resolution/refresh rate
- Hardware host model
- Architecture
- Init system
- Session type
- Terminal
- CPU cores/threads
- Installed package count
- Swap usage
- Load average
- Process count
- Locale
- Timezone
- IP addresses
- Battery status
- Temperature

## Usage

```sh
./fetch.sh                    # Default output (logo + hostname + system info)
./fetch.sh --all              # Show all default and extra fields
./fetch.sh --no-all           # Hide extra fields even if enabled in config
./fetch.sh --fields "OS CPU"  # Override the field list for this run
./fetch.sh --config FILE      # Use a specific config file
./fetch.sh --no-config        # Ignore config files
./fetch.sh --no-logo          # Hide the ASCII logo
./fetch.sh --logo             # Show the ASCII logo (default)
./fetch.sh --logo=arch        # Use a specific ufetch logo
./fetch.sh --color            # Force ANSI colors
./fetch.sh --no-color         # Disable ANSI colors
./fetch.sh --help             # Show help
```

`NO_COLOR=1` disables colors as well, unless `--color` is passed explicitly. Colors use a
256-color palette with balanced luminance so they stay readable on both dark and light
terminal backgrounds. The logo can also be overridden with `SEPIFETCH_LOGO=arch ./fetch.sh`
or `LOGO=arch ./fetch.sh`.

Available field names: `OS`, `Kernel`, `Uptime`, `Shell`, `RAM`, `Storage`, `Desktop`,
`CPU`, `GPU`, `WM`, `Display`, `Host`, `Arch`, `Init`, `Session`, `Terminal`, `Cores`,
`Packages`, `Swap`, `Load`, `Processes`, `Locale`, `Timezone`, `IP`, `Battery`, `Temp`.

## Configuration

sepifetch loads the first existing config file from:

1. `--config FILE` (or `SEPIFETCH_CONFIG=FILE`)
2. `$XDG_CONFIG_HOME/sepifetch/config`
3. `$HOME/.config/sepifetch/config`

CLI options override the config file. `NO_COLOR` disables colors unless `--color` is passed.

Example config (also available as `config.example`):

```ini
logo = on
logo_name =
all = off
color = on
separator = ----------------------------------------
label_width = 10
fields = OS Kernel Uptime Shell RAM Storage Desktop CPU GPU
all_fields = WM Display Host Arch Init Session Terminal Cores Packages Swap Load Processes Locale Timezone IP Battery Temp
```

Copy it with:

```sh
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/sepifetch"
cp config.example "${XDG_CONFIG_HOME:-$HOME/.config}/sepifetch/config"
```

Comments start with `#`, values may be quoted, and boolean options accept `on/off`,
`true/false`, `yes/no`, or `1/0`.

## Requirements

- A POSIX `sh` (dash, busybox sh, bash in POSIX mode, or the BSD `/bin/sh`)
- Linux: `/proc` and `/sys`
- FreeBSD: base `sysctl`, `uname`, `ps`, `swapinfo`, `diskinfo`, `acpiconf`, `ifconfig`
  (optional `pciconf` for GPU detection)
- OpenBSD: base `sysctl`, `uname`, `ps`, `swapctl`, `vmstat`, `apm`, `ifconfig`
- NetBSD: base `sysctl`, `uname`, `ps`, `swapctl`, `vmstat`, `envstat`, `ifconfig`
- Optional: `lspci`, `nvidia-smi` or `glxinfo` for GPU detection, `xrandr` for display
  refresh rate, `lsblk` as a storage fallback, and a package manager query command
  (`dpkg-query`, `pacman`, `rpm`, `apk`, `xbps-query`, `pkg`, `pkg_info`, `pkgin` or
  `brew`) for package counts

Missing hardware or tools simply fall back to `Unknown`/`None`; for example, battery and
temperature fields are reported as `None`/`Unknown` on desktops or VMs without sensors.

## BSD notes

- Supported BSDs: FreeBSD, OpenBSD and NetBSD (DragonFly BSD best-effort).
- Memory, swap, load, CPU, init, host model, storage, IP addresses, battery, temperature,
  GPU (`pciconf` on FreeBSD) and package counts have BSD-specific backends.
- Linux uses the `/proc` and `/sys` code path; BSD detection is based on `uname -s`.
- The prebuilt `sepifetch` binary on the `shellc-binary` branch is Linux x86-64 only.
  On BSD, run `./fetch.sh` directly or rebuild the shellc wrapper on that platform.

## Example

```
     ,---._
   /`  __  \
  |   /    |
  |   `.__.`
   \
    `-,_

user@hostname
----------------------------------------
OS        : Debian GNU/Linux 13 (trixie)
Kernel    : 6.12.0-amd64
Uptime    : 2 days, 5 hours, 30 minutes
Shell     : bash
RAM       : 4.2 GiB / 15.4 GiB (27%)
Storage   : nvme0n1 476.9 GiB (WD PC SN740)
Desktop   : GNOME
CPU       : AMD Ryzen 7 7435HS
GPU       : NVIDIA GeForce GTX 1050
```

## License

- Project code: BSD 3-Clause (see `LICENSE`)
- ASCII logos from ufetch: MIT (see `LICENSE-ufetch`)
