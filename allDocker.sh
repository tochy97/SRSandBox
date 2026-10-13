#!/usr/bin/env bash
#
# The whole game in Docker, in production: the game API (ShadowRuler), the
# chat API (SRMessage), a Postgres of their own, and the app (SR_Front) as a
# website the containers docker-compose.yml describes, started, stopped and
# looked at from one place. start.ps1 is the same in development, straight
# from the code; this is production, as a server would run it.
#
#     ./docker.sh               build and start all four, and wait until the
#                               APIs and the web app answer
#     ./docker.sh up            the same
#     ./docker.sh down          stop them and take the containers away; the
#                               databases, logs and pictures are kept
#     ./docker.sh logs [game|chat|web|db]
#                               follow the logs, all of them or one
#     ./docker.sh status        what is running, and whether each answers
#     ./docker.sh reset         down, and throw away the databases, logs and
#                               pictures too (asks first; --yes does not)
#
# Where they answer, once up the ports start.ps1's use, so it is one or the
# other:
#
#     web app    http://localhost:8081
#     game API   http://localhost:5220/graphql
#     chat API   http://localhost:50776
#     Postgres   localhost:5433, user postgres
#
# `up` stops before starting anything if something else holds a port, and says
# which. The web app is built for production every time (APP_ENV=production),
# calling the APIs at app.json's production addresses, or this machine's while
# those are empty; API_URL and CHAT_URL point it elsewhere for one build (see
# SR_Front/app.config.js). Those, the password, the signing key and the mail
# server's settings are read from the environment or a .env file beside
# docker-compose.yml (see there). The first build of the web app installs its
# packages and takes a few minutes; after that only what changed is rebuilt.
#
# Runs from anywhere: it works from its own folder, the sandbox's root, which is
# where both images have to be built from. Plain bash 3.2 and up, so the bash a
# Mac comes with will do, as will Git Bash on Windows.

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# ── what there is ─────────────────────────────────────────────────────────
#
# Each service by its compose name: what it is called here, the port it is on
# this machine, and what is asked of it to see whether it is up. An answer of
# any kind will do; the chat's refuses a caller who has not said who they are,
# which is still an answer.
SERVICES="game chat web db"
# The ones waited on and asked whether they answer: the database is the APIs'
# to wait on (compose starts them once it is healthy).
APIS="game chat web"

name_of() {
    case $1 in game) echo "game API" ;; chat) echo "chat API" ;; web) echo "web app" ;; db) echo "Postgres" ;; esac
}
port_of() {
    case $1 in game) echo 5220 ;; chat) echo 50776 ;; web) echo 8081 ;; db) echo 5433 ;; esac
}
probe_of() {
    case $1 in
        game) echo "http://localhost:5220/terms" ;;
        chat) echo "http://localhost:50776/api/bubble" ;;
        web) echo "http://localhost:8081/" ;;
    esac
}

# How long the APIs have to answer after their containers start, in seconds;
# WAIT_SECONDS in the environment says otherwise. A first start also makes and
# builds the databases, which takes seconds, not minutes.
WAIT_SECONDS=${WAIT_SECONDS:-120}

if [[ -t 1 ]]; then
    CYAN=$'\e[36m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; RED=$'\e[31m'; GREY=$'\e[90m'; OFF=$'\e[0m'
else
    CYAN=""; GREEN=""; YELLOW=""; RED=""; GREY=""; OFF=""
fi

say()   { printf '%s\n' "$*"; }
title() { printf '\n%s%s%s\n' "$CYAN" "$*" "$OFF"; }
# One service's state on a line: its name, then what it is doing in a colour.
state() { printf '  %-10s %s%s%s\n' "$(name_of "$1")" "$3" "$2" "$OFF"; }
die()   { printf '\n%s%s%s\n' "$RED" "$*" "$OFF" >&2; exit 1; }

# ── docker, and compose ───────────────────────────────────────────────────
#
# Compose as a plugin (`docker compose`) where there is one, the old
# standalone `docker-compose` otherwise. And the daemon asked, not just the
# command found: Docker Desktop installed but not started is the usual reason
# nothing works, and what compose says about it reads like something else.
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

# Which of the three are running now, one name to a line.
running() { compose ps --services --filter status=running 2>/dev/null || true; }

# Whether a name is among those lines.
listed() { grep -qx "$1" <<<"$2"; }

# Whether anything at all is listening on a port of this machine.
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1; }

# Whether an API answers: any HTTP status at all, where curl is to be had, and
# the port taking a connection where it is not.
answers() {
    if command -v curl >/dev/null 2>&1; then
        local code
        code=$(curl -s -o /dev/null -m 3 -w '%{http_code}' "$(probe_of "$1")" || true)
        [[ -n "$code" && "$code" != "000" ]]
    else
        port_busy "$(port_of "$1")"
    fi
}

# ── the commands ──────────────────────────────────────────────────────────

up() {
    need_docker
    title "ShadowRuler in Docker, in production, from $(pwd)"

    # Every port first, all four, before anything is started: a port held by
    # one of these containers is theirs already and fine, and one held by
    # anything else would leave a container that cannot start and an error
    # about binding that does not say who has it.
    local mine taken="" svc
    mine=$(running)
    for svc in $SERVICES; do
        if port_busy "$(port_of "$svc")" && ! listed "$svc" "$mine"; then
            taken="$taken $svc"
        fi
    done
    if [[ -n "$taken" ]]; then
        for svc in $taken; do
            state "$svc" "port $(port_of "$svc") is taken by something else" "$RED"
        done
        say ""
        say "${GREY}  start.ps1's APIs use the same ports under dotnet run, and Metro started by hand is on 8081."
        say "  Stop them, or whatever else holds the port, and run this again.${OFF}"
        exit 1
    fi

    # Built and started, all three. --build so a change to the code is in the
    # image; what has not changed comes out of the build cache in moments.
    title "Building and starting"
    compose up --build --detach

    # And until each answers, or has had its time: the containers being up
    # is not the same as the server in them listening.
    title "Waiting for them to answer"
    local deadline=$((SECONDS + WAIT_SECONDS)) failed=""
    for svc in $APIS; do
        until answers "$svc"; do
            if (( SECONDS >= deadline )); then
                failed="$failed $svc"
                break
            fi
            sleep 2
        done
        if listed "$svc" "$(tr ' ' '\n' <<<"$failed")"; then
            state "$svc" "no answer after ${WAIT_SECONDS}s" "$RED"
        else
            state "$svc" "up on $(port_of "$svc")" "$GREEN"
        fi
    done

    # What a service that never answered said last: almost always why.
    if [[ -n "$failed" ]]; then
        for svc in $failed; do
            title "The last of the $(name_of "$svc")'s log"
            compose logs --tail 40 "$svc" || true
        done
        set -- $failed
        die "Not everything came up. ./docker.sh logs $1 follows it as it goes."
    fi

    say ""
    say "  ${GREY}web app    http://localhost:$(port_of web)"
    say "  game API   http://localhost:$(port_of game)/graphql"
    say "  chat API   http://localhost:$(port_of chat)"
    say "  Postgres   localhost:$(port_of db), user postgres${OFF}"
    say ""
    say "  ${GREY}./docker.sh logs     follow the logs"
    say "  ./docker.sh down     stop them${OFF}"
}

down() {
    need_docker
    title "Stopping"
    compose down
    say "  ${GREY}The databases, logs and pictures are kept for next time; ./docker.sh reset throws them away.${OFF}"
}

logs() {
    need_docker
    if [[ $# -gt 0 ]] && ! listed "$1" "$(tr ' ' '\n' <<<"$SERVICES")"; then
        die "No service called $1. It is one of: $SERVICES."
    fi
    compose logs --follow --tail 100 "$@"
}

status() {
    need_docker
    title "Containers"
    compose ps
    title "Answering"
    local mine svc
    mine=$(running)
    for svc in $APIS; do
        if answers "$svc"; then
            state "$svc" "answers on $(port_of "$svc")" "$GREEN"
        elif listed "$svc" "$mine"; then
            state "$svc" "running, but not answering on $(port_of "$svc") yet" "$YELLOW"
        else
            state "$svc" "not running" "$GREY"
        fi
    done
}

# Down, and the volumes with it: every player, the world, the chat, the logs
# and the pictures that were in these containers. Not this machine's own
# Postgres, which is nothing to do with them. Asked first, because it cannot
# be undone; --yes for a script that has already decided.
reset() {
    need_docker
    if [[ "${1:-}" != "--yes" ]]; then
        [[ -t 0 ]] || die "reset deletes the containers' databases, logs and pictures. Run it with --yes to do that without being asked."
        say ""
        say "${YELLOW}This stops the containers and deletes their databases (main, game_0, chat_0),"
        say "their logs and the players' pictures. This machine's own Postgres is not touched.${OFF}"
        local answer
        read -r -p "Type yes to go on: " answer
        [[ "$answer" == "yes" ]] || { say "  Nothing deleted."; exit 0; }
    fi
    title "Stopping, and deleting the data"
    compose down --volumes
    say "  ${GREY}./docker.sh up starts again from empty databases.${OFF}"
}

# The comment at the top of this file, which is the help.
usage() {
    awk 'NR >= 3 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
}

case "${1:-up}" in
    up|start)         up ;;
    down|stop)        down ;;
    logs)             shift; logs "$@" ;;
    status|ps)        status ;;
    reset)            shift; reset "$@" ;;
    help|-h|--help)   usage ;;
    *)                usage; die "No command called $1." ;;
esac
