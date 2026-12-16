# A PORTBUILD_USER that exists only in the jail, not in the host's passwd: the
# host's chown of the work directory and of the package staging directory goes
# by uid, as the host cannot resolve the name.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

# A name and uid that the host has no entry for, so the host cannot resolve
# either.
JAIL_ONLY_USER="jailbuilder"
JAIL_ONLY_UID="4321"
host_has_user() {
	id -u "${1:?}" >/dev/null 2>&1
}
assert_false host_has_user "${JAIL_ONLY_USER:?}"
assert_false host_has_user "${JAIL_ONLY_UID:?}"

set_poudriere_conf <<-EOF
BUILD_AS_NON_ROOT=yes
PORTBUILD_USER=${JAIL_ONLY_USER:?}
PORTBUILD_GROUP=${JAIL_ONLY_USER:?}
PORTBUILD_UID=${JAIL_ONLY_UID:?}
PORTBUILD_GID=${JAIL_ONLY_UID:?}
EOF

EXPECTED_IGNORED=
EXPECTED_SKIPPED=
EXPECTED_TOBUILD="${LISTPORTS:?}"
EXPECTED_QUEUED="${EXPECTED_TOBUILD:?}"
EXPECTED_LISTED="${LISTPORTS:?}"
EXPECTED_BUILT="${EXPECTED_TOBUILD:?}"
do_bulk -c ${LISTPORTS:?}
assert 0 $? "Bulk should pass with a build user only the jail has"
assert_bulk_queue_and_stats
assert_bulk_build_results

_log_path log || err 99 "Unable to determine logdir"
# What the host's chown prints when it is given a name that the host does not
# have.
assert_false grep -q "illegal user name" "${log:?}/logs/"pkg-*.log

# The build's data records the version the port's log prints.
poudriere_version="$(sed -n 's/^Poudriere version: //p' \
    "${log:?}/logs/"pkg-*.log)" ||
    err 99 "Unable to read the version from the port's log"
assert_not "" "${poudriere_version?}" "Port log should print the version"
for json in "${log:?}/.data.json" "${log:?}/.data.mini.json" \
    "${log%/*}/.data.json"; do
	assert_ret 0 grep -qF "\"poudriere_version\":\"${poudriere_version:?}\"" \
	    "${json:?}"
done
