set -e
. ./common.sh
set +e

# is_mount_name finds the mount point of a device name that holds " on ",
# which mount(8) prints between the device and the mount point. nullfs
# reports the directory it was mounted from as the device name. It mounts, so
# it needs root.

skip_unless_root "mounting nullfs needs root"

# A test's scratch directory, and the mount on DIR/mnt, which a failed assert
# would leave behind.
DIR=
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	umount -f "${DIR:?}/mnt" 2>/dev/null || :
	rm -rf "${DIR:?}"
	DIR=
}

add_test_function test_is_mount_name_device_on
test_is_mount_name_device_on() {
	make_test_dir is_mount_name_nullfs DIR || err 99 "make_test_dir"
	mkdir -p "${DIR:?}/mnt" "${DIR:?}/a on /decoy" || err 99 "mkdir"
	assert_true mount -t nullfs "${DIR:?}/a on /decoy" "${DIR:?}/mnt"
	assert_true is_mount_name "${DIR:?}/mnt"
	assert_ret 1 is_mount_name /decoy
	test_cleanup
}

run_test_functions
