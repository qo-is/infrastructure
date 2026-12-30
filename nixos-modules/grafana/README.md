# Grafana

Serves [Grafana](https://grafana.com/) behind nginx with TLS.

## Add new user

1. Get admin credentials: `sops private/nixos-configurations/lindberg-webapps/secrets.sops.yaml`
1. Login at https://monitoring.qo.is
1. Add user at https://monitoring.qo.is/admin/users
   - new users are not admins by default - which is sufficient (least priviledge)
   - Make user "editor" or "admin" of Main Org

## Single Sign-On

`qois.kanidm-grafana` puts Grafana behind [kanidm-oauth2-proxy](../kanidm-oauth2-proxy/README.md).
Members of the kanidm group `grafana.access` can pass the proxy. `sysadmin` is a member of this group.
After the proxy, Grafana logs you in automatically with the same kanidm account.
To use a local account, open <https://monitoring.qo.is/login?disableAutoLogin>.

These paths do not go through the proxy login:

- `/api/` and `/apis/`, if the request has a service account token (`Bearer glsa_...`). Grafana verifies the token.
- `/api/health`, for the monitoring.

Basic auth and local accounts do not work without the proxy login.

The proxy has its own kanidm client. Create its secrets before the first deployment:

```bash
sops set private/nixos-modules/kanidm/lindberg-webapps.sops.yaml \
  '["kanidm"]["oauth2"]["grafana-proxy"]' "\"$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48)\""
sops set private/nixos-configurations/lindberg-webapps/secrets.sops.yaml \
  '["oauth2-proxy"]["grafana-proxy"]["cookie-secret"]' "\"$(openssl rand -hex 16)\""
```

## Secrets

Grafana credentials and its data-source encryption key live in
`private/nixos-configurations/lindberg-webapps/secrets.sops.yaml`.

The `secret_key` signs data-source secrets. It has no default since NixOS 26.05 and
must be generated once per instance. Generate and store it with:

```bash
sops set private/nixos-configurations/lindberg-webapps/secrets.sops.yaml '["grafana"]["secret_key"]' "\"`openssl rand -hex 32`\""
```

Changing this key afterwards requires re-encoding existing data-source settings.

## Storage

Dashboard and user data is stored in PostgreSQL.

## Git Sync

Config file: `nixos-modules/grafana/git-sync/repository.yaml`

Deploy:

```
gcx login --server https://monitoring.qo.is --token <grafana service account token>
export GIT_PAT=<grafana-bot Forgejo PAT>
gcx resources push -p nixos-modules/grafana/git-sync
```

## MCP

The repository's `.mcp.json` starts `grafana-mcp` (from the dev shell), which reads a
service account token from your keyring. Store the token once with:

```bash
grafana-mcp login
```
