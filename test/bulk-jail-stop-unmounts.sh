LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

# After a bulk nothing is left mounted or present at its MASTERMNTROOT, and
# another MASTERNAME's mount whose name starts with it stays mounted.

skip_unless_root "mounting tmpfs needs root"

_mastermnt MASTERMNT
SIBLING="${MASTERMNTROOT:?}-2"
ORPHAN="${MASTERMNTROOT:?}/orphan"

test_cleanup() {
	umount_under "${MASTERMNTROOT:?}"
	if [ -d "${ORPHAN:?}" ]; then
		rmdir "${ORPHAN:?}" "${MASTERMNTROOT:?}" || :
	fi
	umount -f "${SIBLING:?}" || :
	rmdir "${SIBLING:?}" || :
}

assert_true mount_tmpfs_at "${SIBLING:?}"

# As a failed start or cleanup leaves one; the jail's tmpfs then covers it.
assert_true mount_tmpfs_at "${ORPHAN:?}"

do_bulk -c -n "${LISTPORTS:?}"
BULK_RET=$?
LEFT_MOUNTED="$(mounts_under "${MASTERMNTROOT:?}")"
LEFT_MOUNTED_RET=$?
LEFT_PRESENT=no
if [ -e "${MASTERMNTROOT:?}" ]; then
	LEFT_PRESENT=yes
fi
SIBLING_MOUNTED="$(mounts_under "${SIBLING:?}")"
SIBLING_MOUNTED_RET=$?

assert 0 "${BULK_RET:?}" "Bulk should pass"
assert 0 "${LEFT_MOUNTED_RET:?}" "mounts_under ${MASTERMNTROOT:?}"
assert 0 "${SIBLING_MOUNTED_RET:?}" "mounts_under ${SIBLING:?}"
assert "" "${LEFT_MOUNTED?}" "Nothing should be mounted under ${MASTERMNTROOT:?}"
assert no "${LEFT_PRESENT:?}" "${MASTERMNTROOT:?} should be removed"
assert "${SIBLING:?}" "${SIBLING_MOUNTED?}" "The sibling should stay mounted"
