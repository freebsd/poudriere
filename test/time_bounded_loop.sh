set -e
. ./common.sh
set +e

test_loop() {
	local timeout="$1"
	local tmp

	unset tmp
	while time_bounded_loop tmp "${timeout}"; do
		sleep 0.5
	done
}
test_original() {
	assert_runs_less_than 5 test_loop 3
}
add_test_function test_original

# Returns 0 until the time is up, then 124 and the variable is unset.
test_returns() {
	local tmp

	unset tmp
	assert_true time_bounded_loop tmp 3
	assert_not '' "${tmp-}"
	# Tests the limit itself.
	while time_bounded_loop tmp 1; do
		sleep 0.3
	done
	assert "" "${tmp-}"
}
add_test_function test_returns

# Two loops on different variables keep separate clocks.
test_separate_clocks() {
	# shellcheck disable=SC2034 # a is set and read by time_bounded_loop
	local a b

	unset a b
	assert_true time_bounded_loop a 1
	sleep 1.5
	assert_true time_bounded_loop b 2
	# a started 1.5s ago against a 1s limit.
	assert_ret 124 time_bounded_loop a 1
	assert_true time_bounded_loop b 2
	# Tests the limit itself.
	while time_bounded_loop b 2; do
		sleep 0.3
	done
	assert "" "${b-}"
}
add_test_function test_separate_clocks

run_test_functions
