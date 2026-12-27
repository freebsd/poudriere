set -e
. ./common.sh
set +e

# skip_unless_root ends the test with status 77 and says why unless it runs
# as root, and does nothing as root.  id is stubbed, so this needs no root.
add_test_function test_skip_unless_root_not_root
test_skip_unless_root_not_root() {
	local tsurn_out tsurn_ret

	# shellcheck disable=SC2329 # stub called by skip_unless_root
	tsurn_out="$(id() { echo 1001; }; skip_unless_root "needs root" 2>&1; echo "after")"
	tsurn_ret="$?"
	assert 77 "${tsurn_ret:?}" "skip_unless_root ends the test, as skipped"
	assert "SKIP: needs root" "${tsurn_out?}" "skip_unless_root says why"
}

add_test_function test_skip_unless_root_root
test_skip_unless_root_root() {
	local tsurr_out tsurr_ret

	# shellcheck disable=SC2329 # stub called by skip_unless_root
	tsurr_out="$(id() { echo 0; }; skip_unless_root "needs root" 2>&1; echo "after")"
	tsurr_ret="$?"
	assert 0 "${tsurr_ret:?}" "skip_unless_root returns as root"
	assert "after" "${tsurr_out?}" "skip_unless_root says nothing as root"
}

run_test_functions
