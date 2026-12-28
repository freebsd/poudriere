set -e
. ./common.sh
set +e

# touch(1) opens a file it does not find for writing.  On a pipe nobody reads
# that open sleeps for good.  Do the same in a child, and end it once it
# sleeps, so that nohang goes on and the test can say so.
touch() {
	[ $# -eq 1 ] || eargs touch file
	local touch_pid

	: >> "${1:?}" &
	touch_pid="$!"
	# Until the open sleeps, or is done.
	while :; do
		case "$(ps -o state= -o wchan= -p "${touch_pid:?}")" in
		*fifoow*) kill "${touch_pid:?}"; break ;;
		Z*|"") break ;;
		esac
		sleep 0.1
	done
	wait "${touch_pid:?}" || echo "touch hangs: nobody reads the pipe"
}

add_test_function test_nohang_runs_command
test_nohang_runs_command() {
	# The default time limits.
	assert_out 0 - nohang 86400 7200 "${POUDRIERE_TMPDIR:?}/log" \
	    "${POUDRIERE_TMPDIR:?}/pid" echo "ran" <<-EOF
	ran
	EOF
}

run_test_functions
