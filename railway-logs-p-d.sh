#!/usr/bin/env bash
#
# Every log the live servers on Railway have written, brought down to this
# machine as one zip and then taken off the servers: what each service keeps
# under /data/logs on its volume (see Documents/FutureWork/Deploy.md), fetched
# through `railway ssh`. Pull, then delete, which is what the name says.
#
#     ./railway-logs-p-d.sh                     the api's and the chat's, all of them
#     ./railway-logs-p-d.sh --days 7            only the files written to in the
#                                               last 7 days
#     ./railway-logs-p-d.sh api                 one service's (or name several)
#     ./railway-logs-p-d.sh --out D:/backups    somewhere other than Downloads
#     ./railway-logs-p-d.sh --keep              bring them down and leave them there
#
# What is deleted is exactly what came down and no more: the list is read off
# the files unpacked on this machine, not off the server, so a file the server
# wrote while the transfer was running is not among them and is left alone. It
# runs only after the zip has been made and checked, and only for a service
# that came down whole: a service that failed keeps everything it has.
#
# Nothing is deleted anywhere but under /data/logs, and the empty folders left
# behind go with the files.
#
# The zip lands in your Downloads folder (the folder this was run from where
# there is none), named for the moment it was made, with a folder for each
# service inside it:
#
#     shadowruler-logs-2026-11-22_153000.zip
#         api/logs/2026-11-22/api.log, db.log    the game API's, by UTC day
#         api/logs/mail/                         letters never sent
#         chat/logs/2026-11-22/api.log, db.log   the chat's
#         chat/logs/rooms/2026-11-22/            every room's messages
#
# It holds players' own data: emails, whole requests, private messages. Keep
# it to yourself, and delete it when you are done with it; the servers delete
# theirs after Logs__KeepDays, which is what the privacy policy promises, and
# this takes them off sooner.
#
# The zip is the only copy once this has run. Put it somewhere it will be kept
# before you need it.
#
# Needs the Railway CLI, signed in and linked to the project from this folder
# (`railway login`, `railway link`; Deploy.md's step 1), and an SSH key
# Railway knows, which the first `railway ssh` you run by hand sets up. Each
# service is packed on the server, sent down as text so nothing on the way can
# spoil it, checked complete, and unpacked here before the lot is zipped.
#
# Runs from anywhere: the CLI is asked from this file's folder, the sandbox's
# root, which is where Deploy.md links it. Plain bash 3.2 and up, so the bash a
# Mac comes with will do, as will Git Bash on Windows, where Windows' own
# tar.exe makes the zip.

set -euo pipefail
START=$(pwd)
cd "$(dirname "${BASH_SOURCE[0]}")"

if [[ -t 1 ]]; then
    CYAN=$'\e[36m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; RED=$'\e[31m'; GREY=$'\e[90m'; OFF=$'\e[0m'
else
    CYAN=""; GREEN=""; YELLOW=""; RED=""; GREY=""; OFF=""
fi

say()   { printf '%s\n' "$*"; }
title() { printf '\n%s%s%s\n' "$CYAN" "$*" "$OFF"; }
# A name, then what became of it in a colour.
state() { printf '  %-6s %s%s%s\n' "$1" "$3" "$2" "$OFF"; }
die()   { printf '\n%s%s%s\n' "$RED" "$*" "$OFF" >&2; exit 1; }

# The comment at the top of this file, which is the help.
usage() {
    awk 'NR >= 3 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
}

# ── what was asked ────────────────────────────────────────────────────────

DAYS=""
OUT=""
SERVICES=""
# Deleting is what this script is for, so it is what it does unless told not to.
KEEP=no
while [[ $# -gt 0 ]]; do
    case $1 in
        --keep)          KEEP=yes; shift ;;
        --days)          [[ $# -ge 2 ]] || die "--days wants a number of days."; DAYS=$2; shift 2 ;;
        --days=*)        DAYS=${1#*=}; shift ;;
        --out)           [[ $# -ge 2 ]] || die "--out wants a folder."; OUT=$2; shift 2 ;;
        --out=*)         OUT=${1#*=}; shift ;;
        -h|--help|help)  usage; exit 0 ;;
        -*)              usage; die "No option called $1." ;;
        *)               SERVICES="$SERVICES $1"; shift ;;
    esac
done
SERVICES=${SERVICES:-api chat}
if [[ -n "$DAYS" && ! "$DAYS" =~ ^[1-9][0-9]*$ ]]; then
    die "--days is a whole number of days, 1 or more, not \"$DAYS\"."
fi

# Where the zip goes: --out, taken from where this was run; else Downloads.
if [[ -n "$OUT" ]]; then
    [[ "$OUT" = /* || "$OUT" =~ ^[A-Za-z]: ]] || OUT="$START/$OUT"
elif [[ -d "$HOME/Downloads" ]]; then
    OUT="$HOME/Downloads"
else
    OUT=$START
fi
mkdir -p "$OUT" || die "Cannot make the folder $OUT."

# ── what runs on the server ───────────────────────────────────────────────
#
# Packed with tar and gzip and sent as base64 between two marks, so that any
# line the connection itself prints is left out, and a transfer cut short
# shows as the end mark missing. A log being written while it is read is
# packed as far as it had got, which is what tar's status 1 means; only 2 and
# up are failures. The size first, on the error stream, which comes straight
# to this terminal.
REMOTE=$(cat <<'EOF'
set -euo pipefail
cd /data 2>/dev/null || { echo "  There is no /data here: is the volume mounted at /data?" >&2; exit 3; }
[ -d logs ] || { echo "  There is no /data/logs here yet." >&2; exit 3; }
echo "  $(du -sh logs | cut -f1) of logs on the volume" >&2
days=@DAYS@
pack() {
    if [ -n "$days" ]; then
        find logs -type f -mtime "-$days" -print0 | tar --null --warning=no-file-changed -czf - -T -
    else
        tar --warning=no-file-changed -czf - logs
    fi
}
printf '%s\n' '-----BEGIN LOGS-----'
{ pack || [ $? -eq 1 ]; } | base64
printf '%s\n' '-----END LOGS-----'
EOF
)
REMOTE=${REMOTE//@DAYS@/$DAYS}

# ── railway ───────────────────────────────────────────────────────────────

command -v railway >/dev/null 2>&1 \
    || die "The Railway CLI is not installed (no railway command). npm install -g @railway/cli, then railway login and railway link here."
railway status >/dev/null 2>&1 \
    || die "The Railway CLI is not signed in, or this folder is not linked to the project. Run railway login, then railway link, here: $(pwd)"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/railway-logs.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
mkdir -p "$STAGE"

# One service's logs, into $STAGE/<service>. Says how it went either way.
fetch() {
    local svc=$1 raw="$WORK/$svc.raw" text="$WORK/$svc.txt" packed="$WORK/$svc.tar.gz" files
    title "$svc"
    say "  ${GREY}Packing its /data/logs and bringing it down; a big one takes a while.${OFF}"

    # No path rewriting on Git Bash: the script is for the server's shell, and
    # the /data in it is the server's.
    if ! MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' \
            railway ssh --service "$svc" -- bash -c "$REMOTE" >"$raw"; then
        state "$svc" "railway ssh failed (what it said is above)" "$RED"
        return 1
    fi

    tr -d '\r' <"$raw" >"$text"
    if ! grep -qx -- '-----END LOGS-----' "$text"; then
        state "$svc" "it stopped part way: the end mark never came" "$RED"
        return 1
    fi
    if ! awk '/^-----END LOGS-----$/ { f = 0 } f { print } /^-----BEGIN LOGS-----$/ { f = 1 }' "$text" \
            | base64 --decode >"$packed"; then
        state "$svc" "what came down is not the archive that was sent" "$RED"
        return 1
    fi

    mkdir -p "$STAGE/$svc"
    if ! tar -xzf "$packed" -C "$STAGE/$svc"; then
        state "$svc" "the archive would not unpack" "$RED"
        return 1
    fi
    files=$(find "$STAGE/$svc" -type f | wc -l | tr -d ' ')
    if [[ "$files" == 0 ]]; then
        state "$svc" "no files${DAYS:+ written to in the last $DAYS days}" "$YELLOW"
    else
        state "$svc" "$files files, $(du -h "$packed" | cut -f1) packed" "$GREEN"
    fi
}

# The zip from $STAGE's service folders: with zip where it is installed, with
# Windows' own tar.exe on Git Bash, or with Python's zipfile.
make_zip() {
    local zip=$1; shift
    if command -v zip >/dev/null 2>&1; then
        (cd "$STAGE" && zip -qr "$zip" "$@") && return 0
    fi
    if command -v cygpath >/dev/null 2>&1; then
        local wintar
        wintar="$(cygpath -S 2>/dev/null)/tar.exe"
        if [[ -x "$wintar" ]]; then
            MSYS_NO_PATHCONV=1 "$wintar" -a -c -f "$(cygpath -w "$zip")" -C "$(cygpath -w "$STAGE")" "$@" && return 0
        fi
    fi
    local py
    for py in python3 python; do
        if command -v "$py" >/dev/null 2>&1 && "$py" -c 'import zipfile' >/dev/null 2>&1; then
            (cd "$STAGE" && "$py" -m zipfile -c "$zip" "$@") && return 0
        fi
    done
    return 1
}

# ── taking them off the server ────────────────────────────────────────────
#
# What is removed is read off what was unpacked here, not off the server: the
# paths under $STAGE/<service> are the paths under /data on it, so the list is
# exactly the files that are now on this machine. A file the server wrote while
# the transfer was running is not in it and is not touched.
#
# The list goes down as a here-document rather than as arguments, so a long one
# is not a command line too long to run, and each name is checked to be under
# logs/ before anything happens to it: this is a production volume, and the
# only thing on it this script has any business removing is what it has just
# taken a copy of.
sweep() {
    local svc=$1 list count script lines f quoted
    list=$(cd "$STAGE/$svc" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
    count=$(printf '%s' "$list" | grep -c . || true)
    if [[ "$count" == 0 ]]; then
        state "$svc" "nothing of its came down, so nothing to take off" "$YELLOW"
        return 0
    fi

    # One `take` a file rather than the list fed to a loop on the far side.
    # A here-document inside a here-document is more than bash 3.2's parser
    # will take, and the bash a Mac comes with is 3.2, which this script is
    # written for. Each name is quoted, and a quote inside one is escaped,
    # though a log has never had one in it.
    lines=""
    while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        quoted=${f//\'/\'\\\'\'}
        lines="$lines
take '$quoted'"
    done <<< "$list"

    script=$(cat <<'EOF'
set -uo pipefail
cd /data 2>/dev/null || { echo "  There is no /data here." >&2; exit 3; }
gone=0
missing=0
# Under logs/ and nowhere else, and nothing climbing out of it: this is a
# production volume, and the only thing on it this has any business removing is
# what has just been copied off it.
take() {
    f=$1
    # The patterns are written with their opening bracket, which POSIX allows
    # and bash 3.2 needs here: it finds the end of a $( ) by counting brackets
    # and a lone ) in a case pattern ends it early, heredoc or no heredoc.
    case "$f" in
        (logs/*) ;;
        (*) return 0 ;;
    esac
    case "$f" in
        (*..*) return 0 ;;
    esac
    if [ -f "$f" ]; then
        rm -f -- "$f"
        gone=$((gone + 1))
    else
        missing=$((missing + 1))
    fi
}
EOF
)

    local tail_part
    tail_part=$(cat <<'EOF'
# The folders the files sat in, where nothing is left in them. logs itself
# stays: the service writes into it the moment it has anything to say.
find logs -mindepth 1 -type d -empty -delete 2>/dev/null || true
printf '  %s removed, %s already gone; %s left on the volume\n' \
    "$gone" "$missing" "$(du -sh logs 2>/dev/null | cut -f1 || echo 0)" >&2
EOF
)
    script="$script$lines
$tail_part"

    if ! MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' \
            railway ssh --service "$svc" -- bash -c "$script" >/dev/null; then
        state "$svc" "could not be cleared (what it said is above); its logs are still there" "$RED"
        return 1
    fi
    state "$svc" "$count files taken off the volume" "$GREEN"
}

# ── the lot ───────────────────────────────────────────────────────────────

title "Logs from Railway${DAYS:+, the last $DAYS days}"
GOT=""
FAILED=""
for svc in $SERVICES; do
    if fetch "$svc"; then
        GOT="$GOT $svc"
    else
        FAILED="$FAILED $svc"
    fi
done

[[ -n "$GOT" ]] || die "Nothing came down, so there is no zip."

ZIP="$OUT/shadowruler-logs-$(date +%Y-%m-%d_%H%M%S)${DAYS:+-last${DAYS}d}.zip"
title "Zipping"
# shellcheck disable=SC2086 # the service names, one word each
if ! make_zip "$ZIP" $GOT; then
    rm -f "$ZIP"
    die "Could not make a zip: there is no zip command, no Windows tar.exe and no Python here."
fi

SHOWN=$ZIP
command -v cygpath >/dev/null 2>&1 && SHOWN=$(cygpath -w "$ZIP")
state "zip" "$SHOWN ($(du -h "$ZIP" | cut -f1))" "$GREEN"

# ── and off the servers ───────────────────────────────────────────────────
#
# Only now, and only for what came down whole. The zip is made and checked
# before a single file is removed, so there is never a moment when the logs
# are neither here nor there; a service that failed is not swept, and keeps
# everything it has until it has been fetched.
SWEPT=""
UNSWEPT=""
if [[ "$KEEP" == yes ]]; then
    say ""
    say "  ${GREY}--keep: the servers keep their copies.${OFF}"
else
    title "Clearing the volumes"
    for svc in $GOT; do
        if sweep "$svc"; then
            SWEPT="$SWEPT $svc"
        else
            UNSWEPT="$UNSWEPT $svc"
        fi
    done
fi

say ""
say "  ${GREY}Players' own data is in it: keep it to yourself, and delete it when you are done.${OFF}"
if [[ "$KEEP" != yes && -n "$SWEPT" ]]; then
    say "  ${YELLOW}The zip is the only copy of$SWEPT's logs now. Put it somewhere it will be kept.${OFF}"
fi
if [[ -n "$UNSWEPT" ]]; then
    say "  ${YELLOW}Still on the volume:$UNSWEPT. The zip has them; the server was not cleared.${OFF}"
fi

if [[ -n "$FAILED" ]]; then
    set -- $FAILED
    die "Not every service came down:$FAILED. The zip has the rest, and nothing was deleted for them. ./railway-logs-p-d.sh $1 tries that one again."
fi
