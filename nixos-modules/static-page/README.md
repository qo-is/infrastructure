# Static Pages

This module enables static nginx sites, with data served from "/var/lib/nginx-$id/.local/state/nix/profiles/webroot".

To deploy the site, a user `nginx-$id` is added, of which a `webroot` profile can be deployed, e.g. with deploy-rs.

The page `id` defaults to the domain. Set a shorter one if `nginx-$domain` exceeds the 31 character limit of user names.

## Single Sign-On

Setting `sso = { group = "..."; port = ...; }` on a page restricts it to members of that kanidm
group, through a [kanidm-oauth2-proxy](../kanidm-oauth2-proxy/README.md) instance named after
the page id with dots replaced by dashes.
Add its secrets as described there.
`sso.imageFile` sets the page's icon in the kanidm apps listing. It defaults to the globe from
[Noto Emoji](https://github.com/googlefonts/noto-emoji) (Apache-2.0); `null` shows kanidm's default.
