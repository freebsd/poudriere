# err ends a process once, also when something it calls errs too, and never
# ends exit_handler, which sets ERRORS_ARE_FATAL=0.
set -e
. ./common.sh
set +e

was_a_bulk_run() {
	return 0
}

# err calls it, and it may err, as where write_atomic cannot make its file.
bset() {
	err 3 "bset"
}

ended() {
	err 2 "ended"
}

handler() {
	# shellcheck disable=SC2034 # err reads it
	ERRORS_ARE_FATAL=0
	err 1 "first"
	err 1 "second"
	echo "cleaned"
	return "${exit_status:?}"
}

assert_out 3 "" ended
assert_out 1 "cleaned" handler
