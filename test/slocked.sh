set -e
. ./common.sh
set +e

# Take the lock at once in a process of its own, and give it back.
# Returns: nonzero when it cannot, as another process holds the lock.
_slock_takeable() {
	[ $# -eq 1 ] || eargs _slock_takeable lockname
	local st_lockname="${1:?}"

	(
		slock_acquire "${st_lockname:?}" 0 || exit
		slock_release "${st_lockname:?}"
	)
}

# Hold the lock until told on the fifo to let it go, saying "held" and
# "released" there.
# Runs in: a job of the test.
_slock_hold() {
	[ $# -eq 2 ] || eargs _slock_hold fifo lockname
	local sh_fifo="${1:?}"
	local sh_lockname="${2:?}"
	# shellcheck disable=SC2034 # the read is the signal, not its text
	local sh_line

	slock_acquire "${sh_lockname:?}" 0 || return
	write_pipe "${sh_fifo:?}" held || return
	read_pipe "${sh_fifo:?}" sh_line || return
	slock_release "${sh_lockname:?}"
	write_pipe "${sh_fifo:?}" released
}

# The body runs once, holding the lock, and the lock is free after the
# loop.
add_test_function test_slocked_holds_then_releases
test_slocked_holds_then_releases() {
	# The default is shared with the other tests.
	local SHARED_LOCK_DIR

	make_test_dir slocked SHARED_LOCK_DIR || err 99 "make_test_dir"
	# The subshell keeps slocked's own state out of the test's variables.
	(
		unset ts_locked
		ts_runs=0
		while slocked ts_locked slocked_test; do
			ts_runs="$((ts_runs + 1))"
			assert 1 "${ts_runs:?}" "the body ran again"
			assert_false _slock_takeable slocked_test
		done
		assert 1 "${ts_runs:?}" "the body did not run"
		assert unset "${ts_locked-unset}" "slocked left its variable set"
		# This process still runs, so a lock it kept is not stale.
		assert_true _slock_takeable slocked_test
	)
	assert 0 "$?" "the loop's checks"
	rm -rf "${SHARED_LOCK_DIR:?}"
}

# slocked keeps trying past its wait time until the holder lets go.
add_test_function test_slocked_waits_for_holder
test_slocked_waits_for_holder() {
	local SHARED_LOCK_DIR tsw_fifo tsw_line

	make_test_dir slocked SHARED_LOCK_DIR || err 99 "make_test_dir"
	tsw_fifo="${SHARED_LOCK_DIR:?}/fifo"
	assert_true mkfifo "${tsw_fifo:?}"
	assert_true spawn_job _slock_hold "${tsw_fifo:?}" slocked_test
	assert_true read_pipe "${tsw_fifo:?}" tsw_line
	assert held "${tsw_line?}"
	(
		# With a wait time of 0 the first try fails at once, and
		# slocked sleeps: let the holder go then.
		# shellcheck disable=SC2329 # slocked calls it
		sleep() {
			write_pipe "${tsw_fifo:?}" release || return
			read_pipe "${tsw_fifo:?}" tsw_line
		}
		unset tsw_locked
		tsw_runs=0
		while slocked tsw_locked slocked_test 0; do
			tsw_runs="$((tsw_runs + 1))"
			assert 1 "${tsw_runs:?}" "the body ran again"
			assert released "${tsw_line?}" \
			    "the body ran before the holder let go"
		done
		assert 1 "${tsw_runs:?}" "the body did not run"
	)
	assert 0 "$?" "the loop's checks"
	assert_true _wait "${spawn_job:?}"
	rm -rf "${SHARED_LOCK_DIR:?}"
}

run_test_functions
