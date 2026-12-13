#!/usr/bin/env bash
cd "$(dirname "$0")"
source ./script/setup.sh

rebuild=1
prefix="$HOME/.local"
while test $# -gt 0; do
    case $1 in
        --dont-rebuild) rebuild=0; shift ;;
        --prefix) prefix="$2"; shift 2 ;;
        *) echo "Unknown option $1" > /dev/stderr; exit 1 ;;
    esac
done

if test $rebuild == 1; then
    ./build-release.sh
fi

dists=(.release/AeroSpace-v*/)
if test ${#dists[@]} != 1 || ! test -d "${dists[0]}AeroSpace.app"; then
    echo "Can't find a single release build in .release. Run ./build-release.sh" > /dev/stderr
    exit 1
fi
dist="${dists[0]}"

# The running app is replaced only after the build has succeeded, so a failed build never leaves the machine without AeroSpace
rm -rf /Applications/AeroSpace.app.new
ditto "${dist}AeroSpace.app" /Applications/AeroSpace.app.new
pkill -x AeroSpace || true
# AeroSpace restores windows on SIGTERM. 'open' would only activate the old instance if it were still alive
for _ in {1..100}; do
    pgrep -x AeroSpace > /dev/null || break
    sleep 0.1
done
rm -rf /Applications/AeroSpace.app.old
if test -e /Applications/AeroSpace.app; then mv /Applications/AeroSpace.app /Applications/AeroSpace.app.old; fi
mv /Applications/AeroSpace.app.new /Applications/AeroSpace.app
rm -rf /Applications/AeroSpace.app.old

mkdir -p \
    "$prefix/bin" \
    "$prefix/share/man/man1" \
    "$prefix/share/zsh/site-functions" \
    "$prefix/share/fish/vendor_completions.d" \
    "$prefix/share/bash-completion/completions"
cp "${dist}bin/aerospace" "$prefix/bin/aerospace"
cp "${dist}manpage/"*.1 "$prefix/share/man/man1"
cp "${dist}shell-completion/zsh/_aerospace" "$prefix/share/zsh/site-functions/_aerospace"
cp "${dist}shell-completion/fish/aerospace.fish" "$prefix/share/fish/vendor_completions.d/aerospace.fish"
cp "${dist}shell-completion/bash/aerospace" "$prefix/share/bash-completion/completions/aerospace"

open /Applications/AeroSpace.app

echo
echo "Installed /Applications/AeroSpace.app and $prefix/bin/aerospace"
