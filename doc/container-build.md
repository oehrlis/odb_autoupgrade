# Building an Oracle Home in a Container

How to run the engine inside a container image build: no TTY, MOS credentials from build secrets, nothing of the
build left in the final image. The caller (for example the `oradba-docker` image build) decides the stages; this
page describes what the engine needs and how it behaves.

## Prerequisites in the Builder Stage

<!-- markdownlint-disable MD013 MD060 -->
| Package (Oracle Linux) | Needed by | Note |
| --- | --- | --- |
| `java-11-openjdk-headless` | `au_run.sh` | Java 8 or 11 only (`AUTOUPGRADE_JAVA_SUPPORTED`). A plain `dnf install java` on OL 9 installs 17, which the wrapper refuses |
| `gettext` | `au_run.sh -config` | provides `envsubst`; minimal `oraclelinux` images lack it |
| `expect` | `au_keystore.sh --create`, `--resave` | drives the keystore console through a pty, no TTY needed |
| `unzip` | `au_update_jar.sh`, `create_home` | reads the JAR manifest; `au_update_jar.sh` stops with "unzip not found" |
| `zip` | `create_home` | AutoUpgrade checks it in "Validating Utility Availability"; `au_run.sh` names it before the run |
| `tar`, `gzip` | release tarball, keystore backup | |
<!-- markdownlint-restore -->

For 19c on Linux aarch64 use Oracle Linux 8 - see [ARM (Linux aarch64)](#arm-linux-aarch64).

## Paths

`AUTOUPGRADE_BASE` is always derived from the script location; a value from the environment is ignored with a
WARN. Point the working directories at build mounts one by one:

```bash
export AU_KEYSTORE=/tmp/au/keystore        # tmpfs of the RUN
export AU_LOG_DIR=/tmp/au/logs             # fresh per run, see below
export AU_DOWNLOAD_FOLDER=/var/cache/au    # cache mount, reused between builds
```

## Keystore from Build Secrets

The MOS keystore is created, used and discarded inside one `RUN`:

- Passwords come from files: `--mos-pass-file`, `--ks-pass-file` (owned by the build user, not group or world
  readable). With BuildKit: `RUN --mount=type=secret,id=mos_pass,uid=54321,mode=0600`
- The keystore lives in a `tmpfs` mount of the same `RUN` - never in a layer, not in the builder cache
- Create the keystore and run the download in the same `RUN`. An auto-login keystore (`--auto-login YES`) is
  bound to host and OS user; opened in another container it fails with "Loading auto-login keystore failed"
- `-noconsole` downloads need an auto-login keystore (`YES` or `SHARED`)

```dockerfile
RUN --mount=type=secret,id=mos_user,uid=54321 \
    --mount=type=secret,id=mos_pass,uid=54321,mode=0600 \
    --mount=type=secret,id=ks_pass,uid=54321,mode=0600 \
    --mount=type=tmpfs,target=/tmp/au \
    --mount=type=cache,target=/var/cache/au,uid=54321 \
    export AU_KEYSTORE=/tmp/au/keystore AU_LOG_DIR=/tmp/au/logs AU_DOWNLOAD_FOLDER=/var/cache/au \
 && bin/au_keystore.sh --create --workdir "${AU_KEYSTORE}" \
        --mos-user "$(cat /run/secrets/mos_user)" \
        --mos-pass-file /run/secrets/mos_pass --ks-pass-file /run/secrets/ks_pass \
 && bin/au_keystore.sh --check --allow-unverified --workdir "${AU_KEYSTORE}" \
 && bin/au_run.sh --profile 19.33-arm -config etc/au_patch.cfg -patch -mode download -noconsole
```

### Keystore Check without mkstore

The builder has no Oracle Home yet, so `mkstore` is missing and the key pair `PKEY1` / `PKEY2` cannot be
verified. `au_keystore.sh --check` then exits 2 (warnings only). `--allow-unverified` accepts exactly this case:
the WARN stays, the exit code is 0. Every other finding (permissions, owner, symlink, missing wallet) still exits
with 1. A fresh `--create` always writes the key pair.

### Diagnostics

- `-v` shows the console dialog; every MOS and keystore password is replaced by `********`. The console echoes
  typed input, so the raw output is never logged
- Without `-v`, a console that exits non-zero prints its last 20 output lines to stderr, passwords masked - for
  example "AutoUpgrade JAR not found" from `au_run.sh`
- `AU_KEYSTORE_TIMEOUT` (seconds, default 120) is the wait per console prompt. On a timeout the error names the
  last console output, so a changed prompt of a newer AutoUpgrade is visible in the build log
- A prompt answered more often than the dialog needs (for example a command the console rejects) aborts the run
  instead of looping

## Log Directory per Run

AutoUpgrade resumes an unfinished job it finds in `global_log_dir` instead of starting a new one - an aborted
`create_home` is picked up again with its old error. In a build:

- use a fresh `AU_LOG_DIR` per run (a `tmpfs` mount, or a time stamp in the path), or
- pass `-clear_recovery_data` before a new attempt with the same log directory

Copy the logs you want to keep out of the `tmpfs` before the `RUN` ends.

## Download Configuration

For `-mode download` the renderer drops every `patch1.home_settings.*` line and names it in the log. A download
creates no home, and AutoUpgrade would otherwise check the OS groups (`osdba_group`, ...) against the build user
("The current user is not a member of the dba group"). The same `etc/au_patch.cfg` and profile then serve download
and `create_home` without changes.

`global.keystore` is rendered for `-mode download` and for the keystore console (`-load_password`, no mode), and
dropped for `create_home` and `deploy`.

The pin file `au_patch.env` in the download folder carries `AU_PATCH` only. With a cached download folder from an
ARM run, a later `create_home` without `--profile` validates `CSPU` against the default `LINUX.X64` and stops with
`VCP_CSPU_UNSUPPORTED_ON_LINUX`: pass the same `--profile` (or `AU_PLATFORM` and `AU_TARGET_VERSION`) to every
download, create_home and deploy call. Calls without a patch mode (`-version`, the keystore console) do not
validate the patch list.

## ARM (Linux aarch64)

The shipped profile `19.33-arm` requests `RU:19.33,OPATCH,OJVM:19.33,DPBP,CSPU` for `AU_PLATFORM=ARM.X64`:

- no `MRP` - MRP is Linux x86-64 only; on ARM the monthly patch is `CSPU`
- `AU_GOLD_IMAGE=NO` - Oracle gold images are LINUX.X64 only (`VDGI_LINUX_X64_REQUIRED`)
- measured 2026-12-02 with AutoUpgrade 26.7.2.261111: RU, OJVM and DPBP 19.33, OPatch and CSPU 19.33.0.0.261117
  downloaded for `ARM.X64`

### Base Release for create_home

Without a gold image, `create_home` needs the base release in the download folder. For 19c ARM that is the OTN
download `LINUX.ARM64_1919000_db_home.zip` (19.19, 2'415'583'176 bytes,
SHA256 `44e9fa1b5ca84781bb496fe200b9bd648438819f053b4227b74e5622d959f125`). It needs a license acceptance on OTN and
is never fetched by the engine.

```bash
sha256sum LINUX.ARM64_1919000_db_home.zip    # compare with the value above
cp LINUX.ARM64_1919000_db_home.zip "${AU_DOWNLOAD_FOLDER}/"
bin/au_run.sh --profile 19.33-arm -config etc/au_patch.cfg -patch -mode create_home -noconsole
```

In a container build, bind-mount the zip into the download folder (`RUN --mount=type=bind`) instead of copying it,
so it never lands in a layer. AutoUpgrade installs the base release and applies the RU on top.

### Oracle Linux 8, not 9, for 19c ARM

Measured 2026-12-02 (AutoUpgrade 26.7.2.261111, Docker arm64):

<!-- markdownlint-disable MD013 MD060 -->
| Host | Result |
| --- | --- |
| `oraclelinux:8` aarch64 | `create_home` 19c EE with RU 19.33 green: 7.6 min, home 8.0 GB, of which `.patch_storage` 2.1 GB |
| `oraclelinux:9` aarch64 | fails: the 19.19 installer needs `libnsl.so.2`, which no OL 9 aarch64 package provides; `oracle-database-preinstall-19c` does not exist for OL 9 aarch64 either |
<!-- markdownlint-restore -->

Without the preinstall RPM, create the groups (`oinstall`, `dba`, `oper`, `backupdba`, `dgdba`, `kmdba`,
`racdba`) and the `oracle` user yourself; `au_gen_config.sh --groups-standard` uses the same names.

## Related

- [Keystore and JAR](keystore-and-jar.md) - keystore lifecycle and auto-login modes
- [Patch Profiles](patch-profiles.md) - profile format and shipped profiles
- [Oracle Home Management](oracle-home.md) - create_home, edition, OS groups
- [Proxy and Truststore](proxy-and-truststore.md) - builds behind a proxy
