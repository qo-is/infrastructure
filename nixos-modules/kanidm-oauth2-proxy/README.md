# Single Sign-On Proxy (kanidm-oauth2-proxy)

`qois.kanidm-oauth2-proxy.<name>` puts an nginx virtual host behind a login at
[id.qo.is](https://id.qo.is). Each entry runs its own `oauth2-proxy-<name>` service on a
loopback `port` and registers its own kanidm OAuth2 client `<name>`, so sites on unrelated
domains each keep their own cookies and access groups.

Members of the groups in `roles` may log in; `allowedGroups` lists the `groups` claim values
nginx lets through. The virtual host's content (root, locations, TLS) is configured by the
using module. An optional `imageFile` (SVG, PNG, JPEG, GIF or WebP) replaces kanidm's default
icon in the apps listing.

## Secrets

Per instance, a client secret shared with kanidm and a cookie secret of the serving host:

```bash
export NAME=<name>
sops set private/nixos-modules/kanidm/lindberg-webapps.sops.yaml \
  "[\"kanidm\"][\"oauth2\"][\"$NAME\"]" "\"$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48)\""
sops set private/nixos-configurations/lindberg-webapps/secrets.sops.yaml \
  "[\"oauth2-proxy\"][\"$NAME\"][\"cookie-secret\"]" "\"$(openssl rand -hex 16)\""
```

## Access

Add persons to the instance's group:

```bash
kanidm group add-members <group> <person>
```
