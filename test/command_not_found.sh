set -e
. ./common.sh
set +e

# runtest.sh fails a test whose log says a command was not found, such as a
# helper the branch lacks, whatever the test ends with.

# Assert the status runtest.sh ends with for a test file with the given body,
# run as make check does.
assert_body_status() {
	[ $# -eq 2 ] || eargs assert_body_status status body
	local abs_status="${1:?}"
	local abs_body="${2:?}"
	local abs_dir

	make_test_dir command_not_found abs_dir || err 99 "make_test_dir"
	printf '%s\n' 'set -e' '. ./common.sh' 'set +e' "${abs_body:?}" \
	    > "${abs_dir:?}/body.sh" || err 99 "write body.sh"
	# A BASEFS of its own, as the tests share the poudriere.conf in theirs.
	# This test's log must not get its lines: runtest.sh looks there too.
	# Only make check gives this test abs_top_*.
	(
		cd "${abs_dir:?}" || exit 1
		am_check=1 VPATH="${THISDIR:?}" BASEFS="${abs_dir:?}/basefs" \
		    abs_top_srcdir="${abs_top_srcdir:-${THISDIR%/*}}" \
		    abs_top_builddir="${abs_top_builddir:-${THISDIR%/*}}" \
		    TMPDIR="${abs_dir:?}" sh "${THISDIR:?}/runtest.sh" body.sh \
		    > body.sh.log 2>&1
	)
	assert "${abs_status:?}" "$?" "runtest.sh status of: ${abs_body:?}"
	rm -rf "${abs_dir:?}"
}

assert_body_status 0 'assert 1 1'
assert_body_status 99 'undefined_helper; assert 1 1'
assert_body_status 99 'undefined_helper || exit 77'
