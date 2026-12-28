set -e
. ./common.sh
set +e

# On a first start with ZFS, common.sh makes its datasets while it loads, with
# BASEFS as the top one's mountpoint, less the pool's altroot, which zfs puts
# in front again.  The poudriere.conf of the tests sets NO_ZFS=yes, so each
# test loads common.sh in a new shell with a poudriere.conf of its own.
# Functions there stand in for zfs, zpool and lsvfs, so no pool is needed and
# no dataset is made.

# The test's scratch directory, made in its own TMPDIR.
DIR=

# Remove the test's scratch directory.  Each test calls it last; cleanup calls
# it when an assert ends the test first.
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	rm -rf "${DIR:?}"
	DIR=
}

# Load common.sh for a pool with no datasets and this altroot, - for none, and
# assert the mountpoint it gives the top dataset, for the BASEFS below.
_assert_first_start() {
	[ $# -eq 2 ] || eargs _assert_first_start altroot mountpoint
	local afs_altroot="${1:?}"
	local afs_mountpoint="${2:?}"
	local afs_out

	assert_true mkdir -p "${DIR:?}/etc/poudriere.d"
	cat > "${DIR:?}/etc/poudriere.d/poudriere.conf" <<-EOF
	ZPOOL=tank
	ZROOTFS=/poudriere
	BASEFS=${DIR:?}/alt/poudriere
	EOF
	assert 0 "$?" "write poudriere.conf"
	afs_out="$(
		unset POUDRIERE_TMPDIR
		# The child shell expands the script's variables.
		# shellcheck disable=SC2016
		SCRIPTNAME=get_data_dir POUDRIERE_ETC="${DIR:?}/etc" \
		    FAKE_ALTROOT="${afs_altroot:?}" "${SH:?}" -c '
			lsvfs() { :; }
			zpool() {
				case "${1:?}" in
				list) echo tank ;;
				get) echo "${FAKE_ALTROOT:?}" ;;
				esac
			}
			zfs() {
				case "${1:?}" in
				create) echo "zfs $*" >&2 ;;
				get) return 1 ;;
				esac
			}
			. "${SCRIPTPREFIX:?}/common.sh" || exit
			rm -rf "${POUDRIERE_TMPDIR:?}"' 2>&1
	)"
	assert 0 "$?" "common.sh must load: ${afs_out?}"
	assert_case "*zfs create * mountpoint=${afs_mountpoint:?} tank/poudriere*" \
	    "${afs_out?}" "the top dataset must be made at BASEFS"
}

add_test_function test_first_start
test_first_start() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start - "${DIR:?}/alt/poudriere"
	test_cleanup
}

add_test_function test_first_start_altroot
test_first_start_altroot() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start "${DIR:?}/alt" /poudriere
	test_cleanup
}

run_test_functions
