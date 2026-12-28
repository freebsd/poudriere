# shellcheck disable=SC2034 # common.bulk.sh reads these
LISTPORTS="ports-mgmt/pkg"
set -e
. ./common.bulk.sh
set +e

# leftover_jail_cleanup runs jail -k only where a run left its MASTERMNTROOT,
# and a jail -k that fails does not fail the cleanup.
make_test_dir leftover-jail dir || err 99 "make_test_dir"
do_poudriere() {
	echo "$*" >> "${dir:?}/calls"
	return 1
}

MASTERMNTROOT="${dir:?}/none"
assert_true leftover_jail_cleanup
assert_false [ -e "${dir:?}/calls" ]

MASTERMNTROOT="${dir:?}"
assert_true leftover_jail_cleanup
assert "jail -k -j ${JAILNAME:?} -p ${PTNAME:?} -z ${SETNAME:?}" \
    "$(cat "${dir:?}/calls")" "What it runs"

rm -rf "${dir:?}"
