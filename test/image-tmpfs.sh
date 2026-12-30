# 'poudriere image' with USE_TMPFS=image unmounts its tmpfs and removes its
# work directory, here after it refuses a size that it reads once it has both.
set -e
. ./common.bulk.sh
set +e

skip_unless_root "mounting a tmpfs needs root"

make_test_dir image-tmpfs dir || err 99 "make_test_dir"

test_cleanup() {
	umount_under "${dir:?}"
	rm -rf "${dir:?}"
}

set_poudriere_conf <<-EOF || err 99 "set_poudriere_conf"
POUDRIERE_DATA="${dir:?}/data"
USE_TMPFS=image
EOF

do_poudriere image -t tar -s 1k -j "${JAILNAME:?}" -p "${PTNAME:?}" \
    -z "${SETNAME:?}" -n name > "${dir:?}/out" 2>&1
assert 1 "$?" "The image should fail"
assert_true grep -q -F "Need a bigger image size" "${dir:?}/out"
assert_out 0 "" mounts_under "${dir:?}"
assert_out 0 "" find "${dir:?}/data/images" -mindepth 1
