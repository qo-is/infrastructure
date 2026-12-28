# Nextcloud

Running on [cloud.qo.is](https://cloud.qo.is), contact someone from the board for administrative tasks.

At this time, we do not enforce any size limits or alike.

We have some globally configured shared folders for our family members.

For user documentation, refer to the [upstream Nextcloud docs](https://docs.nextcloud.com/server/stable/user_manual/en/). Clients can be downloaded from [nextcloud.com/install](https://nextcloud.com/install/).

## Single Sign-On

Besides their password, users can log in through [id.qo.is](../kanidm/README.md) (`qois.kanidm-nextcloud`).
A login links to the local account whose id equals the kanidm short name, or creates one.
Members of `nextcloud-users` may log in; `sysadmin` is nested into it and maps to `admin`.
Groups are synced on every login: `sysadmin`, `nextcloud-users` and those in the `groups` option.
The client secret lives at `["kanidm"]["oauth2"]["nextcloud"]` in
`private/nixos-modules/kanidm/lindberg-nextcloud.sops.yaml`.

## Administrators

Members of `sysadmin` get `admin` through single sign-on.
NixOS manages no admin account: the local `root` account is kept, and further local admins are created with
`OC_PASS=... nextcloud-occ user:add --password-from-env --group admin <username>`.

## Backup / Restore

1. Stop all related services: nextcloud, php-fpm, redis etc.
1. (mabe dump redis data?)
1. Import Database Backup
1. Restore `/var/lib/nextcloud`, which is currently a bind mount on `lindberg`'s `/mnt/data` volume
1. Resync nextcloud files and database, see [nextcloud docs](https://docs.nextcloud.com/server/latest/admin_manual/maintenance/restore.html)
