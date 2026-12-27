set -e
. ./common.sh
set +e

# runtest.sh runs each function of a test file on its own, and what a function
# exits with, such as 77 where it cannot run, is its result.

# Run functions.sh in dir with runtest.sh, as make check does.
run_functions() (
	[ "$#" -eq 1 ] || eargs run_functions dir

	cd "${1:?}" || exit 99
	unset TEST_NUMS
	am_VPATH="${THISDIR:?}" TMPDIR="${1:?}" TEST_CONTEXTS_PARALLEL=4 \
	    "${am_abs_top_builddir:?}/sh" "${THISDIR:?}/runtest.sh" \
	    functions.sh >&2
)

# Assert the status runtest.sh ends with for a file of test functions with the
# given bodies.
assert_file_status() {
	[ "$#" -ge 2 ] || eargs assert_file_status status 'body...'
	local afs_status="${1:?}"
	local afs_body afs_dir afs_n
	shift

	make_test_dir function_status afs_dir || err 99 "make_test_dir"
	{
		printf '%s\n' 'set -e' '. ./common.sh' 'set +e'
		afs_n=0
		for afs_body in "$@"; do
			afs_n="$((afs_n + 1))"
			printf 'add_test_function test_%d\ntest_%d() {\n%s\n}\n' \
			    "${afs_n:?}" "${afs_n:?}" "${afs_body:?}"
		done
		echo 'run_test_functions'
	} > "${afs_dir:?}/functions.sh" || err 99 "write functions.sh"
	expect_error_on_stderr assert_ret "${afs_status:?}" \
	    run_functions "${afs_dir:?}"
	rm -rf "${afs_dir:?}"
}

add_test_function test_one_function_skips
test_one_function_skips() {
	assert_file_status 77 'exit 77' 'assert 1 1'
}

# What the function itself leaves in POUDRIERE_TMPDIR still fails it.
add_test_function test_skip_that_leaves_a_file_fails
test_skip_that_leaves_a_file_fails() {
	# shellcheck disable=SC2016 # the test file expands it
	assert_file_status 1 'touch "${POUDRIERE_TMPDIR:?}/left"; exit 77'
}

run_test_functions
