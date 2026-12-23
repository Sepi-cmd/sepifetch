#!/bin/sh
# sepifetch - minimal POSIX shell system information fetch utility
#
# Zero-dependency: only the POSIX shell is required. Linux support uses /proc and /sys;
# BSD support uses standard base-system tools (sysctl, uname, ifconfig, swapinfo/swapctl).
# Optional standard tools (uname, lspci, xrandr, lsblk) are used when present.
#
# Supported systems: Linux, FreeBSD, OpenBSD, NetBSD (and DragonFly BSD partially).
#
# ASCII logos are taken from ufetch (https://gitlab.com/jschx/ufetch)
# by J Schillinger, MIT licensed. See ufetch/LICENSE.

NL='
'
TAB=$(printf '\t')
ESC=$(printf '\033')
uname_s=
is_bsd=0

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
		"Usage: ${0##*/} [options] [logo-name]" \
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

bsd_ram_info() {
	ram_pagesize=
	ram_physmem=
	ram_free_pages=0
	ram_inactive_pages=0
	ram_cache_pages=0
	ram_total_kib=
	ram_avail_kib=

	if command -v sysctl >/dev/null 2>&1; then
		ram_pagesize=$(sysctl -n hw.pagesize 2>/dev/null)
		ram_physmem=$(sysctl -n hw.physmem64 2>/dev/null)
		if [ -z "$ram_physmem" ]; then
			ram_physmem=$(sysctl -n hw.physmem 2>/dev/null)
		fi
		ram_free_pages=$(sysctl -n vm.stats.vm.v_free_count 2>/dev/null)
		ram_inactive_pages=$(sysctl -n vm.stats.vm.v_inactive_count 2>/dev/null)
		ram_cache_pages=$(sysctl -n vm.stats.vm.v_cache_count 2>/dev/null)
	fi

	case "$ram_pagesize" in
		''|*[!0-9]*|0) ram_pagesize=4096 ;;
	esac
	case "$ram_physmem" in
		''|*[!0-9]*) ram_physmem= ;;
	esac
	case "$ram_free_pages" in
		''|*[!0-9]*) ram_free_pages=0 ;;
	esac
	case "$ram_inactive_pages" in
		''|*[!0-9]*) ram_inactive_pages=0 ;;
	esac
	case "$ram_cache_pages" in
		''|*[!0-9]*) ram_cache_pages=0 ;;
	esac

	if [ -n "$ram_physmem" ]; then
		ram_total_kib=$((ram_physmem / 1024))
	fi
	if [ "$ram_free_pages" -gt 0 ] || [ "$ram_inactive_pages" -gt 0 ] || [ "$ram_cache_pages" -gt 0 ]; then
		ram_avail_pages=$((ram_free_pages + ram_inactive_pages + ram_cache_pages))
		ram_avail_kib=$((ram_avail_pages * ram_pagesize / 1024))
	fi

	if { [ -z "$ram_total_kib" ] || [ -z "$ram_avail_kib" ]; } && command -v vmstat >/dev/null 2>&1; then
		ram_vmstat=$(vmstat -s 2>/dev/null)
		if [ -n "$ram_vmstat" ]; then
			ram_vm_total=$(printf '%s\n' "$ram_vmstat" | while IFS= read -r line; do
				set -- $line
				if [ "${2:-}" = "pages" ] && [ "${3:-}" = "managed" ]; then
					printf '%s' "${1:-}"
					break
				fi
			done)
			ram_vm_free=$(printf '%s\n' "$ram_vmstat" | while IFS= read -r line; do
				set -- $line
				if [ "${2:-}" = "pages" ] && [ "${3:-}" = "free" ]; then
					printf '%s' "${1:-}"
					break
				fi
			done)
			case "$ram_vm_total" in
				''|*[!0-9]*) ;;
				*)
					if [ -z "$ram_total_kib" ]; then
						ram_total_kib=$((ram_vm_total * ram_pagesize / 1024))
					fi
					;;
			esac
			case "$ram_vm_free" in
				''|*[!0-9]*) ;;
				*)
					if [ -z "$ram_avail_kib" ]; then
						ram_avail_kib=$((ram_vm_free * ram_pagesize / 1024))
					fi
					;;
			esac
		fi
	fi

	case "$ram_total_kib" in
		''|*[!0-9]*|0)
			return
			;;
	esac
	case "$ram_avail_kib" in
		''|*[!0-9]*) return ;;
	esac
	if [ "$ram_avail_kib" -gt "$ram_total_kib" ]; then
		ram_avail_kib=$ram_total_kib
	fi
	printf '%s %s' "$ram_total_kib" "$ram_avail_kib"
}

bsd_swap_info() {
	swap_found=0
	swap_total=0
	swap_used=0
	swap_totals=

	if command -v swapinfo >/dev/null 2>&1; then
		swap_out=$(swapinfo -k 2>/dev/null)
		if [ -n "$swap_out" ]; then
			swap_found=1
			swap_totals=$(printf '%s\n' "$swap_out" | {
				sw_sum_total=0
				sw_sum_used=0
				while IFS= read -r line; do
					set -- $line
					case "${2:-}" in
						''|*[!0-9]*) continue ;;
					esac
					case "${3:-}" in
						''|*[!0-9]*) continue ;;
					esac
					sw_sum_total=$((sw_sum_total + $2))
					sw_sum_used=$((sw_sum_used + $3))
				done
				printf '%s %s' "$sw_sum_total" "$sw_sum_used"
			})
			swap_total=${swap_totals%% *}
			swap_used=${swap_totals#* }
		fi
	fi

	if [ "$swap_found" -eq 0 ] && command -v swapctl >/dev/null 2>&1; then
		swap_scale=1
		swap_out=$(swapctl -l -k 2>/dev/null)
		if [ -z "$swap_out" ]; then
			swap_out=$(swapctl -l 2>/dev/null)
		fi
		if [ -n "$swap_out" ]; then
			swap_found=1
			case "$swap_out" in
				*"512-blocks"*) swap_scale=2 ;;
			esac
			swap_totals=$(printf '%s\n' "$swap_out" | {
				sw_sum_total=0
				sw_sum_used=0
				while IFS= read -r line; do
					set -- $line
					case "${2:-}" in
						''|*[!0-9]*) continue ;;
					esac
					case "${3:-}" in
						''|*[!0-9]*) continue ;;
					esac
					sw_sum_total=$((sw_sum_total + $2 * swap_scale))
					sw_sum_used=$((sw_sum_used + $3 * swap_scale))
				done
				printf '%s %s' "$sw_sum_total" "$sw_sum_used"
			})
			swap_total=${swap_totals%% *}
			swap_used=${swap_totals#* }
		fi
	fi

	if [ "$swap_found" -eq 1 ]; then
		printf '%s %s' "$swap_total" "$swap_used"
	fi
}

bsd_storage_info() {
	bs_out=
	if [ "$uname_s" = "FreeBSD" ] && command -v sysctl >/dev/null 2>&1 && command -v diskinfo >/dev/null 2>&1; then
		bs_disks=$(sysctl -n kern.disks 2>/dev/null)
		for bs_dev in $bs_disks; do
			case "$bs_dev" in
				cd*|acd*|fd*|md*|zram*|loop*)
					continue
					;;
			esac
			bs_bytes=$(diskinfo -v "$bs_dev" 2>/dev/null | while IFS= read -r line; do
				case "$line" in
					*"# mediasize in bytes"*)
						bs_val=${line%%#*}
						bs_val=$(trim_string "$bs_val")
						printf '%s' "$bs_val"
						break
						;;
				esac
			done)
			case "$bs_bytes" in
				''|*[!0-9]*) continue ;;
			esac
			if [ "$bs_bytes" -gt 0 ]; then
				bs_secs=$((bs_bytes / 512))
				bs_entry="$bs_dev $(format_sectors "$bs_secs")"
				if [ -z "$bs_out" ]; then
					bs_out=$bs_entry
				else
					bs_out="$bs_out, $bs_entry"
				fi
			fi
		done
	fi

	if [ -z "$bs_out" ] && command -v df >/dev/null 2>&1; then
		bs_df=$(df -kP 2>/dev/null)
		if [ -n "$bs_df" ]; then
			bs_out=$(printf '%s\n' "$bs_df" | {
				bs_first=
				bs_seen=' '
				while IFS= read -r line; do
					case "$line" in
						''|' '*|Filesystem*) continue ;;
					esac
					set -- $line
					bs_fs=${1:-}
					bs_blocks=${2:-}
					case "$bs_fs" in
						devfs|procfs|tmpfs|fdescfs|linprocfs|linsysfs|sysfs|nullfs|objfs|cd9660|none)
							continue
							;;
						/dev/*)
							bs_name=${bs_fs#/dev/}
							;;
						/*)
							continue
							;;
						*)
							bs_name=$bs_fs
							;;
					esac
					case "$bs_name" in
						''|devfs|procfs|tmpfs|fdescfs|linprocfs|linsysfs|sysfs|nullfs|objfs|cd9660)
							continue
							;;
					esac
					case "$bs_seen" in
						*" $bs_name "*) continue ;;
					esac
					case "$bs_blocks" in
						''|*[!0-9]*) continue ;;
					esac
					if [ "$bs_blocks" -le 0 ]; then
						continue
					fi
					bs_seen="$bs_seen$bs_name "
					bs_secs=$((bs_blocks * 2))
					bs_entry="$bs_name $(format_sectors "$bs_secs")"
					if [ -n "$bs_first" ]; then
						printf ', '
					fi
					printf '%s' "$bs_entry"
					bs_first=1
				done
			})
		fi
	fi
	printf '%s' "$bs_out"
}

normalize_temp() {
	nt_val=$1
	nt_val=$(trim_string "$nt_val")
	nt_val=${nt_val%%C}
	nt_val=${nt_val%% *}
	case "$nt_val" in
		''|*[!0-9.-]*) return ;;
	esac
	nt_whole=${nt_val%%.*}
	case "$nt_whole" in
		''|*[!0-9-]*) return ;;
	esac
	case "$nt_val" in
		*.*)
			nt_frac=${nt_val#*.}
			case "$nt_frac" in
				[5-9]*)
					if [ "$nt_whole" -ge 0 ]; then
						nt_whole=$((nt_whole + 1))
					else
						nt_whole=$((nt_whole - 1))
					fi
					;;
			esac
			;;
	esac
	printf '%s' "$nt_whole"
}

bsd_temp_info() {
	bt_val=

	if command -v sysctl >/dev/null 2>&1; then
		for bt_key in dev.cpu.0.temperature hw.acpi.thermal.tz0.temperature; do
			bt_raw=$(sysctl -n "$bt_key" 2>/dev/null)
			if [ -n "$bt_raw" ]; then
				bt_val=$(normalize_temp "$bt_raw")
				if [ -n "$bt_val" ]; then
					printf '%s' "$bt_val"
					return
				fi
			fi
		done

		bt_sensors=$(sysctl hw.sensors 2>/dev/null)
		if [ -n "$bt_sensors" ]; then
			bt_val=$(printf '%s\n' "$bt_sensors" | while IFS= read -r line; do
				case "$line" in
					*temp*degC*|*temp*C*)
						bt_raw=${line#*=}
						bt_raw=${bt_raw%% *}
						bt_v=$(normalize_temp "$bt_raw")
						if [ -n "$bt_v" ]; then
							printf '%s' "$bt_v"
							break
						fi
						;;
				esac
			done)
			if [ -n "$bt_val" ]; then
				printf '%s' "$bt_val"
				return
			fi
		fi
	fi

	if command -v envstat >/dev/null 2>&1; then
		bt_env=$(envstat 2>/dev/null)
		if [ -n "$bt_env" ]; then
			bt_val=$(printf '%s\n' "$bt_env" | while IFS= read -r line; do
				case "$line" in
					*temperature*|*temp*)
						case "$line" in
							*degC*|*C*)
								bt_raw=${line##*:}
								bt_raw=$(trim_string "$bt_raw")
								bt_raw=${bt_raw%% *}
								bt_v=$(normalize_temp "$bt_raw")
								if [ -n "$bt_v" ]; then
									printf '%s' "$bt_v"
									break
								fi
								;;
						esac
						;;
				esac
			done)
			if [ -n "$bt_val" ]; then
				printf '%s' "$bt_val"
				return
			fi
		fi
	fi

	if command -v acpi >/dev/null 2>&1; then
		bt_acpi=$(acpi -t 2>/dev/null)
		if [ -n "$bt_acpi" ]; then
			bt_val=$(printf '%s\n' "$bt_acpi" | while IFS= read -r line; do
				case "$line" in
					*,*)
						bt_raw=${line##*, }
						bt_raw=${bt_raw%% *}
						bt_v=$(normalize_temp "$bt_raw")
						if [ -n "$bt_v" ]; then
							printf '%s' "$bt_v"
							break
						fi
						;;
				esac
			done)
			if [ -n "$bt_val" ]; then
				printf '%s' "$bt_val"
				return
			fi
		fi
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
			return
		fi
		if [ -n "${NAME:-}" ]; then
			if [ -n "${VERSION:-}" ]; then
				printf '%s %s' "$NAME" "$VERSION"
			else
				printf '%s' "$NAME"
			fi
			return
		fi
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
	case "$uname_s" in
		FreeBSD)
			if command -v freebsd-version >/dev/null 2>&1; then
				os_ver=$(freebsd-version -u 2>/dev/null)
				if [ -z "$os_ver" ]; then
					os_ver=$(freebsd-version 2>/dev/null)
				fi
				if [ -n "$os_ver" ]; then
					printf 'FreeBSD %s' "$os_ver"
					return
				fi
			fi
			printf 'FreeBSD %s' "$(uname -r 2>/dev/null)"
			return
			;;
		NetBSD|OpenBSD|DragonFly)
			printf '%s %s' "$uname_s" "$(uname -r 2>/dev/null)"
			return
			;;
	esac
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
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/uptime ]; then
		read -r up rest < /proc/uptime
	fi
	up=${up%%.*}
	case "$up" in
		''|*[!0-9]*)
			up=
			boot_raw=
			boot_time=
			if command -v sysctl >/dev/null 2>&1; then
				boot_raw=$(sysctl -n kern.boottime 2>/dev/null)
				case "$boot_raw" in
					*"sec = "*)
						boot_rest=${boot_raw#*sec = }
						boot_time=${boot_rest%%,*}
						boot_time=${boot_time%% *}
						;;
					*)
						boot_time=${boot_raw%% *}
						;;
				esac
			fi
			case "$boot_time" in
				''|*[!0-9]*) ;;
				*)
					now=$(date +%s 2>/dev/null)
					case "$now" in
						''|*[!0-9]*) ;;
						*)
							if [ "$now" -ge "$boot_time" ]; then
								up=$((now - boot_time))
							fi
							;;
					esac
					;;
			esac
			if [ -z "$up" ] && command -v uptime >/dev/null 2>&1; then
				up_raw=$(uptime 2>/dev/null)
				case "$up_raw" in
					*" up "*)
						up_rest=${up_raw#* up }
						up_rest=$(printf '%s' "$up_rest" | tr ',' ' ')
						up_days=0
						up_hours=0
						up_minutes=0
						up_prev=
						set -- $up_rest
						while [ $# -gt 0 ]; do
							case "$1" in
								day|days)
									up_days=${up_prev:-0}
									;;
								*:*)
									up_hours=${1%%:*}
									up_minutes=${1#*:}
									;;
								min|mins|minute|minutes)
									up_minutes=${up_prev:-0}
									;;
								user|users|load|loads|average:|averages:)
									break
									;;
								*)
									up_prev=$1
									;;
							esac
							shift
						done
						case "$up_days$up_hours$up_minutes" in
							''|*[!0-9]*) ;;
							*)
								up=$((up_days * 86400 + up_hours * 3600 + up_minutes * 60))
								;;
						esac
						;;
				esac
			fi
			;;
	esac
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
	if [ -z "$sh_path" ] && [ "$is_bsd" -eq 0 ] && [ -r "/proc/$$/comm" ]; then
		if read -r sh_name < "/proc/$$/comm"; then
			if [ -n "$sh_name" ]; then
				printf '%s' "$sh_name"
				return
			fi
		fi
	fi
	if command -v ps >/dev/null 2>&1; then
		sh_name=$(ps -p $$ -o comm= 2>/dev/null)
		sh_name=${sh_name##*/}
		sh_name=$(trim_string "$sh_name")
		if [ -n "$sh_name" ]; then
			printf '%s' "$sh_name"
			return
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
	ram_from_bsd=0
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/meminfo ]; then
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
		''|*[!0-9]*) total=0 ;;
	esac
	if [ "$total" -le 0 ]; then
		bsd_ram=$(bsd_ram_info)
		if [ -z "$bsd_ram" ]; then
			printf 'Unknown'
			return
		fi
		total=${bsd_ram%% *}
		available=${bsd_ram#* }
		ram_from_bsd=1
	fi
	case "$total" in
		''|*[!0-9]*|0)
			printf 'Unknown'
			return
			;;
	esac
	case "$available" in
		''|*[!0-9]*) available=0 ;;
	esac
	if [ "$available" -eq 0 ] && [ "$ram_from_bsd" -eq 0 ]; then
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
	if [ "$is_bsd" -eq 0 ] && [ -d /sys/block ]; then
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
		out=$(bsd_storage_info)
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
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/cpuinfo ]; then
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
	if [ -z "$model" ] && command -v sysctl >/dev/null 2>&1; then
		for cpu_key in hw.model machdep.cpu.brand_string machdep.cpu_brand; do
			model=$(sysctl -n "$cpu_key" 2>/dev/null)
			if [ -n "$model" ]; then
				break
			fi
		done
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
	if [ -z "$gpu" ] && command -v pciconf >/dev/null 2>&1; then
		pciconf_out=$(pciconf -lv 2>/dev/null)
		if [ -n "$pciconf_out" ]; then
			gpu=$(printf '%s\n' "$pciconf_out" | {
				pci_vendor=
				pci_device=
				while IFS= read -r line; do
					case "$line" in
						*@pci*|*@*:*)
							pci_vendor=
							pci_device=
							;;
						*"vendor"*"="*)
							pci_val=${line#*=}
							pci_val=$(trim_string "$pci_val")
							case "$pci_val" in
								\'*\') pci_val=${pci_val#\'}; pci_val=${pci_val%\'} ;;
							esac
							pci_vendor=$pci_val
							;;
						*"device"*"="*)
							pci_val=${line#*=}
							pci_val=$(trim_string "$pci_val")
							case "$pci_val" in
								\'*\') pci_val=${pci_val#\'}; pci_val=${pci_val%\'} ;;
							esac
							pci_device=$pci_val
							;;
						*"class"*"="*)
							pci_val=${line#*=}
							pci_val=$(trim_string "$pci_val")
							case "$pci_val" in
								\'*\') pci_val=${pci_val#\'}; pci_val=${pci_val%\'} ;;
							esac
							case "$pci_val" in
								display*|Display*|VGA*|[Vv]ideo*)
									if [ -n "$pci_vendor" ] && [ -n "$pci_device" ]; then
										printf '%s %s' "$pci_vendor" "$pci_device"
									elif [ -n "$pci_device" ]; then
										printf '%s' "$pci_device"
									elif [ -n "$pci_vendor" ]; then
										printf '%s' "$pci_vendor"
									fi
									break
									;;
							esac
							;;
					esac
				done
			})
		fi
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
	if [ -z "$res" ] && [ "$is_bsd" -eq 0 ]; then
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
	if [ -z "$host_vendor" ] && [ -z "$host_product" ] && [ -z "$host_version" ]; then
		if command -v kenv >/dev/null 2>&1; then
			host_vendor=$(kenv -q smbios.system.maker 2>/dev/null)
			host_product=$(kenv -q smbios.system.product 2>/dev/null)
			host_version=$(kenv -q smbios.system.version 2>/dev/null)
		fi
		if [ -z "$host_vendor" ] && [ -z "$host_product" ] && [ -z "$host_version" ] && command -v sysctl >/dev/null 2>&1; then
			host_vendor=$(sysctl -n hw.vendor 2>/dev/null)
			if [ -z "$host_vendor" ]; then
				host_vendor=$(sysctl -n machdep.dmi.system-vendor 2>/dev/null)
			fi
			host_product=$(sysctl -n hw.product 2>/dev/null)
			if [ -z "$host_product" ]; then
				host_product=$(sysctl -n machdep.dmi.system-product 2>/dev/null)
			fi
			host_version=$(sysctl -n hw.version 2>/dev/null)
			if [ -z "$host_version" ]; then
				host_version=$(sysctl -n machdep.dmi.system-version 2>/dev/null)
			fi
		fi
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
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/1/comm ]; then
		read -r init_name < /proc/1/comm
	fi
	if [ -z "$init_name" ] && command -v ps >/dev/null 2>&1; then
		init_name=$(ps -p 1 -o comm= 2>/dev/null)
		init_name=${init_name##*/}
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
	swap_used=0
	swap_from_bsd=0
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/meminfo ]; then
		while read -r key value rest; do
			case "$key" in
				SwapTotal:) swap_total=$value ;;
				SwapFree:) swap_free=$value ;;
			esac
		done < /proc/meminfo
	else
		bsd_swap=$(bsd_swap_info)
		if [ -z "$bsd_swap" ]; then
			printf 'Unknown'
			return
		fi
		swap_total=${bsd_swap%% *}
		swap_used=${bsd_swap#* }
		swap_from_bsd=1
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
	if [ "$swap_from_bsd" -eq 0 ]; then
		case "$swap_free" in
			''|*[!0-9]*) swap_free=0 ;;
		esac
		if [ "$swap_free" -gt "$swap_total" ]; then
			swap_free=$swap_total
		fi
		swap_used=$((swap_total - swap_free))
	else
		case "$swap_used" in
			''|*[!0-9]*) swap_used=0 ;;
		esac
		if [ "$swap_used" -gt "$swap_total" ]; then
			swap_used=$swap_total
		fi
	fi
	swap_percent=$((swap_used * 100 / swap_total))
	printf '%s / %s (%s%%)' "$(format_kib "$swap_used")" "$(format_kib "$swap_total")" "$swap_percent"
}

get_load() {
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/loadavg ]; then
		read -r load1 load5 load15 load_rest < /proc/loadavg
		if [ -n "$load1" ] && [ -n "$load5" ] && [ -n "$load15" ]; then
			printf '%s %s %s' "$load1" "$load5" "$load15"
			return
		fi
	fi
	if command -v sysctl >/dev/null 2>&1; then
		load_raw=$(sysctl -n vm.loadavg 2>/dev/null)
		if [ -n "$load_raw" ]; then
			load_raw=$(printf '%s' "$load_raw" | tr -d '{}')
			set -- $load_raw
			if [ -n "${1:-}" ] && [ -n "${2:-}" ] && [ -n "${3:-}" ]; then
				printf '%s %s %s' "$1" "$2" "$3"
				return
			fi
		fi
	fi
	if command -v uptime >/dev/null 2>&1; then
		load_uptime=$(uptime 2>/dev/null)
		case "$load_uptime" in
			*"load averages:"*)
				load_rest=${load_uptime#*load averages:}
				;;
			*"load average:"*)
				load_rest=${load_uptime#*load average:}
				;;
			*)
				load_rest=
				;;
		esac
		if [ -n "$load_rest" ]; then
			load_rest=$(printf '%s' "$load_rest" | tr ',' ' ')
			set -- $load_rest
			if [ -n "${1:-}" ] && [ -n "${2:-}" ] && [ -n "${3:-}" ]; then
				printf '%s %s %s' "$1" "$2" "$3"
				return
			fi
		fi
	fi
	printf 'Unknown'
}

get_processes() {
	proc_count=0
	if [ "$is_bsd" -eq 0 ]; then
		for proc_dir in /proc/[0-9]*; do
			if [ -d "$proc_dir" ]; then
				proc_count=$((proc_count + 1))
			fi
		done
	fi
	if [ "$proc_count" -le 0 ] && command -v ps >/dev/null 2>&1; then
		proc_out=$(ps -ax -o pid= 2>/dev/null)
		if [ -z "$proc_out" ]; then
			proc_out=$(ps -A -o pid= 2>/dev/null)
		fi
		if [ -z "$proc_out" ]; then
			proc_out=$(ps -e -o pid= 2>/dev/null)
		fi
		if [ -n "$proc_out" ]; then
			proc_count=$(printf '%s\n' "$proc_out" | count_lines)
		fi
	fi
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
	if [ -z "$tz_val" ] && [ -r /var/db/zoneinfo ]; then
		read -r tz_val < /var/db/zoneinfo
	fi
	if [ -z "$tz_val" ] && [ -L /etc/localtime ] && command -v readlink >/dev/null 2>&1; then
		tz_val=$(readlink /etc/localtime 2>/dev/null)
	fi
	if [ -z "$tz_val" ]; then
		case "$uname_s" in
			FreeBSD|NetBSD|OpenBSD|DragonFly)
				if command -v date >/dev/null 2>&1; then
					tz_val=$(date +%Z 2>/dev/null)
				fi
				;;
		esac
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
	if [ "$is_bsd" -eq 0 ] && [ -r /proc/cpuinfo ]; then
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
	if [ "$cores_logical" -le 0 ] && command -v sysctl >/dev/null 2>&1; then
		cores_val=$(sysctl -n hw.ncpu 2>/dev/null)
		case "$cores_val" in
			''|*[!0-9]*) ;;
			*) cores_logical=$cores_val ;;
		esac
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

	if command -v acpiconf >/dev/null 2>&1; then
		bat_acpi=$(acpiconf -i 0 2>/dev/null)
		if [ -n "$bat_acpi" ]; then
			bat_result=$(printf '%s\n' "$bat_acpi" | {
				bat_capacity=
				bat_status=
				while IFS= read -r line; do
					case "$line" in
						*"Remaining capacity:"*)
							bat_capacity=${line#*:}
							;;
						*"State:"*)
							bat_status=${line#*:}
							;;
					esac
				done
				bat_capacity=$(trim_string "$bat_capacity")
				bat_status=$(trim_string "$bat_status")
				printf '%s|%s' "$bat_capacity" "$bat_status"
			})
			bat_capacity=${bat_result%%|*}
			bat_status=${bat_result#*|}
			case "$bat_capacity" in
				*%) bat_capacity=${bat_capacity%\%} ;;
			esac
			case "$bat_capacity" in
				''|*[!0-9]*) bat_capacity= ;;
			esac
			if [ -n "$bat_capacity" ]; then
				if [ -n "$bat_status" ]; then
					printf '%s%% (%s)' "$bat_capacity" "$bat_status"
				else
					printf '%s%%' "$bat_capacity"
				fi
				return
			fi
		fi
	fi

	if command -v sysctl >/dev/null 2>&1; then
		bat_capacity=$(sysctl -n hw.acpi.battery.life 2>/dev/null)
		case "$bat_capacity" in
			''|*[!0-9]*) bat_capacity= ;;
		esac
		if [ -n "$bat_capacity" ]; then
			printf '%s%%' "$bat_capacity"
			return
		fi
	fi

	if command -v apm >/dev/null 2>&1; then
		bat_capacity=$(apm -l 2>/dev/null)
		case "$bat_capacity" in
			''|*[!0-9]*) bat_capacity= ;;
		esac
		bat_state=$(apm -b 2>/dev/null)
		if [ -n "$bat_capacity" ] && [ "$bat_state" != "4" ]; then
			bat_status=
			case "$bat_state" in
				0) bat_status='high' ;;
				1) bat_status='low' ;;
				2) bat_status='critical' ;;
				3) bat_status='charging' ;;
			esac
			if [ -n "$bat_status" ]; then
				printf '%s%% (%s)' "$bat_capacity" "$bat_status"
			else
				printf '%s%%' "$bat_capacity"
			fi
			return
		fi
	fi

	if command -v envstat >/dev/null 2>&1; then
		env_out=$(envstat -d acpibat0 2>/dev/null)
		if [ -n "$env_out" ]; then
			bat_nums=$(printf '%s\n' "$env_out" | {
				bat_charge=
				bat_full=
				while IFS= read -r line; do
					case "$line" in
						*charge:*)
							if [ -z "$bat_charge" ]; then
								bat_val=${line##*:}
								set -- $bat_val
								bat_charge=${1:-}
							fi
							;;
						*last-full-capacity:*|*design-capacity:*)
							if [ -z "$bat_full" ]; then
								bat_val=${line##*:}
								set -- $bat_val
								bat_full=${1:-}
							fi
							;;
					esac
				done
				printf '%s %s' "$bat_charge" "$bat_full"
			})
			bat_charge=${bat_nums%% *}
			bat_full=${bat_nums#* }
			if [ -n "$bat_charge" ] && [ -n "$bat_full" ] && command -v awk >/dev/null 2>&1; then
				case "$bat_charge$bat_full" in
					*[!0-9.]*) ;;
					*)
						if [ "$bat_full" != "0" ] && [ "$bat_full" != "0.000" ]; then
							bat_capacity=$(awk -v c="$bat_charge" -v f="$bat_full" 'BEGIN { if (f > 0) printf "%d", (c * 100 / f) + 0.5 }' 2>/dev/null)
							case "$bat_capacity" in
								''|*[!0-9]*) ;;
								*)
									printf '%s%%' "$bat_capacity"
									return
									;;
							esac
						fi
						;;
				esac
			fi
		fi
	fi

	if command -v acpi >/dev/null 2>&1; then
		bat_acpi=$(acpi -b 2>/dev/null)
		if [ -n "$bat_acpi" ]; then
			bat_capacity=$(printf '%s\n' "$bat_acpi" | while IFS= read -r line; do
				case "$line" in
					*%*)
						bat_pct=${line%%%*}
						bat_pct=${bat_pct##* }
						bat_pct=${bat_pct##*,}
						printf '%s' "$bat_pct"
						break
						;;
				esac
			done)
			case "$bat_capacity" in
				''|*[!0-9]*) bat_capacity= ;;
			esac
			if [ -n "$bat_capacity" ]; then
				printf '%s%%' "$bat_capacity"
				return
			fi
		fi
	fi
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
	if [ -z "$ip_addrs" ] && command -v ifconfig >/dev/null 2>&1; then
		ifconfig_out=$(ifconfig 2>/dev/null)
		if [ -n "$ifconfig_out" ]; then
			ip_addrs=$(printf '%s\n' "$ifconfig_out" | while IFS= read -r line; do
				case "$line" in
					*"inet "*)
						ip_rest=${line#*inet }
						ip_addr=${ip_rest%% *}
						ip_addr=${ip_addr%%/*}
						case "$ip_addr" in
							''|127.*|::1)
								;;
							*)
								if [ -n "$ip_first" ]; then
									printf ' '
								fi
								ip_first=1
								printf '%s' "$ip_addr"
								;;
						esac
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
	elif command -v pkg_info >/dev/null 2>&1; then
		pkg_count=$(pkg_info 2>/dev/null | count_lines)
		pkg_mgr=pkg_info
	elif command -v pkgin >/dev/null 2>&1; then
		pkg_count=$(pkgin list 2>/dev/null | count_lines)
		pkg_mgr=pkgin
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
		temp_c=$(bsd_temp_info)
		if [ -n "$temp_c" ]; then
			printf '%s°C' "$temp_c"
		else
			printf 'Unknown'
		fi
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

	uname_s=$(uname -s 2>/dev/null || printf 'Linux')
	case "$uname_s" in
		FreeBSD|NetBSD|OpenBSD|DragonFly) is_bsd=1 ;;
		*) is_bsd=0 ;;
	esac
	os_pretty=$(get_os)
	distro_ids=$(get_distro_id)
	os_id=${distro_ids%% *}
	os_id_like=${distro_ids#* }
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
