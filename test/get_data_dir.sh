set -e
. ./common.sh
set +e

# On a first start with ZFS, common.sh makes its datasets while it loads.  The
# poudriere.conf of the tests sets NO_ZFS=yes, so each test loads common.sh in
# a new shell with a poudriere.conf of its own.  Functions there stand in for
# zfs, zpool and lsvfs, so no pool is needed and no dataset is made.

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

# Load common.sh, without errexit, as for poudriere jail and ports, for a pool
# with no datasets.  top, where given, is the mountpoint of a tank/poudriere
# that is there already, or refused where zfs refuses to make it.  The output
# goes to DIR/out.
# Returns: the status of loading common.sh
_first_start() {
	[ $# -le 2 ] || eargs _first_start '[zrootfs [top]]'
	local fs_zrootfs="${1:-/poudriere}"
	local fs_top="${2-}"

	mkdir -p "${DIR:?}/etc/poudriere.d" || return
	cat > "${DIR:?}/etc/poudriere.d/poudriere.conf" <<-EOF || return
	ZPOOL=tank
	ZROOTFS=${fs_zrootfs:?}
	BASEFS=${DIR:?}/base
	EOF
	(
		unset POUDRIERE_TMPDIR
		# The child shell expands the script's variables.
		# shellcheck disable=SC2016
		SCRIPTNAME=get_data_dir POUDRIERE_ETC="${DIR:?}/etc" \
		    FAKE_TOP="${fs_top?}" "${SH:?}" -c '
			lsvfs() { :; }
			zpool() { echo tank; }
			zfs() {
				case "$*" in
				"get "*" tank/poudriere")
					case "${FAKE_TOP?}" in
					""|refused) return 1 ;;
					*) echo "${FAKE_TOP:?}" ;;
					esac
					;;
				"create "*" canmount=off "*)
					echo "not mounted: $*" >&2
					;;
				"create "*" tank/poudriere")
					case "${FAKE_TOP?}" in
					"") echo "zfs $*" >&2 ;;
					refused)
						echo "permission denied" >&2
						return 1
						;;
					*)
						echo "dataset already exists" >&2
						return 1
						;;
					esac
					;;
				"create "*) echo "zfs $*" >&2 ;;
				*) return 1 ;;
				esac
			}
			. "${SCRIPTPREFIX:?}/common.sh" || exit
			rm -rf "${POUDRIERE_TMPDIR:?}"'
	) > "${DIR:?}/out" 2>&1
}

test_first_start() {
	assert_true make_test_dir get_data_dir DIR
	assert_true _first_start
	assert_true grep -q "zfs create .* mountpoint=${DIR:?}/base tank/poudriere$" \
	    "${DIR:?}/out"
	test_cleanup
}

# Nothing is there above ZROOTFS: it is made, and not mounted.
test_first_start_no_parent() {
	assert_true make_test_dir get_data_dir DIR
	assert_true _first_start /usr/poudriere
	assert_true grep -q "^not mounted: create .* tank/usr$" "${DIR:?}/out"
	assert_true grep -q \
	    "zfs create .* mountpoint=${DIR:?}/base tank/usr/poudriere$" \
	    "${DIR:?}/out"
	test_cleanup
}

# The top dataset was made by hand, on a pool with mountpoint=none: data would
# inherit that.
test_first_start_top_without_mountpoint() {
	assert_true make_test_dir get_data_dir DIR
	assert_ret 1 _first_start /poudriere none
	assert_true grep -q -F \
	    "zfs set mountpoint=${DIR:?}/base tank/poudriere" "${DIR:?}/out"
	assert_false grep -q "zfs create" "${DIR:?}/out"
	test_cleanup
}

# The top dataset was made by hand, with a mountpoint: it is used as it is.
test_first_start_top_by_hand() {
	assert_true make_test_dir get_data_dir DIR
	assert_true _first_start /poudriere /tank/poudriere
	assert_false grep -q "already exists" "${DIR:?}/out"
	assert_true grep -q "zfs create .* tank/poudriere/data$" "${DIR:?}/out"
	test_cleanup
}

test_first_start_top_refused() {
	assert_true make_test_dir get_data_dir DIR
	assert_ret 1 _first_start /poudriere refused
	assert_true grep -q -F "permission denied" "${DIR:?}/out"
	assert_false grep -q "zfs create" "${DIR:?}/out"
	test_cleanup
}

test_first_start
test_first_start_no_parent
test_first_start_top_without_mountpoint
test_first_start_top_by_hand
test_first_start_top_refused
