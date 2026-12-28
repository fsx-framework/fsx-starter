# shellcheck shell=bash
# SPDX-License-Identifier: Apache-2.0
# Finds the folder of the server and writes what belongs in it.

DATA='' RESOURCES='' SERVER_CFG='' TXADMIN=0

json_text() { sed -nE "s/.*\"$1\" *: *\"([^\"]+)\".*/\1/p" "$2" | head -n 1; }

# Sets DATA (with server.cfg and resources) and SERVER_CFG. A command with
# "+exec FILE" runs without txAdmin; else txAdmin's profile names the folder.
find_server() {
    local previous='' word profile=default file
    for word in "$@"; do
        [ "$previous" = +exec ] && SERVER_CFG=$word
        [ "$previous" = serverProfile ] && profile=$word
        previous=$word
    done
    if [ -z "$SERVER_CFG" ]; then
        TXADMIN=1
        file=${TXHOST_DATA_PATH:-$ROOT/txData}/$profile/config.json
        if [ -f "$file" ]; then
            DATA=$(json_text dataPath "$file")
            SERVER_CFG=$(json_text cfgPath "$file")
        fi
        DATA=${FSX_SERVER_DATA:-$DATA}
        [ -n "$DATA" ] || return 1
        [[ $DATA == /* ]] || DATA=$ROOT/$DATA
        SERVER_CFG=${SERVER_CFG:-server.cfg}
        [[ $SERVER_CFG == /* ]] || SERVER_CFG=$DATA/$SERVER_CFG
        [ -f "$SERVER_CFG" ] || return 1
    else
        [[ $SERVER_CFG == /* ]] || SERVER_CFG=$ROOT/$SERVER_CFG
        [ -f "$SERVER_CFG" ] || fail "$SERVER_CFG does not exist"
        DATA=${FSX_SERVER_DATA:-$(dirname "$SERVER_CFG")}
    fi
    DATA=${DATA%/}
    RESOURCES=$DATA/resources
    STATE=$DATA/fsx-installed
    mkdir -p "$RESOURCES" "$STATE" || fail "$DATA cannot be written"
}

# FSX that was put in by hand would run twice.
already_there() {
    local name path found=() lines
    for name in fsx_core fsx_lib fsx_selector "${SCRIPTS[@]/#/fsx_}"; do
        while IFS= read -r path; do
            [ "$path" = "$(home_of "$name")/$name" ] || found+=("${path#"$ROOT"/}")
        done < <(find "$RESOURCES" -type d -name "$name" -prune)
    done
    lines=$(tr -d '\r' <"$SERVER_CFG" | grep -nE '^[[:space:]]*((ensure|start)[[:space:]]+fsx_(core|lib|text|selector|characters|appearance|inventory|target|hud|interiors)|exec[[:space:]].*/adapter\.cfg)([[:space:]"#]|$)')
    [ "${#found[@]}" -eq 0 ] && [ -z "$lines" ] && return
    say "FSX was put into this server by hand before. The starter brings its own copy, so please:"
    [ "${#found[@]}" -eq 0 ] || printf '[fsx]   move out of resources: %s\n' "${found[@]}"
    [ -z "$lines" ] || printf '[fsx]   delete in server.cfg, line %s\n' "${lines//$'\n'/$'\n[fsx]   delete in server.cfg, line '}"
    fail "then start the server again. Your players and settings in fsx-world stay"
}

# fsx.cfg is written at every start. settings.cfg gets the settings of a script
# when it is installed, every line switched off, and is the owner's.
write_cfg() {
    local profile name command
    profile=$(sed -nE 's/^credential_profile *= *"([^"]+)".*/\1/p' "$CONFIG")
    [ -e "$DATA/settings.cfg" ] || printf '%s\n' \
        '# Settings of the FSX scripts. Take the "# " in front of a line away, change the' \
        '# value and restart the server, or type "exec settings.cfg" in its console.' >"$DATA/settings.cfg" ||
        fail "$DATA/settings.cfg cannot be written"
    for name in "${ADDED[@]}"; do
        settings_of "$name" >>"$DATA/settings.cfg"
    done
    {
        printf '%s\n' '# Written by the FSX starter at every start. Your settings belong in settings.cfg,' \
            '# the choice of scripts in fsx-scripts.txt, everything else in server.cfg.' '' \
            "exec \"$WORLD/credentials/$profile/adapter/adapter.cfg\"" '' \
            '# fsx_core gives players their group, job and staff rights.' \
            'add_ace resource.fsx_core command.add_principal allow' \
            'add_ace resource.fsx_core command.remove_principal allow' '' \
            '# Commands of the scripts for your admins.'
        for command in charadmin clothingpictures hudcfg pedmenu zone; do
            printf 'add_ace group.admin command.%s allow\n' "$command"
        done
        printf '%s\n' '' 'exec settings.cfg' 'set fsx_presentation fsx_lib' ''
        printf 'ensure %s\n' "${STARTED[@]}"
    } >"$DATA/fsx.cfg.new" && mv "$DATA/fsx.cfg.new" "$DATA/fsx.cfg" || fail "$DATA/fsx.cfg cannot be written"
    add_line
}

# One line at the end of server.cfg, once, with a copy of the file before it.
add_line() {
    if grep -qE '^[[:space:]]*exec[[:space:]]+"?([^"#]*/)?fsx\.cfg' "$SERVER_CFG"; then return; fi
    if grep -qE '^[[:space:]]*#.*exec[[:space:]]+"?([^"#]*/)?fsx\.cfg' "$SERVER_CFG"; then
        say "FSX does not start: the line \"exec fsx.cfg\" is switched off in server.cfg"
        return
    fi
    cp "$SERVER_CFG" "$STATE/server.cfg.before" || fail "$STATE cannot be written"
    printf '\n\n# FSX: the core and its scripts. Start your own FSX scripts below this line.\nexec fsx.cfg\n' >>"$SERVER_CFG" ||
        fail "$SERVER_CFG cannot be written"
    say "added the line \"exec fsx.cfg\" to server.cfg"
}
