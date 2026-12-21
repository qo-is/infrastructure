# Static Pages

This module enables static nginx sites, with data served from "/var/lib/nginx-$domain/.local/state/nix/profiles/webroot".

To deploy the site, a user `nginx-$domain` is added, of which a `webroot` profile can be deployed, e.g. with deploy-rs.

## Single Sign-On

Setting `sso = { group = "..."; port = ...; }` on a page restricts it to members of that kanidm
group, through a [kanidm-oauth2-proxy](../kanidm-oauth2-proxy/README.md) instance named after
the domain with dots replaced by dashes (e.g. `travels-fabianhauser-ch`).
Add its secrets as described there.
