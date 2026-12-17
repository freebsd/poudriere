set -e
. ./common.sh
set +e

# clonefs must stop, naming the step, when removing, making, cloning,
# mounting or filling its destination fails, and must not return to a caller
# that has errexit off, as the builder start and poudriere jail do. Each step
# is made to fail by a function of its name in a subshell, which stands in
# for the command or function clonefs calls.

TOP=
FROM=

# Make the source directory and its parent.
_setup_dirs() {
	TOP="$(mktemp -dt clonefs_status)" || err 99 "mktemp"
	FROM="${TOP:?}/from"
	mkdir -p "${FROM:?}/etc" || err 99 "mkdir ${FROM:?}"
	echo content > "${FROM:?}/etc/file" || err 99 "write ${FROM:?}/etc/file"
}

_cleanup_dirs() {
	case "${TOP:+set}" in
	set) rm -rf "${TOP:?}" || : ;;
	esac
	TOP=
	FROM=
}

test_cleanup() {
	_cleanup_dirs
}

# Run clonefs for snap in a subshell, after running the stubs in it, and check
# that it ends with a message naming the step and does not return.
# Usage: _assert_clonefs_stops snap message stubs
_assert_clonefs_stops() {
	[ $# -eq 3 ] || eargs _assert_clonefs_stops snap message stubs
	local acs_snap="${1:?}"
	local acs_message="${2:?}"
	local acs_stubs="${3?}"
	local acs_out acs_rc acs_cont acs_to

	acs_to="${TOP:?}/to-${acs_snap:?}"
	acs_out="$( (TEST_OVERRIDE_ERR=0; TMPFS_ALL=0; NO_ZFS=yes; eval "${acs_stubs?}"
	    clonefs "${FROM:?}" "${acs_to:?}" "${acs_snap:?}"
	    echo continued) 2>&1 )"
	acs_rc=$?
	acs_cont=
	case "${acs_out?}" in
	*continued*) acs_cont=yes ;;
	esac
	assert "" "${acs_cont?}" \
	    "clonefs ${acs_snap:?} should not return: ${acs_message:?}"
	assert_not 0 "${acs_rc:?}" \
	    "clonefs ${acs_snap:?} should end: ${acs_message:?}"
	assert_case "*clonefs: ${acs_message:?}*" "${acs_out?}" \
	    "clonefs ${acs_snap:?} should name the step"
}

add_test_function test_destroyfs_fails
test_destroyfs_fails() {
	_setup_dirs
	_assert_clonefs_stops prepkg "Unable to remove " \
	    'destroyfs() { return 1; }'
	_cleanup_dirs
}

add_test_function test_mkdir_fails
test_mkdir_fails() {
	_setup_dirs
	_assert_clonefs_stops prepkg "Unable to create " \
	    'mkdir() { return 1; }'
	_cleanup_dirs
}

add_test_function test_zfs_clone_fails
test_zfs_clone_fails() {
	local tzcf_stub

	_setup_dirs
	# zfs_getfs asks zfs list for the dataset mounted at the source.
	# The stub is eval'd in the subshell, which expands it there.
	# shellcheck disable=SC2016
	tzcf_stub='zfs() {
		case "${1-}" in
		list) printf "pool/fs\t%s\n" "$(realpath "${FROM:?}")" ;;
		*) return 1 ;;
		esac
	}'
	_assert_clonefs_stops prepkg "Unable to clone " \
	    "NO_ZFS= ZPOOL=pool ZROOTFS=/fs
	    destroyfs() { return 0; }
	    ${tzcf_stub:?}"
	_cleanup_dirs
}

add_test_function test_tmpfs_mount_fails
test_tmpfs_mount_fails() {
	_setup_dirs
	_assert_clonefs_stops prepkg "Unable to mount tmpfs " \
	    'TMPFS_ALL=1
	    destroyfs() { return 0; }
	    mnt_tmpfs() { return 1; }'
	_cleanup_dirs
}

add_test_function test_copy_fails
test_copy_fails() {
	local tcf_snap

	_setup_dirs
	# The clean clone also makes a temp cpignore file, which the
	# leak check of run_test_functions finds if it is left.
	for tcf_snap in prepkg clean; do
		_assert_clonefs_stops "${tcf_snap:?}" "Unable to copy " \
		    'cpdup() { return 1; }'
	done
	_cleanup_dirs
}

add_test_function test_copy_passes
test_copy_passes() {
	local tcp_to

	_setup_dirs
	tcp_to="${TOP:?}/to"
	# clonefs reads these.
	# shellcheck disable=SC2034
	(TEST_OVERRIDE_ERR=0; TMPFS_ALL=0; NO_ZFS=yes
	    clonefs "${FROM:?}" "${tcp_to:?}" prepkg)
	assert 0 "$?" "clonefs should pass when the copy passes"
	assert_true [ -f "${tcp_to:?}/etc/file" ]
	_cleanup_dirs
}

run_test_functions
