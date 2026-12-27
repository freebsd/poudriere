LISTPORTS="ports-mgmt/pkg"
OVERLAYS="omnibus"
. ./common.bulk.sh

# The fail points stall the command if it is not refused, and sudo would
# drop them from the environment.
case "${SUDO:+set}" in
set)
	echo "SKIP: Cannot pass fail points through ${SUDO}" >&2
	exit 77
	;;
esac

# Wait for the bulk's master jail to exist and its build to be recorded.
wait_for_build() {
	local n

	n=0
	while [ "${n}" -lt 60 ]; do
		if jail_listed "${MASTERNAME}" && status_lists_set -f; then
			return 0
		fi
		sleep 1
		n=$((n + 1))
	done
	return 1
}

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

# Start a bulk that stays running; sets bulk_job.
start_bulk() {
	local ret

	set_poudriere_conf <<-EOF
	FP_BUILD_QUEUE_RUNNER_ENTER_SLEEP="60"
	EOF
	spawn_job do_bulk -c ${LISTPORTS} >/dev/null 2>&1
	bulk_job="${spawn_job}"
	ret=0
	wait_for_build || ret=$?
	if [ "${ret}" -ne 0 ]; then
		stop_bulk
	fi
	assert 0 "${ret}" "bulk must show up in status -f"
}

stop_bulk() {
	kill "${bulk_job}" 2>/dev/null || :
	wait "${bulk_job}" || :
}

# Run a poudriere command that must be refused at once, as its fail point
# only stalls it if it is not. A command still running after 10s is killed.
# Sets refused_status to the job's status and refused_out to its output.
run_refused() {
	local n out_file

	out_file="$(mktemp -t jail-runs)" || return
	spawn_job expect_error_on_stderr do_poudriere "$@" \
	    >"${out_file}" 2>&1
	n=0
	while [ "${n}" -lt 10 ]; do
		get_job_status "${spawn_job}" refused_status
		case "${refused_status}" in
		Running) sleep 1 ;;
		*) break ;;
		esac
		n=$((n + 1))
	done
	case "${refused_status}" in
	Running) kill "${spawn_job}" 2>/dev/null || : ;;
	esac
	wait "${spawn_job}" || :
	refused_out="$(cat "${out_file}")"
	rm -f "${out_file}"
}

# The command must exit 1 at once with its "it is running" error.
# $1: the verb in the error, "update" or "delete"
assert_refused() {
	assert_case "*Unable to ${1} jail ${JAILNAME}: it is running*" \
	    "${refused_out}"
	assert "Done(1)" "${refused_status}"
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
	local bulk_job refused_status refused_out
	local FP_JAIL_UPDATE_SLEEP jail_version

	export FP_JAIL_UPDATE_SLEEP=30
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
	local bulk_job refused_status refused_out
	local FP_JAIL_DELETE_SLEEP

	export FP_JAIL_DELETE_SLEEP=30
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
