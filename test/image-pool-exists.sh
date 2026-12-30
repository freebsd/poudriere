# 'poudriere image -t zrawdisk' stops where zpool cannot create its pool, such
# as where the host has one of that name, and leaves that pool alone.  One that
# gets a ^C while it creates the pool destroys it.
# shellcheck disable=SC2034 # common.bulk.sh reads it
LISTPORTS="ports-mgmt/pkg"
set -e
. ./common.bulk.sh
set +e

skip_unless_root "a memory disk needs root"

make_test_dir image-pool dir || err 99 "make_test_dir"

test_cleanup() {
	umount_under "${dir:?}"
	rm -rf "${dir:?}"
}

do_image() {
	[ $# -eq 1 ] || eargs do_image name

	rm -f "${dir:?}/ran"
	do_poudriere image -t zrawdisk -s 100m -j "${JAILNAME:?}" \
	    -p "${PTNAME:?}" -z "${SETNAME:?}" -n "${1:?}" \
	    > "${dir:?}/out" 2>&1
}

# No real pool: with its file in here, an image that goes on in it can fill
# TMPDIR, which hangs every zpool and zfs of the host.  The first zfs ends the
# image.  With NO_ZFS nothing but the image runs the two.  A ^C signals both
# poudriere and a command that zpool runs.
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
POUDRIERE_DATA="${dir:?}/data"
NO_ZFS=yes
zpool() {
	echo "zpool \${1:?}" >> "${dir:?}/ran"
	case "\${IMAGENAME:?}.\${1:?}" in
	exists.create) return 1 ;;
	signal.create)
		kill -TERM "\$\$"
		sh -c 'kill -TERM "\$\$"'
		;;
	esac
}
zfs() {
	echo "zfs \${1:?}" >> "${dir:?}/ran"
	err 1 "zfs \$*"
}
EOF

do_image exists
assert 1 "$?" "The image should fail"
assert_file - "${dir:?}/ran" <<-EOF
zpool create
EOF
assert_true grep -q -F "Unable to create the pool existsroot" "${dir:?}/out"
assert_out 0 "" find "${dir:?}/data/images" -mindepth 1

do_image signal
assert 1 "$?" "The signal should end the image"
assert_true grep -q -F "Signal SIGTERM caught" "${dir:?}/out"
assert_file - "${dir:?}/ran" <<-EOF
zpool create
zpool destroy
EOF
assert_out 0 "" find "${dir:?}/data/images" -mindepth 1
