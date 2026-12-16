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

# cond_signal_on_exit passes the command's status on and says "exited:N".
add_test_function test_cond_signal_on_exit_status
test_cond_signal_on_exit_status() {
	# shellcheck disable=SC2329 # called by cond_signal_on_exit
	exit_with() {
		return "${1:?}"
	}
	assert_ret 0 cond_signal_on_exit exit exit_with 0
	assert_true cond_wait exit exited:0
	assert_ret 3 cond_signal_on_exit exit exit_with 3
	assert_true cond_wait exit exited:3
}

# cond_signal_on_exit sets a TERM trap for its own wait; the caller's is
# back once it returns.
add_test_function test_cond_signal_on_exit_keeps_term_trap
test_cond_signal_on_exit_keeps_term_trap() {
	local caller_term otrap

	caller_term=
	trap_push TERM otrap
	trap 'caller_term=1' TERM
	assert_ret 0 cond_signal_on_exit keep :
	assert_true cond_wait keep exited:0
	assert_true raise TERM
	assert "1" "${caller_term?}" "the caller's TERM trap ran"
	trap_pop TERM "${otrap?}"
}

# TERM sent to the job of cond_signal_on_exit ends it, says "exited:143" on
# its channel once the command has exited, and leaves no process in the group.
term_job_and_check() {
	[ $# -eq 4 ] || eargs term_job_and_check job chan command group
	local tjc_job="${1:?}"
	local tjc_chan="${2:?}"
	local tjc_command="${3:?}"
	local tjc_group="${4:?}"

	assert_true kill -TERM "${tjc_job:?}"
	assert_ret 143 _wait "${tjc_job:?}"
	assert_true cond_wait "${tjc_chan:?}" exited:143
	# ps(1) fails when there is no such process, a zombie included.
	assert_ret 1 ps -p "${tjc_command:?}"
	# What the command forked is not waited for: it may still be exiting,
	# or be a zombie not yet reaped.
	while pgrep -g "${tjc_group:?}" >/dev/null; do
		sleep 0.1
	done
	# pgrep(1) fails when no process is in the group.
	assert_ret 1 pgrep -g "${tjc_group:?}"
}

# TERM sent to the job of cond_signal_on_exit ends the command it holds,
# whatever process holds it.
term_held_command() {
	[ $# -ge 3 ] || eargs term_held_command chan fp_name 'cmd...'
	local thc_chan="${1:?}"
	local thc_fp="${2:?}"
	local thc_command thc_pgid thc_status

	shift 2
	assert_true spawn_job cond_signal_on_exit "${thc_chan:?}" "$@"
	assert_not '' "${spawn_job?}"
	thc_pgid="${spawn_pgid:?}"
	assert_true cond_wait "${thc_chan:?}.reached" "${thc_fp:?}"
	assert_true get_job_status "${spawn_job:?}" thc_status
	assert "Running" "${thc_status?}"
	# The job's only child.
	thc_command="$(pgrep -P "${spawn_pid:?}")" || err 99 "pgrep"
	term_job_and_check "${spawn_job:?}" "${thc_chan:?}" \
	    "${thc_command:?}" "${thc_pgid:?}"
}

add_test_function test_cond_signal_on_exit_term_held
test_cond_signal_on_exit_term_held() {
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_HELD_SIGNAL="held.reached"
	local FP_HELD_WAIT="held.release"

	# shellcheck disable=SC2329 # called by term_held_command
	held() {
		fp_hit FP_HELD
	}
	term_held_command held FP_HELD held
	assert_false [ -e "${CONDVAR_DIR:?}/${FP_HELD_WAIT:?}/cv" ]
}

# As above where the command runs more than its last command, so the
# process the wrapper started is not the one that holds.
add_test_function test_cond_signal_on_exit_term_held_nested
test_cond_signal_on_exit_term_held_nested() {
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_NESTED_SIGNAL="nested.reached"
	# shellcheck disable=SC2034 # read by fp_hit
	local FP_NESTED_WAIT="nested.release"

	# The subshell forks the process that holds.
	# shellcheck disable=SC2329 # called by term_held_command
	held() {
		( fp_hit FP_NESTED )
	}
	term_held_command nested FP_NESTED expect_error_on_stderr held
}

case "${SH:?}" in
/bin/sh)
# Only /bin/sh's arm passes TERM on to a group the command leads.
# A command that leads a group of its own, as poudriere's own commands do
# without a controlling terminal, is not in its job's group: the TERM sent
# to the job reaches it because the function passes it on to that group.
add_test_function test_cond_signal_on_exit_term_new_group
test_cond_signal_on_exit_term_new_group() {
	local group

	assert_true spawn_job cond_signal_on_exit newgroup setsid sleep 600
	assert_not '' "${spawn_job?}"
	# As the wrapper's child, setsid is not a group leader, so it calls
	# setsid() and runs sleep in place: the new group is the child's pid.
	until group="$(pgrep -P "${spawn_pid:?}")" &&
	    pgrep -g "${group:?}" -x sleep >/dev/null; do
		:
	done
	term_job_and_check "${spawn_job:?}" newgroup "${group:?}" "${group:?}"
}
;;
esac

run_test_functions
