# Troubleshooting

Recurring cases from real runs. Each entry has the symptom, the cause and the fix. For network problems start with
`bin/au_check_connectivity.sh`; it reports the env files, endpoints, truststore, JAR and keystore in one run.

## Env file refused: directory or file is group/world-writable

Symptom: `au_run.sh` (or another script) stops at start-up with a message like

```text
level-5 (extension): directory '/opt/odb_autoupgrade/etc' containing file is group/world-writable (no sticky bit), refusing - fix: chmod go-w '/opt/odb_autoupgrade/etc'
```

Cause: since 0.6.0 an env file is only sourced when the file and its directory are not group or world writable and
belong to the current user or root. On hosts with `umask 002` the directory created by an install is group writable,
which shows up only at the first real run.

Fix: remove the write bit as named in the message, `chmod go-w <dir> <file>`. `au_check_connectivity.sh` reports every
env file level (`AUTOUPGRADE_ENV_FILE`, `${ORADBA_CONFIG_DIR}/autoupgrade.env`, `etc/autoupgrade.env`) as `[FAIL] env
file ...` with the same fix, before the first real run. Background: [Configuration](configuration.md#file-security-rules).

## Keystore console errors

Symptom: `au_keystore.sh` stops with a console error, a timeout or "last console output".

Cause: the keystore is created and checked through the AutoUpgrade console (`-patch -load_password`). The script
answers its prompts; a different prompt, a wrong password or a slow container ends the dialog.

Fix:

- Read the printed output first: without `-v` a failing console prints its last 20 lines, masked, to stderr.
- Run again with `-v` for the full dialog; every password is replaced by `********`.
- A timeout names the last console output. Raise the wait per prompt with `AU_KEYSTORE_TIMEOUT` (seconds, default
  120), for example `AU_KEYSTORE_TIMEOUT=300 bin/au_keystore.sh ...`.
- `TDE104` / "Loading auto-login keystore failed": an auto-login keystore (`cwallet.sso`) is bound to the host and OS
  user that created it. Create it on the target host or use `--auto-login SHARED`
  (portable, weaker: anyone with the files can use the MOS credentials).

Details: [Keystore and JAR](keystore-and-jar.md), container builds: [Building in a Container](container-build.md).

## TLS inspection or proxy: PKIX error, handshake failure, 407

Symptom: downloads fail with `PKIX path building failed`, a TLS handshake error, HTTP 407 or a hang, while a browser
reaches the same host.

Cause: a TLS-inspecting proxy re-signs the certificates with a corporate CA that the JDK does not trust, or the proxy
is not passed to Java.

Fix: run `bin/au_check_connectivity.sh`; a `[WARN] ... non-public issuer - TLS inspection?` names the host. Then
follow [Proxy and Truststore](proxy-and-truststore.md) (proxy variables, adding the corporate CA to the truststore)
and hand the host list from [Network Endpoints](network-endpoints.md) to the network team.

## Pin file conflicts: the patch list is not what the profile says

Symptom: `create_home` or `deploy` uses another patch list than `--profile` names, or a WARN reports a pin with a
different value.

Cause: the order is caller environment, then `patches/<profile>/au_patch.env` (the pin written after a download),
then the profile. A pin written by an earlier download wins over the profile; an exported `AU_PATCH` wins over both.
`au_patch_pin.sh` does not overwrite a pin with a different value.

Fix: look at the line `Patch list.: ... (pinned by ...)` in the run output. Delete the pin or run
`au_patch_pin.sh --force <folder>` to replace it, run `unset AU_PATCH` when the environment is the cause, and pass the
same `--profile` to download, create_home and deploy. Details: [Patch Profiles](patch-profiles.md#pinning-au_patch_pinsh).

## CSPU rejected on LINUX.X64

Symptom: `VCP_CSPU_UNSUPPORTED_ON_LINUX` for a patch list containing `CSPU`.

Cause: for 19c and 23ai AutoUpgrade accepts `CSPU` only on non-Linux platforms; on LINUX.X64 the monthly patch is
`MRP`. `CSPU` is valid on `ARM.X64`. The error also appears when a pin file from an ARM download meets a later
`create_home` that runs with the default platform `LINUX.X64`.

Fix: use `MRP` instead of `CSPU` on LINUX.X64, or pass the same `--profile` (or `AU_PLATFORM` and
`AU_TARGET_VERSION`) to every call. See [Building in a Container](container-build.md#arm-linux-aarch64).

## oradba_extension.sh: "No releases found"

Symptom: `oradba_extension.sh add oehrlis/odb_autoupgrade` prints `No releases found, checking for tags...`.

Cause: the message appears whenever the GitHub API call fails, not only when a repository has no release (typo in the
repository name, API rate limit, proxy blocking `api.github.com`). The installer may then fall back to the main branch
archive and report success.

Fix: see [Installation](installation.md#no-releases-found), including the offline install.
