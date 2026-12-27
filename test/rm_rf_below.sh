set -e
. ./common.sh
set +e

# rm_rf_below empties a directory and keeps it: dotfiles and a flagged
# file go; a link's target and what a mount below holds stay.  Setting schg
# and mounting tmpfs need root.
skip_unless_root "chflags schg and mounting tmpfs need root"

# The test's scratch directory, made in its own TMPDIR.
DIR=

# Unmount what a test left mounted, clear the flags it set and remove its
# directory.  Each test calls it last; cleanup calls it when an assert ends
# the test first.
test_cleanup() {
	case "${DIR:+set}" in
	set) ;;
	*) return 0 ;;
	esac
	umount_under "${DIR:?}"
	chflags -R 0 "${DIR:?}" || :
	rm -rf "${DIR:?}"
	DIR=
}

# Everything below goes, a dotfile, a subdirectory and a system-immutable
# file included; the directory stays.
add_test_function test_rm_rf_below_empties
test_rm_rf_below_empties() {
	assert_true make_test_dir rm_rf_below DIR
	assert_true mkdir -p "${DIR:?}/d/sub"
	assert_true touch "${DIR:?}/d/.dot" "${DIR:?}/d/sub/f" \
	    "${DIR:?}/d/schg"
	assert_true chflags schg "${DIR:?}/d/schg"
	assert_true rm_rf_below "${DIR:?}/d"
	assert_true [ -d "${DIR:?}/d" ]
	assert_true dirempty "${DIR:?}/d"
	test_cleanup
}

# A link's target, outside the directory, keeps its flags.  The link is in an
# immutable directory, so it outlasts the first pass and the flags pass
# reaches it.
add_test_function test_rm_rf_below_link
test_rm_rf_below_link() {
	local trrl_flags

	assert_true make_test_dir rm_rf_below DIR
	assert_true mkdir -p "${DIR:?}/d/sub"
	assert_true touch "${DIR:?}/target"
	assert_true chflags nodump "${DIR:?}/target"
	trrl_flags="$(stat -f %Sf "${DIR:?}/target")" || err 99 "stat"
	assert_true ln -s "${DIR:?}/target" "${DIR:?}/d/sub/link"
	assert_true chflags schg "${DIR:?}/d/sub"
	assert_true rm_rf_below "${DIR:?}/d"
	assert_true dirempty "${DIR:?}/d"
	assert "${trrl_flags:?}" "$(stat -f %Sf "${DIR:?}/target")" \
	    "the link's target should keep its flags"
	test_cleanup
}

# Make DIR/bin/chflags, for a test to put ahead in PATH: it records each run
# in DIR/chflags.log, then runs the real one by its path, as PATH would find
# this one again.
_fake_chflags() {
	mkdir "${DIR:?}/bin" || return
	cat > "${DIR:?}/bin/chflags" <<-EOF || return
	#! /bin/sh
	echo "\$*" >> "${DIR:?}/chflags.log"
	exec /bin/chflags "\$@"
	EOF
	chmod 0755 "${DIR:?}/bin/chflags"
}

# A tree with no flags set goes in one pass: chflags does not run.
add_test_function test_rm_rf_below_one_pass
test_rm_rf_below_one_pass() {
	local PATH

	assert_true make_test_dir rm_rf_below DIR
	assert_true mkdir -p "${DIR:?}/d/sub"
	assert_true touch "${DIR:?}/d/.dot" "${DIR:?}/d/sub/f"
	assert_true _fake_chflags
	PATH="${DIR:?}/bin:${PATH:?}"
	assert_true rm_rf_below "${DIR:?}/d"
	assert_true dirempty "${DIR:?}/d"
	assert_false [ -e "${DIR:?}/chflags.log" ]
	test_cleanup
}

# A filesystem mounted below is not entered: what it holds stays, and
# rm_rf_below fails as something is left.
add_test_function test_rm_rf_below_mount
test_rm_rf_below_mount() {
	assert_true make_test_dir rm_rf_below DIR
	assert_true mount_tmpfs_at "${DIR:?}/d/mnt"
	assert_true touch "${DIR:?}/d/mnt/keep" "${DIR:?}/d/f"
	assert_ret 1 rm_rf_below "${DIR:?}/d"
	assert_false [ -e "${DIR:?}/d/f" ]
	assert_true [ -f "${DIR:?}/d/mnt/keep" ]
	test_cleanup
}

# A missing directory has nothing to remove.
add_test_function test_rm_rf_below_missing
test_rm_rf_below_missing() {
	assert_true make_test_dir rm_rf_below DIR
	assert_true rm_rf_below "${DIR:?}/missing"
	assert_false [ -e "${DIR:?}/missing" ]
	test_cleanup
}

run_test_functions
