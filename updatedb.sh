#!/usr/bin/env bash
#
# One SQL file run on one database of the live Postgres on Railway, from this
# machine, with psql: a table change, a fix to some rows, the map.
#
#     ./updatedb.sh <database> <file.sql>
#
#     ./updatedb.sh game_0 DBScripts/temp/game20261122.sql
#     ./updatedb.sh game_0 /d/src/SRSandBox/DBScripts/game/GenerateServer.sql
#     ./updatedb.sh main "D:\src\SRSandBox\DBScripts\main\fix.sql"
#
# The databases on it: main (the accounts), game_0 (the world), chat_0 (the
# chat). Any other name there is takes the same way.
#
# Options, before or after the two:
#
#     --yes              run it without asking first
#     --no-transaction   one statement at a time, for a file that cannot run
#                        inside a transaction (CREATE DATABASE, VACUUM, CREATE
#                        INDEX CONCURRENTLY) or that commits on its own
#     --service NAME     the Postgres service's name on Railway, if it is not
#                        Postgres
#     --url URL          a connection URL to use instead of asking Railway;
#                        any database at its end is replaced by <database>
#
# How it runs the file:
#
#   - In one transaction, and stopping at the first error, so it is all or
#     nothing: a failure leaves the database as it was, and the file can be
#     fixed and run again. --no-transaction stops at the first error still,
#     but keeps what ran before it.
#   - With any byte-order mark at its start taken off: psql does not skip one,
#     and left on it fails the first statement. The scripts here are saved
#     with one (GenerateServer.sql is).
#   - Read as UTF-8, whatever the console's code page.
#   - Asked about first, saying which file, which database and which server.
#
# Where the server is: Postgres's DATABASE_PUBLIC_URL, read with the Railway
# CLI, signed in and linked to the project from this folder (`railway login`,
# `railway link`; Deploy.md's step 1). Without public networking on Postgres
# there is none: turn it on under Settings → Networking, run this, and turn it
# off again. The password is never printed.
#
# Needs psql: on the PATH, or PostgreSQL's own install on Windows, which is
# found where it is. Runs from anywhere; a relative file is taken from the
# folder this was run from. Plain bash 3.2 and up, so the bash a Mac comes
# with will do, as will Git Bash on Windows.

set -euo pipefail
START=$(pwd)

if [[ -t 1 ]]; then
    CYAN=$'\e[36m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; RED=$'\e[31m'; GREY=$'\e[90m'; OFF=$'\e[0m'
else
    CYAN=""; GREEN=""; YELLOW=""; RED=""; GREY=""; OFF=""
fi

say()   { printf '%s\n' "$*"; }
title() { printf '\n%s%s%s\n' "$CYAN" "$*" "$OFF"; }
# A name, then what it is in a colour.
state() { printf '  %-9s %s%s%s\n' "$1" "$3" "$2" "$OFF"; }
die()   { printf '\n%s%s%s\n' "$RED" "$*" "$OFF" >&2; exit 1; }

# The comment at the top of this file, which is the help.
usage() {
    awk 'NR >= 3 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
}

# ── what was asked ────────────────────────────────────────────────────────

YES=""
ONE_TRANSACTION=1
SERVICE=Postgres
URL=""
ARGS=()
while [[ $# -gt 0 ]]; do
    case $1 in
        --yes|-y)          YES=1; shift ;;
        --no-transaction)  ONE_TRANSACTION=""; shift ;;
        --service)         [[ $# -ge 2 ]] || die "--service wants the service's name."; SERVICE=$2; shift 2 ;;
        --service=*)       SERVICE=${1#*=}; shift ;;
        --url)             [[ $# -ge 2 ]] || die "--url wants a connection URL."; URL=$2; shift 2 ;;
        --url=*)           URL=${1#*=}; shift ;;
        -h|--help|help)    usage; exit 0 ;;
        -*)                usage; die "No option called $1." ;;
        *)                 ARGS+=("$1"); shift ;;
    esac
done
[[ ${#ARGS[@]} -eq 2 ]] || { usage; die "It takes two things: the database's name, then the SQL file."; }
DB=${ARGS[0]}
FILE=${ARGS[1]}

[[ "$DB" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] \
    || die "\"$DB\" is not a database's name: letters, digits and _ only, such as main, game_0 or chat_0."

# The file, as this machine's bash sees it: a Windows path made a Git Bash
# one, and a relative one taken from where this was run.
if command -v cygpath >/dev/null 2>&1 && [[ "$FILE" =~ ^[A-Za-z]: || "$FILE" == *\\* ]]; then
    FILE=$(cygpath -u "$FILE")
fi
[[ "$FILE" = /* ]] || FILE="$START/$FILE"
[[ -f "$FILE" ]] || die "There is no file at $FILE."
[[ -r "$FILE" ]] || die "The file at $FILE cannot be read."
[[ -s "$FILE" ]] || die "The file at $FILE is empty."

# ── psql ──────────────────────────────────────────────────────────────────

# On the PATH, or the newest of PostgreSQL's own installs where it puts them.
find_psql() {
    if command -v psql >/dev/null 2>&1; then
        command -v psql
        return 0
    fi
    local found
    found=$(ls -d "/c/Program Files/PostgreSQL"/*/bin/psql.exe \
                  /usr/lib/postgresql/*/bin/psql \
                  /opt/homebrew/opt/libpq/bin/psql \
                  /usr/local/opt/libpq/bin/psql \
                  /Applications/Postgres.app/Contents/Versions/latest/bin/psql \
                  2>/dev/null | sort -V | tail -n 1 || true)
    [[ -n "$found" ]] && printf '%s\n' "$found"
}
PSQL=$(find_psql || true)
[[ -n "$PSQL" ]] || die "There is no psql here. Install PostgreSQL (its command-line tools are enough), or put its bin folder on the PATH."

# ── where the server is ───────────────────────────────────────────────────

# The CLI is asked from this file's folder, the sandbox's root, which is where
# Deploy.md links it.
cd "$(dirname "${BASH_SOURCE[0]}")"

if [[ -z "$URL" ]]; then
    command -v railway >/dev/null 2>&1 \
        || die "The Railway CLI is not installed (no railway command). npm install -g @railway/cli, then railway login and railway link here; or give the address with --url."
    # `railway variable list` on a newer CLI, `railway variables` on an older
    # one; --kv prints each as NAME=value, the value as it is.
    VARS=$(railway variable list --service "$SERVICE" --kv 2>/dev/null \
        || railway variables --service "$SERVICE" --kv 2>/dev/null \
        || true)
    [[ -n "$VARS" ]] \
        || die "Railway gave no variables for a service called $SERVICE. Is the CLI signed in, and this folder linked (railway login, railway link, here: $(pwd))? Is the service called something else (--service NAME)?"
    URL=$(printf '%s\n' "$VARS" | tr -d '\r' | grep '^DATABASE_PUBLIC_URL=' | head -n 1 | cut -d= -f2- || true)
    [[ -n "$URL" ]] \
        || die "$SERVICE has no DATABASE_PUBLIC_URL: its public networking is off. Turn it on under $SERVICE's Settings → Networking, run this again, and turn it off after."
fi
[[ "$URL" =~ ^postgres(ql)?:// ]] || die "That is not a Postgres URL (postgresql://…)."

# The database at its end swapped for the one asked for, anything after a ?
# kept as it was.
QUERY=""
[[ "$URL" == *\?* ]] && QUERY="?${URL#*\?}"
BASE=${URL%%\?*}
AUTHORITY=${BASE#*://}
if [[ "$AUTHORITY" == */* ]]; then
    BASE=${BASE%/*}
fi
URL="$BASE/$DB$QUERY"

# Where it is, for saying so, without the password: user@host:port.
WHERE=${AUTHORITY%%/*}
WHO=${WHERE%%@*}
WHO=${WHO%%:*}
WHERE="$WHO@${WHERE#*@}"

# psql as it is run every time: no ~/.psqlrc, UTF-8, named in the server's
# list of connections, and on Git Bash no path rewriting of what it is given.
run_psql() {
    MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' PGCLIENTENCODING=UTF8 PGAPPNAME=updatedb \
        "$PSQL" -X -d "$URL" "$@"
}

# ── the lot ───────────────────────────────────────────────────────────────

title "A SQL file on the live database"
state "file" "$FILE ($(wc -l <"$FILE" | tr -d ' ') lines)" "$OFF"
state "database" "$DB" "$OFF"
state "server" "$WHERE" "$OFF"
if [[ -n "$ONE_TRANSACTION" ]]; then
    state "as" "one transaction: all of it or none of it" "$GREY"
else
    state "as" "a statement at a time, stopping at the first error" "$YELLOW"
fi

# Reached, and the database there, before anything is asked or run.
if ! FOUND=$(run_psql -tAc 'SELECT current_database()' 2>&1); then
    say ""
    say "${RED}  Could not reach $DB at $WHERE:${OFF}"
    printf '%s\n' "$FOUND" | sed 's/^/    /' >&2
    DBS=$(run_psql -tAc 'SELECT datname FROM pg_database WHERE NOT datistemplate ORDER BY 1' 2>/dev/null || true)
    if [[ -n "$DBS" ]]; then
        say ""
        say "  ${GREY}The databases there: $(printf '%s' "$DBS" | tr -d '\r' | tr '\n' ' ')${OFF}"
    fi
    exit 1
fi
state "reached" "yes" "$GREEN"

if [[ -z "$YES" ]]; then
    [[ -t 0 ]] || die "Not asked, because there is nobody to ask: run it with --yes to go ahead without."
    say ""
    say "${YELLOW}  This changes the live database for every player.${OFF}"
    read -r -p "  Type yes to run it: " ANSWER
    [[ "$ANSWER" == "yes" ]] || { say "  Nothing run."; exit 0; }
fi

title "Running"
FLAGS=(-v ON_ERROR_STOP=1)
[[ -n "$ONE_TRANSACTION" ]] && FLAGS+=(--single-transaction)
# The byte-order mark off the first line, and the rest exactly as it is, so
# the line numbers in any error are the file's own. The mark made with printf,
# since a Mac's sed knows no \x.
BOM=$(printf '\357\273\277')
set +e
sed "1s/^$BOM//" "$FILE" | run_psql "${FLAGS[@]}" -f -
STATUS=${PIPESTATUS[1]}
set -e

say ""
if [[ "$STATUS" -eq 0 ]]; then
    state "done" "$(basename "$FILE") ran on $DB" "$GREEN"
elif [[ -n "$ONE_TRANSACTION" ]]; then
    die "It failed (psql's error is above, with the line in the file), and was rolled back: $DB is as it was."
else
    die "It stopped at the first error (above, with the line in the file). What ran before it is kept."
fi
