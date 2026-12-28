# A 'poudriere image' that cannot make its work directory, here as its -n has
# a slash in it, leaves the mounts that are not its own.
# shellcheck disable=SC2034 # common.bulk.sh reads it
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

skip_unless_root "mounting a tmpfs needs root"

make_test_dir image-workdir dir || err 99 "make_test_dir"

test_cleanup() {
	umount_under "${dir:?}"
	rm -rf "${dir:?}"
	# The command makes it where it is missing.
	rmdir "${POUDRIERE_DATA:?}/images" 2>/dev/null || :
}

# With no work directory the cleanup must not take its "image" argument for
# one, and so every mount with "image/" in its path.
mnt="${dir:?}/image/mnt"
assert_true mount_tmpfs_at "${mnt:?}"

do_poudriere image -t tar -j "${JAILNAME:?}" -n no-such-dir/name \
    > "${dir:?}/out" 2>&1
assert 1 "$?" "The image should fail"
cat "${dir:?}/out"
assert_true grep -q -F "Error while create image" "${dir:?}/out"
assert_out 0 "${mnt:?}" mounts_under "${dir:?}"
