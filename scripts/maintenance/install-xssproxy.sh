#!/usr/bin/env bash
# Rebuild a user-local X11 portal backend, from the pinned revision or a local checkout.
set -euo pipefail
if (( EUID == 0 || $# > 1 )); then
    echo "Run as a normal user: $0 [source-directory]" >&2
    exit 2
fi
revision=b1ad139652283fa17ed41d35e6fde3cb27c3b20f
base="https://raw.githubusercontent.com/vincentbernat/xssproxy/$revision"
dest="$HOME/.local/lib/xssproxy"
umask 077
mkdir -p "$dest"
build=$(mktemp -d "$dest/.build-XXXXXXXX")
trap 'rm -rf -- "$build"' EXIT
for name in xssproxy.c LICENSE.txt; do
    if (( $# )); then
        cp -- "$1/$name" "$build/$name"
    else
        curl --proto '=https' --max-time 45 --fail --silent --show-error "$base/$name" -o "$build/$name"
    fi
done
cd "$build"
sha256sum --strict --check <<'SHA'
184d3bd27747d4314cab0125af3a897d3f6b3ce505bb2c589c16d8281a218e85  xssproxy.c
e91960e4da693d836685672379b9c6ae8dc4df8b3db756c4410f9c42bf6c192a  LICENSE.txt
SHA
flags=$(pkg-config --cflags --libs glib-2.0 x11 xscrnsaver dbus-1)
read -r -a args <<< "$flags"
cc -std=c11 -Wall -O2 -fstack-protector-strong -D_FORTIFY_SOURCE=3 -fPIE -pie \
    -Wl,-z,now,-z,relro xssproxy.c -o xssproxy "${args[@]}"
./xssproxy --version
mv -fT LICENSE.txt "$dest/LICENSE.txt"
mv -fT xssproxy "$dest/xssproxy"
