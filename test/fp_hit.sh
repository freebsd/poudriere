set -e
. ./common.sh
set +e

add_test_function test_fp_hit_noop
test_fp_hit_noop() {
	local before after
	local FP_NOOP_SIGNAL FP_NOOP_SLEEP FP_NOOP_WAIT

	before="$(find "${POUDRIERE_TMPDIR:?}" | sort)" || return
	assert_true fp_hit FP_NOOP
	# shellcheck disable=SC2034 # read by fp_hit
	FP_NOOP_SIGNAL=
	# shellcheck disable=SC2034 # read by fp_hit
	FP_NOOP_SLEEP=
	# shellcheck disable=SC2034 # read by fp_hit
	FP_NOOP_WAIT=
	assert_true fp_hit FP_NOOP
	after="$(find "${POUDRIERE_TMPDIR:?}" | sort)" || return
	assert "${before?}" "${after?}"
}

add_test_function test_fp_hit_signal_only
test_fp_hit_signal_only() {
	local FP_SIGONLY_SIGNAL=sigonly

	# Returns with no release.
	assert_true fp_hit FP_SIGONLY
	assert_true cond_wait "${FP_SIGONLY_SIGNAL:?}" FP_SIGONLY
}

add_test_function test_fp_hit_wait_released_first
test_fp_hit_wait_released_first() {
	local FP_WAITONLY_WAIT=waitonly

	assert_true cond_signal "${FP_WAITONLY_WAIT:?}"
	assert_true fp_hit FP_WAITONLY
	# The release is consumed: a second hit needs its own.
	assert_false [ -e "${CONDVAR_DIR:?}/${FP_WAITONLY_WAIT:?}/cv" ]
}

add_test_function test_fp_hit_wait_released_later
test_fp_hit_wait_released_later() {
	local FP_WAITLATER_WAIT=waitlater

	# shellcheck disable=SC2329 # called by spawn_job
	hit_it() {
		fp_hit FP_WAITLATER
	}
	assert_true spawn_job hit_it
	assert_not '' "${spawn_job?}"
	assert_true cond_signal "${FP_WAITLATER_WAIT:?}"
	assert_true _wait "${spawn_job:?}"
}

add_test_function test_fp_hit_signal_and_wait
test_fp_hit_signal_and_wait() {
	local FP_BOTH_SIGNAL=both.reached
	local FP_BOTH_WAIT=both.release
	local dir marker

	assert_true make_test_dir fphit dir
	marker="${dir:?}/marker"
	# shellcheck disable=SC2329 # called by spawn_job
	hit_then_mark() {
		fp_hit FP_BOTH || return
		: > "${marker:?}"
	}
	assert_true spawn_job hit_then_mark
	assert_not '' "${spawn_job?}"
	assert_true cond_wait "${FP_BOTH_SIGNAL:?}" FP_BOTH
	# It is held: it has not got past the point.
	assert_false [ -e "${marker:?}" ]
	assert_true cond_signal "${FP_BOTH_WAIT:?}"
	assert_true _wait "${spawn_job:?}"
	assert_true [ -e "${marker:?}" ]
	assert_true rm -rf "${dir:?}"
}

add_test_function test_fp_hit_signal_before_sleep
test_fp_hit_signal_before_sleep() {
	local FP_SLEEPY_SIGNAL=sleepy
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_SLEEPY_SLEEP=600
	local status

	# shellcheck disable=SC2329 # called by spawn_job
	hit_it() {
		fp_hit FP_SLEEPY
	}
	assert_true spawn_job hit_it
	assert_not '' "${spawn_job?}"
	assert_true cond_wait "${FP_SLEEPY_SIGNAL:?}" FP_SLEEPY
	# The signal came before the sleep ended: the job still runs.
	assert_true get_job_status "${spawn_job:?}" status
	assert "Running" "${status?}"
	assert_ret 143 kill_job 5 "${spawn_job:?}"
}

add_test_function test_fp_hit_relative_channel
test_fp_hit_relative_channel() {
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_REL_SIGNAL="relative"
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_RELW_WAIT="relative"
	local CONDVAR_DIR

	# As in poudriere, which has no CONDVAR_DIR.
	CONDVAR_DIR=
	assert_ret_not 0 catch_err fp_hit FP_REL
	assert_case "*cannot signal*" "${CAUGHT_ERR_MSG?}"
	assert_ret_not 0 catch_err fp_hit FP_RELW
	assert_case "*wait for*" "${CAUGHT_ERR_MSG?}"
}

# A sleep that fails is the status of the point, and the wait after it is
# not made.
add_test_function test_fp_hit_sleep_fails
test_fp_hit_sleep_fails() {
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_BADSLEEP_SLEEP="not-a-time"
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_BADSLEEP_WAIT="badsleep"

	assert_ret_not 0 catch_err fp_hit FP_BADSLEEP
}

add_test_function test_fp_hit_signal_during_hold
test_fp_hit_signal_during_hold() {
	local FP_TERM_SIGNAL=term.reached
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_TERM_WAIT=term.release

	# shellcheck disable=SC2329 # called by spawn_job
	hit_trapped() {
		trap 'exit 3' TERM
		fp_hit FP_TERM
		exit 4
	}
	assert_true spawn_job hit_trapped
	assert_not '' "${spawn_job?}"
	assert_not '' "${spawn_pgid?}"
	assert_true cond_wait "${FP_TERM_SIGNAL:?}" FP_TERM
	# The whole group: the wait may be an external program.
	assert_true kill -TERM -- -"${spawn_pgid:?}"
	assert_ret 3 _wait "${spawn_job:?}"
}

run_test_functions
