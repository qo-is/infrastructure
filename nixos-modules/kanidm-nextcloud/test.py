import base64
import json
import re


def kanidm_cli(command):
    return (
        "KANIDM_URL=https://localhost:8443 KANIDM_ACCEPT_INVALID_CERTS=true "
        f"kanidm {command} --name idm_admin"
    )


def login_url(cloudDomain):
    return f"https://{cloudDomain}/apps/user_oidc/login/1"


def alternative_logins(server, caFile, cloudDomain):
    page = server.succeed(f"curl -sf --cacert {caFile} https://{cloudDomain}/login")
    state = re.search(
        r'id="initial-state-core-alternativeLogins" value="([^"]+)"', page
    )
    assert state, "expected the alternative logins on the login page"
    return json.loads(base64.b64decode(state.group(1)))


def providers(server):
    return json.loads(server.succeed("nextcloud-occ user_oidc:provider --output=json"))


def nextcloud_groups(server, user):
    info = json.loads(server.succeed(f"nextcloud-occ user:info {user} --output=json"))
    return set(info["groups"])


def oidc_login(server, caFile, cloudDomain, username, password):
    jar = server.succeed("mktemp").strip()
    landed = server.succeed(
        f"kanidm-oidc-login {login_url(cloudDomain)} {username} {password} {jar}"
    ).strip()
    assert landed.startswith(f"https://{cloudDomain}/"), (
        f"expected to land on nextcloud but got '{landed}'"
    )
    assert "/login" not in landed, f"expected to be logged in but got '{landed}'"
    user = json.loads(
        server.succeed(
            f"curl -sf --cacert {caFile} --cookie {jar} -H 'OCS-APIRequest: true' "
            f"'https://{cloudDomain}/ocs/v2.php/cloud/user?format=json'"
        )
    )
    return user["ocs"]["data"]["id"]


def test(
    acme,
    server,
    caFile,
    cloudDomain,
    kanidmDomain,
    adminPass,
    idmAdminPassword,
    subtest,
    **_,
):
    acme.wait_for_unit("pebble.service")
    server.wait_for_unit("kanidm.service")
    server.wait_for_unit("nginx.service")
    server.wait_for_unit("nextcloud-kanidm-provider.service")
    dav = f"https://{cloudDomain}/remote.php/dav/files"

    with subtest("oauth2-client-provisioned"):
        server.succeed(
            f"curl -sf --cacert {caFile} https://{kanidmDomain}"
            "/oauth2/openid/nextcloud/.well-known/openid-configuration"
        )
        server.succeed(f"KANIDM_PASSWORD={idmAdminPassword} " + kanidm_cli("login"))
        members = server.succeed(kanidm_cli("group list-members nextcloud-users"))
        assert "sysadmin@" in members, (
            f"expected sysadmin in nextcloud-users, got:\n{members}"
        )

    with subtest("provider-registered-idempotently"):
        server.succeed("systemctl restart nextcloud-kanidm-provider.service")
        registered = providers(server)
        assert len(registered) == 1, registered
        assert registered[0]["identifier"] == kanidmDomain, registered
        assert registered[0]["clientId"] == "nextcloud", registered

    with subtest("redirects-to-kanidm"):
        logins = alternative_logins(server, caFile, cloudDomain)
        assert [login["href"] for login in logins] == ["/apps/user_oidc/login/1"], (
            logins
        )
        assert logins[0]["name"] == f"Login with {kanidmDomain}", logins
        redirect = server.succeed(
            f"curl -s --cacert {caFile} -o /dev/null -w '%{{redirect_url}}' "
            f"{login_url(cloudDomain)}"
        )
        assert redirect.startswith(f"https://{kanidmDomain}/ui/oauth2"), redirect
        assert "client_id=nextcloud" in redirect, redirect
        assert "code_challenge=" in redirect, redirect

    with subtest("existing-account-linked"):
        server.succeed(
            "OC_PASS=snakeoilLocalPassword "
            "nextcloud-occ user:add --password-from-env alice"
        )
        server.succeed("nextcloud-occ group:add family")
        server.succeed("nextcloud-occ group:adduser family alice")
        server.succeed("echo snakeoilContent > /tmp/upload.txt")
        server.succeed(
            f"curl -sSf --cacert {caFile} -u alice:snakeoilLocalPassword "
            f"-T /tmp/upload.txt {dav}/alice/upload.txt"
        )

        server.succeed(
            "kanidm-test-person alice snakeoilAlicePassword nextcloud-users choir"
        )
        user = oidc_login(server, caFile, cloudDomain, "alice", "snakeoilAlicePassword")
        assert user == "alice", f"expected the existing account, got '{user}'"
        groups = nextcloud_groups(server, "alice")
        assert {"nextcloud-users", "choir", "family"} <= groups, groups
        assert "admin" not in groups, groups

        server.succeed(
            f"curl -sSf --cacert {caFile} -u alice:snakeoilLocalPassword "
            f"{dav}/alice/upload.txt | diff - /tmp/upload.txt"
        )

    with subtest("kanidm-group-removal-synced"):
        server.succeed(kanidm_cli("group remove-members choir alice"))
        oidc_login(server, caFile, cloudDomain, "alice", "snakeoilAlicePassword")
        groups = nextcloud_groups(server, "alice")
        assert "choir" not in groups, groups
        assert {"nextcloud-users", "family"} <= groups, groups

    with subtest("sysadmin-is-admin"):
        server.succeed("kanidm-test-person bob snakeoilBobPassword sysadmin")
        user = oidc_login(server, caFile, cloudDomain, "bob", "snakeoilBobPassword")
        assert user == "bob", user
        assert "admin" in nextcloud_groups(server, "bob")

    with subtest("person-without-access-refused"):
        server.succeed("kanidm-test-person carol snakeoilCarolPassword")
        server.execute(
            f"kanidm-oidc-login {login_url(cloudDomain)} carol snakeoilCarolPassword "
            "$(mktemp)"
        )
        server.fail("nextcloud-occ user:info carol")

    with subtest("password-login-still-works"):
        server.succeed(
            f"curl -sSf --cacert {caFile} -u root:{adminPass} -X PROPFIND {dav}/root/"
        )
