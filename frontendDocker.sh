#!/usr/bin/env bash
#
# The app as a website in Docker, and nothing else: docker-compose.yml's web
# container, built for production and served on localhost:8081, without the
# APIs or the Postgres beside it. For playing the web app against servers that
# run somewhere else, such as the live ones on Railway; docker.sh runs the lot
# here.
#
#     ./web.sh               build and start the web app, and wait until it
#                            answers
#     ./web.sh up            the same
#     ./web.sh down          stop it and take its container away; docker.sh's
#                            others, if any are running, are left alone
#     ./web.sh logs          follow its log
#     ./web.sh status        whether it is running and answers
#
# Which servers it calls is fixed when it is built (SR_Front/app.config.js),
# and it is built again every time this starts it:
#
#     API_URL, CHAT_URL      from the environment, or else the .env beside
#                            docker-compose.yml
#     otherwise              app.json's extra.endpoints.production
#     neither                this machine, on 5220 and 50776: only of any use
#                            while docker.sh's APIs are up
#
# For one build against the live servers, without touching app.json:
#
#     API_URL=https://api-production-1234.up.railway.app \
#     CHAT_URL=https://chat-production-1234.up.railway.app ./web.sh
#
# Always on 8081, because http://localhost:8081 is one of the two page origins
# the game API takes calls from (ShadowRuler.API/Program.cs; the other, 8082, is
# start.ps1's Metro): a page served from anywhere else has every call it makes
# refused by the browser. Metro started by hand (npx expo start) uses 8081 too,
# so stop that first.
#
# Runs from anywhere: it works from its own folder, the sandbox's root. Plain
# bash 3.2 and up, so the bash a Mac comes with will do, as will Git Bash on
# Windows.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

PORT=8081
PAGE="http://localhost:$PORT/"

# How long the page has to answer once its container is up, in seconds;
# WAIT_SECONDS in the environment says otherwise. nginx starts in moments: the
# build, which is the slow part, is over before the wait begins.
WAIT_SECONDS=${WAIT_SECONDS:-60}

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

# ── docker, and compose ───────────────────────────────────────────────────
#
# As docker.sh: compose as a plugin where there is one, the old standalone
# docker-compose otherwise, and the daemon asked, not just the command found.
COMPOSE="docker compose"
need_docker() {
    command -v docker >/dev/null 2>&1 \
        || die "Docker is not installed (no docker command). Install Docker Desktop, or Docker Engine with its compose plugin."
    if docker compose version >/dev/null 2>&1; then
        COMPOSE="docker compose"
    elif command -v docker-compose >/dev/null 2>&1; then
        COMPOSE="docker-compose"
    else
        die "Docker is here but compose is not. Install the compose plugin (docker compose)."
    fi
    docker info >/dev/null 2>&1 \
        || die "Docker is installed but not running. Start Docker Desktop (or the docker service) and try again."
}

compose() { $COMPOSE "$@"; }

# Whether the web container is running now.
web_running() { compose ps --services --filter status=running 2>/dev/null | grep -qx web; }

# Whether anything at all is listening on a port of this machine.
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1; }

# Whether the page answers: any HTTP status at all, where curl is to be had,
# and the port taking a connection where it is not.
answers() {
    if command -v curl >/dev/null 2>&1; then
        local code
        code=$(curl -s -o /dev/null -m 3 -w '%{http_code}' "$PAGE" || true)
        [[ -n "$code" && "$code" != "000" ]]
    else
        port_busy "$PORT"
    fi
}

# ── which servers ─────────────────────────────────────────────────────────

# A setting from the .env beside docker-compose.yml, the last line for it, with
# any quotes and Windows line ending taken off; nothing where there is none.
from_dotenv() {
    [[ -f .env ]] || return 0
    local line
    line=$(grep -E "^[[:space:]]*(export[[:space:]]+)?$1=" .env | tail -n 1 || true)
    [[ -n "$line" ]] || return 0
    line=${line#*=}
    line=${line%$'\r'}
    line=${line#\"}; line=${line%\"}
    line=${line#\'}; line=${line%\'}
    printf '%s' "$line"
}

# app.json's production address for "api" or "chat", where node is here to
# read it; nothing otherwise.
from_app_json() {
    command -v node >/dev/null 2>&1 || return 0
    node -e '
        try {
            const e = require("./SR_Front/app.json").expo.extra.endpoints.production || {};
            const v = e[process.argv[1]];
            // The chat may be an address per world: each, by its world.
            process.stdout.write(v && typeof v === "object"
                ? Object.entries(v).filter(([, url]) => url).map(([world, url]) => world + " " + url).join(", ")
                : String(v || ""));
        } catch (_) {}' "$1" 2>/dev/null || true
}

# API_URL and CHAT_URL settled here, from the environment or .env, and handed
# to compose as they are, so what is shown below is what the build is given.
# Either left empty leaves the choice to app.config.js: app.json's, or this
# machine's.
settle() {
    API_URL=${API_URL:-$(from_dotenv API_URL)}
    CHAT_URL=${CHAT_URL:-$(from_dotenv CHAT_URL)}
    export API_URL CHAT_URL
}

# Where one of them will be called, and from what that was decided.
show() {   # name, override, app.json key, this machine's port
    local name=$1 override=$2 key=$3 port=$4 listed
    if [[ -n "$override" ]]; then
        state "$name" "$override" "$GREEN"
        return
    fi
    listed=$(from_app_json "$key")
    if [[ -n "$listed" ]]; then
        state "$name" "$listed  ${GREY}(app.json)" "$GREEN"
    elif command -v node >/dev/null 2>&1; then
        if port_busy "$port"; then
            state "$name" "this machine, port $port" "$YELLOW"
        else
            state "$name" "this machine, port $port, where nothing is listening" "$YELLOW"
            NOWHERE=1
        fi
    else
        state "$name" "app.json's production address, or this machine's port $port" "$YELLOW"
    fi
}

# ── the commands ──────────────────────────────────────────────────────────

up() {
    need_docker
    title "The web app in Docker, on its own, from $(pwd)"

    if port_busy "$PORT" && ! web_running; then
        state "web app" "port $PORT is taken by something else" "$RED"
        say ""
        say "${GREY}  Metro started by hand (npx expo start) uses the same port; start.ps1's is on 8082."
        say "  Stop it, or whatever else holds the port, and run this again.${OFF}"
        exit 1
    fi

    settle
    NOWHERE=""
    title "It will call"
    show "game API" "$API_URL" api 5220
    show "chat API" "$CHAT_URL" chat 50776
    if [[ -n "$NOWHERE" ]]; then
        say ""
        say "${YELLOW}  Nothing answers there now: set API_URL and CHAT_URL, or app.json's production"
        say "  addresses, or start the APIs with ./docker.sh. Building anyway.${OFF}"
    fi

    # The web image alone, built and started. --build so a change to the code
    # or to the addresses is in it; --no-deps so the APIs and the database it
    # is listed beside are not started with it.
    title "Building and starting"
    compose up --build --detach --no-deps web

    title "Waiting for it to answer"
    local deadline=$((SECONDS + WAIT_SECONDS))
    until answers; do
        if (( SECONDS >= deadline )); then
            state "web app" "no answer after ${WAIT_SECONDS}s" "$RED"
            title "The last of its log"
            compose logs --tail 40 web || true
            die "It did not come up. ./web.sh logs follows it as it goes."
        fi
        sleep 2
    done
    state "web app" "up on $PORT" "$GREEN"

    say ""
    say "  ${GREY}$PAGE"
    say ""
    say "  ./web.sh logs     follow its log"
    say "  ./web.sh down     stop it${OFF}"
}

down() {
    need_docker
    title "Stopping the web app"
    compose rm --stop --force web
    say "  ${GREY}Only the web app: anything else docker.sh started is still running.${OFF}"
}

logs() {
    need_docker
    compose logs --follow --tail 100 web
}

status() {
    need_docker
    title "Container"
    compose ps web
    title "Answering"
    if answers; then
        state "web app" "answers on $PORT" "$GREEN"
    elif web_running; then
        state "web app" "running, but not answering on $PORT yet" "$YELLOW"
    else
        state "web app" "not running" "$GREY"
    fi
}

# The comment at the top of this file, which is the help.
usage() {
    awk 'NR >= 3 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
}

case "${1:-up}" in
    up|start)         up ;;
    down|stop)        down ;;
    logs)             logs ;;
    status|ps)        status ;;
    help|-h|--help)   usage ;;
    *)                usage; die "No command called $1." ;;
esac
