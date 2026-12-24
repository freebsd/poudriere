set -e
. ./common.sh
set +e

# stop_builders waits for the pids in MASTER_DATADIR/var/run, and says
# nothing when that directory is gone, as after another teardown.

# The test's scratch directory, made in its own TMPDIR.
DIR=

# Remove the test's directory.  Each test calls it last; cleanup calls it
# when an assert ends the test first.
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	rm -rf "${DIR:?}"
	DIR=
}

# stop_builders' standard error, for a MASTER_DATADIR and no builders.
# MASTERMNTROOT keeps any builder's path inside the test's directory.
_stop_builders_err() {
	local PARALLEL_JOBS MASTER_DATADIR MASTERMNTROOT

	# shellcheck disable=SC2034 # read by stop_builders
	PARALLEL_JOBS=0
	# shellcheck disable=SC2034 # read by stop_builders
	MASTER_DATADIR="${1:?}"
	# shellcheck disable=SC2034 # read by stop_builder, through _my_path
	MASTERMNTROOT="${1:?}"
	{ stop_builders >/dev/null; } 2>&1
}

test_stop_builders_gone() {
	assert_true make_test_dir stop_builders DIR
	assert_out 0 "" _stop_builders_err "${DIR:?}/gone"
	test_cleanup
}

# It still waits for a pid it finds: the job outlives the find by its sleep,
# well inside pwait's 20 s.
test_stop_builders_waits() {
	local sbw_pid

	assert_true make_test_dir stop_builders DIR
	assert_true mkdir -p "${DIR:?}/data/var/run"
	(sleep 3; : > "${DIR:?}/exited") &
	sbw_pid="$!"
	echo "${sbw_pid:?}" > "${DIR:?}/data/var/run/01.pid"
	assert 0 "$?" "writing the pid file"
	assert_out 0 "" _stop_builders_err "${DIR:?}/data"
	assert_true [ -e "${DIR:?}/exited" ]
	assert_true wait "${sbw_pid:?}"
	test_cleanup
}

test_stop_builders_gone
test_stop_builders_waits
