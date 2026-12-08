#!/usr/bin/env bash
# Download the IdP SAML metadata (entity ID, SSO URL, signing certificate)
# so it can be uploaded to Mapbox.
set -euo pipefail

cd "$(dirname "$0")/.."

base_url="${KC_HOSTNAME:-http://localhost:8080}"
out="idp-metadata.xml"

curl -fsS "${base_url}/realms/mapbox/protocol/saml/descriptor" -o "${out}"
echo "Saved ${out}"
echo
echo "IdP Entity ID : ${base_url}/realms/mapbox"
echo "IdP SSO URL   : ${base_url}/realms/mapbox/protocol/saml"
echo "IdP-initiated : ${base_url}/realms/mapbox/protocol/saml/clients/mapbox"
