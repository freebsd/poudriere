set -e
. ./common.sh
set +e

# cleanup() must fail a test that leaves a file in POUDRIERE_TMPDIR, even
# after the test unsets TMPDIR, so this test is in XFAIL_TESTS.
# TEST_RM_LEFTOVER_TMPDIR has cleanup() remove the directory after failing it.
# shellcheck disable=SC2034
TEST_RM_LEFTOVER_TMPDIR=1
unset TMPDIR
assert_true touch "${POUDRIERE_TMPDIR:?}/leftover"
