set -e
. ./common.sh
set +e

# How the bundled sh runs an external command in the foreground: with
# vfork(2), also with redirections and in a child of a shell with job control
# on.  "sh" is the bundled sh under either SH: runtest.sh puts the build
# directory first in PATH.

# Assert that sh runs the command in script with vfork(2), by making vfork
# fail.  The script gets an empty directory as $1.  The command must not be
# its last, which sh execs in its own place.
assert_vforks() {
	[ $# -eq 1 ] || eargs assert_vforks script

	assert_preload_fails vfork '#include <unistd.h>
pid_t vfork(void) { (void)write(2, "vfork:", 6); errno = EAGAIN; return (-1); }' \
	    2 sh -c "${1:?}" sh
}

test_vfork_plain() {
	# shellcheck disable=SC2016 # the child shell expands it
	assert_vforks 'ls "${1:?}"; exit'
}

# A builder is a child of a shell with job control on, and has it on too.
test_vfork_job_control_child() {
	# shellcheck disable=SC2016 # the child shell expands it
	assert_vforks 'set -m; (ls "${1:?}"; exit); exit'
}

test_vfork_redirect() {
	# shellcheck disable=SC2016 # the child shell expands it
	assert_vforks 'ls "${1:?}" >/dev/null; exit'
}

# The shell makes a vforked command's redirections itself, so it must undo
# them.
test_redirect_undone() {
	local tru_dir

	make_test_dir sh_vfork tru_dir || err 99 "make_test_dir"
	echo in >"${tru_dir:?}/in" || err 99 "write in"
	# shellcheck disable=SC2016 # the child shell expands it
	assert_out 0 'stdout in three' sh -c '
	    cd "${1:?}" || exit 99
	    exec 3>three
	    cat <in >out 2>&3 3>&-
	    echo three >&3
	    printf "stdout "
	    echo $(cat out three)' sh "${tru_dir:?}"
	rm -rf "${tru_dir:?}"
}

# A command whose redirection fails exits 2 and leaves no job for wait to
# find.
test_redirect_fails() {
	# shellcheck disable=SC2016 # the child shell expands it
	assert_out 0 '2 0' sh -c '
	    ls 2>/dev/null </nonexistent/poudriere
	    ret="$?"
	    wait
	    echo "${ret:?} $?"'
}

# A shell with job control on gives a redirected command its own group.
test_redirect_job_control() {
	local trjc_out trjc_pid trjc_pgid

	# shellcheck disable=SC2016 # the child shell expands it
	trjc_out="$(sh -c '
	    set -m
	    sh -c "ps -o pid= -o pgid= -p \$\$" 2>/dev/null
	    exit')" || err 99 "ps"
	read -r trjc_pid trjc_pgid <<-EOF
	${trjc_out?}
	EOF
	assert "${trjc_pid:?}" "${trjc_pgid:?}" "the command leads its group"
}

test_vfork_plain
test_vfork_job_control_child
test_vfork_redirect
test_redirect_undone
test_redirect_fails
test_redirect_job_control
