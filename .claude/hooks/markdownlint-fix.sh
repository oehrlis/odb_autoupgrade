#!/usr/bin/env bash
# PostToolUse hook: markdownlint --fix on the Markdown file Claude just wrote or edited.
# Hook input is JSON on stdin (tool_input.file_path). Remaining findings go to stderr with
# exit 2, so Claude sees them; missing tools are named, never skipped silently.
set -euo pipefail

for cmd in jq markdownlint; do
    if ! command -v "${cmd}" > /dev/null 2>&1; then
        echo "markdownlint hook: ${cmd} not found - Markdown not linted" >&2
        exit 1
    fi
done

file="$(jq -r '.tool_input.file_path // empty')"
case "${file}" in
    *.md) ;;
    *) exit 0 ;;
esac
# Same exclusions as make lint-markdown
case "${file}" in
    */CHANGELOG.md | */doc/release_notes/*) exit 0 ;;
esac
[[ -f "${file}" ]] || exit 0

cd "${CLAUDE_PROJECT_DIR:-.}"
if ! out="$(markdownlint --config .markdownlint.yaml --fix "${file}" 2>&1)"; then
    printf 'markdownlint findings left after --fix in %s:\n%s\n' "${file}" "${out}" >&2
    exit 2
fi
