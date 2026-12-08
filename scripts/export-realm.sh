#!/usr/bin/env bash
# Export the current state of realm "mapbox" (clients, mappers, user profile,
# users, signing keys) to local/mapbox-realm.json. This is a personal snapshot:
# set REALM_IMPORT_DIR=./local in .env to start a fresh volume from it.
# It contains the private signing key and password hashes, so never share it.
#
# Keycloak's embedded H2 database cannot be opened by two processes, so the
# server is stopped during the export and started again afterwards.
set -euo pipefail

cd "$(dirname "$0")/.."

realm="mapbox"
out_dir="local"
target="${out_dir}/${realm}-realm.json"
backup_dir="${out_dir}/backup"
tmp_dir="$(mktemp -d "${PWD}/.export.XXXXXX")"
trap 'rm -rf "${tmp_dir}"' EXIT
chmod 777 "${tmp_dir}" # the container runs as a non-root user

was_running="$(docker compose ps --status running -q keycloak)"

echo "Stopping Keycloak..."
docker compose stop keycloak >/dev/null 2>&1

echo "Exporting realm '${realm}'..."
docker compose run --rm --no-deps \
  -v "${tmp_dir}:/opt/keycloak/data/export" \
  keycloak export \
  --dir /opt/keycloak/data/export \
  --realm "${realm}" \
  --users realm_file >/dev/null

mkdir -p "${out_dir}"
if [[ -f "${target}" ]]; then
  mkdir -p "${backup_dir}"
  cp -p "${target}" "${backup_dir}/${realm}-realm.$(date +%Y%m%d-%H%M%S).json"
fi
cp "${tmp_dir}/${realm}-realm.json" "${target}"
chmod 600 "${target}"
echo "Saved ${target} (contains the private signing key and password hashes)"

if [[ -n "${was_running}" ]]; then
  echo "Starting Keycloak..."
  docker compose start keycloak >/dev/null 2>&1
fi
