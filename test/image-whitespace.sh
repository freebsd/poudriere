# 'poudriere image' refuses a space in a value that it uses unquoted, before it
# makes anything, and still takes one in a value that it quotes.
# shellcheck disable=SC2034 # common.bulk.sh reads it
LISTPORTS="ports-mgmt/pkg"
set -e
. ./common.bulk.sh
set +e

make_test_dir image-whitespace dir || err 99 "make_test_dir"

test_cleanup() {
	umount_under "${dir:?}"
	rm -rf "${dir:?}"
}

# -s 1k ends an image that takes the values before it copies the jail.
do_image() {
	[ $# -ge 1 ] || eargs do_image '[args...]'

	do_poudriere image -s 1k -j "${JAILNAME:?}" -p "${PTNAME:?}" \
	    -z "${SETNAME:?}" "$@" > "${dir:?}/out" 2>&1
}

assert_refused() {
	[ $# -ge 2 ] || eargs assert_refused var '[args...]'
	local var="${1:?}"
	shift

	do_image "$@"
	assert 1 "$?" "The image should refuse ${var:?}"
	assert_true grep -q -F "${var:?} cannot contain whitespace" \
	    "${dir:?}/out"
	assert_out 0 "" find "${dir:?}" -name images
}

# image -o expects the data directory to be there.
mkdir "${dir:?}/data" || err 99 "mkdir"

# An image that takes a name makes a directory where it runs: run it in here.
# With NO_ZFS nothing but the image runs zpool, to see that a name is free.
: > "${dir:?}/settings" || err 99 "settings"
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
POUDRIERE_DATA="${dir:?}/data"
NO_ZFS=yes
zpool() {
	case "\${1:?}" in
	list) return 1 ;;
	esac
}
cd "${dir:?}" || exit 99
. "${dir:?}/settings"
EOF

assert_refused IMAGENAME -t tar -n "my image"
assert_refused SETNAME -t tar -z "my set"
assert_refused SNAPSHOT_NAME -t zsnapshot -S "my snapshot"
for var in POUDRIERE_DATA ZFS_POOL_NAME ZFS_BEROOT_NAME ZFS_BOOTFS_NAME; do
	echo "${var:?}=\"${dir:?}/my value\"" > "${dir:?}/settings" ||
	    err 99 "settings"
	assert_refused "${var:?}" -t zfs
done

: > "${dir:?}/settings" || err 99 "settings"
do_image -t zfs -S "my snapshot" -o "${dir:?}/my output"
assert 1 "$?" "The image should end at its size"
assert_true grep -q -F "Need a bigger image size" "${dir:?}/out"

# The pre-script ends this one before it copies the jail.
cat > "${dir:?}/pre" <<-'EOF' || err 99 "pre"
echo "swap is ${SWAPSIZE:?}"
exit 1
EOF
do_image -t tar -s 1g -w "1 g" -B "${dir:?}/pre"
assert 1 "$?" "The pre-script should end the image"
assert_true grep -q -x -F "swap is 931m" "${dir:?}/out"
