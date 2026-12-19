set -e
. ./common.sh
set +e

# dirempty fails for a directory the caller cannot read, as the builtin does
# when open(2) fails with EACCES, and does not answer "empty". Root reads any
# directory, so only a run as another user can trigger it.

case "$(id -u)" in
0)
	echo "SKIP: root can read any directory" >&2
	exit 77
	;;
esac

test_dirempty_unreadable() {
	local tdu_dir

	tdu_dir="$(mktemp -dt dirempty_unreadable)" || err 99 "mktemp"
	mkdir "${tdu_dir:?}/locked" || err 99 "mkdir"
	: > "${tdu_dir:?}/locked/file" || err 99 "touch file"
	chmod 000 "${tdu_dir:?}/locked" || err 99 "chmod"

	assert_ret 1 dirempty "${tdu_dir:?}/locked"

	chmod 755 "${tdu_dir:?}/locked" || err 99 "chmod"
	rm -rf "${tdu_dir:?}"
}

test_dirempty_unreadable
