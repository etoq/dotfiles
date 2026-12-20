#!/usr/bin/env bash
# Only uncomment an existing, unambiguous Arch section. Preserve mirror settings.
set -euo pipefail
render() {
    awk '
        /^#[[:space:]]*\[multilib\][[:space:]]*$/ {
            if (++sections > 1) exit 1
            print "[multilib]"; want=1; next
        }
        want && /^#[[:space:]]*(Include|Server)[[:space:]]*=/ {
            sub(/^#[[:space:]]*/, ""); found=1; want=0
        }
        want && !/^[[:space:]]*$/ { exit 1 }
        { print }
        END { if (!found || want) exit 1 }
    '
}
if [[ ${1:-} == --render ]]; then render; exit; fi
[[ $EUID == 0 && $# == 0 ]] || exit 1
if pacman-conf --repo-list | grep -x multilib >/dev/null; then exit 0; fi
conf=/etc/pacman.conf
[[ -f $conf && ! -L $conf ]] || exit 1
tmp=$(mktemp /etc/.pacman.XXXXXXXX)
trap 'rm -f -- "$tmp"' EXIT
if ! render <"$conf" >"$tmp"; then
    echo "Секция multilib нестандартная. Включи её вручную в /etc/pacman.conf." >&2
    exit 1
fi
pacman-conf --config "$tmp" --repo-list | grep -x multilib >/dev/null
backup=$(mktemp /etc/pacman.conf.before-multilib.XXXXXXXX)
cp -p -- "$conf" "$backup"
echo "Исходный pacman.conf сохранён в $backup"
chmod --reference="$conf" "$tmp"
mv -f -- "$tmp" "$conf"
