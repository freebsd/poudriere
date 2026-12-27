set -e
. ./common.sh
set +e

# A shell with no controlling terminal that turns job control on and then
# off stays in its process group. "sh" is the bundled sh under either SH:
# runtest.sh puts the build directory first in PATH, as it does setsid, the
# one poudriere builds.
add_test_function test_jobctl_notty_keeps_pgrp
test_jobctl_notty_keeps_pgrp() {
	local tjk_out tjk_ret tjk_pid tjk_before tjk_after tjk_tty

	# setsid makes the outer sh lead a session with no controlling
	# terminal; its "exit" keeps it from running the inner sh in its
	# place, so the inner sh leads no group and setpgid(2) could move it.
	tjk_ret=0
	tjk_out="$(setsid -w sh -c '
	    sh -c '\''
		echo "$$"
		ps -o pgid= -p "$$"
		set -m
		set +m
		ps -o pgid= -p "$$"
		if ( : < /dev/tty ) 2>/dev/null; then
			echo tty
		else
			echo notty
		fi
	    '\''
	    exit
	' < /dev/null 2>&1)" || tjk_ret="$?"
	assert 0 "${tjk_ret:?}" "setsid sh: ${tjk_out?}"
	{
		read -r tjk_pid
		read -r tjk_before
		read -r tjk_after
		read -r tjk_tty
	} <<-EOF
	${tjk_out?}
	EOF
	assert "notty" "${tjk_tty?}" "the inner sh has no controlling terminal"
	assert_not "${tjk_pid?}" "${tjk_before?}" "the inner sh leads no group"
	assert "${tjk_before?}" "${tjk_after?}" "set +m kept the process group"
}

run_test_functions
