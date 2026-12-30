set -e
. ./common.sh
set +e

# runtest.sh runs each function of a test file on its own, and what a function
# exits with, such as 77 where it cannot run, is its result. The file's is the
# worst of theirs: 99 (error), then any other failure, then 77, then 0.

# Run functions.sh in dir with runtest.sh, as make check does: its output goes
# to functions.sh.log, where runtest.sh looks for a command not found, and not
# to this test's log, which is looked at too.
run_functions() (
	[ "$#" -eq 1 ] || eargs run_functions dir

	cd "${1:?}" || exit 99
	unset TEST_NUMS
	am_VPATH="${THISDIR:?}" TMPDIR="${1:?}" TEST_CONTEXTS_PARALLEL=4 \
	    "${am_abs_top_builddir:?}/sh" "${THISDIR:?}/runtest.sh" \
	    functions.sh > functions.sh.log 2>&1
)

# Assert the status runtest.sh ends with for a file of test functions with the
# given bodies. -t puts a line of its own above them.
assert_file_status() {
	[ "$#" -ge 2 ] || eargs assert_file_status '[-t line]' status 'body...'
	local OPTIND=1 flag
	local afs_status afs_top afs_body afs_dir afs_n

	afs_top=
	while getopts "t:" flag; do
		case "${flag:?}" in
		t) afs_top="${OPTARG:?}" ;;
		*) err 99 "assert_file_status: Invalid flag" ;;
		esac
	done
	shift $((OPTIND-1))
	[ "$#" -ge 2 ] || eargs assert_file_status '[-t line]' status 'body...'
	afs_status="${1:?}"
	shift

	make_test_dir function_status afs_dir || err 99 "make_test_dir"
	{
		# Its own BASEFS keeps it out of the poudriere.conf the tests share:
		# common.sh would name a DISTFILES_CACHE there that is removed below.
		# The file sets it, as runtest.sh drops it from the environment.
		printf '%s\n' "BASEFS='${afs_dir:?}/basefs'" 'set -e' '. ./common.sh' \
		    'set +e' "${afs_top?}"
		afs_n=0
		for afs_body in "$@"; do
			afs_n="$((afs_n + 1))"
			printf 'add_test_function test_%d\ntest_%d() {\n%s\n}\n' \
			    "${afs_n:?}" "${afs_n:?}" "${afs_body:?}"
		done
		echo 'run_test_functions'
	} > "${afs_dir:?}/functions.sh" || err 99 "write functions.sh"
	assert_ret "${afs_status:?}" run_functions "${afs_dir:?}"
	rm -rf "${afs_dir:?}"
}

add_test_function test_one_function_skips
test_one_function_skips() {
	assert_file_status 77 'exit 77' 'assert 1 1'
}

add_test_function test_every_function_skips
test_every_function_skips() {
	assert_file_status 77 'exit 77' 'exit 77'
}

add_test_function test_failure_outranks_a_skip
test_failure_outranks_a_skip() {
	assert_file_status 1 'exit 77' 'assert 1 0'
}

add_test_function test_error_outranks_a_failure
test_error_outranks_a_failure() {
	assert_file_status 99 'assert 1 0' 'exit 99' 'exit 77'
}

# Added up, these are 256, which a shell exits with as 0.
add_test_function test_failures_are_not_added_up
test_failures_are_not_added_up() {
	assert_file_status 128 'exit 128' 'exit 128'
}

add_test_function test_failed_asserts_are_not_counted
test_failed_asserts_are_not_counted() {
	assert_file_status 1 'ASSERT_CONTINUE=1; assert 1 0; assert 1 0'
}

# A file can skip before any of its functions runs.
add_test_function test_file_skips
test_file_skips() {
	assert_file_status -t 'exit 77' 77 'assert 1 1'
}

# A command not found, such as a helper the branch lacks, is an error whatever
# the function or the file makes of it.
add_test_function test_command_not_found
test_command_not_found() {
	assert_file_status 99 'undefined_helper; assert 1 1'
}

add_test_function test_command_not_found_error_expected
test_command_not_found_error_expected() {
	assert_file_status 99 \
	    'expect_error_on_stderr undefined_helper; assert 1 1'
}

add_test_function test_command_not_found_skips
test_command_not_found_skips() {
	assert_file_status 99 'undefined_helper || exit 77'
}

add_test_function test_command_not_found_skips_file
test_command_not_found_skips_file() {
	assert_file_status -t 'undefined_helper || exit 77' 99 'assert 1 1'
}

# What the function itself leaves in POUDRIERE_TMPDIR still fails it.
add_test_function test_skip_that_leaves_a_file_fails
test_skip_that_leaves_a_file_fails() {
	# shellcheck disable=SC2016 # the test file expands it
	assert_file_status 1 'touch "${POUDRIERE_TMPDIR:?}/left"; exit 77'
}

# Another test's bulk reads the poudriere.conf that the tests share, and fails
# without the DISTFILES_CACHE it names.
add_test_function test_shared_distfiles_cache_exists
test_shared_distfiles_cache_exists() {
	local cache

	assert_file_status 0 'assert 1 1'
	cache="$(sed -n 's/^DISTFILES_CACHE=//p' \
	    "${POUDRIERE_ETC:?}/poudriere.d/poudriere.conf")"
	assert 0 "$?" "read DISTFILES_CACHE"
	assert_true [ -d "${cache:?}" ]
}

run_test_functions
