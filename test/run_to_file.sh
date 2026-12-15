set -e
. ./common.sh
set +e

# run_to_file puts the output of a command, from stdout and stderr, in a file,
# shows the file on stdout, and returns the command's status.
_print_to_both_return_3() {
	echo "to stdout"
	echo "to stderr" >&2
	return 3
}

add_test_function test_run_to_file
test_run_to_file() {
	local trtf_tmpd trtf_ret

	trtf_tmpd="$(mktemp -dt run_to_file)" || err 99 "mktemp"
	run_to_file "${trtf_tmpd:?}/out" _print_to_both_return_3 \
	    > "${trtf_tmpd:?}/shown" 2> "${trtf_tmpd:?}/stderr"
	trtf_ret="$?"
	assert 3 "${trtf_ret:?}" "run_to_file should return the command's status"
	assert "to stdout
to stderr" "$(cat "${trtf_tmpd:?}/out")" "the file should hold stdout and stderr"
	assert "$(cat "${trtf_tmpd:?}/out")" "$(cat "${trtf_tmpd:?}/shown")" \
	    "stdout should show the file"
	assert "" "$(cat "${trtf_tmpd:?}/stderr")" "stderr should be empty"
	rm -rf "${trtf_tmpd:?}"
}

# Callers reuse one file for several runs and search it after each.
add_test_function test_run_to_file_replaces
test_run_to_file_replaces() {
	local trtfr_tmpd trtfr_ret

	trtfr_tmpd="$(mktemp -dt run_to_file)" || err 99 "mktemp"
	echo "old run" > "${trtfr_tmpd:?}/out" || err 99 "echo"
	run_to_file "${trtfr_tmpd:?}/out" echo "new run" > /dev/null
	trtfr_ret="$?"
	assert 0 "${trtfr_ret:?}" "run_to_file should return the command's status"
	assert "new run" "$(cat "${trtfr_tmpd:?}/out")" \
	    "the file should hold only the last run"
	rm -rf "${trtfr_tmpd:?}"
}

run_test_functions
