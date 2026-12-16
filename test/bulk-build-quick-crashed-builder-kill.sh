# shellcheck disable=SC2034 # common.bulk.sh reads these
LISTPORTS="ports-mgmt/pkg misc/foo"
OVERLAYS="omnibus"
# One builder, so misc/foo is the last job and the only one running: no later
# spawn reaps the killed builder by chance.
JFLAG=1
. ./common.bulk.sh

# Let pkg build or we get unrelated failures in build_repo.
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "Unable to write poudriere.conf"
FP_BUILD_PKG_KILL_PKGNAMES=foo
EOF

EXPECTED_IGNORED=
EXPECTED_SKIPPED=
EXPECTED_QUEUED="${LISTPORTS:?}"
EXPECTED_LISTED="${LISTPORTS:?}"
# shellcheck disable=SC2086 # one argument per origin
do_bulk -c -n ${LISTPORTS:?}
assert 0 $? "Bulk should pass"
assert_bulk_queue_and_stats
echo "------" | tee /dev/stderr

# shellcheck disable=SC2086 # one argument per origin
do_bulk -c ${LISTPORTS:?}
assert 1 $? "Bulk should fail due to the killed builder"
assert_bulk_queue_and_stats

_log_path log || err 99 "Unable to determine logdir"
assert_ret 0 grep -q "^ports-mgmt/pkg " "${log:?}/.poudriere.ports.built"
assert_ret 0 grep -Eq "^misc/foo(@[^ ]*)? foo-[^ ]* starting" \
    "${log:?}/.poudriere.ports.failed"
hash_get originspec-pkgname "misc/foo" pkgname ||
    err 99 "Unable to find PKGNAME for misc/foo"
assert_ret 1 [ -e "${PACKAGES:?}/All/${pkgname:?}${P_PKG_SUFX:?}" ]
