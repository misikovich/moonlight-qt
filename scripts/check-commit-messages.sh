#!/bin/sh
# Checks messages against Conventional Commits (https://www.conventionalcommits.org).
#
#   check-commit-messages.sh --file <path>     the commit-msg hook
#   check-commit-messages.sh --title <text>    a pull request title
#   check-commit-messages.sh --range <revs>... commits, as arguments for git rev-list

TYPES='feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert'
PATTERN="^($TYPES)(\([A-Za-z0-9._/-]+\))?!?: [^[:space:]]"

# Reads a message on stdin. $1 names it in the error.
check() {
    message=$(cat)
    subject=$(printf '%s\n' "$message" | sed -n 1p)
    second=$(printf '%s\n' "$message" | sed -n 2p)

    # "Revert" is what git and GitHub write by themselves.
    if ! printf '%s\n' "$subject" | grep -Eq "$PATTERN|^Revert \""; then
        printf '%s: not a conventional commit message: %s\n' "$1" "$subject" >&2
        return 1
    fi
    if [ -n "$second" ]; then
        printf '%s: leave an empty line after the subject: %s\n' "$1" "$subject" >&2
        return 1
    fi
}

help() {
    cat >&2 <<END

Expected: <type>[(scope)][!]: <description>
Types:    $(printf '%s' "$TYPES" | sed 's/|/, /g')
Example:  fix(menu): stop the stutter when it opens
END
    exit 1
}

mode=$1
[ $# -ge 2 ] || { echo "usage: $0 --file <path> | --title <text> | --range <revs>..." >&2; exit 2; }
shift

case $mode in
--file)
    # Merges keep git's own message.
    git rev-parse -q --verify MERGE_HEAD >/dev/null && exit 0
    message=$(git stripspace --strip-comments <"$1") || exit 2
    # Git itself refuses an empty message. Autosquash commits are only for before a push.
    case $message in ''|'fixup! '*|'squash! '*|'amend! '*) exit 0 ;; esac
    printf '%s\n' "$message" | check "commit" || help
    ;;
--title)
    printf '%s\n' "$1" | check "title" || help
    ;;
--range)
    commits=$(git rev-list --no-merges --reverse "$@") || exit 2
    failed=0
    for commit in $commits; do
        git log -1 --format=%B "$commit" | check "$(git rev-parse --short "$commit")" || failed=1
    done
    [ $failed -eq 0 ] || help
    ;;
*)
    echo "$0: unknown option $mode" >&2
    exit 2
    ;;
esac
