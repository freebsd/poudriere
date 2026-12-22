set -e
. ./common.sh
set +e

# is_mount_name is true only for a path that is spelled as a name in the host's
# mount table: nothing is resolved, normalized or followed.

# Print a mount other than / that the host always has, in the form it was
# mounted on, or nothing.
# Returns: nonzero if mount_table fails.
_imn_other_mount() {
	local -
	[ $# -eq 0 ] || eargs _imn_other_mount

	set_pipefail
	mount_table | awk -F'\t' '!found && $2 ~ /^\/[^\/]/ &&
	    $2 !~ /\/$/ && $2 !~ /\/\// { print $2; found = 1 }'
}

test_is_mount_name_names() {
	local timnn_mp

	assert_true is_mount_name /
	assert_ret 1 is_mount_name /nonexistent/poudriere-is-mount-name
	assert_ret 1 is_mount_name ""

	timnn_mp="$(_imn_other_mount)" || err 99 "_imn_other_mount"
	case "${timnn_mp:+set}" in
	set) ;;
	*)
		echo "SKIP: no mount other than / to test" >&2
		return 0
		;;
	esac
	assert_true is_mount_name "${timnn_mp:?}"
	# Not the same spelling, so not the same name.
	assert_ret 1 is_mount_name "${timnn_mp:?}/"
	assert_ret 1 is_mount_name "/${timnn_mp:?}"
	assert_ret 1 is_mount_name "${timnn_mp:?}/."
	assert_ret 1 is_mount_name "${timnn_mp%/*}/./${timnn_mp##*/}"
}

test_is_mount_name_link() {
	local timnl_tmp timnl_mp

	timnl_tmp="$(mktemp -dt is_mount_name)" || err 99 "mktemp"
	timnl_mp="$(_imn_other_mount)" || err 99 "_imn_other_mount"
	# A link to a name in the table is not a name in the table.
	ln -s / "${timnl_tmp:?}/rootlink" || err 99 "ln"
	assert_ret 1 is_mount_name "${timnl_tmp:?}/rootlink"
	assert_ret 1 is_mount_name "${timnl_tmp:?}/rootlink/dev"
	case "${timnl_mp:+set}" in
	set)
		ln -s "${timnl_mp:?}" "${timnl_tmp:?}/mplink" || err 99 "ln"
		assert_ret 1 is_mount_name "${timnl_tmp:?}/mplink"
		;;
	esac
	rm -rf "${timnl_tmp:?}"
}

# With no readable mount table, is_mount_name returns 2, not "not a name".
# The builtin reads the table with getmntinfo(3), not mount(8), so with
# mount(8) failing it still answers; the next test fails its call.
test_is_mount_name_unreadable() {
	local timnu_ret timnu_want

	(
		# shellcheck disable=SC2329 # stub called by is_mount_name
		mount() {
			echo "mount: getmntinfo: Cannot allocate memory" >&2
			return 1
		}
		is_mount_name /
	) 2>/dev/null
	timnu_ret="$?"
	timnu_want=2
	case "$(type is_mount_name 2>/dev/null)" in
	"is_mount_name is a shell builtin") timnu_want=0 ;;
	esac
	assert "${timnu_want:?}" "${timnu_ret:?}" "is_mount_name with mount failing"
}

# The builtin returns 2 when its getmntinfo(3) call fails.  /bin/sh has
# no builtin to fail.
test_is_mount_name_getmntinfo_fails() {
	case "$(type is_mount_name 2>/dev/null)" in
	"is_mount_name is a shell builtin") ;;
	*)
		assert_true true
		return
		;;
	esac
	# shellcheck disable=SC2016 # the child shell expands it
	assert_preload_fails getmntinfo \
	    'struct statfs; int getmntinfo(struct statfs **m, int f) { (void)m; (void)f; errno = EIO; return (0); }' \
	    2 "${SH:?}" -c 'is_mount_name "${1:?}"' sh
}

test_is_mount_name_usage() {
	(is_mount_name) >/dev/null 2>&1
	assert_not 0 "$?" "is_mount_name with no argument"
	(is_mount_name / /) >/dev/null 2>&1
	assert_not 0 "$?" "is_mount_name with two arguments"
}

test_is_mount_name_names
test_is_mount_name_link
test_is_mount_name_unreadable
test_is_mount_name_getmntinfo_fails
test_is_mount_name_usage
