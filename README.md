# Mapbox SSO local tester

This repository runs Keycloak on your own machine as the IdP for testing SAML SSO with a Mapbox account.
It uses the official Keycloak Docker image as is and loads the test configuration (SAML client, attribute mappers and test users) automatically on first start.
You don't need to create test users or custom attributes by hand.

![SAML sequence diagram (IdP-initiated)](docs/saml-sequence.en.png)

Figure: SAML message flow when signing in to Mapbox from the local Keycloak (IdP-initiated). The numbers show the order of events during the sign-in in step 5.
The diagram is also available as [SVG](docs/saml-sequence.en.svg), with its Mermaid source in [docs/saml-sequence.en.mmd](docs/saml-sequence.en.mmd).

## Overview

As the diagram shows, Keycloak and Mapbox exchange SAML messages through the browser. The IdP therefore doesn't need to be exposed to the internet; it works on `localhost`.

What is set up on first start:

| Item | Details |
|---|---|
| Realm | `mapbox` |
| SAML client | For Mapbox. NameID in email format; the response and the assertion are signed with RSA-SHA256 |
| SAML attributes sent | `email`, `firstName`, `lastName`, `role` (the value of the user attribute `mapbox_role`) |
| User Profile | Custom attribute `mapbox_role` already defined |
| Test users | The 2 users below |

| Username | Email (NameID) | Name | role | Password (variable in `.env`) |
|---|---|---|---|---|
| `mbx-root` | `root@mapbox.example.com` | Root User | `Root` | `ROOT_USER_PASSWORD` |
| `mbx-admin` | `admin@mapbox.example.com` | Admin User | `Admin` | `ADMIN_USER_PASSWORD` |

Passwords are generated randomly on each person's machine during setup.
The `mbx-` prefix keeps these usernames apart from the admin console's own `admin` user.

## Prerequisites

- Docker (Docker Desktop or similar)
- Your **Mapbox account name**

The values shown on the Mapbox SSO settings screen follow a fixed pattern. Setup builds them from your account name, so you don't need to enter them.

| Mapbox field | Value |
|---|---|
| Audience restriction | `http://api.mapbox.com/saml/2.0/<account name>` |
| SSO URL | `https://api.mapbox.com/api/sso/saml` (the same for everyone) |

## Setup

### 1. Get the repository

```bash
git clone https://github.com/jtogashi/mapbox-sso-local-tester.git
cd mapbox-sso-local-tester
```

### 2. Create the settings file (.env)

```bash
./scripts/init-env.sh
```

When asked for `Mapbox account`, enter your Mapbox account name.
You can also paste the full Audience restriction URL (`http://api.mapbox.com/saml/2.0/<account name>`).

Passwords for the Keycloak admin and the test users are generated automatically and saved in `.env`.

### 3. Start Keycloak

```bash
docker compose up -d
```

It takes about a minute to start. It is ready when the following URL opens.

- Admin console: http://localhost:8080/admin (username and password are `KC_ADMIN_USERNAME` / `KC_ADMIN_PASSWORD` in `.env`)

If port 8080 is already in use, change `KC_PORT` and `KC_HOSTNAME` in `.env` before starting (for example `KC_PORT=18080` and `KC_HOSTNAME=http://localhost:18080`).

### 4. Register the IdP with Mapbox

```bash
./scripts/export-metadata.sh
```

This creates `idp-metadata.xml`. On the Mapbox SSO settings screen, upload this file or enter the following values.

| Field to register in Mapbox | Value |
|---|---|
| IdP Entity ID (Issuer) | `http://localhost:8080/realms/mapbox` |
| IdP SSO URL | `http://localhost:8080/realms/mapbox/protocol/saml` |
| Signing certificate | The contents of `<ds:X509Certificate>` in `idp-metadata.xml` |

You can also find the certificate in the admin console: switch the realm to **mapbox**, open **Realm settings → Keys → Keys list**, and click **Certificate** on the row where Algorithm is `RS256` and Use is `SIG`. Since PEM format is required, add the lines `-----BEGIN CERTIFICATE-----` and `-----END CERTIFICATE-----` before and after it.

<img width="1769" height="929" alt="Screenshot_2026-12-08_13-00-32_309" src="https://github.com/user-attachments/assets/357f4ae4-61bf-43c9-ae53-d5e1c85d1715" />


The signing key is generated on each person's first start, so every certificate is different. You can't reuse someone else's certificate.

### 5. Try signing in (IdP-initiated)

Open the following URL in your browser.

http://localhost:8080/realms/mapbox/protocol/saml/clients/mapbox

On the Keycloak login page, sign in as the user for the role you want to test (`mbx-root` or `mbx-admin`). Either the username or the email address works.
The password is the value of the `.env` variable listed in the Overview table (for example, `ROOT_USER_PASSWORD` for `mbx-root`).
It worked if you land on Mapbox and are signed in.

## Changing the settings

Switch the realm to **mapbox** in the admin console and make your changes there.
Settings, users and the signing key are stored in a Docker volume, so they survive `docker compose down` / `docker compose up -d`.

| To do this | Where in the admin console |
|---|---|
| Add a user or change a role | Users → select the user → `mapbox_role` on Details |
| Add a user attribute | Realm settings → User profile → Create attribute |
| Add a SAML attribute to send | Clients → the Mapbox client → Client scopes → `<Client ID>-dedicated` → Add mapper → By configuration → User Attribute |
| Connect to a different Mapbox account | Clients → the Mapbox client → Settings → set Client ID to `http://api.mapbox.com/saml/2.0/<account name>` |

User attributes are not saved unless they are defined in the User Profile (Keycloak 24 and later).

### Save the current state

```bash
./scripts/export-realm.sh
```

This writes the current configuration to `local/mapbox-realm.json` (Keycloak is paused while exporting).
If you set `REALM_IMPORT_DIR=./local` in `.env`, Keycloak starts from this state even after the volume is deleted and recreated, and keeps using the same certificate.

This file contains the private signing key and password hashes. **Don't share or commit it.**

### Reset to the initial state

Set `REALM_IMPORT_DIR=./realm` (the default) in `.env`, then recreate everything including the volume.

```bash
docker compose down -v && docker compose up -d
```

The signing key is regenerated, so register the certificate again as in step 4.

## Customizing the realm template

`realm/mapbox-realm.json` is imported on first start. It contains no keys, passwords or IDs; values that differ per person are environment-variable placeholders filled from `.env`.

| Placeholder | Source |
|---|---|
| `${MAPBOX_SP_ENTITY_ID}` | The Audience restriction, built by `compose.yaml` from `MAPBOX_ACCOUNT` |
| `${ROOT_USER_PASSWORD}` | Password of `mbx-root` |
| `${ADMIN_USER_PASSWORD}` | Password of `mbx-admin` |

The SSO URL (`https://api.mapbox.com/api/sso/saml`) is the same for everyone, so it is written in the template directly.
Test users follow the pattern `mbx-<role>` / `<role>@mapbox.example.com` / `<Role> User`.

To add a role, add an entry to `users` in the same format, and add its password variable to the `environment` of `compose.yaml`, `.env.example` and `scripts/init-env.sh`.
To bring in settings you made in the admin console, copy the relevant parts (`clients[].protocolMappers`, `users`, `components."org.keycloak.userprofile.UserProfileProvider"` and so on) from the output of `./scripts/export-realm.sh`.
Don't copy `id`, `secret`, credential hashes or `org.keycloak.keys.KeyProvider`.

## Letting Mapbox fetch the metadata by URL

Normal SSO goes through browser redirects and POSTs, so the IdP doesn't need to be reachable from the internet.
Only if Mapbox's servers must reach the IdP directly, expose it with a tunnel:

```bash
cloudflared tunnel --url http://localhost:8080
```

Set the printed `https://….trycloudflare.com` URL as `KC_HOSTNAME` in `.env` and run `docker compose up -d` to apply it.

## Troubleshooting

Check the Keycloak logs with the following command.

```bash
docker compose logs -f keycloak
```

| Symptom | Likely cause and fix |
|---|---|
| Keycloak shows `Invalid Request` / `Client not found` | The Issuer sent by Mapbox doesn't match the Client ID. Check that `MAPBOX_ACCOUNT` in `.env` (or the Client ID) has the same account name as the Audience restriction on the Mapbox screen |
| `docker compose up` stops with `required variable MAPBOX_ACCOUNT is missing` | `.env` is missing or `MAPBOX_ACCOUNT` is empty. Run `./scripts/init-env.sh` |
| Keycloak shows `Invalid signature` | The request from Mapbox isn't signed. Turn off Client signature required on the client's Keys tab |
| Mapbox shows an error | Check the Audience, that the registered certificate belongs to the current signing key, and the email address in the NameID |
| Changes to `.env` have no effect | The configuration is loaded only when the volume is empty (first start). Change it in the admin console, or recreate as in "Reset to the initial state" |

You can inspect the SAML messages sent and received with the **SAML-tracer** browser extension.

## Notes

- If SSO is made mandatory for the Mapbox organization, nobody can sign in while this IdP is down. Test with a test organization.
- Keycloak runs in development mode (`start-dev`: HTTP, embedded database). Don't use it for production.
- `.env` and `local/` contain passwords and the private key. Don't share them (both are in `.gitignore`).
