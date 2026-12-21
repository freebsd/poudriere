set -e
. ./common.sh
set +e

# A dir that exists is resolved by realpath(1), with one "/" at the end,
# whatever its name holds.
add_test_function test_relpath_resolve_exists
test_relpath_resolve_exists() {
	local trre_dir trre_real trre_out

	trre_dir="$(mktemp -dt relpath_resolve)" || err 99 "mktemp"
	mkdir "${trre_dir:?}/it's" || err 99 "mkdir ${trre_dir:?}/it's"
	trre_real="$(realpath "${trre_dir:?}/it's")" || err 99 "realpath"
	assert_true _relpath_resolve "${trre_dir:?}//it's/" trre_out
	assert "${trre_real:?}/" "${trre_out?}"
	assert_true _relpath_resolve / trre_out
	assert "/" "${trre_out?}"
	rm -rf "${trre_dir:?}"
}

# A dir that does not exist keeps its spelling, with each run of "/"
# squeezed and one "/" at the end.
add_test_function test_relpath_resolve_missing
test_relpath_resolve_missing() {
	local trrm_out

	assert_true _relpath_resolve \
	    "/nonexistent/poudriere-relpath-resolve///it's//a" trrm_out
	assert "/nonexistent/poudriere-relpath-resolve/it's/a/" "${trrm_out?}"
}

add_test_function test_relpath_resolve_usage
test_relpath_resolve_usage() {
	assert_false catch_err _relpath_resolve /
}

run_test_functions
