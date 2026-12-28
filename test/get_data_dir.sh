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
# assert the mountpoint it gives the top dataset, for the BASEFS below, and
# the message it prints before that; for an empty mountpoint, assert the
# message, and that it ends there and makes no dataset.  top, where given, is
# the mountpoint of a top dataset that is there already, which must be used as
# it is, or refused where zfs refuses to make one.
_assert_first_start() {
	[ $# -eq 2 ] || [ $# -eq 3 ] || [ $# -eq 4 ] ||
	    eargs _assert_first_start altroot mountpoint '[message [top]]'
	local afs_altroot="${1:?}"
	local afs_mountpoint="${2?}"
	local afs_message="${3-}"
	local afs_top="${4-}"
	local afs_out afs_ret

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
		    FAKE_ALTROOT="${afs_altroot:?}" FAKE_TOP="${afs_top?}" \
		    "${SH:?}" -c '
			lsvfs() { :; }
			zpool() {
				case "${1:?}" in
				list) echo tank ;;
				get) echo "${FAKE_ALTROOT:?}" ;;
				esac
			}
			zfs() {
				case "$*" in
				"get "*" tank/poudriere")
					case "${FAKE_TOP?}" in
					""|refused) return 1 ;;
					*) echo "${FAKE_TOP:?}" ;;
					esac
					;;
				"get "*) return 1 ;;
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
				esac
			}
			. "${SCRIPTPREFIX:?}/common.sh" || exit
			rm -rf "${POUDRIERE_TMPDIR:?}"' 2>&1
	)"
	afs_ret="$?"
	# assert_case logs it, and runtest.sh fails a log with "Error:" in it.
	gsub "${afs_out?}" "Error:" "ExpectedError:" afs_out
	assert 0 "$?" "gsub"
	case "${afs_mountpoint:+set}" in
	"")
		assert 1 "${afs_ret:?}" "common.sh must end: ${afs_out?}"
		assert_case "*${afs_message:?}*" "${afs_out?}"
		assert 0 "$(echo "${afs_out?}" | grep -c "zfs create")" \
		    "no dataset may be made: ${afs_out?}"
		return 0
		;;
	esac
	assert 0 "${afs_ret:?}" "common.sh must load: ${afs_out?}"
	case "${afs_top:+set}" in
	set)
		assert 0 "$(echo "${afs_out?}" | grep -c "already exists")" \
		    "the top dataset must be used as it is: ${afs_out?}"
		assert_case "*zfs create * tank/poudriere/data*" \
		    "${afs_out?}" "data must be made below it"
		return 0
		;;
	esac
	assert_case "*${afs_message?}*zfs create * mountpoint=${afs_mountpoint:?} tank/poudriere*" \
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

# The first start is without errexit, as for poudriere jail and ports.
add_test_function test_first_start_altroot_is_basefs
test_first_start_altroot_is_basefs() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start "${DIR:?}/alt/poudriere" "" \
	    "is the altroot of pool tank"
	test_cleanup
}

# BASEFS is below neither altroot: zfs takes "/" as none.
add_test_function test_first_start_altroot_not_above
test_first_start_altroot_not_above() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start / "${DIR:?}/alt/poudriere"
	_assert_first_start "${DIR:?}/al" "${DIR:?}/alt/poudriere"
	test_cleanup
}

# Nothing is there above ZROOTFS: it is made, and not mounted.  The first start
# runs in a subshell, so the stubs do not outlive it.
add_test_function test_first_start_no_parent
# shellcheck disable=SC2034,SC2329 # get_data_dir reads and calls these
_first_start_no_parent() (
	zfs() {
		set -- "$*"
		case "${1:?}" in
		"create "*" canmount=off "*) echo "made ${1##* }" >&2 ;;
		"create "*) echo "mounted ${1##* }" >&2 ;;
		*) return 1 ;;
		esac
	}
	zpool() {
		echo -
	}
	NO_ZFS=
	ZPOOL=tank
	ZROOTFS=/usr/local/poudriere
	BASEFS=/base
	POUDRIERE_DATA=
	get_data_dir 2>&1
)
test_first_start_no_parent() {
	local tfsnp_out

	tfsnp_out="$(_first_start_no_parent)"
	assert 0 "$?" "the first start"
	assert_case "made tank/usr
made tank/usr/local
mounted tank/usr/local/poudriere
mounted *" "${tfsnp_out?}" "what is above the top dataset must be made, not mounted"
}

# The top dataset was made by hand, on a pool with mountpoint=none: data would
# inherit that.
add_test_function test_first_start_top_without_mountpoint
test_first_start_top_without_mountpoint() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start - "" \
	    "zfs set mountpoint=${DIR:?}/alt/poudriere tank/poudriere" none
	test_cleanup
}

# The top dataset was made by hand, with a mountpoint.
add_test_function test_first_start_top_by_hand
test_first_start_top_by_hand() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start - /tank/poudriere "" /tank/poudriere
	test_cleanup
}

add_test_function test_first_start_top_refused
test_first_start_top_refused() {
	assert_true make_test_dir get_data_dir DIR
	_assert_first_start - "" "permission denied" refused
	test_cleanup
}

run_test_functions
