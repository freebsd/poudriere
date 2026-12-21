set -e
. ./common.sh
set +e

# zfs(8) writes its arguments to a file in the test's TMPDIR, one a line.
zfs() {
	printf '%s\n' "$@" > "${POUDRIERE_TMPDIR:?}/zfs.args"
}

# The zfs_getfs cache is not under test, as in test/umountfs.sh.
cache_invalidate() {
	:
}

# The directory made is the path asked for, a run of spaces included.
add_test_function test_createfs_path_kept
test_createfs_path_kept() {
	local tcpk_dir

	tcpk_dir="$(mktemp -dt createfs)" || err 99 "mktemp"
	assert_true createfs test "${tcpk_dir:?}/a  b" none
	assert_true [ -d "${tcpk_dir:?}/a  b" ]
	assert_false [ -e "${tcpk_dir:?}/a b" ]
	rm -rf "${tcpk_dir:?}"
}

# The ZFS mount point has each run of "/" squeezed to one, and stays one
# argument.
add_test_function test_createfs_zfs_mountpoint
test_createfs_zfs_mountpoint() {
	local NO_ZFS

	# shellcheck disable=SC2034 # read by createfs
	NO_ZFS=
	assert_true createfs test "/tc///a b//c" "pool/fs"
	assert_file - "${POUDRIERE_TMPDIR:?}/zfs.args" <<-EOF
	create
	-p
	-o
	compression=on
	-o
	atime=off
	-o
	mountpoint=/tc/a b/c
	pool/fs
	EOF
	rm -f "${POUDRIERE_TMPDIR:?}/zfs.args"
}

run_test_functions
