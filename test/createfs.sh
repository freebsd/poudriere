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

# createfs says whether it made the directory: made_dir for a new one,
# found for an empty one that was there.
add_test_function test_createfs_result_dir
test_createfs_result_dir() {
	local tcrd_dir tcrd_result

	tcrd_dir="$(mktemp -dt createfs)" || err 99 "mktemp"
	tcrd_result=
	assert_true createfs test "${tcrd_dir:?}/new" none tcrd_result
	assert made_dir "${tcrd_result?}" "createfs made the directory"
	tcrd_result=
	assert_true createfs test "${tcrd_dir:?}/new" none tcrd_result
	assert found "${tcrd_result?}" "the empty directory was there"
	rm -rf "${tcrd_dir:?}"
}

# With ZFS, createfs says whether the dataset was there and, if it was,
# whether anything was at the mount point: zfs create -p succeeds and
# changes nothing for a dataset that exists.  It runs in a subshell, so the
# stub does not outlive it.
add_test_function test_createfs_result_zfs
_createfs_result_zfs() (
	local tcrz_dir="${1:?}"
	local NO_ZFS tcrz_list_ret tcrz_result

	# shellcheck disable=SC2329 # stub called by createfs
	zfs() {
		case "${1:?}" in
		list) return "${tcrz_list_ret:?}" ;;
		esac
	}
	# shellcheck disable=SC2034 # read by createfs
	NO_ZFS=
	tcrz_list_ret=1
	assert_true createfs test "${tcrz_dir:?}/new" pool/new tcrz_result
	assert made_dataset "${tcrz_result?}" "createfs made the dataset"
	tcrz_list_ret=0
	assert_true createfs test "${tcrz_dir:?}/old" pool/old tcrz_result
	assert missing "${tcrz_result?}" "the dataset was there, the path not"
	assert_true touch "${tcrz_dir:?}/old"
	assert_true createfs test "${tcrz_dir:?}/old" pool/old tcrz_result
	assert found "${tcrz_result?}" "a file was at the path"
	assert_true rm "${tcrz_dir:?}/old"
	assert_true ln -s "${tcrz_dir:?}/nowhere" "${tcrz_dir:?}/old"
	assert_true createfs test "${tcrz_dir:?}/old" pool/old tcrz_result
	assert found "${tcrz_result?}" "a link to nothing was at the path"
)
test_createfs_result_zfs() {
	local tcrz_dir

	tcrz_dir="$(mktemp -dt createfs)" || err 99 "mktemp"
	assert_true _createfs_result_zfs "${tcrz_dir:?}"
	rm -rf "${tcrz_dir:?}"
}

# zfs(8) for a pool that has the datasets in DIR/datasets: list finds one, and
# create -p adds one and each missing above it.  Those that zfs would mount go
# to DIR/mounted.
_fake_zfs() {
	local fz_fs fz_parent

	for fz_fs in "$@"; do :; done
	case "${1:?}" in
	list) grep -q -x -F "${fz_fs:?}" "${DIR:?}/datasets" ;;
	create)
		fz_parent="${fz_fs%/*}"
		until grep -q -x -F "${fz_parent:?}" "${DIR:?}/datasets"; do
			echo "${fz_parent:?}" >> "${DIR:?}/datasets"
			echo "${fz_parent:?}" >> "${DIR:?}/mounted"
			fz_parent="${fz_parent%/*}"
		done
		echo "${fz_fs:?}" >> "${DIR:?}/datasets"
		case "$*" in
		*" canmount=off "*) ;;
		*) echo "${fz_fs:?}" >> "${DIR:?}/mounted" ;;
		esac
		;;
	esac
}

# zfs_create_parents_unmounted makes what is missing above a dataset once,
# mounts none of it, and stops at one it cannot make.  The stubs run in a
# subshell, so they do not outlive it.
add_test_function test_zfs_create_parents_unmounted
_zfs_create_parents_unmounted() (
	# shellcheck disable=SC2329 # stub called by zfs_create_parents_unmounted
	zfs() {
		_fake_zfs "$@"
	}
	zfs_create_parents_unmounted "${1:?}"
)
_zfs_create_parents_unmounted_fails() (
	# shellcheck disable=SC2329 # stub called by zfs_create_parents_unmounted
	zfs() {
		case "${1:?}" in
		list) return 1 ;;
		esac
		shift $(($# - 1))
		echo "${1:?}"
		return 3
	}
	zfs_create_parents_unmounted pool/a/b/c
)
test_zfs_create_parents_unmounted() {
	local DIR

	assert_true make_test_dir createfs DIR
	printf '%s\n' pool pool/usr > "${DIR:?}/datasets"
	assert 0 "$?" "write the datasets"
	assert_true _zfs_create_parents_unmounted pool/usr/local/poudriere
	assert_true _zfs_create_parents_unmounted pool/usr/local/poudriere
	assert_true _zfs_create_parents_unmounted pool/poudriere
	assert_file - "${DIR:?}/datasets" <<-EOF
	pool
	pool/usr
	pool/usr/local
	EOF
	assert_false [ -e "${DIR:?}/mounted" ]
	assert_out 3 'pool/a$' _zfs_create_parents_unmounted_fails
	rm -rf "${DIR:?}"
}

# createfs mounts nothing it makes above ZROOTFS, or above a dataset outside
# it: that can hide a directory, such as /usr/local.
add_test_function test_createfs_parents
# shellcheck disable=SC2034,SC2329 # createfs reads and calls these
_createfs_parents() (
	zfs() {
		_fake_zfs "$@"
	}
	zpool() {
		echo -
	}
	NO_ZFS=
	ZPOOL=pool
	ZROOTFS=/usr/local/poudriere
	createfs test "${DIR:?}/mnt" "${1:?}"
)
test_createfs_parents() {
	local DIR

	assert_true make_test_dir createfs DIR
	printf '%s\n' pool pool/usr > "${DIR:?}/datasets"
	assert 0 "$?" "write the datasets"
	assert_true _createfs_parents pool/usr/local/poudriere/jails/test
	assert_file_unordered - "${DIR:?}/mounted" <<-EOF
	pool/usr/local/poudriere
	pool/usr/local/poudriere/jails
	pool/usr/local/poudriere/jails/test
	EOF
	assert_true _createfs_parents pool/other/jails/test
	assert_file - "${DIR:?}/mounted" <<-EOF
	pool/other/jails/test
	EOF
	rm -rf "${DIR:?}"
}

# destroyfs_created removes what a create put at the mount point and keeps what
# was there before, by createfs's result, and looks no dataset up by the
# mount point.  zfs_getfs answers with a dataset createfs did not make, so a
# lookup shows in zfs.log.  The stubs are as in test/umountfs.sh: this checks
# only what it asks zfs to do.  It runs in a subshell, so the stubs do not
# outlive it.
add_test_function test_destroyfs_created
_destroyfs_created() (
	local tdc_dir="${1:?}"
	local NO_ZFS tdc_zfs_ret

	# shellcheck disable=SC2329 # stub called by destroyfs
	zfs_getfs() {
		echo "pool/other"
	}
	# shellcheck disable=SC2329 # stub called by destroyfs_created
	zfs() {
		echo "zfs $*" >> "${tdc_dir:?}/zfs.log"
		return "${tdc_zfs_ret:?}"
	}
	# shellcheck disable=SC2034 # read by destroyfs
	NO_ZFS=
	tdc_zfs_ret=0

	# Empty: createfs did not succeed, so what is there stays.
	assert_true mkdir "${tdc_dir:?}/m"
	assert_true touch "${tdc_dir:?}/m/f"
	assert_true destroyfs_created "${tdc_dir:?}/m" jail pool/made ""
	assert_true [ -f "${tdc_dir:?}/m/f" ]
	# found: the directory stays, emptied.
	assert_true destroyfs_created "${tdc_dir:?}/m" jail pool/made found
	assert_true [ -d "${tdc_dir:?}/m" ]
	assert_true dirempty "${tdc_dir:?}/m"
	# missing: the path goes with what is below it.
	assert_true touch "${tdc_dir:?}/m/f"
	assert_true destroyfs_created "${tdc_dir:?}/m" jail pool/made missing
	assert_false [ -e "${tdc_dir:?}/m" ]
	# made_dir: the same.
	assert_true mkdir "${tdc_dir:?}/m"
	assert_true touch "${tdc_dir:?}/m/f"
	assert_true destroyfs_created "${tdc_dir:?}/m" jail pool/made made_dir
	assert_false [ -e "${tdc_dir:?}/m" ]
	assert_false [ -e "${tdc_dir:?}/zfs.log" ]
	# made_dataset: the dataset goes by its name, then the path.
	assert_true mkdir "${tdc_dir:?}/m"
	assert_true touch "${tdc_dir:?}/m/f"
	assert_true destroyfs_created "${tdc_dir:?}/m" jail pool/made \
	    made_dataset
	assert_file - "${tdc_dir:?}/zfs.log" <<-EOF
	zfs destroy -rf pool/made
	EOF
	assert_false [ -e "${tdc_dir:?}/m" ]
	# made_dataset, where zfs destroy fails: the path stays.
	assert_true mkdir "${tdc_dir:?}/m"
	tdc_zfs_ret=1
	assert_ret 1 destroyfs_created "${tdc_dir:?}/m" jail pool/made \
	    made_dataset
	assert_true [ -d "${tdc_dir:?}/m" ]
)
test_destroyfs_created() {
	local tdc_dir

	tdc_dir="$(mktemp -dt createfs)" || err 99 "mktemp"
	assert_true _destroyfs_created "${tdc_dir:?}"
	rm -rf "${tdc_dir:?}"
}

run_test_functions
