set -e
. ./common.sh
set +e

# A signal the shell catches with no trap, such as SIGQUIT, interrupts the
# builtin's wait for the lock; it waits again only for what is left of its
# limit.  The program /bin/sh runs has no such retry.
case "${SH:?}" in
/bin/sh) exit 77 ;;
esac

# Wait for the lock in a shell of its own, which the test can signal.
_lms_wait() {
	# shellcheck disable=SC2016 # the child shell expands them
	exec "${SH:?}" -c 'locked_mkdir 6 "${1:?}" "${2:?}"' sh "$@"
}

add_test_function test_locked_mkdir_sigquit
test_locked_mkdir_sigquit() {
	local tlms_dir tlms_start tlms_end

	tlms_dir="$(mktemp -dt locked_mkdir)" || err 99 "mktemp"
	# This shell holds the lock, so the job waits.
	assert_true locked_mkdir 5 "${tlms_dir:?}/lock" "$$"
	tlms_start="$(clock -monotonic)" || err 99 "clock"
	assert_true spawn_job _lms_wait "${tlms_dir:?}/lock" "$$"
	assert_not '' "${spawn_job?}"
	# Until it sleeps in kevent(2) for the lock.
	while :; do
		case "$(ps -o wchan= -p "${spawn_pid:?}")" in
		*kqread*) break ;;
		esac
		sleep 0.1
	done
	# Two thirds of the way through its 6 seconds.
	sleep 4
	assert_true kill -QUIT "${spawn_pid:?}"
	assert_ret 124 timed_wait_and_kill_job 10 "${spawn_job:?}"
	tlms_end="$(clock -monotonic)" || err 99 "clock"
	# Its 6 seconds, not 4 and then 6 more.
	assert_true [ "$((tlms_end - tlms_start))" -lt 9 ]
	rm -rf "${tlms_dir:?}"
}

run_test_functions
