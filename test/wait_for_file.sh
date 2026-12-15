set -e
. ./common.sh
set +e

# Every case runs against each implementation there is: the builtin (not
# with SH=/bin/sh), the libexec program, and the shell version. The timeout
# cases test the timeout itself; every other wait here has no limit, so a
# missed wakeup hangs until runtest.sh's timeout fails the test.
WFF_IMPLS=
if have_builtin wait_for_file; then
	WFF_IMPLS="builtin"
fi
case "${am_installcheck:-0}" in
1) WFF_PROG="${am_pkglibexecdir:?}/wait_for_file" ;;
*) WFF_PROG="${am_abs_top_builddir:?}/wait_for_file" ;;
esac
if [ ! -x "${WFF_PROG:?}" ]; then
	err 99 "The wait_for_file program is missing: ${WFF_PROG:?}"
fi
WFF_IMPLS="${WFF_IMPLS:+${WFF_IMPLS:?} }libexec sh"

# Whether this context is for one of the implementations; if not, it has
# nothing to run.
wff_only() {
	[ $# -ge 1 ] || eargs wff_only 'impl...'
	local wo_impl

	for wo_impl in "$@"; do
		case "${wo_impl:?}" in
		"${IMPL:?}") return 0 ;;
		esac
	done
	echo "Only for: $*" >&2
	assert_true :
	return 1
}

# Run a job, wait for the file with wff, then reap the job.
wff_after() {
	[ $# -ge 2 ] || eargs wff_after file job_function '[args]'
	local wfa_file="${1:?}"
	local wfa_job="${2:?}"

	shift 2
	assert_true spawn_job "${wfa_job:?}" "$@"
	assert_not '' "${spawn_job?}"
	assert_true "${wff:?}" "${wfa_file:?}"
	assert_true _wait "${spawn_job:?}"
}

# Jobs that make the path, given the directory.
job_create() {
	: > "${1:?}/file"
}
job_atomic_write() {
	write_atomic "${1:?}/file" "whole content"
}
job_stepwise() {
	mkdir "${1:?}/a" || return
	mkdir "${1:?}/a/b" || return
	mkdir "${1:?}/a/b/c" || return
	: > "${1:?}/a/b/c/file"
}
job_at_once() {
	mkdir -p "${1:?}/a/b/c" || return
	: > "${1:?}/a/b/c/file"
}
job_parent_only() {
	mkdir "${1:?}/p" || return
	: > "${1:?}/p/file"
}
# A component made, removed and made again.
job_remade() {
	mkdir "${1:?}/a" || return
	rmdir "${1:?}/a" || return
	mkdir "${1:?}/a" || return
	mkdir "${1:?}/a/b" || return
	: > "${1:?}/a/b/file"
}
# The file's directory renamed away and a new one put in its place.
job_renamed() {
	mkdir "${1:?}/d" || return
	mv "${1:?}/d" "${1:?}/d.old" || return
	mkdir "${1:?}/d" || return
	: > "${1:?}/d/file"
}
# A regular file in the way, replaced by a directory.
job_file_to_dir() {
	rm "${1:?}/f" || return
	mkdir "${1:?}/f" || return
	: > "${1:?}/f/file"
}
job_retarget() {
	ln -sfn "${1:?}/two" "${1:?}/link"
}
job_moved_away() {
	mv "${1:?}/d" "${1:?}/d.old" || return
	: > "${1:?}/d.old/file"
}
# Many unrelated entries come and go in the directory, then the file.
job_busy() {
	local n

	n=0
	while [ "${n:?}" -lt 200 ]; do
		: > "${1:?}/noise.${n:?}" || return
		rm "${1:?}/noise.${n:?}" || return
		n="$((n + 1))"
	done
	: > "${1:?}/file"
}
# A directory on the path made and removed over and over, so the wait can
# find it gone between opening it and watching it, then made for good.
job_dir_churn() {
	local n

	n=0
	while [ "${n:?}" -lt 500 ]; do
		mkdir "${1:?}/d" || return
		rmdir "${1:?}/d" || return
		n="$((n + 1))"
	done
	mkdir "${1:?}/d" || return
	: > "${1:?}/d/file"
}
# Channel ${2} says the job is about to wait.
job_wait_signaled() {
	trap 'exit 3' TERM
	cond_signal "${2:?}" || return
	"${wff:?}" "${1:?}/file"
	exit 4
}
# Wait for a file in a directory deep enough that finding and watching it
# takes a while; the TERM it is sent may come before, during or after that.
# The exit status is the wait's own, 0 when TERM came before the wait began.
job_signal_sweep() {
	trap 'exit "${?}"' TERM
	case "${3?}" in
	info) trap : INFO ;;
	esac
	cond_signal "${2:?}" || return
	"${wff:?}" "${1:?}/file"
	exit 4
}
# HUP and TERM are both noted when the job leaves its critical section, HUP's
# trap running first, so the wait it makes starts with TERM already noted.
# Mode "forked" waits in a subshell, which has no trap for TERM, with a limit
# so that it ends. Status 3 is TERM's trap; HUP's wait leaves its status in
# ${4}.
job_signals_held() {
	[ $# -eq 5 ] || eargs job_signals_held dir ready_chan sent_chan \
	    status_file mode
	local jsh_file jsh_res jsh_ready jsh_sent jsh_mode

	jsh_file="${1:?}/file"
	jsh_ready="${2:?}"
	jsh_sent="${3:?}"
	jsh_res="${4:?}"
	jsh_mode="${5:?}"
	case "${jsh_mode:?}" in
	forked)
		trap '( "${wff:?}" -t 1 "${jsh_file:?}"
		    echo "${?}" > "${jsh_res:?}" )' HUP
		;;
	*)
		trap '"${wff:?}" "${jsh_file:?}"
		    echo "${?}" > "${jsh_res:?}"' HUP
		;;
	esac
	case "${jsh_mode:?}" in
	info) trap : INFO ;;
	esac
	trap 'exit 3' TERM
	critical_start
	cond_signal "${jsh_ready:?}" || return
	cond_wait "${jsh_sent:?}" || return
	critical_end
	exit 4
}
job_make_d() {
	mkdir "${1:?}/d" || return
	: > "${1:?}/d/file"
}
# Wait for d/file by a relative path.
wait_relative() (
	cd "${1:?}" || exit
	"${wff:?}" d/file
)

case_exists() {
	assert_true : > "${dir:?}/file"
	assert_true "${wff:?}" "${dir:?}/file"
	assert_true "${wff:?}" -t 5 "${dir:?}/file"
}

case_created_later() {
	wff_after "${dir:?}/file" job_create "${dir:?}"
}

case_atomic_write() {
	local got

	wff_after "${dir:?}/file" job_atomic_write "${dir:?}"
	assert_true read_file got "${dir:?}/file"
	assert "whole content" "${got?}"
}

case_timeout() {
	# A directory with other entries must not end the wait.
	assert_true : > "${dir:?}/other"
	assert_ret 124 "${wff:?}" -t 1 "${dir:?}/file"
	assert_ret 124 "${wff:?}" -t 0.5 "${dir:?}/file"
	assert_ret 124 "${wff:?}" -t 0 "${dir:?}/file"
}

# The alarm builtin, which timeout runs a builtin under, ends the wait.
case_alarm() {
	wff_only builtin || return 0
	assert_ret 124 timeout 1 "${wff:?}" "${dir:?}/file"
	assert_ret 124 timeout 1 "${wff:?}" "${dir:?}/missing/dir/file"
}

case_bad_args() {
	assert_ret_not 0 catch_err "${wff:?}"
	assert_ret_not 0 catch_err "${wff:?}" -t 1
	assert_ret_not 0 catch_err "${wff:?}" -x file
	assert_ret_not 0 catch_err "${wff:?}" one two
	assert_ret_not 0 catch_err "${wff:?}" -t bad file
}

case_signal() {
	local chan=wff.up

	assert_true spawn_job job_wait_signaled "${dir:?}" "${chan:?}"
	assert_not '' "${spawn_job?}"
	assert_not '' "${spawn_pgid?}"
	assert_true cond_wait "${chan:?}"
	case "${IMPL:?}" in
	libexec)
		# The program has no handler for TERM, so it must exist to
		# be killed. A TERM sent before it does is only the shell's.
		until pgrep -g "${spawn_pgid:?}" -x "${wff##*/}" \
		    >/dev/null; do
			:
		done
		;;
	esac
	# The whole group: the wait may be an external program.
	assert_true kill -TERM -- -"${spawn_pgid:?}"
	assert_ret 3 _wait "${spawn_job:?}"
}

# A TERM sent at every moment around the start of a wait must end it, whether
# or not a SIGINFO follows. Which moment lands before the wait blocks, the
# window where the signal is only noted and the wait would never end, is not
# known, so the sends are spread over the whole start.
wff_signal_sweep() {
	[ $# -eq 1 ] || eargs wff_signal_sweep 'info|none'
	local wss_info="${1:?}"
	local wss_chan=wff.sweep
	local wss_deep wss_n wss_ret wss_hits

	wff_only builtin || return 0
	wss_deep="${dir:?}"
	wss_n=0
	while [ "${wss_n:?}" -lt 300 ]; do
		wss_deep="${wss_deep:?}/d"
		wss_n="$((wss_n + 1))"
	done
	assert_true mkdir -p "${wss_deep:?}"
	wss_hits=0
	wss_n=0
	while [ "${wss_n:?}" -lt 40 ]; do
		assert_true spawn_job job_signal_sweep "${wss_deep:?}" \
		    "${wss_chan:?}" "${wss_info:?}"
		assert_not '' "${spawn_job?}"
		assert_true cond_wait "${wss_chan:?}"
		# A quarter of a millisecond more each time.
		assert_true sleep "$(printf '0.%06d' "$((wss_n * 250))")"
		assert_true kill -TERM "${spawn_pid:?}"
		case "${wss_info:?}" in
		info) assert_true kill -INFO "${spawn_pid:?}" ;;
		esac
		wss_ret=0
		_wait "${spawn_job:?}" || wss_ret="$?"
		case "${wss_ret:?}" in
		143) wss_hits="$((wss_hits + 1))" ;;
		0) ;;
		*) assert "0 or 143" "${wss_ret:?}" "the wait's status" ;;
		esac
		wss_n="$((wss_n + 1))"
	done
	assert_not 0 "${wss_hits:?}" "no TERM ended a wait"
}

case_signal_first() {
	wff_signal_sweep none
}

case_signal_first_then_info() {
	wff_signal_sweep info
}

# Signals noted before a wait starts end it: the wait made in HUP's trap
# starts with TERM noted, at once whichever backend watches. mode: held,
# info (a trapped SIGINFO follows TERM) or forked (see job_signals_held).
wff_signals_held() {
	[ $# -eq 2 ] || eargs wff_signals_held mode want
	local wsh_mode="${1:?}"
	local wsh_want="${2:?}"
	local wsh_chan=wff.held
	local wsh_got

	wff_only builtin || return 0
	assert_true spawn_job job_signals_held "${dir:?}" "${wsh_chan:?}.up" \
	    "${wsh_chan:?}.sent" "${dir:?}/status" "${wsh_mode:?}"
	assert_not '' "${spawn_job?}"
	assert_true cond_wait "${wsh_chan:?}.up"
	assert_true kill -HUP "${spawn_pid:?}"
	assert_true kill -TERM "${spawn_pid:?}"
	case "${wsh_mode:?}" in
	info) assert_true kill -INFO "${spawn_pid:?}" ;;
	esac
	assert_true cond_signal "${wsh_chan:?}.sent"
	assert_ret 3 _wait "${spawn_job:?}"
	assert_true read_file wsh_got "${dir:?}/status"
	assert "${wsh_want:?}" "${wsh_got?}" "the wait's status in HUP's trap"
}

case_signal_held() {
	wff_signals_held held 143
}

case_signal_held_then_info() {
	wff_signals_held info 143
}

# A subshell keeps the parent's noted signals but not its traps, so TERM,
# which it has no trap for, does not end its wait.
case_signal_not_inherited() {
	wff_signals_held forked 124
}

# The path does not exist yet, and appears one piece at a time or at once.
case_dirs_appear() {
	local n

	n=0
	while [ "${n:?}" -lt 5 ]; do
		wff_after "${dir:?}/a/b/c/file" job_stepwise "${dir:?}"
		assert_true rm -rf "${dir:?}/a"
		wff_after "${dir:?}/a/b/c/file" job_at_once "${dir:?}"
		assert_true rm -rf "${dir:?}/a"
		wff_after "${dir:?}/p/file" job_parent_only "${dir:?}"
		assert_true rm -rf "${dir:?}/p"
		n="$((n + 1))"
	done
}

case_dir_replaced() {
	wff_after "${dir:?}/a/b/file" job_remade "${dir:?}"
	assert_true rm -rf "${dir:?}/a"
	wff_after "${dir:?}/d/file" job_renamed "${dir:?}"
	assert_true rm -rf "${dir:?}/d" "${dir:?}/d.old"
	assert_true : > "${dir:?}/f"
	wff_after "${dir:?}/f/file" job_file_to_dir "${dir:?}"
}

case_link_retargeted() {
	assert_true mkdir "${dir:?}/one" "${dir:?}/two"
	assert_true : > "${dir:?}/two/file"
	assert_true ln -sfn "${dir:?}/one" "${dir:?}/link"
	wff_after "${dir:?}/link/file" job_retarget "${dir:?}"
}

# A file made in a directory that was renamed away from the path is not the
# file; and a regular file where a directory belongs keeps the wait going.
case_not_the_path() {
	assert_true mkdir "${dir:?}/d"
	assert_true spawn_job job_moved_away "${dir:?}"
	assert_not '' "${spawn_job?}"
	# Tests the timeout: nothing ever appears at the path.
	assert_ret 124 "${wff:?}" -t 1 "${dir:?}/d/file"
	assert_true _wait "${spawn_job:?}"
	assert_true : > "${dir:?}/f"
	assert_ret 124 "${wff:?}" -t 1 "${dir:?}/f/file"
}

case_link_loop() {
	assert_true ln -s "${dir:?}/loop2" "${dir:?}/loop1"
	assert_true ln -s "${dir:?}/loop1" "${dir:?}/loop2"
	case "${IMPL:?}" in
	builtin|libexec)
		# The path can never resolve.
		assert_ret 1 expect_error_on_stderr "${wff:?}" \
		    "${dir:?}/loop1/file"
		;;
	sh)
		# It cannot tell never from not yet.
		assert_ret 124 "${wff:?}" -t 1 "${dir:?}/loop1/file"
		;;
	esac
}

case_relative() {
	assert_true mkdir "${dir:?}/d"
	assert_true : > "${dir:?}/d/file"
	assert_true wait_relative "${dir:?}"
	assert_true rm -rf "${dir:?}/d"
	assert_true spawn_job job_make_d "${dir:?}"
	assert_not '' "${spawn_job?}"
	assert_true wait_relative "${dir:?}"
	assert_true _wait "${spawn_job:?}"
}

case_busy_dir() {
	wff_after "${dir:?}/file" job_busy "${dir:?}"
}

case_dir_churn() {
	wff_after "${dir:?}/d/file" job_dir_churn "${dir:?}"
}

# The shell version with a dirwatch that fails with the given shell code
# in place of the real one, found on PATH. A dirwatch builtin hides it, so
# these cases only run where dirwatch is a program, as with SH=/bin/sh.
# Sets out to its stderr and ret to its status.
wff_fake_dirwatch() {
	[ $# -ge 2 ] || eargs wff_fake_dirwatch code args
	local wfd_code="${1:?}"
	local wfd_bin

	shift
	make_test_dir wff-fake wfd_bin || return
	cat > "${wfd_bin:?}/dirwatch" <<-EOF
	#!/bin/sh
	${wfd_code:?}
	EOF
	assert_true chmod +x "${wfd_bin:?}/dirwatch"
	ret=0
	# util.sh's timeout() runs only programs and builtins, so the fake is a
	# program found on PATH.
	out="$(PATH="${wfd_bin:?}:${PATH:?}"
	    ${wfd_wrap:-} _wait_for_file_sh "$@" 2>&1)" || ret="$?"
	assert_true rm -rf "${wfd_bin:?}"
}

# Whether the fake dirwatch cases can run in this context.
wff_fake_ok() {
	wff_only sh || return
	if have_builtin dirwatch; then
		echo "dirwatch is a builtin: nothing to fake" >&2
		assert_true :
		return 1
	fi
}

# dirwatch failing is a real error, and its message is shown, whether or
# not its directory is still there.
case_sh_dirwatch_error() {
	local out ret wfd_wrap

	wff_fake_ok || return 0
	wfd_wrap=expect_error_on_stderr
	wff_fake_dirwatch 'echo "fake dirwatch failure" >&2; exit 1' \
	    "${dir:?}/file"
	assert 1 "${ret?}" "a failing dirwatch must fail the wait"
	assert_case "*fake dirwatch failure*" "${out?}"
	# shellcheck disable=SC2016 # expanded by the fake dirwatch's sh
	wff_fake_dirwatch \
	    'rmdir "${2:?}"; echo "fake dirwatch failure" >&2; exit 1' \
	    "${dir:?}/file"
	assert 1 "${ret?}" "a failing dirwatch must fail the wait"
	assert_case "*fake dirwatch failure*" "${out?}"
}

# dirwatch's own status for a missing directory is the expected race: the
# wait goes on and says nothing.
case_sh_dirwatch_dir_gone() {
	local out ret wfd_wrap

	wff_fake_ok || return 0
	wfd_wrap=
	# shellcheck disable=SC2016 # expanded by the fake dirwatch's sh
	wff_fake_dirwatch \
	    'rmdir "${2:?}"; echo "fake dirwatch: gone" >&2; exit '"${EX_NOINPUT:?}" \
	    -t 1 "${dir:?}/file"
	assert 124 "${ret?}" "the wait must go on until its limit"
	assert "" "${out?}" "the expected race must not be reported"
}

WFF_CASES="exists created_later atomic_write timeout alarm bad_args signal
signal_first signal_first_then_info signal_held signal_held_then_info
signal_not_inherited dirs_appear dir_replaced link_retargeted
not_the_path link_loop relative busy_dir dir_churn sh_dirwatch_error
sh_dirwatch_dir_gone"
# shellcheck disable=SC2086 # split into one word per case
set -- ${WFF_CASES:?}
set_test_contexts - '' '' <<-EOF
IMPL ${WFF_IMPLS:?}
CASE $*
EOF
while get_test_context; do
	case "${IMPL:?}" in
	builtin) wff="wait_for_file" ;;
	libexec) wff="${WFF_PROG:?}" ;;
	sh) wff="_wait_for_file_sh" ;;
	*) err 99 "Unknown implementation: ${IMPL:?}" ;;
	esac
	make_test_dir wff dir || err 99 "make_test_dir"
	"case_${CASE:?}"
	assert_true rm -rf "${dir:?}"
	unset dir wff
done
