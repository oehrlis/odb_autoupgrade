#!/usr/bin/env bash
# ------------------------------------------------------------------------------
# OraDBA - Oracle Database Infrastructure and Security, 5630 Muri, Switzerland
# ------------------------------------------------------------------------------
# Name.......: validate_cfg.sh
# Author.....: Stefan Oehrli (oes) stefan.oehrli@oradba.ch
# Editor.....: Stefan Oehrli
# Date.......: 2026.12.17
# Purpose....: Render etc/au_patch.cfg for -mode download per patch profile and
#              let AutoUpgrade check it offline in the AutoUpgrade tools image
#              (make validate-cfg, #21).
# Notes......: - Image: AU_TOOLS_IMAGE:AU_TOOLS_TAG (pinned ghcr image). Missing
#                locally -> docker pull; pull fails -> ERROR with the local build
#                command from oradba-docker, exit 3. Never a silent skip.
#              - Config goes in over stdin (no bind mount: Docker Desktop file
#                sharing and CI runners differ). All runs --network none.
#              - AutoUpgrade ends every offline run with rc 1. Verdict from the
#                messages (AutoUpgrade 26.7): valid = reaches the MOS keystore
#                stage and shows no config check message; invalid = anything else.
#              - Rendering ignores site config (autoupgrade.env levels 3-5,
#                AU_* from the caller): only template + profile count. Paths point
#                into the container (/tmp/au/...).
#              - gold_image YES/AUTO/ALL: AutoUpgrade stops at the MOS credential
#                check before the patch checks, so the config is checked with
#                gold_image=NO and a NOTE names it (VDGI rules stay unchecked).
#              - create_home and deploy need an Oracle home and are not checked
#                by AutoUpgrade here; their template lines are covered by the
#                render tests (tests/lib_au_env.bats).
#              - Exit: 0 all valid, 1 at least one invalid, 2 usage, 3 docker or
#                image not available.
# Reference..: https://github.com/oehrlis/odb_autoupgrade
# License....: Apache License Version 2.0, January 2004 as shown
#              at http://www.apache.org/licenses/
# ------------------------------------------------------------------------------
# Modified...:
# 2026.12.17 oehrli - initial version (#21)
# ------------------------------------------------------------------------------

set -euo pipefail

SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_DIR="$(dirname "${SCRIPT_DIR}")"
readonly SCRIPT_NAME SCRIPT_DIR REPO_DIR

# Defaults - a later ghcr release only needs a new tag here or in the Makefile
: "${AU_TOOLS_IMAGE:=ghcr.io/oehrlis/oradba-au-tools}"
: "${AU_TOOLS_TAG:=26.7.3.261211}"
: "${AU_TOOLS_PLATFORM:=linux/amd64}"
TEMPLATE="${REPO_DIR}/etc/au_patch.cfg"
IMAGE=""
DRY_RUN=false
PROFILES=()
WORK=""

# AutoUpgrade messages the verdict relies on (AutoUpgrade 26.7)
readonly MSG_KEYSTORE="requires MOS credentials to be loaded into keystore"
readonly MSG_CHECK='VCP_|ConfigurationError|not available|Consider'
# Build hint when the image is missing (oradba-docker owns the image)
readonly BUILD_HINT="make au-tools-build au-tools-test (oradba-docker checkout, https://github.com/oehrlis/oradba-docker)"

# ------------------------------------------------------------------------------
# Function: usage
# Purpose.: Show help and exit 0
# ------------------------------------------------------------------------------
usage() {
    cat <<EOF
Usage: ${SCRIPT_NAME} [--profile <name|path>]... [--image <name:tag>] [--dry-run]

  Render etc/au_patch.cfg for -mode download per patch profile and let
  AutoUpgrade check it offline in the tools image (make validate-cfg).

Options:
  -p, --profile   Profile name (etc/profiles) or path, repeatable
                  (default: every etc/profiles/*.profile)
  -i, --image     Image (default \${AU_TOOLS_IMAGE}:\${AU_TOOLS_TAG} =
                  ${AU_TOOLS_IMAGE}:${AU_TOOLS_TAG})
      --platform  Container platform (default ${AU_TOOLS_PLATFORM})
  -n, --dry-run   Render and print the configs, no container
  -y, --yes       Accepted for the OraDBA flag set (nothing to confirm)
      --delete    Accepted for the OraDBA flag set (nothing to delete)
  -h, --help      Show this help

Exit: 0 all valid, 1 at least one invalid, 2 usage, 3 docker or image missing.
Image missing and not pullable: ${BUILD_HINT}
EOF
    exit 0
}

# ------------------------------------------------------------------------------
# Function: parse_args
# Purpose.: Parse command line options
# Args....: "$@"
# ------------------------------------------------------------------------------
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -p | --profile)
                [[ $# -ge 2 ]] || { echo "ERROR: $1 needs a value" >&2; exit 2; }
                PROFILES+=("$2"); shift 2 ;;
            -i | --image)
                [[ $# -ge 2 ]] || { echo "ERROR: $1 needs a value" >&2; exit 2; }
                IMAGE="$2"; shift 2 ;;
            --platform)
                [[ $# -ge 2 ]] || { echo "ERROR: $1 needs a value" >&2; exit 2; }
                AU_TOOLS_PLATFORM="$2"; shift 2 ;;
            -n | --dry-run) DRY_RUN=true; shift ;;
            -y | --yes | --delete) shift ;;
            -h | --help) usage ;;
            *) echo "ERROR: unknown option $1 (see --help)" >&2; exit 2 ;;
        esac
    done
    : "${IMAGE:=${AU_TOOLS_IMAGE}:${AU_TOOLS_TAG}}"
    if [[ ${#PROFILES[@]} -eq 0 ]]; then
        local f
        for f in "${REPO_DIR}"/etc/profiles/*.profile; do
            [[ -f "${f}" ]] && PROFILES+=("${f}")
        done
    fi
    if [[ ${#PROFILES[@]} -eq 0 ]]; then
        echo "ERROR: no profile found in ${REPO_DIR}/etc/profiles" >&2
        exit 2
    fi
}

# ------------------------------------------------------------------------------
# Function: profile_path
# Purpose.: Resolve a profile name or path to a file
# Args....: $1 - name or path
# Returns.: 0 and prints the path; 1 if not found
# ------------------------------------------------------------------------------
profile_path() {
    local p="$1"
    if [[ "${p}" != */* ]]; then
        p="${REPO_DIR}/etc/profiles/${p%.profile}.profile"
    fi
    if [[ ! -f "${p}" ]]; then
        echo "ERROR: profile not found: $1" >&2
        return 1
    fi
    printf '%s\n' "${p}"
}

# ------------------------------------------------------------------------------
# Function: render_download
# Purpose.: Render the template for -mode download with one profile only
#           (no site config, container paths) in a subshell
# Args....: $1 - profile path, $2 - output file, $3 - optional AU_GOLD_IMAGE
#           override (the profile value otherwise)
# Returns.: 0 on success; non-zero with the library message on stderr
# ------------------------------------------------------------------------------
render_download() {
    local profile="$1" out="$2" gold="${3:-}"
    (
        # Only template + profile: drop caller AU_* and the site config levels
        local v
        while IFS= read -r v; do
            case "${v}" in
                AU_TOOLS_*) ;;
                AU_* | AUTOUPGRADE_* | ORADBA_CONFIG_DIR | ORADBA_ETC) unset "${v}" ;;
            esac
        done < <(compgen -e)
        # Empty base: no level-5 env file, no pin file
        export AUTOUPGRADE_BASE="${WORK}/base"
        export AU_LOG_DIR=/tmp/au/logs AU_KEYSTORE=/tmp/au/keystore AU_DOWNLOAD_FOLDER=/tmp/au/patches
        export LOG_LEVEL=WARN
        # shellcheck source=lib/au_lib.sh
        . "${REPO_DIR}/lib/au_lib.sh"
        _AU_PROFILE_PATH="${profile}"
        au_load_config
        if [[ -n "${gold}" ]]; then
            export AU_GOLD_IMAGE="${gold}"
        fi
        au_set_edition_defaults
        au_set_group_defaults
        au_check_restoration
        au_check_binopts
        au_validate_profile
        au_check_cfg_mode download
        au_check_cfg_vars "${TEMPLATE}"
        au_render_cfg "${TEMPLATE}" download "${out}"
    )
}

# ------------------------------------------------------------------------------
# Function: render_or_report
# Purpose.: render_download; on failure print INVALID with the library message
# Args....: $1 - profile name, $2 - profile path, $3 - output file,
#           $4 - optional AU_GOLD_IMAGE override
# Returns.: 0 rendered, 1 failed (reported)
# ------------------------------------------------------------------------------
render_or_report() {
    local name="$1" err="${WORK}/$1.err"
    if render_download "$2" "$3" "${4:-}" 2>"${err}"; then
        return 0
    fi
    echo "INVALID ${name}: rendering failed${4:+ (gold_image=$4)}" >&2
    sed -e 's/^/    /' "${err}" >&2
    return 1
}

# ------------------------------------------------------------------------------
# Function: ensure_image
# Purpose.: Make sure docker and the image are there: local, else pull, else
#           ERROR with the build command (exit 3)
# ------------------------------------------------------------------------------
ensure_image() {
    if ! command -v docker >/dev/null 2>&1; then
        echo "ERROR: docker not found - validate-cfg runs AutoUpgrade in a container" >&2
        exit 3
    fi
    if docker image inspect "${IMAGE}" >/dev/null 2>&1; then
        echo "image ${IMAGE} (local)"
        return 0
    fi
    echo "image ${IMAGE} not found locally - trying docker pull"
    if docker pull --platform "${AU_TOOLS_PLATFORM}" "${IMAGE}" >/dev/null 2>&1; then
        echo "image ${IMAGE} (pulled)"
        return 0
    fi
    {
        echo "ERROR: image ${IMAGE} not found locally and docker pull failed."
        echo "       Build it locally: ${BUILD_HINT}"
        echo "       or point to another image: AU_TOOLS_IMAGE=<name> AU_TOOLS_TAG=<tag> (or --image)"
    } >&2
    exit 3
}

# ------------------------------------------------------------------------------
# Function: run_check
# Purpose.: Run AutoUpgrade -mode download offline on a config (stdin)
# Args....: $1 - rendered config file
# Returns.: 0; prints the combined AutoUpgrade output (its rc 1 is expected)
# ------------------------------------------------------------------------------
run_check() {
    # shellcheck disable=SC2016 # ${AU_JAR} expands inside the container
    docker run --rm -i --platform "${AU_TOOLS_PLATFORM}" --network none --entrypoint bash "${IMAGE}" -c \
        'mkdir -p /tmp/au/logs /tmp/au/keystore /tmp/au/patches && cat >/tmp/au/x.cfg && java -jar "${AU_JAR}" -patch -config /tmp/au/x.cfg -mode download -noconsole' \
        <"$1" 2>&1 || true
}

# ------------------------------------------------------------------------------
# Function: verdict
# Purpose.: Judge AutoUpgrade output: valid only with the keystore message and
#           without a config check message
# Args....: $1 - AutoUpgrade output
# Returns.: 0 valid, 1 invalid
# ------------------------------------------------------------------------------
verdict() {
    if grep -qF "${MSG_KEYSTORE}" <<<"$1" && ! grep -qE "${MSG_CHECK}" <<<"$1"; then
        return 0
    fi
    return 1
}

# ------------------------------------------------------------------------------
# Function: cleanup
# Purpose.: Remove the work dir - in this shell only. au_env.sh chains the EXIT
#           trap it finds (trap -p shows the parent trap in a subshell), so
#           without the guard each render subshell would delete WORK.
# ------------------------------------------------------------------------------
cleanup() {
    if [[ "${BASHPID}" == "$$" && -n "${WORK}" ]]; then
        rm -rf "${WORK}"
    fi
}

# ------------------------------------------------------------------------------
# Function: main
# ------------------------------------------------------------------------------
main() {
    parse_args "$@"
    WORK="$(mktemp -d "${TMPDIR:-/tmp}/au_validate_XXXXXX")"
    trap cleanup EXIT
    mkdir -p "${WORK}/base"
    echo "validate ${#PROFILES[@]} profile(s): template etc/au_patch.cfg, -mode download, site config ignored"
    [[ "${DRY_RUN}" == true ]] || ensure_image

    local p path name cfg out gold note valid=0 invalid=0
    for p in "${PROFILES[@]}"; do
        if ! path="$(profile_path "${p}")"; then
            invalid=$((invalid + 1))
            continue
        fi
        name="${path##*/}"; name="${name%.profile}"
        cfg="${WORK}/${name}.cfg"
        if ! render_or_report "${name}" "${path}" "${cfg}"; then
            invalid=$((invalid + 1))
            continue
        fi
        # gold_image YES/AUTO/ALL: AutoUpgrade stops at "requires MOS username/password
        # credentials" before the patch and platform checks - check those with NO
        note=""
        gold="$(sed -n -e 's/^patch1\.gold_image=//p' "${cfg}")"
        if [[ -n "${gold}" && "${gold^^}" != "NO" ]]; then
            if ! render_or_report "${name}" "${path}" "${cfg}" NO; then
                invalid=$((invalid + 1))
                continue
            fi
            note=" (checked with gold_image=NO)"
            echo "NOTE    ${name}: gold_image=${gold} not checked offline, AutoUpgrade needs MOS credentials for it"
        fi
        if [[ "${DRY_RUN}" == true ]]; then
            echo "DRY-RUN ${name}: rendered config"
            grep -vE '^[[:space:]]*(#|$)' "${cfg}" | sed -e 's/^/    /' || true
            continue
        fi
        out="$(run_check "${cfg}")"
        if verdict "${out}"; then
            echo "OK      ${name}: config check passed, stops at the MOS keystore (offline)${note}"
            valid=$((valid + 1))
        else
            echo "INVALID ${name}: AutoUpgrade refused the config" >&2
            grep -v '^[[:space:]]*$' <<<"${out}" | sed -e 's/^/    /' >&2 || true
            invalid=$((invalid + 1))
        fi
    done

    if [[ "${DRY_RUN}" == true ]]; then
        echo "dry-run: no container started (${invalid} rendering failure(s))"
        [[ "${invalid}" -eq 0 ]] || exit 1
        return 0
    fi
    echo "result: ${valid} valid, ${invalid} invalid"
    [[ "${invalid}" -eq 0 ]] || exit 1
}

main "$@"
