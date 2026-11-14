#!/bin/sh
# Tests for the pure helpers of railway-start.sh. Run: sh test/railway-start.test.sh
set -u
cd "$(dirname "$0")/.." || exit 1
RAILWAY_START_SOURCED=1
. ./railway-start.sh

fails=0
check() { # description, command...
	desc=$1; shift
	if "$@"; then printf 'ok   %s\n' "$desc"; else printf 'FAIL %s\n' "$desc"; fails=$((fails + 1)); fi
}
not() { ! "$@"; }

check "port 3000 valid" valid_port 3000
check "port 0 invalid" not valid_port 0
check "port 70000 invalid" not valid_port 70000
check "port text invalid" not valid_port abc
check "port empty invalid" not valid_port ''
check "email valid" valid_email owner@example.com
check "email without tld invalid" not valid_email admin@localhost
check "email without at invalid" not valid_email admin
check "password 8 chars valid" valid_password 12345678
check "password 7 chars invalid" not valid_password 1234567
check "password 129 chars invalid" not valid_password "$(printf 'x%.0s' $(seq 1 129))"
check "password with newline invalid" not valid_password "$(printf 'abcd\nefghij')"
check "url https valid" valid_url https://sign.example.com
check "url with port valid" valid_url http://localhost:3000
check "url without scheme invalid" not valid_url sign.example.com
check "url javascript invalid" not valid_url 'javascript:alert(1)'

# sanitize: bad values fall back, never exit
PORT=abc DOCUSEAL_ADMIN_EMAIL=nope DOCUSEAL_ADMIN_PASSWORD=short DOCUSEAL_APP_URL=bad \
	RAILWAY_PUBLIC_DOMAIN=x.up.railway.app DOCUSEAL_WAIT_SECONDS=soon SECRET_KEY_BASE=k
export PORT DOCUSEAL_ADMIN_EMAIL DOCUSEAL_ADMIN_PASSWORD DOCUSEAL_APP_URL RAILWAY_PUBLIC_DOMAIN DOCUSEAL_WAIT_SECONDS SECRET_KEY_BASE
sanitize >/dev/null
check "bad port -> 3000" [ "$PORT" = 3000 ]
check "bad email -> default" [ "$ADMIN_EMAIL" = admin@example.com ]
check "short password -> locked" [ "$PASSWORD_OK" = false ]
check "password removed from env" [ -z "${DOCUSEAL_ADMIN_PASSWORD:-}" ]
check "bad url -> railway domain" [ "$APP_URL" = https://x.up.railway.app ]
check "bad wait -> 600" [ "$WAIT_SECONDS" = 600 ]
check "company default" [ "$COMPANY" = DocuSeal ]

DOCUSEAL_ADMIN_EMAIL=' Owner@Example.COM ' DOCUSEAL_ADMIN_PASSWORD=correct-horse DOCUSEAL_APP_URL=https://sign.example.com/ \
	DOCUSEAL_COMPANY_NAME='Acme Ltd' PORT=3000
sanitize >/dev/null
check "email trimmed and lower-cased" [ "$ADMIN_EMAIL" = owner@example.com ]
check "good password kept" [ "$PASSWORD_OK" = true ]
check "trailing slash removed" [ "$APP_URL" = https://sign.example.com ]
check "company kept" [ "$COMPANY" = 'Acme Ltd' ]

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
