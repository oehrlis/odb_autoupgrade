#!/usr/bin/env bash
# ------------------------------------------------------------------------------
# tests/fixtures/fake_au_console.sh
# Stand-in for bin/au_run.sh in au_keystore.bats: replays the console dialog of
# "-patch -load_password" as recorded with AutoUpgrade 26.7.2.261111 on
# oraclelinux:9 arm64 (2026-12-02) - new keystore (create) and existing
# keystore (resave). Runs under the pty of the real expect, so the terminal
# echoes every input like the real console does.
# Env: FAKE_CONSOLE_LOG  - file receiving "<prompt>|<input>" per answer
#      FAKE_CONSOLE_MODE - normal (default) | reject (every MOS command is
#                          rejected) | stuck (prints an unknown prompt) |
#                          fail (error before any prompt, exit 1) |
#                          fail_after_pw (error after the keystore password) |
#                          silent (exit 1 without output)
# ------------------------------------------------------------------------------
set -euo pipefail

LOG="${FAKE_CONSOLE_LOG:-/dev/null}"
MODE="${FAKE_CONSOLE_MODE:-normal}"
printf 'ARGS|%s\n' "$*" >> "${LOG}"

# ask PROMPT - print the prompt without newline, read one answer, log it
ask() {
    printf '%s' "$1"
    IFS= read -r REPLY || exit 3
    REPLY="${REPLY%$'\r'}"
    printf '%s|%s\n' "$1" "${REPLY}" >> "${LOG}"
}

if [[ "${MODE}" == "silent" ]]; then
    exit 1
fi

printf 'Processing config file ...\n\n'

if [[ "${MODE}" == "fail" ]]; then
    printf '[ERROR] AutoUpgrade JAR not found at /nowhere/jar/autoupgrade.jar\n' >&2
    exit 1
fi

if [[ "${MODE}" == "stuck" ]]; then
    ask "Unexpected question from a newer console [A|B]: "
    exit 0
fi

if [[ -f ewallet.p12 ]]; then
    printf 'Loading AutoUpgrade Patching keystore\nAutoUpgrade Patching keystore is loaded\n\n'
    printf 'Starting AutoUpgrade Patching Password Loader - Type help for available options\n\n'
    new_keystore=false
else
    printf 'Starting AutoUpgrade Patching Password Loader - Type help for available options\n'
    printf 'Creating new AutoUpgrade Patching keystore - Password required\n'
    ask "Enter password:   "
    if [[ "${MODE}" == "fail_after_pw" ]]; then
        printf '\nKeystore error: password does not meet the policy\n'
        exit 1
    fi
    printf '\n'
    ask "Enter password again:   "
    printf '\nAutoUpgrade Patching keystore was successfully created\n\n'
    new_keystore=true
fi

for _ in 1 2 3 4 5 6 7 8 9 10; do
    ask "MOS> "
    if [[ "${MODE}" == "reject" ]]; then
        printf 'Unknown command: %s\n' "${REPLY}"
        continue
    fi
    case "${REPLY}" in
        "add -user "*)
            ask "Enter your secret/Password:   "
            ask "Re-enter your secret/Password:   "
            ;;
        "group mos")
            printf 'Group [mos] is already active\n'
            ;;
        save)
            printf '\nAutoUpgrade Patching keystore Password is required prior to operation\n'
            ask "Enter wallet password:   "
            printf '\nContinuing...\n\n'
            touch ewallet.p12 cwallet.sso
            ;;
        exit)
            if [[ "${new_keystore}" == true ]]; then
                ask "Save the AutoUpgrade Patching keystore before exiting [YES|NO] ? "
                ask "Select auto-login mode for the AutoUpgrade Patching keystore [YES|NO|SHARED]: "
                touch ewallet.p12
                [[ "${REPLY}" == "NO" ]] || touch cwallet.sso
            fi
            printf '\nAutoUpgrade Patching Password Loader finished - Exiting AutoUpgrade Patching\n'
            exit 0
            ;;
        *)
            printf 'Unknown command: %s\n' "${REPLY}"
            ;;
    esac
done
printf 'fake console: no exit after 10 commands\n'
exit 4
