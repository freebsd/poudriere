set -e
. ./common.sh
set +e

# dirempty is true for a directory with nothing in it but "." and "..", and
# false when it holds anything else, a dotfile included. It is a builtin, and
# a shell function under SH=/bin/sh, which must agree.

# Print whether dirempty says dir is empty, as "empty" or "not empty".
_dirempty_says() {
	[ $# -eq 1 ] || eargs _dirempty_says dir
	if dirempty "${1:?}"; then
		echo empty
	else
		echo "not empty"
	fi
}

add_test_function test_dirempty
test_dirempty() {
	local td_dir td_name

	td_dir="$(mktemp -dt dirempty)" || err 99 "mktemp"

	# Nothing in it but "." and "..".
	assert "empty" "$(_dirempty_says "${td_dir:?}")" "a new directory"

	for td_name in plain .hidden ..dots ...three .a; do
		: > "${td_dir:?}/${td_name:?}" || err 99 "touch ${td_name:?}"
		assert "not empty" "$(_dirempty_says "${td_dir:?}")" \
		    "a file named ${td_name:?}"
		rm -f "${td_dir:?}/${td_name:?}" || err 99 "rm ${td_name:?}"
		assert "empty" "$(_dirempty_says "${td_dir:?}")" \
		    "empty again after ${td_name:?}"
	done

	mkdir "${td_dir:?}/.subdir" || err 99 "mkdir"
	assert "not empty" "$(_dirempty_says "${td_dir:?}")" "a hidden directory"
	rmdir "${td_dir:?}/.subdir" || err 99 "rmdir"

	rm -rf "${td_dir:?}"
}

# A path that is not a directory fails rather than answering "empty", and the
# shell that called it survives.
add_test_function test_dirempty_not_a_directory
test_dirempty_not_a_directory() {
	local tdnad_dir

	tdnad_dir="$(mktemp -dt dirempty)" || err 99 "mktemp"

	expect_error_on_stderr assert_false dirempty "${tdnad_dir:?}/missing"

	: > "${tdnad_dir:?}/file" || err 99 "touch file"
	expect_error_on_stderr assert_false dirempty "${tdnad_dir:?}/file"

	rm -rf "${tdnad_dir:?}"
}

# A readdir() error makes dirempty fail and say why, not answer "empty".
# The child shell is the bundled sh, whose builtin runs, or /bin/sh, which
# runs the program.
add_test_function test_dirempty_readdir_fails
test_dirempty_readdir_fails() {
	# shellcheck disable=SC2016 # the child shell expands it
	assert_preload_fails readdir \
	    'struct dirent *readdir(DIR *d) { (void)d; errno = EIO; return (NULL); }' \
	    1 "${SH:?}" -c 'dirempty "${1:?}"' sh
}

run_test_functions
