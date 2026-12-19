set -e
. ./common.sh
set +e

# umountfs unmounts what is mounted at and under a path, and nothing beside
# it; destroyfs leaves nothing mounted or present at the path. With real
# tmpfs mounts, so it needs root.
skip_unless_root "mounting tmpfs needs root"

# The test's scratch directory, made in its own TMPDIR.
DIR=

# Unmount what a test left mounted and remove its directory.  Each test
# calls it last; cleanup calls it when an assert ends the test first.
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	umount_under "${DIR:?}"
	rm -rf "${DIR:?}"
	DIR=
}

# A sibling whose name starts with the path, such as another MASTERNAME's
# .m/<name>-2, is not the path's child.
add_test_function test_umountfs_sibling
_umountfs_sibling() {
	local us_dir="${1:?}"

	assert_true mount_tmpfs_at "${us_dir:?}/a"
	assert_true mount_tmpfs_at "${us_dir:?}/a-2"

	assert_true umountfs "${us_dir:?}/a"
	assert_ret 1 is_mount_name "${us_dir:?}/a"
	assert_true is_mount_name "${us_dir:?}/a-2"
}
test_umountfs_sibling() {
	assert_true make_test_dir umountfs DIR
	_umountfs_sibling "${DIR:?}"
	test_cleanup
}

# childonly 1 keeps the path's own mount; 0, like no argument, takes it too.
add_test_function test_umountfs_childonly
_umountfs_childonly() {
	local uc_dir="${1:?}"

	assert_true mount_tmpfs_at "${uc_dir:?}/c"
	assert_true mount_tmpfs_at "${uc_dir:?}/c/sub"

	assert_true umountfs "${uc_dir:?}/c" 1
	assert_ret 1 is_mount_name "${uc_dir:?}/c/sub"
	assert_true is_mount_name "${uc_dir:?}/c"

	assert_true mount_tmpfs_at "${uc_dir:?}/c/sub"
	assert_true umountfs "${uc_dir:?}/c" 0
	assert_out 0 "" mounts_under "${uc_dir:?}/c"
}
test_umountfs_childonly() {
	assert_true make_test_dir umountfs DIR
	_umountfs_childonly "${DIR:?}"
	test_cleanup
}

# A path with a space, and a mount under it.
add_test_function test_umountfs_space
_umountfs_space() {
	local usp_dir="${1:?}"

	assert_true mount_tmpfs_at "${usp_dir:?}/with space"
	assert_true mount_tmpfs_at "${usp_dir:?}/with space/sub dir"
	assert_true is_mount_name "${usp_dir:?}/with space/sub dir"

	assert_true umountfs "${usp_dir:?}/with space"
	assert_out 0 "" mounts_under "${usp_dir:?}/with space"
}
test_umountfs_space() {
	assert_true make_test_dir umountfs DIR
	_umountfs_space "${DIR:?}"
	test_cleanup
}

# With TMPFS_ALL the path is a tmpfs: its mounts and the mount point go,
# with or without a space in the path.
add_test_function test_destroyfs_tmpfs
_destroyfs_tmpfs() {
	local dt_dir="${1:?}"
	local TMPFS_ALL dt_mnt

	TMPFS_ALL=1
	for dt_mnt in "${dt_dir:?}/tmpfs" "${dt_dir:?}/tmpfs space"; do
		assert_true mount_tmpfs_at "${dt_mnt:?}"
		assert_true mount_tmpfs_at "${dt_mnt:?}/sub dir"
		assert_true is_mount_name "${dt_mnt:?}/sub dir"

		assert_true destroyfs "${dt_mnt:?}" jail
		assert_out 0 "" mounts_under "${dt_mnt:?}"
		assert_false [ -e "${dt_mnt:?}" ]
	done
}
test_destroyfs_tmpfs() {
	assert_true make_test_dir umountfs DIR
	_destroyfs_tmpfs "${DIR:?}"
	test_cleanup
}

# With ZFS in use, a caller's fs=none, such as the one it passed to
# createfs, must not keep destroyfs from destroying the dataset. The zfs
# commands are stubbed: this checks only what destroyfs asks zfs to do. It runs
# in a subshell, so the stubs do not outlive it.
add_test_function test_destroyfs_fs_none
_destroyfs_fs_none() (
	local dfn_dir="${1:?}"
	local TMPFS_ALL NO_ZFS dfn_fs

	# shellcheck disable=SC2329 # stubs called by destroyfs
	zfs_getfs() {
		echo "testpool/destroyfs"
	}
	# shellcheck disable=SC2329 # stubs called by destroyfs
	zfs() {
		echo "zfs $*" >> "${dfn_dir:?}/zfs.log"
	}
	# shellcheck disable=SC2329 # stubs called by destroyfs
	cache_invalidate() {
		:
	}
	# shellcheck disable=SC2034 # read by createfs and destroyfs
	TMPFS_ALL=0
	# shellcheck disable=SC2034 # read by createfs and destroyfs
	NO_ZFS=
	dfn_fs=none
	assert_true createfs test "${dfn_dir:?}/zfs" "${dfn_fs:?}"
	assert_true destroyfs "${dfn_dir:?}/zfs" jail
	assert "zfs destroy -rf testpool/destroyfs" \
	    "$(cat "${dfn_dir:?}/zfs.log")" "destroyfs should destroy the dataset"
	assert_false [ -e "${dfn_dir:?}/zfs" ]
)
test_destroyfs_fs_none() {
	assert_true make_test_dir umountfs DIR
	assert_true _destroyfs_fs_none "${DIR:?}"
	test_cleanup
}

run_test_functions
