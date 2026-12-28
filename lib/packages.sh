# shellcheck shell=bash
# SPDX-License-Identifier: Apache-2.0
# Downloads, checks and installs the core and the scripts of versions.txt.
#
# STATE keeps the checksums of every installed file. With them an update tells
# the owner's changes from ours, and keeps them.

STATE=''
FIRST=0     # 1 until the core is there: then every download has to work
STARTED=()  # resources to start, in this order
ADDED=()    # resources that were not here before

# Sets VERSION, SUM and URL of a line in versions.txt.
entry() {
    local name
    while read -r name VERSION SUM URL; do
        [ "$name" = "$1" ] && return
    done <"$HERE/versions.txt"
    fail "versions.txt has no line for $1"
}

home_of() {
    case $1 in
        fsx_core | fsx_lib) printf '%s' "$RESOURCES/[fsx]" ;;
        *) printf '%s' "$RESOURCES/[fsx-modules]" ;;
    esac
}

# The installed version of a resource, or nothing.
installed() {
    local first=''
    [ -d "$(home_of "$1")/$1" ] && [ -f "$STATE/$1.sum" ] && read -r first <"$STATE/$1.sum"
    printf '%s' "${first#\# }"
}

# True when version $1 is the same as $2 or newer.
at_least() { [ -n "$1" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]; }

matches() { [ "$(sha256sum <"$1")" = "$SUM  -" ]; }

# Leaves the checked archive of URL in FILE. An archive that was uploaded into
# "downloads" by hand is taken when it is the right one.
fetch() {
    FILE=$HERE/downloads/${URL##*/}
    mkdir -p "$HERE/downloads" || return 1
    if [ -f "$FILE" ]; then
        matches "$FILE" && return
        say "$FILE is not the right file and is downloaded again"
    fi
    curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error --retry 3 \
        --connect-timeout 20 --speed-limit 1000 --speed-time 60 --output "$FILE.part" "$URL" || return 1
    if ! matches "$FILE.part"; then
        rm -f -- "$FILE.part"
        say "${URL##*/} arrived damaged: its checksum is wrong"
        return 1
    fi
    mv "$FILE.part" "$FILE"
}

# Unpacks a line of versions.txt. TOP is the folder in it.
unpack() {
    local tops
    say "downloading $1 $VERSION"
    fetch || return 1
    rm -rf -- "${STATE:?}/new"
    mkdir -p "$STATE/new" || return 1
    case $FILE in
        *.zip) unzip -qo "$FILE" -d "$STATE/new" ;;
        *) tar -xzf "$FILE" -C "$STATE/new" ;;
    esac || {
        say "${FILE##*/} could not be unpacked. Is the disk full?"
        return 1
    }
    tops=("$STATE/new"/*/)
    TOP=${tops[0]%/}
    rm -f -- "$FILE"
}

no_download() { fail "$1 could not be downloaded, see the line above. Without internet, upload $URL into fsx-starter/downloads"; }

core_release() {
    local have=''
    [ -f "$CORE/MANIFEST.json" ] && have=$(json_text version "$CORE/MANIFEST.json")
    [ -n "$have" ] || FIRST=1
    entry core
    at_least "$have" "$VERSION" && return
    [ -z "$have" ] && [ -e "$CORE" ] && fail "the folder $CORE is not the core. Rename it, then start again"
    if ! unpack core; then
        [ "$FIRST" -eq 0 ] || no_download "The core"
        say "the core stays on $have"
        return
    fi
    rm -rf -- "${STATE:?}/core.old"
    [ ! -e "$CORE" ] || mv "$CORE" "$STATE/core.old" || fail "$CORE cannot be replaced"
    mv "$TOP" "$CORE" || fail "$CORE cannot be written"
    rm -rf -- "${STATE:?}/core.old"
}

sums_of() { (cd "$1" && find . -type f -print0 | xargs -0 -r sha256sum); }

# Reads checksum lines into the array that $1 names.
read_sums() {
    local -n into=$1
    local line
    while IFS= read -r line; do
        [[ $line == \#* ]] || into[${line#*  }]=${line%% *}
    done
}

take_over() {
    mkdir -p "$(dirname "$2/$3")" && { cp -lf "$1/$3" "$2/$3" 2>/dev/null || cp -f "$1/$3" "$2/$3"; } ||
        fail "$2/$3 cannot be written"
}

# Before an update: carries the owner's own files and changes over to the new
# version. A file that both sides changed is put aside and named.
keep_changes() {
    local name=$1 here=$2 next=$3 file sum aside
    local -A was=() new=() now=()
    aside=$STATE/changed/$name-$(installed "$name")
    [ -f "$STATE/$name.sum" ] && read_sums was <"$STATE/$name.sum"
    read_sums new < <(sums_of "$next")
    read_sums now < <(sums_of "$here")
    for file in "${!now[@]}"; do
        sum=${now[$file]}
        [ "$sum" = "${new[$file]:-}" ] && continue
        [ "$sum" = "${was[$file]:-}" ] && continue
        if [ -z "${new[$file]:-}" ] || [ "${new[$file]}" = "${was[$file]:-}" ]; then
            take_over "$here" "$next" "$file"
        else
            take_over "$here" "$aside" "$file"
            say "you changed ${file#./} of $name, and so did the new version. Yours is in ${aside#"$ROOT"/}: make your change again"
        fi
    done
}

# Puts the resource folder $2 in place as version $3 of resource $1.
put() {
    local name=$1 source=$2 version=$3 home target old=$STATE/$1.old
    home=$(home_of "$name")
    target=$home/$name
    mkdir -p "$home" && { printf '# %s\n' "$version" && sums_of "$source"; } >"$STATE/$name.sum.new" ||
        fail "$home cannot be written"
    if [ -d "$target" ]; then
        keep_changes "$name" "$target" "$source"
        rm -rf -- "$old"
        mv "$target" "$old" || fail "$target cannot be replaced"
    else
        ADDED+=("$name")
    fi
    mv "$source" "$target" && mv "$STATE/$name.sum.new" "$STATE/$name.sum" || fail "$target cannot be written"
    rm -rf -- "$old"
}

# A resource that comes with the core.
part_of_core() {
    local version
    version=$(json_text version "$CORE/MANIFEST.json")
    if [ "$(installed "$1")" != "$version" ]; then
        rm -rf -- "${STATE:?}/new"
        mkdir -p "$STATE/new" && cp -r "$CORE/resources/$2$1" "$STATE/new/$1" || fail "$STATE cannot be written"
        put "$1" "$STATE/new/$1" "$version"
    fi
    STARTED+=("$1")
}

script() {
    local name=fsx_$1 have
    entry "$1"
    have=$(installed "$name")
    if ! at_least "$have" "$VERSION"; then
        if unpack "$1"; then
            put "$name" "$TOP/$name" "$VERSION"
        elif [ "$FIRST" -eq 1 ]; then
            no_download "$name"
        elif [ -n "$have" ]; then
            say "$name stays on $have"
        else
            say "$name is left out this time"
            return
        fi
    fi
    STARTED+=("$name")
}

# Pictures for the clothing shops, a download of their own.
pictures() {
    local folder have=''
    folder=$(home_of fsx_appearance)/fsx_appearance/pictures
    [ "${ON[appearance_pictures]}" = yes ] && [ -d "$folder" ] || return 0
    entry appearance_pictures
    [ -f "$STATE/appearance_pictures" ] && have=$(<"$STATE/appearance_pictures")
    [ "$have" = "$VERSION" ] && [ -n "$(find "$folder" -name '*.webp' -print -quit)" ] && return
    if ! unpack appearance_pictures; then
        say "the clothing shops have no pictures for now"
        return
    fi
    cp -rf "$TOP/fsx_appearance/pictures/." "$folder/" || fail "$folder cannot be written"
    printf '%s\n' "$VERSION" >"$STATE/appearance_pictures"
}

# An update that was cut off left the old folder aside: put it back first.
finish_cut_off() {
    local old name target
    for old in "$STATE"/fsx_*.old; do
        name=${old##*/}
        name=${name%.old}
        target=$(home_of "$name")/$name
        if [ -d "$target" ]; then rm -rf -- "$old"; else mv "$old" "$target" || fail "$target cannot be written"; fi
    done
}

install_all() {
    local name
    finish_cut_off
    core_release
    part_of_core fsx_core ''
    script lib
    for name in "${SCRIPTS[@]}"; do
        if [ "${ON[$name]}" = yes ]; then
            script "$name"
        elif [ "$name" = characters ]; then
            part_of_core fsx_selector '[fsx_examples]/' # players need some way to choose a character
        fi
    done
    pictures
    rm -rf -- "${STATE:?}/new"
}

# The settings file of a resource, without the lines that explain the file.
settings_of() {
    local example
    example=$(home_of "$1")/$1/settings.example.cfg
    [ -f "$example" ] || return 0
    grep -q "fsx:$1:" "$DATA/settings.cfg" && return
    printf '\n\n# ======== %s ========\n' "$1"
    sed '1,/^$/d' "$example"
}
