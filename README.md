# sepifetch

A minimal, zero-dependency system information fetch utility written in pure POSIX shell.

It reads system information directly from `/proc`, `/sys` and POSIX-standard commands, and
uses ASCII logos imported from [ufetch](https://gitlab.com/jschx/ufetch) (MIT licensed, see
`LICENSE-ufetch`). It runs as a normal user and does not require root.

## Features

- OS name and version
- Kernel version
- Uptime
- Shell (shown by default)
- RAM usage
- Storage (real block devices only; zram, loop, ram and other virtual devices are filtered out)
- Desktop environment
- CPU model
- GPU
- Window manager and display (`--all`)
- Distro-aware ASCII logo from ufetch

## Usage

```sh
./fetch.sh                 # Default output (logo + hostname + system info)
./fetch.sh --all           # Also show window manager and display
./fetch.sh --no-logo       # Hide the ASCII logo
./fetch.sh --logo          # Show the ASCII logo (default)
./fetch.sh --logo=arch     # Use a specific ufetch logo
./fetch.sh --no-color      # Disable ANSI colors
./fetch.sh --help          # Show help
```

`NO_COLOR=1` disables colors as well. Colors use a 256-color palette with balanced
luminance so they stay readable on both dark and light terminal backgrounds. The logo
can also be overridden with `SEPIFETCH_LOGO=arch ./fetch.sh` or `LOGO=arch ./fetch.sh`.

## Requirements

- Linux with a POSIX `sh` (dash, busybox sh, bash in POSIX mode, etc.)
- `/proc` and `/sys`
- Optional: `lspci`, `nvidia-smi` or `glxinfo` for GPU detection, `xrandr` for display
  refresh rate, and `lsblk` as a storage fallback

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
OS      : Debian GNU/Linux 13 (trixie)
Kernel  : 6.12.0-amd64
Uptime  : 2 days, 5 hours, 30 minutes
Shell   : bash
RAM     : 4.2 GiB / 15.4 GiB (27%)
Storage : nvme0n1 476.9 GiB (WD PC SN740)
Desktop : GNOME
CPU     : AMD Ryzen 7 7435HS
GPU     : NVIDIA GeForce GTX 1050
```

## License

- Project code: BSD 3-Clause (see `LICENSE`)
- ASCII logos from ufetch: MIT (see `LICENSE-ufetch`)
