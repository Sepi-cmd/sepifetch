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

## Embedded C launcher build

This branch includes a plain, unobfuscated C launcher named `sepifetch` (prebuilt for
x86-64 Linux) that embeds `fetch.sh` verbatim and runs it with `sh -c`:

```sh
# Regenerate fetch.sh.c from fetch.sh
make regenerate

# Compile the generated launcher
make
```

Or directly:

```sh
sh embed.sh fetch.sh > fetch.sh.c
cc -O2 -o sepifetch fetch.sh.c
```

`fetch.sh.c` stores the complete script as a readable C string; there is no
obfuscation, shellc runtime or temporary FIFO. The launcher still invokes `sh` at
runtime, so a POSIX shell is required, and it passes `sepifetch` as `$0` so usage
output matches the binary name. `fetch.sh` itself remains BSD 3-Clause.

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
