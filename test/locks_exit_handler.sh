# In exit_handler, where err returns, _lock_release leaves a lock that this
# process does not hold.
set -e
. ./common.sh
set +e

# The default is shared with the other tests.
make_test_dir locks SHARED_LOCK_DIR || err 99 "make_test_dir"
lockdir="${SHARED_LOCK_DIR:?}/lock-poudriere-shared-TEST"

# Release what this process holds as exit_handler does.
release() {
	# shellcheck disable=SC2034 # err reads it
	ERRORS_ARE_FATAL=0
	slock_release_all
}

# The pid file names another process.
taken() {
	slock_acquire TEST 0 || exit 99
	echo 1 > "${lockdir:?}.pid" || exit 99
	release
}

# A signal came once the lock was released, before its name left SLOCKS, and
# another process has made the directory but not yet written the pid file.
released() {
	slock_acquire TEST 0 || exit 99
	slock_release TEST
	# shellcheck disable=SC2034 # slock_release_all reads it
	SLOCKS=TEST
	mkdir "${lockdir:?}" || exit 99
	release
}

for how in taken released; do
	( "${how:?}" )
	assert 0 "$?" "${how:?}"
	assert_true [ -d "${lockdir:?}" ]
	rmdir "${lockdir:?}"
done
rm -rf "${SHARED_LOCK_DIR:?}"
