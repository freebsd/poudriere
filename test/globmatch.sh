set -e
. ./common.sh
set +e

tdir=$(mktemp -d) || exit 1

assert_ret 1 globmatch "${tdir:?}" "*"
assert_ret 0 dirempty "${tdir}"
touch "${tdir}/blah"
echo ${tdir}/*
assert_ret 0 globmatch "${tdir:?}" "*"
assert_ret 1 dirempty "${tdir}"

# The directory is a name, not a pattern: a space does not split it, and
# "[x]" is not "x".
GM_DIR="$(mktemp -dt globmatch)" || err 99 "mktemp"
mkdir "${GM_DIR:?}/a b" "${GM_DIR:?}/[x]" "${GM_DIR:?}/x" || err 99 "mkdir"
: > "${GM_DIR:?}/x/file" || err 99 "touch x/file"
assert_ret 1 globmatch "${GM_DIR:?}/a b" "*"
assert_ret 1 globmatch "${GM_DIR:?}/[x]" "*"
assert_ret 0 globmatch "${GM_DIR:?}/x" "*"
# The dirempty fallback under SH=/bin/sh answers as the builtin does.
assert_ret 0 dirempty "${GM_DIR:?}/a b"
assert_ret 0 dirempty "${GM_DIR:?}/[x]"
rm -rf "${GM_DIR:?}"
rm -rf "${tdir:?}"
