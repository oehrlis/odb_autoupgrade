#!/usr/bin/env bats
# ------------------------------------------------------------------------------
# tests/validate_cfg.bats
# BATS tests for scripts/validate_cfg.sh (make validate-cfg, #21). docker is a
# stub: image present or missing, pull ok or failing, AutoUpgrade output valid
# or invalid. The real image run is make validate-cfg / check-validate-cfg.
# ------------------------------------------------------------------------------

load 'test_helper'

setup() {
    setup_helper
    SCRIPT="${REPO_ROOT}/scripts/validate_cfg.sh"
    STUB_LOG="${WORK_DIR}/docker.log"
    STUB_STDIN="${WORK_DIR}/docker_stdin"
    export STUB_LOG STUB_STDIN
    export STUB_INSPECT=0 STUB_PULL=1
    export STUB_OUT="${WORK_DIR}/au_out"
    unset AU_PATCH AU_PLATFORM AU_TARGET_VERSION AU_GOLD_IMAGE AUTOUPGRADE_ENV_FILE \
        ORADBA_CONFIG_DIR ORADBA_ETC AU_TOOLS_IMAGE AU_TOOLS_TAG AU_TOOLS_PLATFORM 2>/dev/null || true

    # docker stub: inspect/pull rc from STUB_INSPECT/STUB_PULL; run saves stdin,
    # prints STUB_OUT and ends with rc 1 like AutoUpgrade offline
    cat >"${WORK_DIR}/bin/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${STUB_LOG}"
case "$1" in
    image) exit "${STUB_INSPECT}" ;;
    pull) exit "${STUB_PULL}" ;;
    run) cat >"${STUB_STDIN}"; cat "${STUB_OUT}"; exit 1 ;;
esac
exit 0
STUB
    chmod +x "${WORK_DIR}/bin/docker"
    PATH="${WORK_DIR}/bin:${PATH}"

    au_valid_output
}

teardown() {
    teardown_helper
}

# AutoUpgrade 26.7 output of a valid config, offline
au_valid_output() {
    printf '%s\n' "AutoUpgrade Patching 26.7.3.261211 launched with default internal options" \
        "Processing config file ..." \
        "Operation requires MOS credentials to be loaded into keystore" >"${STUB_OUT}"
}

# AutoUpgrade 26.7 output of a refused config
au_invalid_output() {
    printf '%s\n' "AutoUpgrade Patching 26.7.3.261211 launched with default internal options" \
        "Processing config file ..." \
        "MRP patches are not available on this platform. Consider using CSPU instead." >"${STUB_OUT}"
}

@test "image missing and pull fails: exit 3 with the oradba-docker build command" {
    STUB_INSPECT=1 STUB_PULL=1 run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 3 ]
    [[ "$output" == *"not found locally and docker pull failed"* ]]
    [[ "$output" == *"make au-tools-build au-tools-test"* ]]
    ! grep -q '^run ' "${STUB_LOG}"
}

@test "image missing, pull works: pulled image is used" {
    STUB_INSPECT=1 STUB_PULL=0 run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 0 ]
    [[ "$output" == *"(pulled)"* ]]
    grep -q '^pull --platform linux/amd64 ghcr.io/oehrlis/oradba-au-tools:' "${STUB_LOG}"
}

@test "docker not on PATH: exit 3" {
    local p
    p="$(path_without docker)"
    PATH="${p}" run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 3 ]
    [[ "$output" == *"docker not found"* ]]
}

@test "image present, valid config: exit 0, offline run with the config on stdin" {
    run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK      19.32"* ]]
    [[ "$output" == *"1 valid, 0 invalid"* ]]
    grep -q -- '--network none' "${STUB_LOG}"
    grep -q -- '--platform linux/amd64' "${STUB_LOG}"
    grep -qx 'patch1.patch=RU:19.32,OPATCH,OJVM:19.32,DPBP,MRP' "${STUB_STDIN}"
    grep -qx 'global.keystore=/tmp/au/keystore' "${STUB_STDIN}"
}

@test "AutoUpgrade refuses the config: exit 1 and its message" {
    au_invalid_output
    run "${SCRIPT}" --profile "${REPO_ROOT}/tests/fixtures/profiles/broken-mrp-arm.profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"INVALID broken-mrp-arm"* ]]
    [[ "$output" == *"MRP patches are not available on this platform"* ]]
}

@test "keystore message plus a config check message is not valid" {
    printf '%s\n' "MRP patches are not available on this platform. Consider using CSPU instead." \
        "Operation requires MOS credentials to be loaded into keystore" >"${STUB_OUT}"
    run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 1 ]
}

@test "local AU_PATCH check fails: exit 1, no container run" {
    printf '%s\n' 'AU_PATCH=RU:19.33,OPATCH,CSPU' AU_TARGET_VERSION=19 AU_PLATFORM=LINUX.X64 \
        >"${WORK_DIR}/cspu.profile"
    run "${SCRIPT}" --profile "${WORK_DIR}/cspu.profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"INVALID cspu: rendering failed"* ]]
    [[ "$output" == *"VCP_CSPU_UNSUPPORTED_ON_LINUX"* ]]
    ! grep -q '^run ' "${STUB_LOG}"
}

@test "gold_image=YES: checked with NO and named in a NOTE" {
    run "${SCRIPT}" --profile cputest-example
    [ "$status" -eq 0 ]
    [[ "$output" == *"NOTE    cputest-example: gold_image=YES not checked offline"* ]]
    grep -qx 'patch1.gold_image=NO' "${STUB_STDIN}"
}

@test "caller AU_PATCH and site env file do not reach the rendered config" {
    printf 'AU_PATCH=RU:19.20\n' >"${WORK_DIR}/site.env"
    chmod 600 "${WORK_DIR}/site.env"
    AU_PATCH=RU:19.99 AUTOUPGRADE_ENV_FILE="${WORK_DIR}/site.env" run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 0 ]
    grep -qx 'patch1.patch=RU:19.32,OPATCH,OJVM:19.32,DPBP,MRP' "${STUB_STDIN}"
}

@test "dry-run renders without docker" {
    run "${SCRIPT}" --dry-run --profile 19.32
    [ "$status" -eq 0 ]
    [[ "$output" == *"DRY-RUN 19.32: rendered config"* ]]
    [[ "$output" == *"patch1.platform=LINUX.X64"* ]]
    [ ! -s "${STUB_LOG}" ]
}

@test "AU_TOOLS_IMAGE and AU_TOOLS_TAG select the image" {
    AU_TOOLS_IMAGE=local/au-tools AU_TOOLS_TAG=1.2.3 run "${SCRIPT}" --profile 19.32
    [ "$status" -eq 0 ]
    grep -q 'local/au-tools:1.2.3' "${STUB_LOG}"
}

@test "unknown profile and unknown option" {
    run "${SCRIPT}" --profile does-not-exist
    [ "$status" -eq 1 ]
    [[ "$output" == *"profile not found: does-not-exist"* ]]
    run "${SCRIPT}" --bogus
    [ "$status" -eq 2 ]
}
