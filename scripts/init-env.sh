#!/usr/bin/env bash
# Create .env interactively: ask for the Mapbox account name and generate
# random passwords for the Keycloak admin and the test users.
# The Audience restriction (http://api.mapbox.com/saml/2.0/<account>) and the
# fixed SSO URL are derived from the account name in compose.yaml.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ -f .env ]]; then
  echo ".env already exists; leaving it untouched." >&2
  exit 1
fi

ask() {
  # ask <prompt> <default>
  local answer
  read -r -p "$1${2:+ [$2]}: " answer
  echo "${answer:-$2}"
}

rand_pw() {
  openssl rand -base64 18 | tr -d '/+='
}

account="$(ask 'Mapbox account' '')"
# Accept a pasted Audience restriction as well and keep only the account part.
account="${account#http://api.mapbox.com/saml/2.0/}"
account="${account%/}"

if [[ ! "${account}" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "Invalid Mapbox account: '${account}'" >&2
  exit 1
fi

umask 077
cat > .env <<EOF
KC_ADMIN_USERNAME=admin
KC_ADMIN_PASSWORD=$(rand_pw)
KC_PORT=8080
KC_HOSTNAME=http://localhost:8080

# Audience restriction = http://api.mapbox.com/saml/2.0/${account}
MAPBOX_ACCOUNT=${account}

ROOT_USER_PASSWORD=$(rand_pw)
ADMIN_USER_PASSWORD=$(rand_pw)

REALM_IMPORT_DIR=./realm
EOF

echo
echo "Created .env (passwords are in the file). Next: docker compose up -d"
