# sepifetch

A minimal, zero-dependency system information fetch utility written in pure POSIX shell.

It reads system information directly from `/proc`, `/sys` and POSIX-standard commands, and
uses ASCII logos imported from [ufetch](https://gitlab.com/jschx/ufetch) (MIT licensed, see
`LICENSE-ufetch`). It runs as a normal user and does not require root.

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

## Binary build with shellc

This branch includes a compiled x86-64 Linux binary named `sepifetch`, generated from
`fetch.sh` with [shellc](https://github.com/chenzhch/shellc):

```sh
# Build shellc itself
cc shellc.c -O2 -o shellc

# Convert fetch.sh into C (traceable mode, no pthread/ptrace requirement)
./shellc sh fetch.sh -t

# Compile the generated wrapper
cc fetch.sh.c -O2 -s -o sepifetch
```

Or simply run `make` (`make regenerate` re-runs shellc if it is installed in `PATH`).

`fetch.sh.c` embeds the obfuscated script and the shellc launcher. The binary still invokes
`sh` at runtime and uses a temporary FIFO under `/tmp`, so a POSIX shell and a writable
`/tmp` are required. The wrapper also hardcodes the usage name `sepifetch` because the
script is executed from a temporary path. The `fetch.sh.c` file and compiled binary
incorporate shellc runtime code (GPLv3; see `LICENSE-shellc`); `fetch.sh` itself remains
BSD 3-Clause.

## Requirements

- Linux with a POSIX `sh` (dash, busybox sh, bash in POSIX mode, etc.)
- `/proc` and `/sys`
- Optional: `lspci`, `nvidia-smi` or `glxinfo` for GPU detection, `xrandr` for display
  refresh rate, `lsblk` as a storage fallback, and a package manager query command
  (`dpkg-query`, `pacman`, `rpm`, `apk`, `xbps-query`, `pkg` or `brew`) for package counts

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
