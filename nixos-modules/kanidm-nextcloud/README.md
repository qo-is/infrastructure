# Nextcloud Single Sign-On (kanidm-nextcloud)

`qois.kanidm-nextcloud.enable` adds a "Login with id.qo.is" button to
[cloud.qo.is](https://cloud.qo.is). The password login keeps working.

Enable it on both hosts: on the host running Nextcloud, and on the host running kanidm with
`consumerHost` set to the Nextcloud host.

The [user_oidc](https://github.com/nextcloud/user_oidc) app is registered by the
`nextcloud-kanidm-provider` service on every boot.

## Accounts

The Nextcloud user id is the kanidm short name (`preferred_username`). If a local account with
that id already exists, the login is linked to it, so its files and shares stay. Otherwise a
new account is created.

## Groups

| kanidm group | Nextcloud group |
| ----------------- | ----------------- |
| `sysadmin` | `admin` |
| `nextcloud-users` | `nextcloud-users` |
| `groups` option | same name |

Members of these groups may log in; `sysadmin` is nested into `nextcloud-users`. The groups
are synced on every login. Other Nextcloud groups are left untouched, so groups managed in
Nextcloud keep working.

```bash
kanidm group add-members nextcloud-users <person>
```

## Secrets

The client secret is shared with kanidm through the Nextcloud host's kanidm sops file:

```bash
sops set private/nixos-modules/kanidm/lindberg-nextcloud.sops.yaml \
  '["kanidm"]["oauth2"]["nextcloud"]' "\"$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 48)\""
```
