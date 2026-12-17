#!/usr/bin/env bats
# ------------------------------------------------------------------------------
# tests/script_version.bats
# --version of every script reads VERSION (single source, issue #24)
# ------------------------------------------------------------------------------

setup() {
    REPO_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
    COPY="${BATS_TEST_TMPDIR}/repo"
    mkdir -p "${COPY}"
    cp -R "${REPO_ROOT}/bin" "${REPO_ROOT}/lib" "${COPY}/"
    SCRIPTS="au_check_connectivity au_gen_config au_goldimage au_home_verify au_keystore \
au_log_cleanup au_patch_pin au_patch_verify au_run au_update_jar"
}

@test "--version of every script prints the value of VERSION" {
    echo "9.8.7" > "${COPY}/VERSION"
    local s
    for s in ${SCRIPTS}; do
        run bash "${COPY}/bin/${s}.sh" --version
        [ "${status}" -eq 0 ]
        [[ "${output}" == "${s}.sh v9.8.7" ]] || { echo "${s}: ${output}"; return 1; }
    done
}

@test "--version follows a changed VERSION file" {
    echo "1.2.3" > "${COPY}/VERSION"
    run bash "${COPY}/bin/au_gen_config.sh" --version
    [[ "${output}" == *"v1.2.3" ]]
    echo "1.2.4" > "${COPY}/VERSION"
    run bash "${COPY}/bin/au_gen_config.sh" --version
    [[ "${output}" == *"v1.2.4" ]]
}

@test "--version falls back to unknown when VERSION is missing" {
    rm -f "${COPY}/VERSION"
    run bash "${COPY}/bin/au_gen_config.sh" --version
    [ "${status}" -eq 0 ]
    [[ "${output}" == "au_gen_config.sh unknown" ]]
}

@test "no script or library hardcodes the release version" {
    local v
    v="$(tr -d '[:space:]' < "${REPO_ROOT}/VERSION")"
    run grep -rnF "${v}" "${REPO_ROOT}/bin" "${REPO_ROOT}/lib"
    [ "${status}" -eq 1 ]
}
