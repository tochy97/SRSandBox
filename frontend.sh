#!/usr/bin/env bash
#
# The app alone, against the live servers on Railway: Metro on this machine
# serving the development bundle on localhost:8082, and nothing else here. No
# game API, no chat and no Postgres are started: the app calls the ones
# already running on Railway, app.json's production addresses
# (SR_Front/app.json, extra.endpoints.production).
#
#     ./frontend.sh            start Metro; press w in it for the browser, or
#                              scan its QR code with Expo Go on a phone
#     ./frontend.sh web        the same, with the browser opened on it
#     ./frontend.sh tunnel     through Expo's tunnel, for a phone that is not on
#                              this machine's network
#
# Which servers it calls:
#
#     API_URL, CHAT_URL      from the environment, for another pair
#     otherwise              app.json's extra.endpoints.production
#
#     API_URL=https://api-production-1234.up.railway.app ./frontend.sh
#
# A development bundle (APP_ENV=development), with the live addresses put over
# the development ones (SR_Front/app.config.js): the ad stand-in, the warnings
# and the quick reloads of development, the servers of production. What is done
# here is done on the live world, to whichever account signs in.
#
# Always on 8082, because http://localhost:8082 is one of the two page origins
# the game API takes calls from (ShadowRuler.API/Program.cs; the other, 8081, is
# web.sh's and docker.sh's website): a page served from anywhere else has every
# call it makes refused by the browser. A phone's Expo Go is not held to that.
# start.ps1's Metro is on 8082 too, so stop that first.
#
# --clear every time: the servers' addresses are baked into the bundle as Metro
# starts, and a cached one would keep the last run's.
#
# Runs from anywhere: it works from its own folder, the sandbox's root. Plain
# bash 3.2 and up, so the bash a Mac comes with will do, as will Git Bash on
# Windows.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

PORT=8082
APP_DIR=SR_Front

if [[ -t 1 ]]; then
    CYAN=$'\e[36m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; RED=$'\e[31m'; GREY=$'\e[90m'; OFF=$'\e[0m'
else
    CYAN=""; GREEN=""; YELLOW=""; RED=""; GREY=""; OFF=""
fi

say()   { printf '%s\n' "$*"; }
title() { printf '\n%s%s%s\n' "$CYAN" "$*" "$OFF"; }
# A name, then what it is in a colour.
state() { printf '  %-10s %s%s%s\n' "$1" "$3" "$2" "$OFF"; }
die()   { printf '\n%s%s%s\n' "$RED" "$*" "$OFF" >&2; exit 1; }

# Whether anything at all is listening on a port of this machine.
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1; }

# app.json's production address for "api" or "chat". The chat may be an
# address for each world: the first world's, as the app itself falls back to
# (app.config.js), since CHAT_URL is one address for every world.
from_app_json() {
    node -e '
        try {
            const e = require("./'"$APP_DIR"'/app.json").expo.extra.endpoints.production || {};
            const v = e[process.argv[1]];
            const url = v && typeof v === "object" ? Object.values(v).find((u) => u) : v;
            process.stdout.write(String(url || ""));
        } catch (_) {}' "$1" 2>/dev/null || true
}

# A bare host, as Railway's dashboard shows a domain, taken as https.
with_scheme() {
    local url=${1%/}
    [[ -z "$url" || "$url" == *"://"* ]] && { printf '%s' "$url"; return; }
    printf 'https://%s' "$url"
}

# The HTTP status a server answers with, or 000 where it does not answer.
status_of() {   # url, then curl's own arguments
    local url=$1; shift
    curl -s -o /dev/null -m 8 -w '%{http_code}' "$@" "$url" 2>/dev/null || printf '000'
}

# ── what it needs ─────────────────────────────────────────────────────────

command -v node >/dev/null 2>&1 || die "Node.js is not installed (no node command). Install Node.js, then run this again."
command -v npx >/dev/null 2>&1 || die "npx is not here. It comes with Node.js's npm: install or repair Node.js."
[[ -d "$APP_DIR" ]] || die "There is no $APP_DIR folder beside this script."

MODE=${1:-}
case "$MODE" in
    ""|start) EXTRA=() ;;
    web)      EXTRA=(--web) ;;
    tunnel)   EXTRA=(--tunnel) ;;
    -h|--help|help)
        sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//'
        exit 0 ;;
    *) die "No such command: $MODE. It is one of: start (the default), web, tunnel." ;;
esac

title "The app alone, against the live servers, from $(pwd)/$APP_DIR"

# ── which servers ─────────────────────────────────────────────────────────

API_URL=$(with_scheme "${API_URL:-$(from_app_json api)}")
CHAT_URL=$(with_scheme "${CHAT_URL:-$(from_app_json chat)}")
[[ -n "$API_URL" ]] || die "No game API address: app.json's extra.endpoints.production.api is empty, and API_URL is not set."
[[ -n "$CHAT_URL" ]] || die "No chat address: app.json's extra.endpoints.production.chat is empty, and CHAT_URL is not set."

title "It will call"
state "game API" "$API_URL" "$GREEN"
state "chat API" "$CHAT_URL" "$GREEN"

# Whether they answer: the game API asked for nothing at all, as a GraphQL
# request, which it answers with 200; the chat for anything, any status. Said,
# and gone on with either way: a server asleep or redeploying may be back by
# the time the app asks it anything.
if command -v curl >/dev/null 2>&1; then
    title "Are they up"
    code=$(status_of "$API_URL/graphql/" -X POST -H 'content-type: application/json' --data '{"query":"{__typename}"}')
    if [[ "$code" == "200" ]]; then
        state "game API" "answers" "$GREEN"
    elif [[ "$code" == "000" ]]; then
        state "game API" "no answer (asleep, redeploying, or the address is wrong)" "$YELLOW"
    else
        state "game API" "answers $code" "$YELLOW"
    fi
    code=$(status_of "$CHAT_URL/")
    if [[ "$code" == "000" ]]; then
        state "chat API" "no answer (asleep, redeploying, or the address is wrong)" "$YELLOW"
    else
        state "chat API" "answers" "$GREEN"
    fi
fi

# ── the port, and the packages ────────────────────────────────────────────

if port_busy "$PORT"; then
    state "Metro" "port $PORT is taken" "$RED"
    say ""
    say "${GREY}  start.ps1's Metro uses the same port. Stop it, or whatever else holds the"
    say "  port, and run this again: the game API takes calls from no other page.${OFF}"
    exit 1
fi

cd "$APP_DIR"
if [[ ! -d node_modules ]]; then
    title "Installing the app's packages (npm install), once"
    npm install
fi

# ── Metro ─────────────────────────────────────────────────────────────────

title "Starting Metro on $PORT"
say "  ${GREY}http://localhost:$PORT    press w for the browser, or scan the QR code with Expo Go"
say "  Ctrl+C stops it.${OFF}"
say ""

export APP_ENV=development API_URL CHAT_URL
exec npx expo start --clear --port "$PORT" ${EXTRA[@]+"${EXTRA[@]}"}
