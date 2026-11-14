#!/bin/sh
# railway-start: Railway entrypoint for DocuSeal.
#
# Written for this community template (see NOTICE.md). It runs the upstream
# DocuSeal image unmodified and only prepares its start:
#   1. Deploy-form values never fail the deploy: invalid values are replaced
#      by safe defaults with a warning (template STANDARD rule 29). An unusable
#      admin password locks the admin with a random password instead.
#   2. Waits for Postgres on cold start.
#   3. First-run security: DocuSeal lets whoever opens /setup first create the
#      admin user. While the database has no user, this script starts DocuSeal
#      on 127.0.0.1 only, submits upstream's own setup form there
#      (railway/setup.rb) with DOCUSEAL_ADMIN_* values, stops it, and only then
#      starts DocuSeal on the public port. If that fails it exits instead of
#      exposing an unclaimed instance.
#   4. Optional admin password reset (DOCUSEAL_RESET_ADMIN_PASSWORD=true).
#   5. Execs the image's own command (puma with embedded Sidekiq and Redis).
set -u

readonly DEFAULT_PORT=3000
readonly DEFAULT_ADMIN_EMAIL=admin@example.com
readonly DEFAULT_COMPANY=DocuSeal
readonly DEFAULT_WAIT_SECONDS=600
readonly BOOT_PORT=39181
readonly BOOT_ATTEMPTS=3
readonly HELPERS=/usr/local/lib/docuseal-railway
APP_DIR=${DOCUSEAL_APP_DIR:-/app}
BUNDLE=${DOCUSEAL_BUNDLE:-/app/bin/bundle}

log() { printf '[railway-start] %s\n' "$*"; }
warn() { printf '[railway-start] WARNING: %s\n' "$*"; }

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

is_true() {
	case "$(lower "${1:-}")" in
	true | 1 | yes | on) return 0 ;;
	*) return 1 ;;
	esac
}

valid_port() {
	case "$1" in
	'' | *[!0-9]*) return 1 ;;
	esac
	[ "${#1}" -le 5 ] && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

# DocuSeal's own check (User::VALIDATE_EMAIL_REGEXP).
valid_email() {
	printf '%s' "$1" | grep -Eq '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'
}

# DocuSeal (Devise) accepts 6-128 characters; this template asks for 8-128.
valid_password() {
	[ "${#1}" -ge 8 ] && [ "${#1}" -le 128 ] || return 1
	case "$1" in
	*[[:cntrl:]]*) return 1 ;;
	esac
}

valid_url() {
	printf '%s' "$1" | grep -Eq '^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^[:space:]]*)?$'
}

clean_text() {
	# One line, no control characters, at most 100 characters.
	printf '%s' "$1" | tr -d '\001-\037\177' | cut -c1-100
}

random_password() {
	head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32
}

sanitize() {
	if ! valid_port "${PORT:-}"; then
		[ -n "${PORT:-}" ] && warn "PORT='${PORT}' is not a valid port; using ${DEFAULT_PORT}"
		PORT=$DEFAULT_PORT
	fi
	export PORT

	if [ -z "${SECRET_KEY_BASE:-}" ]; then
		warn "SECRET_KEY_BASE is empty: DocuSeal stores a generated one in docuseal.env on the volume"
	fi

	ADMIN_EMAIL=$(lower "$(printf '%s' "${DOCUSEAL_ADMIN_EMAIL:-}" | tr -d '[:space:]')")
	if ! valid_email "$ADMIN_EMAIL"; then
		warn "DOCUSEAL_ADMIN_EMAIL='${DOCUSEAL_ADMIN_EMAIL:-}' is not a valid e-mail address; using ${DEFAULT_ADMIN_EMAIL}"
		ADMIN_EMAIL=$DEFAULT_ADMIN_EMAIL
	fi

	ADMIN_PASSWORD=${DOCUSEAL_ADMIN_PASSWORD:-}
	PASSWORD_OK=true
	valid_password "$ADMIN_PASSWORD" || PASSWORD_OK=false
	# DocuSeal must not inherit the admin password.
	unset DOCUSEAL_ADMIN_PASSWORD

	COMPANY=$(clean_text "${DOCUSEAL_COMPANY_NAME:-}")
	[ -n "$COMPANY" ] || COMPANY=$DEFAULT_COMPANY
	FIRST_NAME=$(clean_text "${DOCUSEAL_ADMIN_FIRST_NAME:-Admin}")
	[ -n "$FIRST_NAME" ] || FIRST_NAME=Admin
	LAST_NAME=$(clean_text "${DOCUSEAL_ADMIN_LAST_NAME:-User}")
	[ -n "$LAST_NAME" ] || LAST_NAME=User

	APP_URL=$(printf '%s' "${DOCUSEAL_APP_URL:-}" | tr -d '[:space:]')
	APP_URL=${APP_URL%/}
	if ! valid_url "$APP_URL"; then
		fallback="http://localhost:${PORT}"
		[ -n "${RAILWAY_PUBLIC_DOMAIN:-}" ] && fallback="https://${RAILWAY_PUBLIC_DOMAIN}"
		[ -n "$APP_URL" ] && warn "DOCUSEAL_APP_URL='${APP_URL}' is not an http(s) URL; using ${fallback}"
		APP_URL=$fallback
	fi

	WAIT_SECONDS=${DOCUSEAL_WAIT_SECONDS:-$DEFAULT_WAIT_SECONDS}
	case "$WAIT_SECONDS" in
	'' | *[!0-9]*)
		warn "DOCUSEAL_WAIT_SECONDS='${WAIT_SECONDS}' is not a number; using ${DEFAULT_WAIT_SECONDS}"
		WAIT_SECONDS=$DEFAULT_WAIT_SECONDS
		;;
	esac
}

# 0 = users exist, 1 = no user yet, 2 = database unreachable, 3 = not Postgres.
check_users() {
	(cd "$APP_DIR" && "$BUNDLE" exec ruby "$HELPERS/has_users.rb")
}

# Sets USERS_STATE to exists | none | unknown.
wait_for_database() {
	deadline=$(($(date +%s) + WAIT_SECONDS))
	while :; do
		check_users
		case $? in
		0) USERS_STATE=exists; log "Postgres is reachable; DocuSeal already has a user"; return ;;
		1) USERS_STATE=none; log "Postgres is reachable; no DocuSeal user yet"; return ;;
		3) USERS_STATE=unknown; log "DATABASE_URL is not PostgreSQL; checking setup over loopback"; return ;;
		esac
		if [ "$(date +%s)" -ge "$deadline" ]; then
			USERS_STATE=unknown
			warn "Postgres is not reachable after ${WAIT_SECONDS}s; continuing anyway"
			return
		fi
		log "waiting for Postgres..."
		sleep 3
	done
}

stop_pid() {
	kill -TERM "$1" 2>/dev/null
	wait "$1" 2>/dev/null
}

# Starts DocuSeal on 127.0.0.1:BOOT_PORT and runs upstream's setup form there.
# Returns 0 when a user exists afterwards.
setup_on_loopback() {
	password=$ADMIN_PASSWORD
	if [ "$PASSWORD_OK" != true ]; then
		warn "DOCUSEAL_ADMIN_PASSWORD must be 8-128 characters without control characters."
		warn "The admin is created with a random password that is not stored anywhere."
		warn "To log in: set DOCUSEAL_ADMIN_PASSWORD to a valid value and DOCUSEAL_RESET_ADMIN_PASSWORD=true, then redeploy."
		password=$(random_password)
	fi
	PORT=$BOOT_PORT "$BUNDLE" exec puma -C "$APP_DIR/config/puma.rb" --dir "$APP_DIR" -b "tcp://127.0.0.1:${BOOT_PORT}" &
	pid=$!
	trap 'stop_pid "$pid"; exit 143' TERM INT
	SETUP_BASE_URL="http://127.0.0.1:${BOOT_PORT}" SETUP_EMAIL=$ADMIN_EMAIL SETUP_PASSWORD=$password \
		SETUP_FIRST_NAME=$FIRST_NAME SETUP_LAST_NAME=$LAST_NAME SETUP_COMPANY=$COMPANY SETUP_APP_URL=$APP_URL \
		SETUP_TIMEZONE=${DOCUSEAL_TIMEZONE:-UTC} SETUP_LOCALE=${DOCUSEAL_LOCALE:-en-US} \
		ruby "$HELPERS/setup.rb"
	result=$?
	stop_pid "$pid"
	trap - TERM INT
	case $result in
	0) log "admin ${ADMIN_EMAIL} created on loopback; the setup page is closed"; return 0 ;;
	10) return 0 ;;
	*) return 1 ;;
	esac
}

ensure_initialized() {
	[ "$USERS_STATE" = exists ] && return 0
	attempt=1
	while [ "$attempt" -le "$BOOT_ATTEMPTS" ]; do
		setup_on_loopback && return 0
		warn "first-run setup attempt ${attempt}/${BOOT_ATTEMPTS} failed; retrying in $((attempt * 10))s"
		sleep $((attempt * 10))
		attempt=$((attempt + 1))
	done
	return 1
}

reset_password() {
	is_true "${DOCUSEAL_RESET_ADMIN_PASSWORD:-false}" || return 0
	if [ "$PASSWORD_OK" != true ]; then
		warn "DOCUSEAL_RESET_ADMIN_PASSWORD=true needs DOCUSEAL_ADMIN_PASSWORD with 8-128 characters; no reset"
		return 0
	fi
	if (cd "$APP_DIR" && DOCUSEAL_ADMIN_EMAIL=$ADMIN_EMAIL RAILWAY_RESET_PASSWORD=$ADMIN_PASSWORD \
		"$BUNDLE" exec rails runner "$HELPERS/reset_password.rb"); then
		log "set DOCUSEAL_RESET_ADMIN_PASSWORD=false again"
	else
		warn "admin password reset failed"
	fi
}

main() {
	sanitize
	wait_for_database
	if ! ensure_initialized; then
		# Never expose an instance whose setup page anyone could submit.
		warn "first-run setup did not complete; exiting so Railway restarts the service"
		exit 1
	fi
	reset_password
	unset ADMIN_PASSWORD
	log "starting DocuSeal on port ${PORT}"
	exec "$BUNDLE" exec puma -C "$APP_DIR/config/puma.rb" --dir "$APP_DIR" "$@"
}

if [ "${RAILWAY_START_SOURCED:-}" != 1 ]; then
	main "$@"
fi
