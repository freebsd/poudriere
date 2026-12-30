# The ports tree git commit that the packages are built from is given to pkg
# repo by the build, and by each poudriere repo and pkgclean after it even
# though the ports tree has moved on.
LISTPORTS="ports-mgmt/pkg"
OVERLAYS="omnibus"
# The default ports tree is shared with the other tests.
PTNAME="repo-ports-commit${TEST_NUMS%% *}"
. ./common.bulk.sh

if [ ! -x "${GIT_CMD?}" ]; then
	exit 77
fi

# Commit a change to the ports tree and set var_return to the new commit.
ports_tree_commit() {
	[ $# -eq 1 ] || eargs ports_tree_commit var_return
	local ptc_hash

	echo >> "${PORTSDIR:?}/revision" || err 99 "${PORTSDIR:?}/revision"
	assert_true git -C "${PORTSDIR:?}" add revision
	assert_true git -C "${PORTSDIR:?}" commit -q -m "revision"
	ptc_hash="$(git -C "${PORTSDIR:?}" rev-parse HEAD)"
	assert 0 "$?" "git rev-parse"
	setvar "${1:?}" "${ptc_hash:?}"
}

# Assert that the last command gave pkg repo this commit, or none if empty.
assert_given_commit() {
	[ $# -eq 1 ] || eargs assert_given_commit commit
	local commit="${1?}"

	case "${commit:+set}" in
	set)
		assert_file - "${work:?}/given" <<-EOF
		  ports_top_git_hash = "${commit:?}";
		  ports_top_checkout_unclean = "no";
		EOF
		;;
	"")
		assert_file - "${work:?}/given" < /dev/null
		;;
	esac
}

do_repo() {
	do_poudriere repo \
	    -j "${JAILNAME:?}" -p "${PTNAME:?}" -z "${SETNAME:?}"
}

set_test_contexts - '' '' <<-EOF
ATOMIC_PACKAGE_REPOSITORY yes no
EOF
while get_test_context; do
	set_poudriere_conf <<-EOF
	ATOMIC_PACKAGE_REPOSITORY=${ATOMIC_PACKAGE_REPOSITORY:?}
	EOF
	make_test_dir repo-ports-commit work || err 99 "make_test_dir"

	ports_src="${PORTSDIR:?}"
	# Not work itself, which only root can read.
	PORTSDIR="${work:?}/ports"
	assert_true mkdir "${PORTSDIR:?}"
	copy_git_init "${ports_src:?}" "${PORTSDIR:?}"
	pset "${PTNAME:?}" mnt "${PORTSDIR:?}"

	# The tests' pkg does not copy the commit to meta.conf, so look at the
	# file that pkg repo was given.
	set_hook_plugin pkgrepo.sh <<-EOF
	case "\${MASTERNAME-}:\${1-}" in
	${MASTERNAME:?}:publish)
		grep -s ports_top "\${MASTERMNT:?}/tmp/pkgmeta" \
		    > "${work:?}/given" || :
		;;
	esac
	EOF

	ports_tree_commit built
	do_bulk -c ${LISTPORTS:?}
	assert 0 "$?" "Bulk should pass"
	assert_given_commit "${built:?}"

	# A testport that builds no dependency leaves the packages as they are.
	ports_tree_commit moved_on
	do_testport misc/foo
	assert 0 "$?" "Testport should pass"
	do_repo
	assert 0 "$?" "Repo should pass"
	assert_given_commit "${built:?}"
	# Not do_pkgclean, which runs a bulk first.
	do_poudriere pkgclean -j "${JAILNAME:?}" -p "${PTNAME:?}" \
	    -z "${SETNAME:?}" -u -y ${LISTPORTS:?}
	assert 0 "$?" "Pkgclean should pass"
	assert_given_commit "${built:?}"

	# One that builds one of its two dependencies adds that to the packages,
	# but to a copy not yet published if they are atomic.
	set_make_conf <<-EOF
	.if \${.CURDIR:M*/ports-mgmt/poudriere-devel}
	RUN_DEPENDS+=	foo:misc/foo
	.endif
	misc_foo_SET=	FAILURE
	EOF
	expect_error_on_stderr assert_ret 1 \
	    do_testport ports-mgmt/poudriere-devel
	set_make_conf < /dev/null
	do_repo
	assert 0 "$?" "Repo should pass"
	case "${ATOMIC_PACKAGE_REPOSITORY:?}" in
	yes) assert_given_commit "${built:?}" ;;
	no) assert_given_commit "${moved_on:?}" ;;
	esac

	# A bulk that makes no repository leaves its commit for repo.
	ports_tree_commit moved_on
	do_bulk -N ${LISTPORTS:?}
	assert 0 "$?" "Bulk -N should pass"
	assert_given_commit ""
	do_repo
	assert 0 "$?" "Repo should pass"
	assert_given_commit "${moved_on:?}"

	# A bulk from a ports tree without git has none, nor does repo then.
	assert_true rm -rf "${PORTSDIR:?}/.git"
	do_bulk ${LISTPORTS:?}
	assert 0 "$?" "Bulk without git should pass"
	assert_given_commit ""
	do_repo
	assert 0 "$?" "Repo should pass"
	assert_given_commit ""

	rm -rf "${work:?}"
	PORTSDIR="${ports_src:?}"
done
