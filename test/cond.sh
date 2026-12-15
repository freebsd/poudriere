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

# A name is under CONDVAR_DIR and its directory is made.
add_test_function test_cond_mkchan_name
test_cond_mkchan_name() {
	local CONDVAR_DIR path

	assert_true make_test_dir cond CONDVAR_DIR
	assert_true _cond_mkchan name path
	assert "${CONDVAR_DIR:?}/name/cv" "${path?}"
	assert_true [ -d "${CONDVAR_DIR:?}/name" ]
	assert_true rm -rf "${CONDVAR_DIR:?}"
}

# An empty channel is CONDVAR_DIR itself.
add_test_function test_cond_mkchan_empty
test_cond_mkchan_empty() {
	local CONDVAR_DIR path

	assert_true make_test_dir cond CONDVAR_DIR
	assert_true _cond_mkchan "" path
	assert "${CONDVAR_DIR:?}/cv" "${path?}"
	assert_true rm -rf "${CONDVAR_DIR:?}"
}

# An absolute channel is used as given, with or without CONDVAR_DIR.
add_test_function test_cond_mkchan_absolute
test_cond_mkchan_absolute() {
	local CONDVAR_DIR path abs

	assert_true make_test_dir cond abs
	CONDVAR_DIR=
	assert_true _cond_mkchan "${abs:?}/chan" path
	assert "${abs:?}/chan/cv" "${path?}"
	assert_true [ -d "${abs:?}/chan" ]
	unset CONDVAR_DIR
	assert_true _cond_mkchan "${abs:?}/other" path
	assert "${abs:?}/other/cv" "${path?}"
	assert_true rm -rf "${abs:?}"
}

# A relative or empty channel has no directory to be under without
# CONDVAR_DIR, as in poudriere.
add_test_function test_cond_mkchan_no_condvar_dir
test_cond_mkchan_no_condvar_dir() {
	local CONDVAR_DIR path

	CONDVAR_DIR=
	assert_ret 1 expect_error_on_stderr _cond_mkchan name path
	assert_ret 1 expect_error_on_stderr _cond_mkchan "" path
	unset CONDVAR_DIR
	assert_ret 1 expect_error_on_stderr _cond_mkchan name path
	assert_ret 1 expect_error_on_stderr _cond_mkchan "" path
}

# A directory that cannot be made fails.
add_test_function test_cond_mkchan_mkdir_fails
test_cond_mkchan_mkdir_fails() {
	local CONDVAR_DIR path

	assert_true make_test_dir cond CONDVAR_DIR
	assert_true : > "${CONDVAR_DIR:?}/file"
	assert_ret_not 0 catch_err _cond_mkchan file/sub path
	assert_true rm -rf "${CONDVAR_DIR:?}"
}

# CONDVAR_DIR follows cd, so a channel signalled from another directory is
# the one cond_wait reads.
add_test_function test_cond_channel_after_cd
test_cond_channel_after_cd() {
	local dir

	# shellcheck disable=SC2329 # called by assert_true
	signal_from() {
		(
			cd "${1:?}" || exit
			cond_signal moved "from elsewhere"
		)
	}
	assert_true make_test_dir cond dir
	assert_true signal_from "${dir:?}"
	assert_true cond_wait moved "from elsewhere"
	assert_true rm -rf "${dir:?}"
}

# An absolute channel is the directory itself, not a name under CONDVAR_DIR.
add_test_function test_cond_absolute_channel
test_cond_absolute_channel() {
	local dir

	assert_true make_test_dir cond dir
	assert_true cond_signal "${dir:?}/abs" "why"
	assert_true [ -e "${dir:?}/abs/cv" ]
	assert_true cond_wait "${dir:?}/abs" "why"
	assert_false [ -e "${dir:?}/abs/cv" ]
	assert_true rm -rf "${dir:?}"
}

# A signal not yet received is not replaced without -f, with or without a
# reason; with -f it is. The refusal returns, as the caller may be a shell
# that cannot end.
add_test_function test_cond_signal_noclobber
test_cond_signal_noclobber() {
	assert_true cond_signal clobber
	assert_ret 1 expect_error_on_stderr cond_signal clobber
	assert_ret 1 expect_error_on_stderr cond_signal clobber "second"
	assert_true cond_signal -f clobber "forced"
	assert_true cond_wait clobber "forced"
}

add_test_function test_cond_signal_reason_noclobber
test_cond_signal_reason_noclobber() {
	assert_true cond_signal rclobber "first"
	assert_ret 1 expect_error_on_stderr cond_signal rclobber "second"
	assert_true cond_wait rclobber "first"
}

# A signal with another reason than the wait expects is an error, and is
# consumed, so the next signal is accepted.
add_test_function test_cond_wait_reason_mismatch
test_cond_wait_reason_mismatch() {
	assert_true cond_signal mismatch "sent"
	assert_ret 1 expect_error_on_stderr cond_wait mismatch "expected"
	assert_true cond_signal mismatch
	assert_true cond_wait mismatch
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
