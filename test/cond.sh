set -e
. ./common.sh
set +e

# A channel is a directory; cond_signal writes its "cv".

add_test_function test_cond_signal_no_reason
test_cond_signal_no_reason() {
	assert_true cond_signal noreason
	assert_true cond_wait noreason
	# The wait consumed the signal, so another is accepted.
	assert_true cond_signal noreason
	assert_true cond_wait noreason
}

add_test_function test_cond_signal_reason
test_cond_signal_reason() {
	assert_true cond_signal reason "the reason"
	assert_true cond_wait reason "the reason"
	assert_true cond_signal reason "the reason"
	assert_true cond_wait reason "the reason"
}

add_test_function test_cond_wait_no_limit
test_cond_wait_no_limit() {
	# Without -t the wait goes on past a time that would be a limit.
	# shellcheck disable=SC2329 # called by spawn_job
	signal_later() {
		sleep 2
		cond_signal later "go"
	}
	assert_true spawn_job signal_later
	assert_not '' "${spawn_job?}"
	assert_true cond_wait later "go"
	assert_true _wait "${spawn_job:?}"
}

add_test_function test_cond_wait_timeout
test_cond_wait_timeout() {
	# Tests the limit itself.
	assert_ret 124 expect_error_on_stderr cond_wait -t 1 nosignal
}

add_test_function test_cond_bad_args
test_cond_bad_args() {
	assert_ret_not 0 catch_err cond_signal -x chan
	assert_ret_not 0 catch_err cond_wait -x chan
	assert_ret_not 0 catch_err cond_wait -t
	assert_ret_not 0 catch_err cond_wait chan reason extra
}

run_test_functions
