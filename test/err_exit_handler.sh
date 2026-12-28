# err ends a process once, also when something it calls errs too, and never
# ends its exit handlers, however the process ended.
# shellcheck disable=SC2034 # test/common.sh reads it
TEST_OVERRIDE_ERR=0
set -e
. ./common.sh
set +e

# err calls it, and it may err, as where write_atomic cannot make its file.
bset() {
	err 3 "bset"
}

handler() {
	err 1 "first"
	err 1 "second"
	echo "cleaned"
	return "${EXIT_STATUS:?}"
}

end_by() {
	setup_traps handler
	case "${1:?}" in
	exit) exit 0 ;;
	err) err 2 "ended" ;;
	signal) raise TERM ;;
	esac
}

for how in exit err signal; do
	assert_out 1 'cleaned$' catch_err end_by "${how:?}"
done

assert_ret 3 catch_err err 2 "ended"
