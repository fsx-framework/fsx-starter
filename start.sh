#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Sets up FSX and starts the server. Put it in front of the server's start
# command:
#
#   exec bash fsx-starter/start.sh COMMAND [ARGUMENT]...
#
# The first start downloads the core and the scripts, checks them, writes the
# settings and approves the scripts. Every later start only looks whether
# something changed: a script switched on or off in fsx-scripts.txt, or a new
# version of this starter.
#
#   FSX_WORLD         folder of the world (fsx-world in the current folder)
#   FSX_SERVER_DATA   folder with server.cfg, when it is not found by itself
#
# Exit status: that of the server; 2 when FSX could not be set up.

set -u
shopt -s nullglob

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
ROOT=$PWD
CORE=$ROOT/fsx
WORLD=${FSX_WORLD:-$ROOT/fsx-world}
CONFIG=$WORLD/fsx.toml
CHOICES=$ROOT/fsx-scripts.txt
SCRIPTS=(target inventory characters appearance interiors hud) # in the order they start

say() { printf '[fsx] %s\n' "$*"; }
fail() {
    say "$*"
    exit 2
}

# shellcheck source=lib/packages.sh
. "$HERE/lib/packages.sh"
# shellcheck source=lib/server.sh
. "$HERE/lib/server.sh"

# Reads fsx-scripts.txt into ON. A script that a newer starter brings is
# written into the file as "no", so that nothing appears by surprise.
declare -A ON=()
choices() {
    local name value line number=0
    [ -f "$CHOICES" ] || cp "$HERE/fsx-scripts.txt" "$CHOICES" || fail "$CHOICES cannot be written"
    while IFS= read -r line || [ -n "$line" ]; do
        number=$((number + 1))
        line=${line%%#*}
        line=${line//[[:space:]]/}
        [ -n "$line" ] || continue
        name=${line%%=*}
        value=${line#*=}
        case ${value,,} in
            yes | no) ON[$name]=${value,,} ;;
            *) fail "fsx-scripts.txt, line $number: write \"$name = yes\" or \"$name = no\"" ;;
        esac
    done <"$CHOICES"
    for name in "${!ON[@]}"; do
        [[ " ${SCRIPTS[*]} appearance_pictures " == *" $name "* ]] || fail "fsx-scripts.txt: there is no script called \"$name\""
    done
    for name in "${SCRIPTS[@]}" appearance_pictures; do
        [ -n "${ON[$name]:-}" ] && continue
        say "new in fsx-scripts.txt: $name (off)"
        printf '\n%s = no\n' "$name" >>"$CHOICES"
        ON[$name]=no
    done
    [ "${ON[appearance]}" = yes ] || ON[appearance_pictures]=no
}

# The settings of the world: written once, then the owner's. Settings that are
# still the untouched example of the core are replaced.
config() {
    local example=$CORE/config/fsx.example.toml new=$WORLD/fsx.toml.new
    [ -d "$WORLD" ] || mkdir -m 700 "$WORLD" || fail "$WORLD cannot be written"
    if [ -f "$CONFIG" ]; then
        [ -f "$example" ] || return 0
        sed 's/^# \(resource_policy = \)/\1/' "$example" | cmp -s - "$CONFIG" || return 0
    fi
    cp "$HERE/fsx.toml" "$new" || fail "$WORLD cannot be written"
    if [ -d "$WORLD/credentials" ]; then
        old_world "$new"
        if ! "$CORE/bin/fsx-server" check --config "$new" >/dev/null 2>&1; then
            rm -f -- "$new"
            say "the settings of the world stay as they are. The items of the scripts are in fsx-starter/fsx.toml"
            return
        fi
    fi
    mv "$new" "$CONFIG" || fail "$CONFIG cannot be written"
    say "settings of the world written: $CONFIG"
}

# A world of the example keeps the size of its shop and every item it knows.
old_world() {
    sed -i '/^\[merchants\.pier\]/,/^$/{s/^slot_limit = .*/slot_limit = 4/;s/^mass_limit_g = .*/mass_limit_g = 5000/}' "$1"
    printf '\n[items.ammo_9mm]\nlabel = "9 mm rounds"\nmass_g = 10\nstack_limit = 50\n' >>"$1"
}

core_command() {
    local out
    out=$("$CORE/bin/fsx-server" "$@" --config "$CONFIG" 2>&1) && return
    printf '%s\n' "$out"
    return 1
}

# Approves what this starter installed, and nothing else. A script that is
# started without the access it asks for would only report errors.
approve() {
    local name empty only=()
    if ! grep -q '^resource_policy *=' "$CONFIG"; then
        say "resource_policy is off in fsx.toml, so the access of the scripts is yours to write there"
        return
    fi
    if [ ! -e "$WORLD/resources.approved.toml" ]; then # the core needs the file, also without scripts
        empty=$(mktemp -d) || fail "no temporary folder"
        core_command resources sync --resources "$empty" --apply || fail "the core cannot be set up, see the lines above"
        rmdir -- "$empty"
    fi
    for name in "${STARTED[@]}"; do
        grep -q "^\[resources\.$name\]" "$CONFIG" && continue # the owner wrote its access there
        grep -q '^fsx_\(grants\|requires\)' "$(home_of "$name")/$name/fxmanifest.lua" && only+=(--only "$name")
    done
    [ "${#only[@]}" -eq 0 ] && return
    core_command resources sync --resources "$RESOURCES" --apply "${only[@]}" ||
        fail "the scripts were not approved, see the lines above"
}

# A new world, with something to buy at the kiosk on the pier.
world() {
    [ -d "$WORLD/credentials" ] && return
    say "first start: creating the world"
    mkdir -p "$WORLD/data" "$WORLD/backups" || fail "$WORLD cannot be written"
    core_command provision || fail "the credentials were not created, see the lines above"
    core_command init || fail "the world was not created, see the lines above"
    core_command shop stock --merchant pier --item water --quantity 500 --reason "first stock" --operator starter ||
        say "the kiosk is empty, see the lines above"
}

[ "$#" -gt 0 ] || fail "the start command of the server is missing after start.sh"
command -v curl >/dev/null && command -v unzip >/dev/null || fail "this server has no curl or no unzip"

if ! find_server "$@"; then
    say "FSX is set up once the server exists: finish the setup in txAdmin, then restart the server in the panel"
    exec "$@"
fi
choices
already_there
config
install_all
approve
world
write_cfg
[ "$TXADMIN" -eq 1 ] || [[ " $* " == *" onesync "* ]] || set -- "$@" +set onesync on

say "ready: ${STARTED[*]}"
exec bash "$CORE/supervisor/linux/fsx-container.sh" "$@"
