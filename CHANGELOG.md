# Changelog

## Unreleased

### Added

- `make validate-cfg` (`scripts/validate_cfg.sh`) renders `etc/au_patch.cfg` for `-mode download` with each shipped
  profile (or `PROFILES=...`) and lets AutoUpgrade check it offline in the tools image
  `AU_TOOLS_IMAGE:AU_TOOLS_TAG` (default `ghcr.io/oehrlis/oradba-au-tools:26.7.3.261211`, built by oradba-docker),
  config over stdin, `--network none`, `--platform linux/amd64`. Valid = the run reaches the MOS keystore stage
  without a config check message. Missing image: `docker pull`, then exit 3 with the oradba-docker build command -
  never a silent skip. Site config and `AU_*` from the shell are ignored; gold image profiles are checked with
  `gold_image=NO` and named. `make check-validate-cfg` proves a broken profile
  (`tests/fixtures/profiles/broken-mrp-arm.profile`, MRP on ARM) is refused. Not in `make ci` until the image is on
  ghcr (#21)
- `au_gen_config.sh` and `au_run.sh` render `patch1.home_settings.binopt.<opt>` for `asm dm dnfs jox olap part rac rat
  sdo uniaud` from `AU_BINOPT_<OPT>` (`YES`/`NO` in any case, `ON`/`OFF` accepted, rendered `yes`/`no`), so a gold
  image home without `source_home` can be relinked with the expected binary options before deploy. `au_gen_config.sh`
  gets `--binopt <opt>=<yes|no>` (repeatable) and `--binopt-from <home>` (reads `asm`, `rac`, `jox` from
  `rdbms/lib/libknlopt.a`; `ols` has no key and is skipped, named). With a `source_home` the keys are dropped and
  named because AutoUpgrade derives them; modes other than `create_home` and `deploy` drop them as well. Any other
  value stops the run. Key names: AutoUpgrade patch parameters (docs.oracle.com, 19c to 26ai). The rendered config
  was not run through AutoUpgrade config validation here (#19)
- `au_check_connectivity.sh` reports every env file level `au_load_config` would read (`etc/autoupgrade.env`,
  `${ORADBA_CONFIG_DIR}/autoupgrade.env`, `AUTOUPGRADE_ENV_FILE`) in a new "Env Files" section: FAIL with the
  `chmod go-w` fix when the file or its directory is group/world-writable (same check as `au_load_config`), FAIL for a
  missing `AUTOUPGRADE_ENV_FILE`. An unsafe level is no longer fatal for the pre-flight check; it is not loaded and the
  other checks still run (#18)
- `doc/troubleshooting.md`: env file refused, keystore console errors and `AU_KEYSTORE_TIMEOUT`, TLS inspection and
  proxy, pin file conflicts, `CSPU` on LINUX.X64, "No releases found"; linked from `doc/index.md` (#22)

### Changed

- The script version comes from `VERSION` at runtime (`AU_VERSION` in `lib/common.sh`, `unknown` when the file is
  missing). The 16 hardcoded `Version` header lines and `SCRIPT_VERSION` values are gone; a release bump touches
  `VERSION` and the `.extension` metadata only. `--version` now also works in `au_run.sh` (wrapper option, AutoUpgrade
  keeps `-version`) and `au_check_connectivity.sh`; `au_keystore.sh` prints a leading `v` like the other scripts.
  A bats test fails when a script or library hardcodes the release version (#24)
- `release.yml` fails with a clear error when `doc/release_notes/v<version>.md` is missing instead of publishing a
  generic text that still pointed to `make install` and `au_download.cfg` (#23)

## 0.6.5 - 2026-12-14

### Added

- `AU_RESTORATION` (`YES`/`NO`, any case) renders `patch1.restoration` in `etc/au_patch.cfg` - the guaranteed
  restore point of `-mode deploy` can be switched off. Needed for Standard Edition 2, which has no Flashback
  Database. Empty keeps the AutoUpgrade default; the key is rendered for `deploy` and `analyze` only and dropped
  (named) for other modes; any other value stops the run (`au_check_restoration`)

### Fixed

- `make lint-shell` is green again with shellcheck 0.12.0: SC2337 (`grep -q` at the end of a pipe under `pipefail`)
  in `bin/au_gen_config.sh` and `bin/au_home_verify.sh` is fixed with a here-string, behaviour unchanged
- The Claude Code markdownlint hook in `.claude/settings.json` was a silent no-op: it read
  `$CLAUDE_TOOL_OUTPUT_PATH`, which Claude Code does not set. `.claude/hooks/markdownlint-fix.sh` reads the file
  path from the hook input on stdin, runs on Write and Edit, and reports remaining findings and missing tools
- `make version-bump-{patch,minor,major}` fell back to BSD-only `sed -i` with an empty suffix argument, which
  breaks with GNU sed first in PATH. The `.extension` version is now set with `perl -pi -e`, and a failed update
  stops the target

### Changed

- Local working material leaves the public repository: `tasks/` is a symlink into a private notes checkout,
  `.claude/aitk.toml`, `CLAUDE.local.md`, `.claude/settings.local.json`, `prompts/` and `.mcp.json` are gitignored;
  `make lint-markdown` skips `tasks/` and `ref/`
- `CLAUDE.md`, `doc/design.md`, `doc/installation.md` and `doc/upgrade-0.6.0.md` no longer name the private
  predecessor repository
- The markdownlint hook moves from the tracked `.claude/settings.json` to the local `.claude/settings.local.json`;
  `.claude/hooks/markdownlint-fix.sh` stays in the repository
- `doc/design.md` drops the interim private image build repository from the repository map and the migration order

### Removed

- `.claude/aitk.toml` from version control - local installation data, rewritten by `aitk init`

## 0.6.4 - 2026-12-02

### Fixed

- `au_run.sh` validated `AU_PATCH` on every call: a pin file `au_patch.env` from an `ARM.X64` download (`CSPU`)
  stopped `-version` (the install check of `au_update_jar.sh`) and the keystore console (`au_keystore.sh --create`)
  with `VCP_CSPU_UNSUPPORTED_ON_LINUX`, because those calls default to `LINUX.X64`. The patch list is now validated
  only for `-mode download`, `create_home` and `deploy`
- A failed `AU_PATCH` validation names the checked `AU_PATCH`, `AU_TARGET_VERSION` and `AU_PLATFORM` and how to set
  the platform
- `au_keystore.sh`: a console that fails without any output says "no console output" instead of an empty list

### Changed

- `doc/container-build.md`: the pin file carries `AU_PATCH` only - pass the same `--profile` (or `AU_PLATFORM`,
  `AU_TARGET_VERSION`) to every download, create_home and deploy call

## 0.6.3 - 2026-12-02

### Fixed

- `au_keystore.sh --create` and `--resave` without `-v` swallowed every error of the console and of `au_run.sh`
  (for example "AutoUpgrade JAR not found"); only the ERR trap line of `au_keystore.sh` was left. A console that
  exits non-zero now prints its last 20 output lines to stderr, passwords masked

## 0.6.2 - 2026-12-02

### Added

- `doc/container-build.md` - building an Oracle Home in a container image build: prerequisites (Java 8/11,
  `gettext`, `expect`, `unzip`, `zip`), paths, keystore from build secrets in a `tmpfs`, keystore and download in
  one `RUN`, a fresh log directory per run, ARM base release and Oracle Linux 8 for 19c ARM
- Profile `19.33-arm` for Linux aarch64 (`ARM.X64`): `RU:19.33,OPATCH,OJVM:19.33,DPBP,CSPU`, no MRP, no gold
  image
- `au_keystore.sh --check --allow-unverified`: exit 0 instead of 2 when only the key pair is unverified (no
  `mkstore`, e.g. a builder without an Oracle Home); the WARN stays, failures still exit 1
- `AU_KEYSTORE_TIMEOUT` - seconds to wait for each keystore console prompt (default 120); a timeout names the last
  console output
- `au_run.sh -mode create_home` names a missing `zip` or `unzip` before the run (AutoUpgrade checks both)

### Fixed

- `au_keystore.sh --create` failed: `global.keystore` was dropped for `-load_password` (no `-mode`), AutoUpgrade
  stopped with "global.keystore configuration parameter is required". It is now dropped only for other modes
- `au_keystore.sh --create` and `--resave` ran into the 120 s timeout: the `MOS>` pattern was anchored with `^`
  (expect anchors at the start of the unmatched buffer) and the auto-login pattern expected `[YES]` instead of
  `[YES|NO|SHARED]`
- `au_keystore.sh --resave` looped on `group mos`: an existing keystore opens with group `mos` active and the
  prompt stays `MOS>`. The dialog is now `group mos`, `save`, `exit`; a prompt seen more often than the dialog needs
  aborts the run
- Security: `au_keystore.sh -v` could print the MOS and keystore passwords, because the console echoes typed input.
  `-v` now shows the dialog with every password masked
- `-mode download` checked the OS groups of `home_settings` against the current user ("not a member of the dba
  group"): `patch1.home_settings.*` is dropped for download and named in the log
- `au_update_jar.sh` without `unzip` reported "not an AutoUpgrade JAR"; it now stops with "unzip not found".
  `au_check_connectivity.sh` and `au_keystore.sh --check` name the missing `unzip` instead of skipping silently
- `au_update_jar.sh` warned "au_run.sh -version returned non-zero" after a good install: `| head -5` under
  `pipefail` killed the writer with SIGPIPE
- `au_keystore.sh --check` printed an ERROR stack trace for exit code 2 (warnings only)
- `doc/installation.md` and `README.md` named "Java 8 or later"; the wrapper accepts Java 8 and 11

### Changed

- CI installs `expect`, `zip` and `unzip`; the keystore console tests run the real `expect` against the dialog
  recorded with AutoUpgrade 26.7.2.261111 (`tests/fixtures/fake_au_console.sh`)

## 0.6.1 - 2026-10-14

### Added

- `doc/network-endpoints.md` - endpoint table for network teams (purpose, when needed, public source), TLS
  inspection, connectivity check, change request template
- `au_check_connectivity.sh` checks `edelivery.oracle.com` (latest AutoUpgrade, listed by the Upgrade Guide)

### Fixed

- `au_gen_config.sh --groups-standard` rendered no `os*_group` lines: unset `AU_GROUP_*` now default to the
  preinstall names (`dba`, `oper`, `backupdba`, `dgdba`, `kmdba`, `racdba`), set values are kept (#7)
- `au_run.sh --dry-run` printed only the java command line: it now prints the rendered config on stdout with
  secret values masked, as documented (#6)
- Prerequisites name `gettext` (`envsubst`) and `expect`; minimal `oraclelinux:9` images lack `gettext` (#5)
- `au_validate_profile` warned `unknown keyword 'JDK'` on every profile load: `JDK`, `OCW` and `GI` (also with
  version) are valid, the same set `au_patch_pin.sh` accepts
- `au_patch_pin.sh --resolve-mrp` kept the `MRP` keyword silently when `patches_info.json` has no MRP entry (the
  case in every measured download); it now prints a WARN
- `doc/installation.md` was still the generic extension template: it now names the repository
  `oehrlis/odb_autoupgrade`, covers the OraDBA online and offline install (`sha256sum -c`), update, standalone
  install, and explains the misleading "No releases found" message of `oradba_extension.sh`
- The release tarball did not contain `doc/` although `.extension` declares `provides: doc: true`; it now ships
  `doc/`, `jar/README.md` and `patches/README.md`
- `doc/proxy-and-truststore.md` documented exit code 2 of `au_check_connectivity.sh` as "checks skipped"; it means
  warnings only. Endpoint sources now cite the Oracle Upgrade Guide instead of jar internals

### Changed

- `cputest-example` profile and the CPU-test workflow in `doc/patch-profiles.md`: the monthly patch is requested
  by keyword (`AU_PATCH=RU:19.32,OPATCH,OJVM:19.32,DPBP,JDK,MRP`, `AU_GOLD_IMAGE=YES`), the MOS patch number is a
  header record only - the convention of the `cpu-patch-tests` profiles. The `99999999` placeholder is gone
- `au_run.sh --dry-run` output: the rendered config goes to stdout, the command line stays on stderr

## 0.6.0 - 2026-10-12

### Added

- `lib/common.sh` (port of the odb_datasafe library), `lib/au_env.sh`, `lib/au_net.sh`, `lib/au_tools.sh`;
  `lib/au_lib.sh` is now the loader
- `bin/template.sh` - script template for new tools
- `etc/au_patch.cfg` - one template for download, create_home and deploy; empty values are dropped and named,
  mandatory values are checked per mode, `global.keystore` is rendered for download only
- Configuration precedence: caller > `AUTOUPGRADE_ENV_FILE` > `${ORADBA_CONFIG_DIR}/autoupgrade.env` >
  `etc/autoupgrade.env` > pin file > defaults; every loaded or refused file is named
- `au_run.sh` prints the `VDGI_*` / `GOLD_IMAGE` lines of the patching log after a download
- Patch profiles (`--profile`, `etc/profiles/`): `recommended`, `19.32`, a CPU-test example with a pinned MRP
  number and a 21c CSPU example; search path `AU_PROFILE_DIR` > OraDBA site directory > `etc/profiles`
- `au_patch_pin.sh` (pin `AU_PATCH` from `patches_info.json`, `--resolve-mrp`) and `au_patch_verify.sh` (size and
  SHA-256 of every listed file); `au_run.sh` pins automatically after a download (`--no-pin`)
- `AU_EDITION` (EE default without source home, SE2) and `AU_GROUP_*` (preinstall names by default, derived from
  the source home `config.c`); example site group profile `etc/groups/os-fixed-gid.env`
- `au_log_cleanup.sh` - lists by default, deletes with `--delete --yes`, never touches the files AutoUpgrade reuses
- `au_gen_config.sh` (per-host create_home configuration, home naming `product/<RU>` with `_2`/`_3`),
  `au_home_verify.sh` (patches, binary options, groups, edition), `au_goldimage.sh` (create, verify and install a
  self-built gold image; `root.sh` is printed, never run)
- `au_keystore.sh --check`, `--resave`, `--backup` and `etc/au_keystore.cfg`; `au_update_jar.sh` version
  compare with downgrade guard, `--from`, `--sha256`, `--keep`, re-save warning; `AU_JAR_DIR`
- Documentation: configuration, patch profiles, Oracle homes and gold images, keystore and JAR, log cleanup,
  upgrade to 0.6.0
- `doc/design.md` - Phase 2 design: inventory legacy vs target, target architecture, configuration precedence,
  gold image paths, patch profiles, one template `au_patch.cfg` for all modes, edition and OS groups,
  cross-repository ownership, field findings mapping, work packages and decisions

### Changed

- Legacy configurations removed: `download_RU19.*.cfg`, `download_patch.cfg`, `download_test.cfg`,
  `sample_*.cfg`, `test.cfg`, and `bin/extension_tool.sh`
- The release tarball has normalized permissions (directories 755, files 644, scripts 755) and the `.sha256`
  file names only the tarball, so `sha256sum -c` works on the target host
- bash 4.2 or later is required (Oracle Linux 8/9; Homebrew bash on macOS)
- The 0.5.0 templates `au_download.cfg`, `au_create_home.cfg`, `au_deploy.cfg` print a deprecation warning
- Env files are refused when their directory is group or world writable - run `chmod go-w` on `etc/` and the
  site configuration directory

### Security

- `patches_info.json` is treated as untrusted: verification fails on parse errors, missing hashes and unsafe
  file names; pinned values are validated (RU version, patch numbers, keyword allow-list)
- Profiles get the same file checks as env files and are parsed, never sourced; profile values and group names
  are validated wherever they enter a configuration or installer response file
- Log cleanup refuses directories that contain Oracle homes or inventories or are ancestors of ORACLE_BASE,
  ORACLE_HOME, the download folder or the keystore
- Binaries from a given Oracle home run only when owned by the user or root and not writable by others; gold
  image zips are checked for path traversal before extraction
- Keystore passwords never reach child processes; manifest versions are validated before comparison
- Env files are opened once and checked on the open file (owner by numeric uid, mode, parent directories
  including every symlink hop), then sourced from that file descriptor
- Higher configuration levels are chosen from the caller environment only, never by a lower-level file
- Readonly conflicts, template lines without `=`, duplicate `-mode` and missing `envsubst` abort with a message;
  renderer temp files are removed on every exit
- Keystore backups refuse a backup root inside the keystore; `--workdir .` and `..` are resolved first
- Version comparison covers every dotted part, so a downgrade in a fourth part is no longer seen as equal
- Release tarball entries carry owner 0/0 instead of the build user

## 0.5.0 - 2026-10-08

### Added

- **Proxy and truststore handling** in `bin/au_run.sh` (fixes PKIX
  `unable to find valid certification path` behind proxies with TLS inspection)
  - Proxy from `AUTOUPGRADE_PROXY` > `https_proxy` > `HTTPS_PROXY` > `http_proxy` > `HTTP_PROXY`,
    `none` disables; credentials in the URL are stripped with a warning
  - Exports a sanitized lowercase `https_proxy` (the only proxy variable AutoUpgrade reads) and passes
    `-Dhttps.proxyHost/Port`, `-Dhttp.proxyHost/Port`, `-Dhttp.nonProxyHosts` (from `no_proxy`)
  - OS truststore (`/etc/pki/ca-trust/extracted/java/cacerts`, `/etc/ssl/certs/java/cacerts`) instead of
    the Oracle Home JDK cacerts; override with `AUTOUPGRADE_TRUSTSTORE` (`none` = JDK default)
  - `AUTOUPGRADE_JAVA_HOME`, `AUTOUPGRADE_JAVA_OPTS`, `AUTOUPGRADE_JAVA_SUPPORTED`,
    `AUTOUPGRADE_DEBUG_SSL`, `AUTOUPGRADE_DRY_RUN`; JVM options on the command line, not `JAVA_TOOL_OPTIONS`
- `lib/au_lib.sh` - shared Java, proxy, truststore, env file and config checks
- `etc/autoupgrade.env.example` - optional site settings and template variables
- Generic templates `etc/au_download.cfg`, `etc/au_create_home.cfg`, `etc/au_deploy.cfg` - no file per RU;
  one patch list `AU_PATCH` (default `RECOMMENDED`, pinned via `patches/au_patch.env`), gold image via
  `AU_GOLD_IMAGE=YES`, create_home and deploy without keystore
- `bin/au_check_connectivity.sh` - pre-flight check of endpoints, TLS issuer, keystore and JAR version
- `doc/proxy-and-truststore.md` - symptom, cause, configuration, required network endpoints
- BATS tests for the wrapper, the library and the connectivity check

### Changed

- Scripts renamed to the `au_` prefix: `au_run.sh`, `au_update_jar.sh`, `au_keystore.sh`; the old names
  remain as deprecation shims until 1.0
- `au_keystore.sh` runs AutoUpgrade through `au_run.sh` (proxy, truststore) and answers the 26.x auto-login
  prompt (`--auto-login YES|SHARED|NO`)
- `etc/autoupgrade.env` no longer overrides variables set by the caller
- Java version check is configurable; Oracle Home JDK is preferred over `PATH`
- Config files abort with a list of unset variables instead of expanding them to empty strings
- `.gitignore` and `.checksumignore` exclude keystore, JAR, patches, logs and `etc/autoupgrade.env`

### Security

- `etc/autoupgrade.env` is refused unless owned by the current user and not group/world writable; caller
  variables are restored without `eval`
- `patches/au_patch.env` is parsed (only `AU_PATCH=`), never sourced, with ownership and permission checks
- `envsubst` expands only the variables referenced in the config; values with newlines are rejected
- Proxy URL parsing strips credentials reliably (also with `/` in the password) and validates host and port
- `-Djavax.net.ssl.trustStorePassword` is passed only when `AUTOUPGRADE_TRUSTSTORE_PASS` is set
- `au_keystore.sh`: passwords on the command line require `--insecure-argv`; passwords are not inherited
  by AutoUpgrade; `umask 077`, keystore directory `0700`, symlinks refused, WARN for `--auto-login SHARED`
- `au_check_connectivity.sh`: curl verifies against the same truststore as Java; truststore errors are FAIL;
  issuer check matches the CA organisation exactly across all redirect hops
- `au_update_jar.sh`: HTTPS-only download, zip and size check, SHA-256 printed

### Fixed

- AutoUpgrade exit code is propagated by the wrapper
- Wrapper aborts when the `-config` file is not found
- Temporary config is removed reliably (portable `mktemp`, `trap`)

## 0.4.0 - 2026-02-17

### Added

- **Optional extension etc hook scaffolding**
  - Added explicit `.extension` metadata flags:
    - `load_env: false`
    - `load_aliases: false`
  - Added `etc/env.sh` as optional environment hook
  - Added `etc/aliases.sh` as optional aliases hook
  - Hook support is disabled by default and can be enabled explicitly per extension

### Documentation

- Added release notes for v0.4.0: `doc/release_notes/v0.4.0.md`
- Updated README and documentation index with env/alias hook usage details

## 0.3.1 - 2026-01-13

### Added

- **Release Notes Documentation** - Comprehensive release notes for version 0.3.1
  - Added `doc/release_notes/v0.3.1.md` - Enhanced release workflow
  - Detailed documentation of workflow improvements and features
  - Professional format with usage examples and best practices
  - Existing `doc/release_notes/v0.3.0.md` retained

### Changed

- **Release Workflow Enhancement** - Smart release notes generation
  - Updated `.github/workflows/release.yml` to check for version-specific release notes
  - Workflow now uses detailed release notes from `doc/release_notes/v{VERSION}.md` if available
  - Falls back to comprehensive generic notes with proper odb_autoupgrade branding
  - Improved documentation links specific to autoupgrade operations
  - Better user experience with professional release documentation
  - Generic fallback includes installation and usage instructions

## 0.3.0 - 2026-01-12

### Changed

- **Development Workflow Enhancement**: Synchronized with oradba_extension template v0.3.0
  - Comprehensive Makefile with color-coded output and extensive help system
  - Added categorized help with Development, Build, Version, CI/CD, and Tools sections
  - New targets: `format`, `format-check`, `check`, `ci`, `pre-commit`, `tools`, `info`, `status`
  - Version management targets: `version-bump-patch`, `version-bump-minor`, `version-bump-major`, `tag`
  - Quick shortcuts: `t` (test), `l` (lint), `f` (format), `b` (build), `c` (clean)
  - Improved error messages and tool installation guidance
  - Better formatting with consistent indentation and structure

- **CI/CD Improvements**:
  - Updated GitHub Actions workflows to use Makefile targets
  - CI workflow now uses `make lint-shell` and `make lint-markdown` for consistency
  - Release workflow simplified to use `make ci` for all checks and build
  - Centralized CI logic in Makefile for better maintainability

- **Documentation**:
  - Enhanced README.md Integrity Checking section with more details
  - Added "Common use cases" description for `.checksumignore` patterns
  - Added clarification about OraDBA integrity verification process
  - Better formatting consistency throughout documentation

### Added

- **Development Tools**:
  - `make tools` - Display status of all development tools (shellcheck, shfmt, markdownlint, bats, git)
  - `make info` - Show comprehensive project information and file counts
  - `make status` - Display git status and current version
  - `make clean-all` - Deep clean including caches and temporary files

- **Pre-commit Support**: New `make pre-commit` target for running format, lint, and test before commits

## 0.2.0 - 2026-01-07

### Added

- **Checksum Exclusion Support**: Added `.checksumignore` file for customizable
  integrity checks
  - Define patterns for files to exclude from checksum verification
  - Supports glob patterns: `*`, `?`, directory matching (`pattern/`)
  - Default exclusions: `.extension`, `.checksumignore`, `log/`
  - Per-extension configuration in template
  - Common use cases: credentials, caches, temporary files, user-specific configs
  - Included in build tarball for distribution

- **Enhanced SQL Script Examples**: Added comprehensive SQL script templates
  - `sql/extension_simple.sql` - Basic query example with standard formatting
  - `sql/extension_comprehensive.sql` - Production-ready script with:
    - Automatic log directory detection from ORADBA_LOG environment variable
    - Dynamic spool file naming with timestamp and database SID
    - Multiple report sections with proper headers
    - Tablespace usage, session info, top objects, and SQL activity
    - Error handling with WHENEVER OSERROR
    - Integration with OraDBA logging infrastructure
  - Updated `sql/extension_query.sql` with proper header and formatting

- **Enhanced RMAN Script Template**: Comprehensive `rcv/extension_backup.rcv` example
  - Documents all 17+ template tags supported by oradba_rman.sh
  - Full backup workflow: database, archivelogs, controlfile, SPFILE
  - Variable substitution examples: `<BCK_PATH>`, `<START_DATE>`, `<ORACLE_SID>`
  - Safety features: DELETE/CROSSCHECK commands commented out
  - Usage examples with multiple invocation patterns
  - Serves as reference guide for extension developers

### Changed

- **Build Process**: Updated `scripts/build.sh` to include `.checksumignore` in CONTENT_PATHS
- **Documentation**: Enhanced README.md with "Integrity Checking" section
  - Pattern syntax and examples
  - Default exclusions documented
  - Common use case patterns provided

## 0.1.1 - 2026-01-07

- Add .extension.checksum generation to build artifacts
- Fix release workflow heredoc formatting
- Add Makefile help target and ensure dist auto-created

## 0.1.0 - 2026-01-07

- Initial template for OraDBA extensions with sample structure, packaging script, rename helper, and CI workflows.
- Release workflow fixed (heredoc), build script lint fixes, dist auto-creation, BATS passing, Makefile help target added.
