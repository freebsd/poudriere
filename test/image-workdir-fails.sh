# A 'poudriere image' that cannot make its work directory, here as its -n has
# a slash in it, leaves the mounts that are not its own and no temporary
# files, and says what failed.  One that gets a ^C while it makes the
# directory removes it.
# shellcheck disable=SC2034 # common.bulk.sh reads it
LISTPORTS="ports-mgmt/pkg"
set -e
. ./common.bulk.sh
set +e

skip_unless_root "mounting a tmpfs needs root"

make_test_dir image-workdir dir || err 99 "make_test_dir"

test_cleanup() {
	umount_under "${dir:?}"
	rm -rf "${dir:?}"
}

# It refuses -s 1k once the work directory is there, so no run copies the jail
# to TMPDIR, also where the signal is lost.
do_image() {
	[ $# -eq 1 ] || eargs do_image name

	do_poudriere image -t tar -s 1k -j "${JAILNAME:?}" -p "${PTNAME:?}" \
	    -z "${SETNAME:?}" -n "${1:?}" > "${dir:?}/out" 2>&1
}

# This mktemp sends a signal to poudriere and to a command of its own, as a ^C
# does, once it has made the work directory.
mkdir "${dir:?}/tmp" || err 99 "mkdir"
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
POUDRIERE_DATA="${dir:?}/data"
TMPDIR="${dir:?}/tmp"
mktemp() {
	local mt_file

	_mktemp mt_file "\$@" || return
	echo "\${mt_file:?}"
	case "\${mt_file:?}" in
	"${dir:?}/data/images/"*)
		touch "${dir:?}/made"
		kill -TERM "\$\$"
		sh -c 'kill -TERM "\$\$"'
		;;
	esac
}
EOF

# destroyfs with no directory would take its "image" argument for one, and so
# every mount with "image/" in its path.
mnt="${dir:?}/image/mnt"
assert_true mount_tmpfs_at "${mnt:?}"

do_image no-such-dir/name
assert 1 "$?" "The image should fail"
assert_out 0 "${mnt:?}" mounts_under "${dir:?}"
assert_true dirempty "${dir:?}/tmp"
assert_true grep -q -F "Unable to create the work directory" "${dir:?}/out"

do_image name
assert 1 "$?" "The signal should end the image"
assert_true grep -q -F "Signal SIGTERM caught" "${dir:?}/out"
assert_true [ -e "${dir:?}/made" ]
assert_out 0 "" find "${dir:?}/data/images" -mindepth 1
assert_true dirempty "${dir:?}/tmp"
