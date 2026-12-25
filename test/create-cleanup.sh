# A failed 'jail -c' or 'ports -c' removes what it made and nothing else.
# Given with -f none -M, a directory that holds anything is refused and
# kept, and an empty one is kept, with what the create put in it removed;
# one the create made goes.
. ./common.bulk.sh

skip_unless_root "jail -c and ports -c need root"

# The test's scratch directory, made in its own TMPDIR, and the settings of
# the jail or ports tree it creates, which are outside it.
DIR=
SETTINGS=

# Remove the test's settings and its scratch directory.  Each test calls it
# last; cleanup calls it when an assert ends the test first.
test_cleanup() {
	case "${SETTINGS:+set}" in
	set)
		rm -rf "${SETTINGS:?}"
		SETTINGS=
		;;
	esac
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	rm -rf "${DIR:?}"
	DIR=
}

# Run 'jail -c' for name at mnt with -f none, from a tarball that holds a
# file, and with a kernel config that does not exist, so a create that
# gets past createfs fails after it extracts.  The output goes to DIR/out.
# Returns: poudriere's status
_jail_create() {
	[ $# -eq 2 ] || eargs _jail_create name mnt
	local jc_name="${1:?}"
	local jc_mnt="${2:?}"

	mkdir -p "${DIR:?}/base/etc" || return
	: >"${DIR:?}/base/etc/marker" || return
	tar -cf "${DIR:?}/base.tar" -C "${DIR:?}/base" . || return
	SETTINGS="${POUDRIERE_ETC:?}/poudriere.d/jails/${jc_name:?}"
	do_poudriere jail -c -j "${jc_name:?}" -v 14.0-RELEASE \
	    -m "tar=${DIR:?}/base.tar" -f none -M "${jc_mnt:?}" \
	    -K NOSUCHKERNEL >"${DIR:?}/out" 2>&1
}

# Run 'ports -c' for name at mnt with -f none, from a git repository that
# does not exist, so a create that gets past createfs fails when it clones.
# The output goes to DIR/out.
# Returns: poudriere's status
_ports_create() {
	[ $# -eq 2 ] || eargs _ports_create name mnt
	local pc_name="${1:?}"
	local pc_mnt="${2:?}"

	SETTINGS="${POUDRIERE_ETC:?}/poudriere.d/ports/${pc_name:?}"
	do_poudriere ports -c -p "${pc_name:?}" -m git \
	    -U "${DIR:?}/no-such-repo" -f none -M "${pc_mnt:?}" \
	    >"${DIR:?}/out" 2>&1
}

# The create that runner runs is refused a directory that holds file: the
# file stays and the settings go.
_create_refused() {
	[ $# -eq 3 ] || eargs _create_refused runner name file
	local cr_runner="${1:?}"
	local cr_name="${2:?}"
	local cr_file="${3:?}"

	assert_true mkdir "${DIR:?}/mnt"
	assert_true touch "${DIR:?}/mnt/${cr_file:?}"
	assert_ret 1 "${cr_runner:?}" "${cr_name:?}" "${DIR:?}/mnt"
	assert_true grep -q -F "Directory not empty at ${DIR:?}/mnt" \
	    "${DIR:?}/out"
	assert_true [ -f "${DIR:?}/mnt/${cr_file:?}" ]
	assert_false [ -e "${SETTINGS:?}" ]
}

# The create that runner runs takes an empty directory and fails after
# createfs: the directory stays, empty, and the settings go.
_create_empties() {
	[ $# -eq 2 ] || eargs _create_empties runner name
	local ce_runner="${1:?}"
	local ce_name="${2:?}"

	assert_true mkdir "${DIR:?}/mnt"
	assert_ret 1 "${ce_runner:?}" "${ce_name:?}" "${DIR:?}/mnt"
	assert_true grep -q -F "fs at ${DIR:?}/mnt... done" "${DIR:?}/out"
	assert_true grep -q -F "Error while creating" "${DIR:?}/out"
	assert_true [ -d "${DIR:?}/mnt" ]
	assert_true dirempty "${DIR:?}/mnt"
	assert_false [ -e "${SETTINGS:?}" ]
}

# The create that runner runs makes the directory and fails after createfs:
# the directory and the settings go.
_create_removes() {
	[ $# -eq 2 ] || eargs _create_removes runner name
	local crm_runner="${1:?}"
	local crm_name="${2:?}"

	assert_ret 1 "${crm_runner:?}" "${crm_name:?}" "${DIR:?}/mnt"
	assert_true grep -q -F "fs at ${DIR:?}/mnt... done" "${DIR:?}/out"
	assert_true grep -q -F "Error while creating" "${DIR:?}/out"
	assert_false [ -e "${DIR:?}/mnt" ]
	assert_false [ -e "${SETTINGS:?}" ]
}

add_test_function test_jail_create_refused_keeps_file
test_jail_create_refused_keeps_file() {
	assert_true make_test_dir create-cleanup DIR
	_create_refused _jail_create jcrkeep keep
	test_cleanup
}

# A dotfile alone makes a directory not empty too.
add_test_function test_jail_create_refused_keeps_dotfile
test_jail_create_refused_keeps_dotfile() {
	assert_true make_test_dir create-cleanup DIR
	_create_refused _jail_create jcrdot .hidden
	test_cleanup
}

add_test_function test_jail_create_empties_given_dir
test_jail_create_empties_given_dir() {
	assert_true make_test_dir create-cleanup DIR
	_create_empties _jail_create jcrempty
	# It failed after the extraction, whose files are gone.
	assert_true grep -q -F "Unable to find specified KERNCONF" \
	    "${DIR:?}/out"
	test_cleanup
}

add_test_function test_jail_create_removes_made_dir
test_jail_create_removes_made_dir() {
	assert_true make_test_dir create-cleanup DIR
	_create_removes _jail_create jcrmade
	test_cleanup
}

# A refused 'ports -c' sets no cleanup hook, so it prints no cleanup line.
add_test_function test_ports_create_refused_keeps_file
test_ports_create_refused_keeps_file() {
	assert_true make_test_dir create-cleanup DIR
	_create_refused _ports_create pcrkeep keep
	assert_ret 1 grep -q -F "Error while creating" "${DIR:?}/out"
	test_cleanup
}

add_test_function test_ports_create_empties_given_dir
test_ports_create_empties_given_dir() {
	assert_true make_test_dir create-cleanup DIR
	_create_empties _ports_create pcrempty
	test_cleanup
}

add_test_function test_ports_create_removes_made_dir
test_ports_create_removes_made_dir() {
	assert_true make_test_dir create-cleanup DIR
	_create_removes _ports_create pcrmade
	test_cleanup
}

run_test_functions
