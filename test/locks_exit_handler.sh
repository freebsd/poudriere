# In an exit handler, where err returns, _lock_release leaves a lock that this
# process does not hold.
# shellcheck disable=SC2034 # test/common.sh reads it
TEST_OVERRIDE_ERR=0
set -e
. ./common.sh
set +e

# The default is shared with the other tests.
make_test_dir locks SHARED_LOCK_DIR || err 99 "make_test_dir"
lockdir="${SHARED_LOCK_DIR:?}/lock-poudriere-shared-TEST"

# The pid file names another process.
taken() {
	setup_traps slock_release_all
	slock_acquire TEST 0 || exit 99
	echo 1 > "${lockdir:?}.pid" || exit 99
	exit 0
}

# A signal came once the lock was released, before its name left SLOCKS, and
# another process has made the directory but not yet written the pid file.
released() {
	setup_traps slock_release_all
	slock_acquire TEST 0 || exit 99
	slock_release TEST
	SLOCKS=TEST
	mkdir "${lockdir:?}" || exit 99
	exit 0
}

for how in taken released; do
	assert_true catch_err "${how:?}"
	assert_true [ -d "${lockdir:?}" ]
	rmdir "${lockdir:?}"
done
rm -rf "${SHARED_LOCK_DIR:?}"
