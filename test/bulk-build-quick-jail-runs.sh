LISTPORTS="ports-mgmt/pkg"
OVERLAYS="omnibus"
. ./common.bulk.sh

# The fail points hold the command if it is not refused, and sudo would
# drop them from the environment.
case "${SUDO:+set}" in
set)
	echo "SKIP: Cannot pass fail points through ${SUDO}" >&2
	exit 77
	;;
esac

# Is the jail named exactly NAME listed by jls(8)? Compares with awk as
# mastername_runs() does.
jail_listed() {
	jls name | awk -v name="${1:?}" '$0 == name { found = 1 }
	    END { exit !found }'
}

# Does 'poudriere status [args]' list a build of SETNAME?
status_lists_set() {
	do_status -H "$@" 2>/dev/null |
	    awk -F '\t' -v set="${SETNAME}" '$1 == set { found = 1 }
	    END { exit !found }'
}

# A bulk held at its builder job, and a command held at its fail point; each
# has a channel that says the point was reached and one that releases it.
# Absolute: poudriere reads them and has no CONDVAR_DIR.
BULK_FP="${CONDVAR_DIR_ABS:?}/bulk"
CMD_FP="${CONDVAR_DIR_ABS:?}/cmd"

# Start a bulk that stays running; sets bulk_job. Returns once a builder
# job reached its fail point, and holds it there.
start_bulk() {
	local ret

	assert_true rm -rf "${BULK_FP:?}.reached" "${BULK_FP:?}.release"
	set_poudriere_conf <<-EOF
	FP_BUILD_QUEUE_RUNNER_ENTER_SIGNAL="${BULK_FP:?}.reached"
	FP_BUILD_QUEUE_RUNNER_ENTER_WAIT="${BULK_FP:?}.release"
	EOF
	assert_true spawn_job cond_signal_on_exit "${BULK_FP:?}.reached" \
	    do_bulk -c ${LISTPORTS:?} >/dev/null 2>&1
	bulk_job="${spawn_job}"
	ret=0
	# "exited:N" instead means the bulk ended without reaching it.
	cond_wait "${BULK_FP:?}.reached" \
	    FP_BUILD_QUEUE_RUNNER_ENTER || ret=$?
	if [ "${ret}" -ne 0 ]; then
		stop_bulk
	fi
	assert 0 "${ret:?}" "bulk must reach its builder job"
	assert_true jail_listed "${MASTERNAME:?}"
	assert_true status_lists_set -f
}

# Signal the job: the wrapper passes it on to the bulk and waits for the
# bulk to finish cleaning up. The wrapper then signals "exited:N" on a
# channel nobody waits on, so remove the channels.
stop_bulk() {
	kill -TERM "${bulk_job:?}" 2>/dev/null || :
	wait "${bulk_job}" || :
	assert_true rm -rf "${BULK_FP:?}.reached" "${BULK_FP:?}.release"
}

# Run a poudriere command that must be refused at once: its fail point,
# just after the refusal, holds it if it is not, and it is never released,
# so the shared jail is never touched. Sets refused_ret to the status of the
# wait for it to exit with status 1, and refused_out to its output.
run_refused() {
	local out_file cmd_job

	assert_true rm -rf "${CMD_FP:?}.reached" "${CMD_FP:?}.release"
	out_file="$(mktemp -t jail-runs)" || return
	assert_true spawn_job expect_error_on_stderr cond_signal_on_exit \
	    "${CMD_FP:?}.reached" do_poudriere "$@" >"${out_file:?}" 2>&1
	cmd_job="${spawn_job:?}"
	refused_ret=0
	cond_wait "${CMD_FP:?}.reached" "exited:1" || refused_ret=$?
	case "${refused_ret:?}" in
	0) ;;
	*) kill -TERM "${cmd_job:?}" 2>/dev/null || : ;;
	esac
	wait "${cmd_job:?}" || :
	assert_true rm -rf "${CMD_FP:?}.reached" "${CMD_FP:?}.release"
	refused_out="$(cat "${out_file}")"
	rm -f "${out_file}"
}

# The command must exit 1 at once with its "it is running" error.
# $1: the verb in the error, "update" or "delete"
assert_refused() {
	assert_case "*Unable to ${1} jail ${JAILNAME}: it is running*" \
	    "${refused_out}"
	assert 0 "${refused_ret:?}" "must exit 1 before its fail point"
}

add_test_function test_status_running_bulk
test_status_running_bulk() {
	local bulk_job ret

	assert_false status_lists_set
	start_bulk
	ret=0
	status_lists_set || ret=$?
	stop_bulk
	assert 0 "${ret}" "status without -f must list the running build"
}

add_test_function test_jail_update_running_bulk
test_jail_update_running_bulk() {
	local bulk_job refused_ret refused_out
	local FP_JAIL_UPDATE_SIGNAL FP_JAIL_UPDATE_WAIT jail_version

	export FP_JAIL_UPDATE_SIGNAL="${CMD_FP:?}.reached"
	export FP_JAIL_UPDATE_WAIT="${CMD_FP:?}.release"
	jail_version="$(do_api "jget ${JAILNAME} version")"
	start_bulk
	run_refused jail -u -j "${JAILNAME}"
	stop_bulk
	assert_refused update
	assert "${jail_version}" "$(do_api "jget ${JAILNAME} version")" \
	    "jail must be unchanged"
}

add_test_function test_jail_delete_running_bulk
test_jail_delete_running_bulk() {
	local bulk_job refused_ret refused_out
	local FP_JAIL_DELETE_SIGNAL FP_JAIL_DELETE_WAIT

	export FP_JAIL_DELETE_SIGNAL="${CMD_FP:?}.reached"
	export FP_JAIL_DELETE_WAIT="${CMD_FP:?}.release"
	start_bulk
	run_refused jail -d -j "${JAILNAME}"
	stop_bulk
	assert_refused delete
	assert_true do_api "jget ${JAILNAME} mnt"
}

add_test_function test_second_bulk_running_bulk
test_second_bulk_running_bulk() {
	local bulk_job out ret

	start_bulk
	ret=0
	out="$(expect_error_on_stderr do_bulk -c ${LISTPORTS} 2>&1)" ||
	    ret=$?
	stop_bulk
	assert_case "*jail already running: ${MASTERNAME}*" "${out}"
	assert 1 "${ret}"
}

add_test_function test_jail_kill_running_bulk
test_jail_kill_running_bulk() {
	local bulk_job out_file ret

	out_file="$(mktemp -t jail-runs)" || return
	start_bulk
	ret=0
	do_poudriere jail -k -j "${JAILNAME}" -p "${PTNAME}" \
	    -z "${SETNAME}" >"${out_file}" 2>&1 || ret=$?
	stop_bulk
	assert_false grep -q "not running, but cleaning up anyway" "${out_file}"
	rm -f "${out_file}"
	assert 0 "${ret}"
}

run_test_functions
