set -e
. common.sh
. ${SCRIPTPREFIX}/common.sh
set +e

tdir=$(mktemp -d) || exit 1

assert_ret 1 globmatch "${tdir}/*"
assert_ret 0 dirempty "${tdir}"
touch "${tdir}/blah"
echo ${tdir}/*
assert_ret 0 globmatch "${tdir}/*"
assert_ret 1 dirempty "${tdir}"

rm -rf "${tdir:?}"
