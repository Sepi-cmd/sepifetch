#!/bin/sh
# sepifetch - minimal POSIX shell system information fetch utility
#
# Zero-dependency: only the POSIX shell, /proc and /sys are required.
# Optional standard tools (uname, lspci, xrandr, lsblk) are used when present.
#
# ASCII logos are taken from ufetch (https://gitlab.com/jschx/ufetch)
# by J Schillinger, MIT licensed. See ufetch/LICENSE.

NL='
'
TAB=$(printf '\t')
ESC=$(printf '\033')

show_logo=1
show_all=0
use_color=1
logo_override=${SEPIFETCH_LOGO:-${LOGO:-}}

usage() {
	printf '%s\n' \
		"sepifetch - minimal POSIX shell system information fetch utility" \
		"" \
		"Usage: ${0##*/} [options] [logo-name]" \
		"" \
		"Options:" \
		"  -a, --all        Show extra information (WM, display)" \
		"  -l, --logo       Show the ASCII logo (default)" \
		"  -L, --no-logo    Hide the ASCII logo" \
		"      --logo=NAME  Use a specific ufetch logo" \
		"      --no-color   Disable ANSI colors" \
		"  -h, --help       Show this help" \
		"" \
		"Logos are taken from ufetch: https://gitlab.com/jschx/ufetch"
}

while [ $# -gt 0 ]; do
	case "$1" in
		-h|--help)
			usage
			exit 0
			;;
		-a|--all|-all)
			show_all=1
			;;
		-l|--logo|-logo)
			show_logo=1
			;;
		-L|--no-logo)
			show_logo=0
			;;
		--no-color)
			use_color=0
			;;
		--logo=*)
			logo_override=${1#--logo=}
			show_logo=1
			;;
		--)
			shift
			break
			;;
		-*)
			printf 'sepifetch: unknown option: %s\n' "$1" >&2
			usage >&2
			exit 2
			;;
		*)
			logo_override=$1
			show_logo=1
			;;
	esac
	shift
done

if [ "$use_color" -eq 0 ] || [ -n "${NO_COLOR:-}" ]; then
	c_reset=
	c_bold=
	c_red=
	c_green=
	c_yellow=
	c_blue=
	c_magenta=
	c_cyan=
	c_host=
	c_label=
	c_value=
else
	# 256-color palette chosen with mid-range luminance so every color keeps
	# readable contrast against both dark and light terminal backgrounds.
	c_reset="${ESC}[0m"
	c_bold="${ESC}[1m"
	c_red="${ESC}[1;38;5;167m"      # #d75f5f
	c_green="${ESC}[1;38;5;29m"     # #00875f
	c_yellow="${ESC}[1;38;5;136m"   # #af8700
	c_blue="${ESC}[1;38;5;31m"      # #0087af
	c_magenta="${ESC}[1;38;5;97m"   # #875faf
	c_cyan="${ESC}[1;38;5;30m"      # #008787
	c_host="${ESC}[1;38;5;29m"      # #00875f
	c_label="${ESC}[1;38;5;31m"     # #0087af
	c_value="${ESC}[0m"
fi

trim_string() {
	tr_val=$1
	while :; do
		case "$tr_val" in
			' '*|"$TAB"*)
				tr_val=${tr_val#?}
				;;
			*' '|*"$TAB")
				tr_val=${tr_val%?}
				;;
			*)
				break
				;;
		esac
	done
	printf '%s' "$tr_val"
}

format_kib() {
	kib=$1
	if [ "$kib" -ge 1048576 ]; then
		tenths=$(((kib * 10 + 524288) / 1048576))
		printf '%d.%d GiB' $((tenths / 10)) $((tenths % 10))
	elif [ "$kib" -ge 1024 ]; then
		printf '%d MiB' $(((kib + 512) / 1024))
	else
		printf '%d KiB' "$kib"
	fi
}

format_sectors() {
	secs=$1
	if [ "$secs" -ge 2147483648 ]; then
		tenths=$(((secs * 10 + 1073741824) / 2147483648))
		printf '%d.%d TiB' $((tenths / 10)) $((tenths % 10))
	elif [ "$secs" -ge 2097152 ]; then
		tenths=$(((secs * 10 + 1048576) / 2097152))
		printf '%d.%d GiB' $((tenths / 10)) $((tenths % 10))
	elif [ "$secs" -ge 2048 ]; then
		printf '%d MiB' $(((secs + 1024) / 2048))
	else
		printf '%d KiB' $(((secs * 512 + 1023) / 1024))
	fi
}

get_os() {
	PRETTY_NAME=
	NAME=
	VERSION=
	if [ -r /etc/os-release ]; then
		. /etc/os-release
		if [ -n "${PRETTY_NAME:-}" ]; then
			printf '%s' "$PRETTY_NAME"
		elif [ -n "${NAME:-}" ]; then
			if [ -n "${VERSION:-}" ]; then
				printf '%s %s' "$NAME" "$VERSION"
			else
				printf '%s' "$NAME"
			fi
		fi
		return
	fi
	if [ -r /etc/lsb-release ]; then
		DISTRIB_DESCRIPTION=
		DISTRIB_ID=
		DISTRIB_RELEASE=
		. /etc/lsb-release
		if [ -n "${DISTRIB_DESCRIPTION:-}" ]; then
			printf '%s' "$DISTRIB_DESCRIPTION"
			return
		fi
		if [ -n "${DISTRIB_ID:-}" ]; then
			printf '%s %s' "$DISTRIB_ID" "${DISTRIB_RELEASE:-}"
			return
		fi
	fi
	uname -s 2>/dev/null || printf 'Unknown'
}

get_distro_id() {
	ID=
	ID_LIKE=
	if [ -r /etc/os-release ]; then
		. /etc/os-release
	fi
	printf '%s %s' "${ID:-}" "${ID_LIKE:-}"
}

detect_logo() {
	id=$1
	like=$2
	pretty=$3
	sys=$4

	case "$id" in
		opensuse*|suse*|sles*|sled*)
			printf 'suse'
			return
			;;
		manjaro*)
			printf 'manjaro'
			return
			;;
		linuxmint|mint)
			printf 'mint'
			return
			;;
		pop)
			printf 'popos'
			return
			;;
		raspbian|raspberrypios)
			printf 'raspberrypios'
			return
			;;
	esac

	case " $id " in
		*" alpine "*) printf 'alpine'; return ;;
		*" antergos "*) printf 'antergos'; return ;;
		*" arch "*) printf 'arch'; return ;;
		*" archbang "*) printf 'archbang'; return ;;
		*" arco "*) printf 'arco'; return ;;
		*" artix "*) printf 'artix'; return ;;
		*" centos "*) printf 'centos'; return ;;
		*" crux "*) printf 'crux'; return ;;
		*" debian "*) printf 'debian'; return ;;
		*" devuan "*) printf 'devuan'; return ;;
		*" elementary "*) printf 'elementary'; return ;;
		*" fedora "*) printf 'fedora'; return ;;
		*" gentoo "*) printf 'gentoo'; return ;;
		*" gnewsense "*) printf 'gnewsense'; return ;;
		*" guix "*) printf 'guix'; return ;;
		*" hyperbola "*) printf 'hyperbola'; return ;;
		*" instantos "*) printf 'instantos'; return ;;
		*" linuxlite "*) printf 'linuxlite'; return ;;
		*" mageia "*) printf 'mageia'; return ;;
		*" mx "*) printf 'mx'; return ;;
		*" nixos "*) printf 'nixos'; return ;;
		*" parabola "*) printf 'parabola'; return ;;
		*" pureos "*) printf 'pureos'; return ;;
		*" slackware "*) printf 'slackware'; return ;;
		*" ubuntu "*) printf 'ubuntu'; return ;;
		*" void "*) printf 'void'; return ;;
		*" voyager "*) printf 'voyager'; return ;;
	esac

	case " $like " in
		*" ubuntu "*) printf 'ubuntu'; return ;;
		*" debian "*) printf 'debian'; return ;;
		*" arch "*) printf 'arch'; return ;;
		*" fedora "*) printf 'fedora'; return ;;
		*" rhel "*) printf 'centos'; return ;;
		*" centos "*) printf 'centos'; return ;;
		*" suse "*) printf 'suse'; return ;;
		*" gentoo "*) printf 'gentoo'; return ;;
		*" slackware "*) printf 'slackware'; return ;;
		*" void "*) printf 'void'; return ;;
		*" alpine "*) printf 'alpine'; return ;;
		*" freebsd "*) printf 'freebsd'; return ;;
		*" netbsd "*) printf 'netbsd'; return ;;
		*" openbsd "*) printf 'openbsd'; return ;;
	esac

	case "$pretty" in
		*[Rr]aspberry*|*[Rr]aspbian*) printf 'raspberrypios'; return ;;
		*[Mm]anjaro*) printf 'manjaro'; return ;;
		*[Pp]op*_?[Oo][Ss]*|*"Pop!_OS"*) printf 'popos'; return ;;
		*[Ll]inux[Mm]int*|*[Mm]int*) printf 'mint'; return ;;
		*[Ll]inux[Ll]ite*) printf 'linuxlite'; return ;;
		*[Uu]buntu*) printf 'ubuntu'; return ;;
		*[Dd]ebian*) printf 'debian'; return ;;
		*[Ff]edora*) printf 'fedora'; return ;;
		*[Aa]rch*) printf 'arch'; return ;;
		*[Gg]entoo*) printf 'gentoo'; return ;;
		*[Vv]oid*) printf 'void'; return ;;
		*[Ss]lackware*) printf 'slackware'; return ;;
		*[Oo]pen[Ss][Uu][Ss][Ee]*|*[Ss][Uu][Ss][Ee]*) printf 'suse'; return ;;
		*[Nn]ix[Oo][Ss]*) printf 'nixos'; return ;;
		*[Aa]lpine*) printf 'alpine'; return ;;
		*[Mm]ageia*) printf 'mageia'; return ;;
		*[Ee]lementary*) printf 'elementary'; return ;;
		*[Vv]oyager*) printf 'voyager'; return ;;
	esac

	case "$sys" in
		Darwin) printf 'macos'; return ;;
		FreeBSD) printf 'freebsd'; return ;;
		NetBSD) printf 'netbsd'; return ;;
		OpenBSD) printf 'openbsd'; return ;;
		A/UX) printf 'aux'; return ;;
	esac

	printf 'linux'
}

get_hostname() {
	if [ -r /proc/sys/kernel/hostname ]; then
		if read -r hostname_value < /proc/sys/kernel/hostname; then
			if [ -n "$hostname_value" ]; then
				printf '%s' "$hostname_value"
				return
			fi
		fi
	fi
	uname -n 2>/dev/null || printf 'unknown'
}

get_user() {
	if [ -n "${USER:-}" ]; then
		printf '%s' "$USER"
	elif [ -n "${LOGNAME:-}" ]; then
		printf '%s' "$LOGNAME"
	else
		id -un 2>/dev/null || printf 'user'
	fi
}

get_kernel() {
	uname -r 2>/dev/null || printf 'Unknown'
}

get_uptime() {
	up=
	rest=
	if [ -r /proc/uptime ]; then
		read -r up rest < /proc/uptime
	fi
	up=${up%%.*}
	case "$up" in
		''|*[!0-9]*)
			printf 'Unknown'
			return
			;;
	esac
	days=$((up / 86400))
	hours=$(((up % 86400) / 3600))
	mins=$(((up % 3600) / 60))
	out=
	if [ "$days" -gt 0 ]; then
		if [ "$days" -eq 1 ]; then
			out="1 day"
		else
			out="$days days"
		fi
	fi
	if [ "$hours" -gt 0 ]; then
		if [ "$hours" -eq 1 ]; then
			part="1 hour"
		else
			part="$hours hours"
		fi
		if [ -n "$out" ]; then
			out="$out, $part"
		else
			out=$part
		fi
	fi
	if [ "$mins" -gt 0 ] || [ -z "$out" ]; then
		if [ "$mins" -eq 1 ]; then
			part="1 minute"
		else
			part="$mins minutes"
		fi
		if [ -n "$out" ]; then
			out="$out, $part"
		else
			out=$part
		fi
	fi
	printf '%s' "$out"
}

get_shell() {
	sh_path=${SHELL:-}
	if [ -n "$sh_path" ]; then
		printf '%s' "${sh_path##*/}"
		return
	fi
	if [ -r "/proc/$$/comm" ]; then
		if read -r sh_name < "/proc/$$/comm"; then
			if [ -n "$sh_name" ]; then
				printf '%s' "$sh_name"
				return
			fi
		fi
	fi
	printf 'sh'
}

get_ram() {
	total=0
	available=0
	free=0
	buffers=0
	cached=0
	if [ -r /proc/meminfo ]; then
		while read -r key value rest; do
			case "$key" in
				MemTotal:) total=$value ;;
				MemAvailable:) available=$value ;;
				MemFree:) free=$value ;;
				Buffers:) buffers=$value ;;
				Cached:) cached=$value ;;
			esac
		done < /proc/meminfo
	fi
	case "$total" in
		''|*[!0-9]*)
			printf 'Unknown'
			return
			;;
	esac
	if [ "$total" -le 0 ]; then
		printf 'Unknown'
		return
	fi
	case "$available" in
		''|*[!0-9]*) available=0 ;;
	esac
	if [ "$available" -eq 0 ]; then
		available=$((free + buffers + cached))
	fi
	if [ "$available" -gt "$total" ]; then
		available=$total
	fi
	used=$((total - available))
	percent=$((used * 100 / total))
	used_h=$(format_kib "$used")
	total_h=$(format_kib "$total")
	printf '%s / %s (%s%%)' "$used_h" "$total_h" "$percent"
}

get_storage() {
	out=
	if [ -d /sys/block ]; then
		for dev in /sys/block/*; do
			[ -e "$dev" ] || continue
			name=${dev##*/}
			case "$name" in
				zram*|loop*|ram*|sr*|fd*|dm-*|md*|nbd*)
					continue
					;;
				sd*|hd*|vd*|xvd*|nvme*|mmcblk*|rbd*)
					;;
				*)
					continue
					;;
			esac
			secs=
			if [ -r "$dev/size" ]; then
				read -r secs < "$dev/size"
			fi
			case "$secs" in
				''|*[!0-9]*)
					size='?'
					;;
				*)
					if [ "$secs" -gt 0 ]; then
						size=$(format_sectors "$secs")
					else
						size='?'
					fi
					;;
			esac
			model=
			if [ -r "$dev/device/model" ]; then
				read -r model < "$dev/device/model" || true
				model=$(trim_string "$model")
			fi
			entry="$name $size"
			if [ -n "$model" ]; then
				entry="$entry ($model)"
			fi
			if [ -z "$out" ]; then
				out=$entry
			else
				out="$out, $entry"
			fi
		done
	fi
	if [ -z "$out" ] && command -v lsblk >/dev/null 2>&1; then
		lsblk_out=$(lsblk -dn -o NAME,SIZE,TYPE 2>/dev/null)
		if [ -n "$lsblk_out" ]; then
			out=$(printf '%s\n' "$lsblk_out" | while IFS= read -r line; do
				set -- $line
				dev_name=${1:-}
				dev_size=${2:-}
				case "$dev_name" in
					''|zram*|loop*|ram*|sr*|fd*)
						continue
						;;
					sd*|hd*|vd*|xvd*|nvme*|mmcblk*|rbd*)
						if [ -n "$first" ]; then
							printf ', '
						fi
						first=1
						printf '%s %s' "$dev_name" "$dev_size"
						;;
				esac
			done)
		fi
	fi
	if [ -z "$out" ]; then
		out='Unknown'
	fi
	printf '%s' "$out"
}

get_desktop() {
	if [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
		printf '%s' "$XDG_CURRENT_DESKTOP"
	elif [ -n "${DESKTOP_SESSION:-}" ]; then
		printf '%s' "$DESKTOP_SESSION"
	elif [ -n "${XDG_SESSION_DESKTOP:-}" ]; then
		printf '%s' "$XDG_SESSION_DESKTOP"
	elif [ -n "${DE:-}" ]; then
		printf '%s' "$DE"
	else
		printf 'Unknown'
	fi
}

get_cpu() {
	model=
	hardware=
	if [ -r /proc/cpuinfo ]; then
		while IFS= read -r line; do
			case "$line" in
				"model name"*:*|"Model"*:*|"cpu model"*:*|"Processor"*:*)
					if [ -z "$model" ]; then
						model=${line#*:}
					fi
					;;
				"Hardware"*:*)
					if [ -z "$hardware" ]; then
						hardware=${line#*:}
					fi
					;;
			esac
		done < /proc/cpuinfo
	fi
	if [ -z "$model" ]; then
		model=$hardware
	fi
	if [ -z "$model" ]; then
		model=$(uname -p 2>/dev/null)
		if [ -z "$model" ]; then
			model=$(uname -m 2>/dev/null)
		fi
	fi
	model=$(trim_string "$model")
	if [ -z "$model" ]; then
		model='Unknown'
	fi
	printf '%s' "$model"
}

get_gpu() {
	gpu=
	if command -v lspci >/dev/null 2>&1; then
		lspci_out=$(lspci 2>/dev/null)
		if [ -n "$lspci_out" ]; then
			gpu=$(printf '%s\n' "$lspci_out" | while IFS= read -r line; do
				case "$line" in
					*[Vv][Gg][Aa]*|*[Dd]isplay*|*3[Dd]*|*[Vv]ideo*)
						case "$line" in
							*": "*)
								printf '%s' "${line#*: }"
								break
								;;
						esac
						;;
				esac
			done)
		fi
	fi
	if [ -z "$gpu" ] && command -v nvidia-smi >/dev/null 2>&1; then
		tmp=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null)
		gpu=${tmp%%"$NL"*}
	fi
	if [ -z "$gpu" ] && command -v glxinfo >/dev/null 2>&1; then
		tmp=$(glxinfo 2>/dev/null)
		gpu=$(printf '%s\n' "$tmp" | while IFS= read -r line; do
			case "$line" in
				*"OpenGL renderer string:"*)
					printf '%s' "${line#*: }"
					break
					;;
			esac
		done)
	fi
	if [ -z "$gpu" ]; then
		gpu='Unknown'
	fi
	printf '%s' "$gpu"
}

get_wm() {
	if [ -n "${WM:-}" ]; then
		printf '%s' "$WM"
		return
	fi
	if [ -n "${WINDOW_MANAGER:-}" ]; then
		printf '%s' "$WINDOW_MANAGER"
		return
	fi
	home=${HOME:-}
	if [ -n "$home" ]; then
		for f in "$home/.xinitrc" "$home/.xsession"; do
			[ -r "$f" ] || continue
			last=
			while IFS= read -r line; do
				if [ -n "$line" ]; then
					last=$line
				fi
			done < "$f"
			case "$last" in
				*' '*)
					rest=${last#* }
					wm_name=${rest%% *}
					if [ -n "$wm_name" ] && [ "$wm_name" != '&' ]; then
						printf '%s' "$wm_name"
						return
					fi
					;;
			esac
		done
	fi
	printf 'Unknown'
}

get_display() {
	res=
	if command -v xrandr >/dev/null 2>&1; then
		xr=$(xrandr 2>/dev/null)
		if [ -n "$xr" ]; then
			res=$(printf '%s\n' "$xr" | while IFS= read -r line; do
				case "$line" in
					*\**)
						set -- $line
						if [ -n "${1:-}" ]; then
							rate=
							for tok in "$@"; do
								case "$tok" in
									*\**)
										rate=${tok%%\**}
										break
										;;
								esac
							done
							if [ -n "$rate" ]; then
								printf '%s @ %s Hz' "$1" "$rate"
							else
								printf '%s' "$1"
							fi
							break
						fi
						;;
				esac
			done)
		fi
	fi
	if [ -z "$res" ]; then
		for modefile in /sys/class/drm/card*-*/modes; do
			[ -r "$modefile" ] || continue
			read -r res < "$modefile"
			if [ -n "$res" ]; then
				break
			fi
		done
	fi
	if [ -z "$res" ]; then
		res='Unknown'
	fi
	printf '%s' "$res"
}

add_line() {
	padded_label=$(printf '%-8s' "$1")
	info_lines="${info_lines}${c_label}${padded_label}${c_reset}: $2${NL}"
}

logo_lines() {
	while IFS= read -r line; do
		printf '%s\n' "$line"
	done
}

logo_color_for() {
	case "$1" in
		debian|ubuntu|mint|centos|freebsd|crux|antergos)
			printf '%s' "$c_red"
			;;
		manjaro|suse|void|elementary)
			printf '%s' "$c_green"
			;;
		slackware|linuxlite|mageia|devuan|gnewsense|aux)
			printf '%s' "$c_yellow"
			;;
		gentoo|raspberrypios|archbang|arco)
			printf '%s' "$c_magenta"
			;;
		*)
			printf '%s' "$c_cyan"
			;;
	esac
}

logo_for() {
	case "$1" in
	alpine)
		logo_lines <<'EOF'
        /\
       /  \
      / /\ \  /\
     / /  \ \/  \
    / /    \ \/\ \
   / / /|   \ \ \ \
  /_/ /_|    \_\ \_\
EOF
		;;

	antergos)
		logo_lines <<'EOF'
       .```.
      /     \
     /  .`   \
    / .` .` . \
   / ` .`.` .` \
  |    `.`  `   |
   \___________/
EOF
		;;

	arch)
		logo_lines <<'EOF'
        /\
       /  \
      /\   \
     /  __  \
    /  (  )  \
   / __|  |__\\
  /.`        `.\
EOF
		;;

	archbang)
		logo_lines <<'EOF'
        /\
       / _\
      /  \ /
     /   // \
    /   //   \
   / ___()___ \
  /.`        `.\
EOF
		;;

	arco)
		logo_lines <<'EOF'
        /\
       /  \
      / /\ \
     / /  \ \
    / /    \ \
   / / -----\ \
  /_/  ````-.\_\
EOF
		;;

	artix)
		logo_lines <<'EOF'
        /\
       /  \
      /`'.,\
     /     ',
    /      ,`\
   /   ,.'`.  \
  /.,'`     `'.\
EOF
		;;

	aux)
		logo_lines <<'EOF'
          _
         (/
    .---__--.
   /         \
  |         /
  |         \_
   \         /
    `._.-._.`
EOF
		;;

	centos)
		logo_lines <<'EOF'
   ____^____
   |\  |  /|
   | \ | / |
  <---- ---->
   | / | \ |
   |/__|__\|
       v
EOF
		;;

	crux)
		logo_lines <<'EOF'
      ___
     (.· |
     (<> |
    / __  \
   ( /  \ /|
  _/\ __)/_)
  \/-____\/
EOF
		;;

	debian)
		logo_lines <<'EOF'
     ,---._
   /`  __  \
  |   /    |
  |   `.__.`
   \
    `-,_
EOF
		;;

	devuan)
		logo_lines <<'EOF'
  -.,
     `'-.,
          `':.
             ::
        __--`:`
   _,--` _.-`
  :_,--``
EOF
		;;

	elementary)
		logo_lines <<'EOF'
    _______
   /  ___  \
  /  |  /  /\
  |__\ /  / |
  \   /__/  /
   \_______/
EOF
		;;

	fedora)
		logo_lines <<'EOF'
        _____
       /   __)\
       |  /  \ \
    ___|  |__/ /
   / (_    _)_/
  / /  |  |
  \ \__/  |
   \(_____/
EOF
		;;

	freebsd)
		logo_lines <<'EOF'
   _  _____  _
  / \`     `/ \
  \/       (__/
  |           |
  |           |
   \         /
    `-_____-`
EOF
		;;

	gentoo)
		logo_lines <<'EOF'
    .-----.
  .`    _  `.
  `.   (_)   `.
    `.        /
   .`       .`
  /       .`
  \____.-`
EOF
		;;

	gnewsense)
		logo_lines <<'EOF'
     ________
   .`__.---.__`.
  / /  |  *|  \ \
  | |  \___/  | |
  \ \         / /
   `.`       `.`
EOF
		;;

	guix)
		logo_lines <<'EOF'
  |.__          __.|
  |__ \        / __|
     \ \      / /
      \ \    / /
       \ \  / /
        \ \/ /
         \__/
EOF
		;;

	hyperbola)
		logo_lines <<'EOF'
      |`__.`/
      \____/
      .--.
     /    \
    /  ___ \
   / .`   `.\
  /.`      `.\
EOF
		;;

	instantos)
		logo_lines <<'EOF'
   ,-''-,
  : .''. :
  : ',,' :
   '-____:__
         :  `.
         `._.'
EOF
		;;

	linux)
		logo_lines <<'EOF'
      ___
     (.. \
     (<> |
    //  \ \
   ( |  | /|
  _/\ __)/_)
  \/-____\/
EOF
		;;

	linuxlite)
		logo_lines <<'EOF'
     /\
    /  \
   / / /
  > / /
  \ \ \
   \_\_\
      \
EOF
		;;

	macos)
		logo_lines <<'EOF'
          _
         (/
    .---__--.
   /         \
  |         /
  |         \_
   \         /
    `._.-._.`
EOF
		;;

	mageia)
		logo_lines <<'EOF'
     *
      *
     **
   /\__/\
  /      \
  \      /
   \____/
EOF
		;;

	manjaro)
		logo_lines <<'EOF'
  ||||||||| ||||
  ||||||||| ||||
  ||||      ||||
  |||| |||| ||||
  |||| |||| ||||
  |||| |||| ||||
  |||| |||| ||||
EOF
		;;

	mint)
		logo_lines <<'EOF'
   _____________
  |_            \
    |  | _____  |
    |  | | | |  |
    |  | | | |  |
    |  \_____/  |
    \___________/
EOF
		;;

	mx)
		logo_lines <<'EOF'
      \\  /
       \\/
        \\
     /\/ \\
    /  \  /\
   /    \/  \
  /__________\
EOF
		;;

	netbsd)
		logo_lines <<'EOF'
  \\`-______,----__
   \\        __,---`_
    \\       `.____
     \\-______,----`-
      \\
       \\
        \\
EOF
		;;

	nixos)
		logo_lines <<'EOF'
    \\   \\ //
   ==\\___\\/ //
     //    \\//
  ==//      //==
   //\\____//
  // /\\   \\==
    // \\   \\
EOF
		;;

	openbsd)
		logo_lines <<'EOF'
       _____
     \-     -/
  \_/         \
  |        O O |
  |_  <   )  3 )
  / \         /
     /-_____-\
EOF
		;;

	parabola)
		logo_lines <<'EOF'
    __ __ __  _
  .`_//_//_/ / `.
            /  .`
           / .`
          /.`
         /`
EOF
		;;

	popos)
		logo_lines <<'EOF'
  ______
  \   _ \        __
   \ \ \ \      / /
    \ \_\ \    / /
     \  ___\  /_/
      \ \    _
     __\_\__(_)_
    (___________)
EOF
		;;

	pureos)
		logo_lines <<'EOF'
   _____________
  |  _________  |
  | |         | |
  | |         | |
  | |_________| |
  |_____________|
EOF
		;;

	raspberrypios)
		logo_lines <<'EOF'
    __  __
   (_\)(/_)
   (_(__)_)
  (_(_)(_)_)
   (_(__)_)
     (__)
EOF
		;;

	slackware)
		logo_lines <<'EOF'
     ________
    /  ______|
    | |______
    \______  \
     ______| |
  | |________/
  |____________
EOF
		;;

	suse)
		logo_lines <<'EOF'
      _______
  -___|   __ \
         / .\ \
         \__/ |
       _______|
       \_______
  --__________/
EOF
		;;

	ubuntu)
		logo_lines <<'EOF'
           _
       ---(_)
   _/  ---  \
  (_) |   |
    \  --- _/
       ---(_)
EOF
		;;

	void)
		logo_lines <<'EOF'
      _______
      \_____ `-
   /\   ___ `- \
  | |  /   \  | |
  | |  \___/  | |
   \ `-_____  \/
    `-______\
EOF
		;;

	voyager)
		logo_lines <<'EOF'
   _____   ____
  |     | |    |
  |     | |    |
  |     | |    |
  |     | |____|
  |     | _____
  |     ||     |
  |_____||_____|
EOF
		;;
		*)
			logo_lines <<'EOF'
      ___
     (.. \
     (<> |
    //  \ \
   ( |  | /|
  _/\ __)/_)
  \/-____\/
EOF
			;;
	esac
}

print_logo() {
	logo_name=$1
	logo_col=$(logo_color_for "$logo_name")
	logo_for "$logo_name" | while IFS= read -r logo_line; do
		if [ -n "$logo_line" ]; then
			printf '%s%s%s\n' "$logo_col" "$logo_line" "$c_reset"
		else
			printf '\n'
		fi
	done
}

main() {
	os_pretty=$(get_os)
	distro_ids=$(get_distro_id)
	os_id=${distro_ids%% *}
	os_id_like=${distro_ids#* }
	uname_s=$(uname -s 2>/dev/null || printf 'Linux')
	logo_name=$(detect_logo "$os_id" "$os_id_like" "$os_pretty" "$uname_s")
	if [ -n "$logo_override" ]; then
		logo_name=$logo_override
	fi

	host_part=$(get_hostname)
	user_part=$(get_user)
	if [ -n "$user_part" ]; then
		host_line="${user_part}@${host_part}"
	else
		host_line=$host_part
	fi

	info_lines=
	add_line "OS" "$os_pretty"
	add_line "Kernel" "$(get_kernel)"
	add_line "Uptime" "$(get_uptime)"
	add_line "Shell" "$(get_shell)"
	add_line "RAM" "$(get_ram)"
	add_line "Storage" "$(get_storage)"
	add_line "Desktop" "$(get_desktop)"
	add_line "CPU" "$(get_cpu)"
	add_line "GPU" "$(get_gpu)"
	if [ "$show_all" -eq 1 ]; then
		add_line "WM" "$(get_wm)"
		add_line "Display" "$(get_display)"
	fi

	if [ "$show_logo" -eq 1 ]; then
		print_logo "$logo_name"
		printf '\n'
	fi
	printf '%s%s%s\n' "$c_host" "$host_line" "$c_reset"
	printf '%s\n' '----------------------------------------'
	printf '%s' "$info_lines"
}

main
