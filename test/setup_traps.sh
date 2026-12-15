set -e
. ./common.sh
set +e

READY_FILE="channel"
EXIT_FILE="exit_file"

# Basic test: should return 143 from handler
add_test_function test_basic_sigterm
test_basic_sigterm() {
	worker_cleanup() {
		local ret="$?"
		echo "in here" >&2
		echo "${ret}" > "${EXIT_FILE}"
	}
	worker() {
		local tmp

		set -x
		echo "I AM $(getpid)" >&2
		setup_traps worker_cleanup
		trap >&2
		assert_true cond_signal child
		unset tmp
		while time_bounded_loop tmp 10; do
			sleep 0.01
		done
	}
	assert_true spawn_job worker
	assert_not '' "${spawn_jobid}"
	assert_true cond_timedwait 5 child
	assert_ret 143 kill_job 5 "%${spawn_jobid}"
	assert_file - "${EXIT_FILE}" <<-EOF
	143
	EOF
}

# Should return 1 from set -e failure
add_test_function test_set_e
test_set_e() {
	worker_cleanup() {
		local ret=$?
		echo "in here $ret" >&2
		assert_true cond_signal child
		echo "${ret}" > "${EXIT_FILE}"
	}
	worker() {
		echo "I AM $(getpid)" >&2
		setup_traps worker_cleanup
		set -e
		false
	}
	assert_true spawn_job worker
	assert_not '' "${spawn_jobid}"
	assert_true cond_timedwait 5 child
	assert_ret 1 kill_job 2 "%${spawn_jobid}"
	assert_file - "${EXIT_FILE}" <<-EOF
	1
	EOF
}

# Should exit 42 from exit call
add_test_function test_exit
test_exit() {
	worker_cleanup() {
		local ret=$?
		echo "in here $ret" >&2
		assert_true cond_signal child
		echo "${ret}" > "${EXIT_FILE}"
	}
	worker() {
		echo "I AM $(getpid)" >&2
		setup_traps worker_cleanup
		exit 42
	}
	assert_true spawn_job worker
	assert_not '' "${spawn_jobid}"
	assert_true cond_timedwait 5 child
	assert_ret 42 kill_job 2 "%${spawn_jobid}"
	assert_file - "${EXIT_FILE}" <<-EOF
	42
	EOF
}

# Should exit 41 from cleanup changing exit code
add_test_function test_exit_in_exit_handler
test_exit_in_exit_handler() {
	worker_cleanup() {
		local ret=$?
		echo "in here $ret" >&2
		assert_true cond_signal child
		echo "${ret}" > "${EXIT_FILE}"
		exit 41
	}
	worker() {
		echo "I AM $(getpid)" >&2
		setup_traps worker_cleanup
		exit 42
	}
	assert_true spawn_job worker
	assert_not '' "${spawn_jobid}"
	assert_true cond_timedwait 5 child
	assert_ret 41 kill_job 2 "%${spawn_jobid}"
	assert_file - "${EXIT_FILE}" <<-EOF
	42
	EOF
}

# Should exit 41 from cleanup changing exit code
add_test_function test_return_in_exit_handler
test_return_in_exit_handler() {
	worker_cleanup() {
		local ret=$?
		echo "in here $ret" >&2
		assert_true cond_signal child
		echo "${ret}" > "${EXIT_FILE}"
		return 41
	}
	worker() {
		echo "I AM $(getpid)" >&2
		setup_traps worker_cleanup
		exit 42
	}
	assert_true spawn_job worker
	assert_not '' "${spawn_jobid}"
	assert_true cond_timedwait 5 child
	assert_ret 41 kill_job 2 "%${spawn_jobid}"
	assert_file - "${EXIT_FILE}" <<-EOF
	42
	EOF
}

# The status of a job just sent a signal, before it is reaped. Waits up to 7
# seconds for it to exit, and returns what it has then if it has not.
job_status_after_exit() {
	[ "$#" -eq 2 ] || eargs job_status_after_exit '%job' status_var_return
	local jsae_job="${1:?}"
	local jsae_status_var_return="${2:?}"
	local jsae_ret=0
	local jsae_status

	pwait_jobs -t 7 "${jsae_job:?}" || jsae_ret=$?
	# pwait can return before the shell has seen the job exit.
	while :; do
		assert_true get_job_status "${jsae_job:?}" jsae_status
		case "${jsae_status:?}.${jsae_ret:?}" in
		Running.0) sleep 0.01 ;;
		*) break ;;
		esac
	done
	setvar "${jsae_status_var_return:?}" "${jsae_status:?}"
}

# A handler ends with a status after SIGTERM: it saw 143, and the job ends as
# $3 says before it is reaped, with that status.
# $1: the status the handler ends with
# $2: how the handler ends, "exit" or "return"
# $3: the job status expected, "Done(<status>)" or "Terminated"
assert_handler_status_exits() {
	[ "$#" -eq 3 ] || eargs assert_handler_status_exits status how want_status
	local status="${1:?}"
	local how="${2:?}"
	local want_status="${3:?}"
	local got_status

	worker_cleanup() {
		local ret=$?

		echo "${ret:?}" > "${EXIT_FILE:?}"
		"${how:?}" "${status:?}"
	}
	worker() {
		setup_traps worker_cleanup
		assert_true cond_signal child
		while :; do
			sleep 0.01
		done
	}
	assert_true spawn_job worker
	assert_true cond_timedwait 0 child
	assert_ret 0 kill "%${spawn_jobid:?}"
	job_status_after_exit "%${spawn_jobid:?}" got_status
	assert "${want_status:?}" "${got_status:?}"
	assert_ret "${status:?}" kill_job 3 "%${spawn_jobid:?}"
	assert_file - "${EXIT_FILE:?}" <<-EOF
	143
	EOF
}

# Should show handler got $?=143 but then exit 41
add_test_function test_exit_handler_sets_code
test_exit_handler_sets_code() {
	assert_handler_status_exits 41 exit "Done(41)"
}

# Should show handler got $?=143 but then exit 41
add_test_function test_exit_handler_sets_code_with_return
test_exit_handler_sets_code_with_return() {
	assert_handler_status_exits 41 return "Done(41)"
}

# The status a handler leaves with is the signal's own, so it is raised.
add_test_function test_handler_status_is_the_signal
test_handler_status_is_the_signal() {
	assert_handler_status_exits 143 return "Terminated"
}

# 145 is 128 + SIGSTOP: raising it stopped the process before it could exit.
add_test_function test_handler_returns_sigstop_status
test_handler_returns_sigstop_status() {
	assert_handler_status_exits 145 return "Done(145)"
}

# 144 is 128 + SIGURG: raising it did nothing, and the process carried on.
add_test_function test_handler_returns_sigurg_status
test_handler_returns_sigurg_status() {
	assert_handler_status_exits 144 return "Done(144)"
}

# 131 is 128 + SIGQUIT: raising it quit the process with a core dump.
add_test_function test_handler_returns_sigquit_status
test_handler_returns_sigquit_status() {
	assert_handler_status_exits 131 return "Done(131)"
}

# Should NOT exit SIGPIPE from handler
add_test_function test_no_sigpipe_in_handler
test_no_sigpipe_in_handler() {
	local FIFO writer_jobid stderr_jobid

	worker_cleanup() {
		local ret=$?
		assert 0 "${ret}" "worker had error before entering worker_cleanup; should not SIGPIPE until here" 2>&4
		# Cause an SIGPIPE here to ensure it does not recurse
		pipe_ret=0
		echo "in here $ret" >&2 || pipe_ret=$?
		assert 2 "${pipe_ret}" "stderr should cause write error" 2>&4
		echo "${ret}" > "${EXIT_FILE}"
		assert_true cond_timedwait 5 parent 2>&4
		assert_true cond_signal child "exiting" 2>&4
	}
	worker() {
		echo "I AM $(getpid)" >&2
		assert_true [ -p "${FIFO}" ]
		ret=0
		exec 2>"${FIFO}" || ret=$?
		assert 0 "$ret" "redirect stderr to ${FIFO}" 2>&4
		setup_traps worker_cleanup
		ret=0
		echo "FIFO should work" >&2 || ret=$?
		assert 0 "$ret" "echo to stderr" 2>&4
		# We should now SIGPIPE if writing to stderr.
		# The process will only SIGPIPE in worker_cleanup()
		{
			assert_true cond_signal child "piped stderr"
			assert_true cond_timedwait 5 parent
			set -x
			assert_true cond_signal child "worker end"
			echo "leaving set -x block" >&2
		} 2>&4
	}
	stderr_reader() {
		assert_true cond_signal stderr_reader
		exec 3<"${FIFO}"
		ret=0
		read_blocking -t20 n <&3 || ret=0
		assert 0 "${ret}"
		assert "FIFO should work" "${n}"
		exec 3>&-
		assert_true cond_signal stderr_reader
	}
	FIFO=$(mktemp -ut fifo)
	assert_true mkfifo "${FIFO}"
	assert_true spawn_job stderr_reader
	stderr_jobid="${spawn_jobid}"
	assert_not '' "${stderr_jobid}"
	assert_true cond_timedwait 5 stderr_reader
	exec 4>&2
	assert_true spawn_job worker
	writer_jobid="${spawn_jobid}"
	assert_not '' "${writer_jobid}"
	assert_true cond_timedwait 5 child "piped stderr"
	assert_true cond_timedwait 5 stderr_reader
	# Nuke stderr reader
	assert_ret 0 timed_wait_and_kill_job 5 "%${stderr_jobid}"
	# This serializes some of the test to ensure proper setup of set -x
	# for the SIGPIPE test.
	assert_true cond_signal parent
	assert_true cond_timedwait 5 child "worker end"
	assert_true cond_signal parent
	assert_true cond_timedwait 5 child "exiting"
	# No SIGPIPE should come through from exit handler
	assert_ret 0 kill_job 2 "%${writer_jobid}"
	exec 4>&-
	assert_file - "${EXIT_FILE}" <<-EOF
	0
	EOF
	rm -f "${FIFO}"
}

run_test_functions
