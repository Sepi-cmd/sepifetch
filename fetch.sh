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
logo_override=
separator='----------------------------------------'
label_width=10
fields='OS Kernel Uptime Shell RAM Storage Desktop CPU GPU'
all_fields='WM Display Host Arch Init Session Terminal Cores Packages Swap Load Processes Locale Timezone IP Battery Temp'

# CLI overrides (applied after the config file is loaded)
cli_show_logo=
cli_show_all=
cli_use_color=
cli_logo_override=
cli_logo_override_set=0
cli_fields=
cli_fields_set=0
cli_separator=
cli_separator_set=0
cli_label_width=
cli_label_width_set=0
cli_config=
cli_no_config=0

usage() {
	printf '%s\n' \
		"sepifetch - minimal POSIX shell system information fetch utility" \
		"" \
		"Usage: sepifetch [options] [logo-name]" \
		"" \
		"Options:" \
		"  -a, --all           Show extra fields (same as all=on in config)" \
		"      --no-all        Hide extra fields even if all=on in config" \
		"  -c, --config FILE   Use a specific config file" \
		"      --no-config     Do not load any config file" \
		"      --fields LIST   Override the field list (whitespace-separated)" \
		"  -l, --logo          Show the ASCII logo (default)" \
		"  -L, --no-logo       Hide the ASCII logo" \
		"      --logo=NAME     Use a specific ufetch logo" \
		"      --color         Force ANSI colors" \
		"      --no-color      Disable ANSI colors" \
		"  -h, --help          Show this help" \
		"" \
		"Config: ${XDG_CONFIG_HOME:-$HOME/.config}/sepifetch/config" \
		"Fields: OS, Kernel, Uptime, Shell, RAM, Storage, Desktop, CPU, GPU," \
		"        WM, Display, Host, Arch, Init, Session, Terminal, Cores," \
		"        Packages, Swap, Load, Processes, Locale, Timezone, IP," \
		"        Battery, Temp" \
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
			cli_show_all=1
			;;
		--no-all)
			cli_show_all=0
			;;
		-c|--config)
			if [ $# -lt 2 ]; then
				printf 'sepifetch: %s requires a file argument\n' "$1" >&2
				exit 2
			fi
			cli_config=$2
			shift
			;;
		--config=*)
			cli_config=${1#--config=}
			;;
		--no-config)
			cli_no_config=1
			;;
		--fields)
			if [ $# -lt 2 ]; then
				printf 'sepifetch: %s requires an argument\n' "$1" >&2
				exit 2
			fi
			cli_fields=$2
			cli_fields_set=1
			shift
			;;
		--fields=*)
			cli_fields=${1#--fields=}
			cli_fields_set=1
			;;
		-l|--logo|-logo)
			cli_show_logo=1
			;;
		-L|--no-logo)
			cli_show_logo=0
			;;
		--color)
			cli_use_color=1
			;;
		--no-color)
			cli_use_color=0
			;;
		--logo=*)
			cli_logo_override=${1#--logo=}
			cli_logo_override_set=1
			cli_show_logo=1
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
			cli_logo_override=$1
			cli_logo_override_set=1
			cli_show_logo=1
			;;
	esac
	shift
done

setup_colors() {
if [ "$use_color" -eq 0 ] || { [ -n "${NO_COLOR:-}" ] && [ "$cli_use_color" != 1 ]; }; then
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
}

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

parse_bool() {
	case "$1" in
		1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn]|[Ee][Nn][Aa][Bb][Ll][Ee][Dd]|[Ss][Hh][Oo][Ww]|[Aa][Uu][Tt][Oo])
			printf '1'
			;;
		0|[Ff][Aa][Ll][Ss][Ee]|[Nn][Oo]|[Oo][Ff][Ff]|[Dd][Ii][Ss][Aa][Bb][Ll][Ee][Dd]|[Hh][Ii][Dd][Ee]|[Nn][Oo][Nn][Ee])
			printf '0'
			;;
	esac
}

strip_config_value() {
	cfg_strip=$1
	cfg_strip=$(trim_string "$cfg_strip")
	case "$cfg_strip" in
		\"*\")
			cfg_strip=${cfg_strip#\"}
			cfg_strip=${cfg_strip%\"}
			;;
		\'*\')
			cfg_strip=${cfg_strip#\'}
			cfg_strip=${cfg_strip%\'}
			;;
		*)
			case "$cfg_strip" in
				*" #"*)
					cfg_strip=${cfg_strip%%" #"*}
					;;
			esac
			case "$cfg_strip" in
				*"$TAB#"*)
					cfg_strip=${cfg_strip%%"$TAB#"*}
					;;
			esac
			cfg_strip=$(trim_string "$cfg_strip")
			;;
	esac
	printf '%s' "$cfg_strip"
}

load_config() {
	cfg_file=$1
	while IFS= read -r cfg_line || [ -n "$cfg_line" ]; do
		cfg_line=$(trim_string "$cfg_line")
		case "$cfg_line" in
			''|'#'*)
				continue
				;;
		esac
		case "$cfg_line" in
			*=*)
				;;
			*)
				continue
				;;
		esac
		cfg_key=${cfg_line%%=*}
		cfg_raw=${cfg_line#*=}
		cfg_key=$(trim_string "$cfg_key")
		cfg_val=$(strip_config_value "$cfg_raw")
		case "$cfg_key" in
			logo|show_logo|show-logo)
				cfg_bool=$(parse_bool "$cfg_val")
				if [ -n "$cfg_bool" ]; then
					show_logo=$cfg_bool
				fi
				;;
			all|show_all|show-all)
				cfg_bool=$(parse_bool "$cfg_val")
				if [ -n "$cfg_bool" ]; then
					show_all=$cfg_bool
				fi
				;;
			color|use_color|use-color)
				cfg_bool=$(parse_bool "$cfg_val")
				if [ -n "$cfg_bool" ]; then
					use_color=$cfg_bool
				fi
				;;
			logo_name|logo-name|logo_override)
				logo_override=$cfg_val
				;;
			separator)
				separator=$cfg_val
				;;
			label_width|label-width)
				label_width=$cfg_val
				;;
			fields)
				fields=$cfg_val
				;;
			all_fields|all-fields)
				all_fields=$cfg_val
				;;
		esac
	done < "$cfg_file"
}

resolve_config() {
	if [ "$cli_no_config" -eq 1 ]; then
		return
	fi
	cfg_path=
	cfg_explicit=0
	if [ -n "$cli_config" ]; then
		cfg_path=$cli_config
		cfg_explicit=1
	elif [ -n "${SEPIFETCH_CONFIG:-}" ]; then
		cfg_path=$SEPIFETCH_CONFIG
		cfg_explicit=1
	elif [ -n "${XDG_CONFIG_HOME:-}" ]; then
		cfg_path=$XDG_CONFIG_HOME/sepifetch/config
	elif [ -n "${HOME:-}" ]; then
		cfg_path=$HOME/.config/sepifetch/config
	fi
	if [ -n "$cfg_path" ] && [ -f "$cfg_path" ] && [ -r "$cfg_path" ]; then
		load_config "$cfg_path"
	elif [ "$cfg_explicit" -eq 1 ] && [ -n "$cfg_path" ]; then
		printf 'sepifetch: cannot read config file: %s\n' "$cfg_path" >&2
		exit 2
	fi
}

count_lines() {
	cl_count=0
	cl_line=
	while IFS= read -r cl_line || [ -n "$cl_line" ]; do
		if [ -n "$cl_line" ]; then
			cl_count=$((cl_count + 1))
		fi
	done
	printf '%s' "$cl_count"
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

get_host() {
	host_vendor=
	host_product=
	host_version=
	host_out=
	if [ -r /sys/class/dmi/id/sys_vendor ]; then
		read -r host_vendor < /sys/class/dmi/id/sys_vendor
	fi
	if [ -r /sys/class/dmi/id/product_name ]; then
		read -r host_product < /sys/class/dmi/id/product_name
	fi
	if [ -r /sys/class/dmi/id/product_version ]; then
		read -r host_version < /sys/class/dmi/id/product_version
	fi
	host_vendor=$(trim_string "$host_vendor")
	host_product=$(trim_string "$host_product")
	host_version=$(trim_string "$host_version")
	if [ -n "$host_vendor" ] && [ -n "$host_product" ]; then
		host_out="$host_vendor $host_product"
	elif [ -n "$host_product" ]; then
		host_out=$host_product
	elif [ -n "$host_vendor" ]; then
		host_out=$host_vendor
	fi
	if [ -n "$host_version" ] && [ "$host_version" != "$host_product" ]; then
		if [ -n "$host_out" ]; then
			host_out="$host_out ($host_version)"
		else
			host_out=$host_version
		fi
	fi
	if [ -z "$host_out" ] && [ -r /proc/device-tree/model ] && command -v tr >/dev/null 2>&1; then
		host_out=$(tr -d '\000' < /proc/device-tree/model 2>/dev/null)
		host_out=$(trim_string "$host_out")
	fi
	if [ -z "$host_out" ]; then
		host_out='Unknown'
	fi
	printf '%s' "$host_out"
}

get_arch() {
	uname -m 2>/dev/null || printf 'Unknown'
}

get_init() {
	init_name=
	if [ -r /proc/1/comm ]; then
		read -r init_name < /proc/1/comm
	fi
	init_name=$(trim_string "$init_name")
	if [ -z "$init_name" ]; then
		init_name='Unknown'
	fi
	printf '%s' "$init_name"
}

get_swap() {
	swap_total=0
	swap_free=0
	if [ -r /proc/meminfo ]; then
		while read -r key value rest; do
			case "$key" in
				SwapTotal:) swap_total=$value ;;
				SwapFree:) swap_free=$value ;;
			esac
		done < /proc/meminfo
	fi
	case "$swap_total" in
		''|*[!0-9]*)
			printf 'Unknown'
			return
			;;
	esac
	if [ "$swap_total" -le 0 ]; then
		printf 'None'
		return
	fi
	case "$swap_free" in
		''|*[!0-9]*) swap_free=0 ;;
	esac
	if [ "$swap_free" -gt "$swap_total" ]; then
		swap_free=$swap_total
	fi
	swap_used=$((swap_total - swap_free))
	swap_percent=$((swap_used * 100 / swap_total))
	printf '%s / %s (%s%%)' "$(format_kib "$swap_used")" "$(format_kib "$swap_total")" "$swap_percent"
}

get_load() {
	if [ -r /proc/loadavg ]; then
		read -r load1 load5 load15 load_rest < /proc/loadavg
		if [ -n "$load1" ] && [ -n "$load5" ] && [ -n "$load15" ]; then
			printf '%s %s %s' "$load1" "$load5" "$load15"
			return
		fi
	fi
	printf 'Unknown'
}

get_processes() {
	proc_count=0
	for proc_dir in /proc/[0-9]*; do
		if [ -d "$proc_dir" ]; then
			proc_count=$((proc_count + 1))
		fi
	done
	if [ "$proc_count" -gt 0 ]; then
		printf '%s' "$proc_count"
	else
		printf 'Unknown'
	fi
}

get_session() {
	if [ -n "${XDG_SESSION_TYPE:-}" ]; then
		printf '%s' "$XDG_SESSION_TYPE"
	elif [ -n "${WAYLAND_DISPLAY:-}" ]; then
		printf 'wayland'
	elif [ -n "${DISPLAY:-}" ]; then
		printf 'x11'
	elif [ -n "${XDG_SESSION_CLASS:-}" ]; then
		printf '%s' "$XDG_SESSION_CLASS"
	else
		printf 'Unknown'
	fi
}

get_locale() {
	locale_val=${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}
	if [ -z "$locale_val" ] && [ -r /etc/locale.conf ]; then
		while IFS= read -r line; do
			case "$line" in
				LANG=*)
					locale_val=${line#*=}
					;;
			esac
		done < /etc/locale.conf
	fi
	locale_val=$(trim_string "$locale_val")
	if [ -z "$locale_val" ]; then
		locale_val='C'
	fi
	printf '%s' "$locale_val"
}

get_timezone() {
	tz_val=${TZ:-}
	tz_val=${tz_val#:}
	if [ -z "$tz_val" ] && [ -r /etc/timezone ]; then
		read -r tz_val < /etc/timezone
	fi
	if [ -z "$tz_val" ] && [ -L /etc/localtime ] && command -v readlink >/dev/null 2>&1; then
		tz_val=$(readlink /etc/localtime 2>/dev/null)
	fi
	tz_val=$(trim_string "$tz_val")
	if [ -z "$tz_val" ]; then
		printf 'Unknown'
		return
	fi
	case "$tz_val" in
		*/zoneinfo/*)
			tz_val=${tz_val#*zoneinfo/}
			;;
	esac
	printf '%s' "$tz_val"
}

get_terminal() {
	if [ -n "${TERM_PROGRAM:-}" ]; then
		if [ -n "${TERM_PROGRAM_VERSION:-}" ]; then
			printf '%s %s' "$TERM_PROGRAM" "$TERM_PROGRAM_VERSION"
		else
			printf '%s' "$TERM_PROGRAM"
		fi
	elif [ -n "${TERM:-}" ]; then
		printf '%s' "$TERM"
	elif [ -n "${COLORTERM:-}" ]; then
		printf '%s' "$COLORTERM"
	else
		printf 'Unknown'
	fi
}

get_cores() {
	cores_logical=0
	cores_per_socket=0
	cores_sockets=0
	cores_phys_ids=' '
	if [ -r /proc/cpuinfo ]; then
		while IFS= read -r line; do
			case "$line" in
				"processor"*:*)
					cores_logical=$((cores_logical + 1))
					;;
				"cpu cores"*:*)
					cores_val=${line#*:}
					cores_val=$(trim_string "$cores_val")
					case "$cores_val" in
						''|*[!0-9]*) ;;
						*)
							if [ "$cores_per_socket" -eq 0 ]; then
								cores_per_socket=$cores_val
							fi
							;;
					esac
					;;
				"physical id"*:*)
					cores_val=${line#*:}
					cores_val=$(trim_string "$cores_val")
					case "$cores_phys_ids" in
						*" $cores_val "*)
							;;
						*)
							cores_phys_ids="$cores_phys_ids$cores_val "
							cores_sockets=$((cores_sockets + 1))
							;;
					esac
					;;
			esac
		done < /proc/cpuinfo
	fi
	if [ "$cores_logical" -le 0 ]; then
		printf 'Unknown'
		return
	fi
	if [ "$cores_per_socket" -gt 0 ] && [ "$cores_sockets" -gt 0 ]; then
		cores_physical=$((cores_per_socket * cores_sockets))
		if [ "$cores_physical" -lt "$cores_logical" ]; then
			printf '%s cores / %s threads' "$cores_physical" "$cores_logical"
		elif [ "$cores_logical" -eq 1 ]; then
			printf '1 core'
		else
			printf '%s cores' "$cores_logical"
		fi
	elif [ "$cores_logical" -eq 1 ]; then
		printf '1 logical CPU'
	else
		printf '%s logical CPUs' "$cores_logical"
	fi
}

get_battery() {
	for bat_dir in /sys/class/power_supply/BAT* /sys/class/power_supply/battery*; do
		[ -d "$bat_dir" ] || continue
		bat_capacity=
		bat_status=
		if [ -r "$bat_dir/capacity" ]; then
			read -r bat_capacity < "$bat_dir/capacity"
		fi
		if [ -r "$bat_dir/status" ]; then
			read -r bat_status < "$bat_dir/status"
		fi
		bat_capacity=$(trim_string "$bat_capacity")
		bat_status=$(trim_string "$bat_status")
		if [ -n "$bat_capacity" ]; then
			if [ -n "$bat_status" ]; then
				printf '%s%% (%s)' "$bat_capacity" "$bat_status"
			else
				printf '%s%%' "$bat_capacity"
			fi
			return
		fi
	done
	printf 'None'
}

get_ip() {
	ip_addrs=
	if command -v hostname >/dev/null 2>&1; then
		ip_addrs=$(hostname -I 2>/dev/null)
		ip_addrs=$(trim_string "$ip_addrs")
	fi
	if [ -z "$ip_addrs" ] && command -v ip >/dev/null 2>&1; then
		ip_out=$(ip -o -4 addr show scope global 2>/dev/null)
		if [ -n "$ip_out" ]; then
			ip_addrs=$(printf '%s\n' "$ip_out" | while IFS= read -r line; do
				case "$line" in
					*" inet "*)
						ip_rest=${line#* inet }
						ip_addr=${ip_rest%% *}
						ip_addr=${ip_addr%%/*}
						if [ -n "$ip_addr" ]; then
							if [ -n "$ip_first" ]; then
								printf ' '
							fi
							ip_first=1
							printf '%s' "$ip_addr"
						fi
						;;
				esac
			done)
		fi
	fi
	if [ -z "$ip_addrs" ]; then
		ip_addrs='Unknown'
	fi
	printf '%s' "$ip_addrs"
}

get_packages() {
	pkg_count=
	pkg_mgr=
	if command -v dpkg-query >/dev/null 2>&1; then
		pkg_count=$(dpkg-query -W -f='${binary:Package}\n' 2>/dev/null | count_lines)
		pkg_mgr=dpkg
	elif command -v pacman >/dev/null 2>&1; then
		pkg_count=$(pacman -Qq 2>/dev/null | count_lines)
		pkg_mgr=pacman
	elif command -v rpm >/dev/null 2>&1; then
		pkg_count=$(rpm -qa 2>/dev/null | count_lines)
		pkg_mgr=rpm
	elif command -v apk >/dev/null 2>&1; then
		pkg_count=$(apk info 2>/dev/null | count_lines)
		pkg_mgr=apk
	elif command -v xbps-query >/dev/null 2>&1; then
		pkg_count=$(xbps-query -l 2>/dev/null | count_lines)
		pkg_mgr=xbps
	elif command -v pkg >/dev/null 2>&1; then
		pkg_count=$(pkg info 2>/dev/null | count_lines)
		pkg_mgr=pkg
	elif command -v brew >/dev/null 2>&1; then
		pkg_count=$(brew list --formula 2>/dev/null | count_lines)
		pkg_mgr=brew
	fi
	case "$pkg_count" in
		''|*[!0-9]*|0)
			printf 'Unknown'
			;;
		*)
			printf '%s (%s)' "$pkg_count" "$pkg_mgr"
			;;
	esac
}

get_temp() {
	temp_max=
	for temp_file in /sys/class/thermal/thermal_zone*/temp; do
		[ -r "$temp_file" ] || continue
		read -r temp_raw < "$temp_file"
		case "$temp_raw" in
			''|*[!0-9-]*) continue ;;
		esac
		if [ "$temp_raw" -gt 0 ]; then
			if [ -z "$temp_max" ] || [ "$temp_raw" -gt "$temp_max" ]; then
				temp_max=$temp_raw
			fi
		fi
	done
	if [ -n "$temp_max" ]; then
		temp_c=$(((temp_max + 500) / 1000))
		printf '%s°C' "$temp_c"
	else
		printf 'Unknown'
	fi
}

emit_field() {
	case "$1" in
		[Oo][Ss])
			add_line "OS" "$os_pretty"
			;;
		[Kk][Ee][Rr][Nn][Ee][Ll])
			add_line "Kernel" "$(get_kernel)"
			;;
		[Uu][Pp][Tt][Ii][Mm][Ee])
			add_line "Uptime" "$(get_uptime)"
			;;
		[Ss][Hh][Ee][Ll][Ll])
			add_line "Shell" "$(get_shell)"
			;;
		[Rr][Aa][Mm])
			add_line "RAM" "$(get_ram)"
			;;
		[Ss][Tt][Oo][Rr][Aa][Gg][Ee])
			add_line "Storage" "$(get_storage)"
			;;
		[Dd][Ee][Ss][Kk][Tt][Oo][Pp])
			add_line "Desktop" "$(get_desktop)"
			;;
		[Cc][Pp][Uu])
			add_line "CPU" "$(get_cpu)"
			;;
		[Gg][Pp][Uu])
			add_line "GPU" "$(get_gpu)"
			;;
		[Ww][Mm])
			add_line "WM" "$(get_wm)"
			;;
		[Dd][Ii][Ss][Pp][Ll][Aa][Yy])
			add_line "Display" "$(get_display)"
			;;
		[Hh][Oo][Ss][Tt])
			add_line "Host" "$(get_host)"
			;;
		[Aa][Rr][Cc][Hh])
			add_line "Arch" "$(get_arch)"
			;;
		[Ii][Nn][Ii][Tt])
			add_line "Init" "$(get_init)"
			;;
		[Ss][Ee][Ss][Ss][Ii][Oo][Nn])
			add_line "Session" "$(get_session)"
			;;
		[Tt][Ee][Rr][Mm][Ii][Nn][Aa][Ll])
			add_line "Terminal" "$(get_terminal)"
			;;
		[Cc][Oo][Rr][Ee][Ss])
			add_line "Cores" "$(get_cores)"
			;;
		[Pp][Aa][Cc][Kk][Aa][Gg][Ee][Ss])
			add_line "Packages" "$(get_packages)"
			;;
		[Ss][Ww][Aa][Pp])
			add_line "Swap" "$(get_swap)"
			;;
		[Ll][Oo][Aa][Dd])
			add_line "Load" "$(get_load)"
			;;
		[Pp][Rr][Oo][Cc][Ee][Ss][Ss][Ee][Ss])
			add_line "Processes" "$(get_processes)"
			;;
		[Ll][Oo][Cc][Aa][Ll][Ee])
			add_line "Locale" "$(get_locale)"
			;;
		[Tt][Ii][Mm][Ee][Zz][Oo][Nn][Ee])
			add_line "Timezone" "$(get_timezone)"
			;;
		[Ii][Pp])
			add_line "IP" "$(get_ip)"
			;;
		[Bb][Aa][Tt][Tt][Ee][Rr][Yy])
			add_line "Battery" "$(get_battery)"
			;;
		[Tt][Ee][Mm][Pp])
			add_line "Temp" "$(get_temp)"
			;;
	esac
}

add_line() {
	padded_label=$(printf "%-${label_width}s" "$1")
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
	resolve_config

	if [ -n "${SEPIFETCH_LOGO:-}" ]; then
		logo_override=$SEPIFETCH_LOGO
	elif [ -n "${LOGO:-}" ]; then
		logo_override=$LOGO
	fi
	if [ -n "$cli_show_logo" ]; then
		show_logo=$cli_show_logo
	fi
	if [ -n "$cli_show_all" ]; then
		show_all=$cli_show_all
	fi
	if [ -n "$cli_use_color" ]; then
		use_color=$cli_use_color
	fi
	if [ "$cli_logo_override_set" -eq 1 ]; then
		logo_override=$cli_logo_override
	fi
	if [ "$cli_fields_set" -eq 1 ]; then
		fields=$cli_fields
	fi
	if [ "$cli_separator_set" -eq 1 ]; then
		separator=$cli_separator
	fi
	if [ "$cli_label_width_set" -eq 1 ]; then
		label_width=$cli_label_width
	fi

	case "$label_width" in
		''|*[!0-9]*|0)
			label_width=10
			;;
	esac
	if [ "$label_width" -gt 64 ]; then
		label_width=64
	fi
	if [ "$show_logo" != 1 ]; then
		show_logo=0
	fi
	if [ "$show_all" != 1 ]; then
		show_all=0
	fi
	if [ "$use_color" != 1 ]; then
		use_color=0
	fi
	setup_colors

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

	active_fields=$fields
	if [ "$show_all" -eq 1 ]; then
		active_fields="$fields $all_fields"
	fi
	info_lines=
	fields_remaining=$active_fields
	while [ -n "$fields_remaining" ]; do
		fields_remaining=$(trim_string "$fields_remaining")
		if [ -z "$fields_remaining" ]; then
			break
		fi
		case "$fields_remaining" in
			*' '*)
				field=${fields_remaining%% *}
				fields_remaining=${fields_remaining#* }
				;;
			*"$TAB"*)
				field=${fields_remaining%%"$TAB"*}
				fields_remaining=${fields_remaining#*"$TAB"}
				;;
			*)
				field=$fields_remaining
				fields_remaining=
				;;
		esac
		emit_field "$field"
	done

	if [ "$show_logo" -eq 1 ]; then
		print_logo "$logo_name"
		printf '\n'
	fi
	printf '%s%s%s\n' "$c_host" "$host_line" "$c_reset"
	if [ -n "$separator" ]; then
		printf '%s\n' "$separator"
	fi
	printf '%s' "$info_lines"
}

main
