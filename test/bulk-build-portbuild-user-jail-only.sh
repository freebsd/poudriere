# A PORTBUILD_USER that exists only in the jail, not in the host's passwd: the
# host's chown of the work directory and of the package staging directory goes
# by uid, as the host cannot resolve the name.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

# A name and uid that the host has no entry for.
JAIL_ONLY_USER="jailbuilder"
JAIL_ONLY_UID="4321"
assert_ret 1 id -u "${JAIL_ONLY_USER:?}"
assert_ret 1 id -u "${JAIL_ONLY_UID:?}"

cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "Unable to write poudriere.conf"
BUILD_AS_NON_ROOT=yes
PORTBUILD_USER=${JAIL_ONLY_USER:?}
PORTBUILD_GROUP=${JAIL_ONLY_USER:?}
PORTBUILD_UID=${JAIL_ONLY_UID:?}
PORTBUILD_GID=${JAIL_ONLY_UID:?}
EOF

EXPECTED_IGNORED=
EXPECTED_SKIPPED=
EXPECTED_QUEUED="${LISTPORTS:?}"
EXPECTED_LISTED="${LISTPORTS:?}"
do_bulk -c ${LISTPORTS:?}
assert 0 $? "Bulk should pass with a build user only the jail has"
assert_bulk_queue_and_stats
assert_bulk_build_results

_log_path log || err 99 "Unable to determine logdir"
# What the host's chown prints when it is given a name that the host does not
# have.
assert_ret 1 grep -q "illegal user name" "${log:?}/logs/"pkg-*.log
