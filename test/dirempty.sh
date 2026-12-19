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

run_test_functions
