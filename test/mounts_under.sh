set -e
. ./common.sh
set +e

# mounts_under prints the mount points at and under a path, each before the
# mounts it is under, and not a sibling whose name starts with the path;
# umount_under unmounts those and nothing else.  With real tmpfs mounts, so
# it needs root.
skip_unless_root "mounting tmpfs needs root"

# The test's mounts under dir, in mount order.  a-2 starts with a but is not
# under it.
_tree_mounts() {
	[ $# -eq 1 ] || eargs _tree_mounts dir
	local tms_dir="${1:?}"

	printf '%s\n' "${tms_dir:?}/a" "${tms_dir:?}/a/b" "${tms_dir:?}/a/b/c" \
	    "${tms_dir:?}/a/with space" "${tms_dir:?}/a-2"
}

# Mount a tmpfs at each of the test's mounts under dir.
_tree_mount() {
	[ $# -eq 1 ] || eargs _tree_mount dir
	local tm_mnt

	_tree_mounts "${1:?}" | while IFS= read -r tm_mnt; do
		mount_tmpfs_at "${tm_mnt:?}" || exit
	done
}

# Unmount the test's mounts under dir by name, last first, without the helpers
# under test.
_tree_umount() {
	[ $# -eq 1 ] || eargs _tree_umount dir
	local tu_mnt

	_tree_mounts "${1:?}" |
	    awk '{ l[NR] = $0 } END { for (i = NR; i > 0; i--) print l[i] }' |
	    while IFS= read -r tu_mnt; do
		if is_mount_name "${tu_mnt:?}"; then
			umount -f "${tu_mnt:?}" || :
		fi
	done
}

# The test's scratch directory, made in its own TMPDIR.
DIR=

# Unmount what a test left mounted and remove its directory.  Each test
# calls it last; cleanup calls it when an assert ends the test first.
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	_tree_umount "${DIR:?}"
	rm -rf "${DIR:?}"
	DIR=
}

add_test_function test_mounts_under
_mounts_under_tree() {
	local mut_dir="${1:?}"

	assert_true _tree_mount "${mut_dir:?}"
	# a and the mounts under it, longest first.
	assert_out 0 - mounts_under "${mut_dir:?}/a" <<-EOF
	${mut_dir:?}/a/with space
	${mut_dir:?}/a/b/c
	${mut_dir:?}/a/b
	${mut_dir:?}/a
	EOF
	assert_out 0 - mounts_under "${mut_dir:?}/a-2" <<-EOF
	${mut_dir:?}/a-2
	EOF
	assert_out 0 "" mounts_under "${mut_dir:?}/none"
}
test_mounts_under() {
	assert_true make_test_dir mounts_under DIR
	_mounts_under_tree "${DIR:?}"
	test_cleanup
}

add_test_function test_umount_under
_umount_under_tree() {
	local uut_dir="${1:?}"
	local uut_m

	assert_true _tree_mount "${uut_dir:?}"
	assert_true umount_under "${uut_dir:?}/a"
	for uut_m in a a/b a/b/c "a/with space"; do
		assert_ret 1 is_mount_name "${uut_dir:?}/${uut_m:?}"
	done
	assert_true is_mount_name "${uut_dir:?}/a-2"
}
test_umount_under() {
	assert_true make_test_dir mounts_under DIR
	_umount_under_tree "${DIR:?}"
	test_cleanup
}

run_test_functions
