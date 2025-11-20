set -e
. ./common.sh
set +e

# How the bundled sh runs an external command in the foreground: with
# vfork(2), also in a child of a shell with job control on.  "sh" is the
# bundled sh under either SH: runtest.sh puts the build directory first in
# PATH.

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

test_vfork_plain
test_vfork_job_control_child
