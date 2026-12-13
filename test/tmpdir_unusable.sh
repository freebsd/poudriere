set -e
. ./common.sh
set +e

# When mktemp cannot make POUDRIERE_TMPDIR, loading common.sh must fail.
# An empty POUDRIERE_TMPDIR sends lock files and mktemp -t files to /.
# The children only load common.sh: they make nothing under /.
out="$(
	unset POUDRIERE_TMPDIR
	SCRIPTNAME=tmpdir_unusable POUDRIERE_ETC="${POUDRIERE_ETC:?}" \
	    TMPDIR=/nonexistent/poudriere-tmpdir \
	    ${SH} -c '. "${SCRIPTPREFIX:?}/common.sh" || exit
		echo "LOADED POUDRIERE_TMPDIR=[${POUDRIERE_TMPDIR-unset}]"' 2>&1
)"
ret=$?
assert_not 0 "${ret}" "common.sh must fail without a usable TMPDIR: ${out}"
case "${out}" in
*"LOADED"*)
	assert "not loaded" "${out}" "common.sh went on without POUDRIERE_TMPDIR"
	;;
esac
case "${out}" in
*POUDRIERE_TMPDIR*) ;;
*) assert "a message naming POUDRIERE_TMPDIR" "${out}" ;;
esac

# A usable TMPDIR still gives a directory.
out="$(
	unset POUDRIERE_TMPDIR
	SCRIPTNAME=tmpdir_unusable POUDRIERE_ETC="${POUDRIERE_ETC:?}" \
	    ${SH} -c '. "${SCRIPTPREFIX:?}/common.sh" || exit
		[ -d "${POUDRIERE_TMPDIR:?}" ] || exit 3
		rm -rf "${POUDRIERE_TMPDIR:?}"' 2>&1
)"
assert 0 "$?" "common.sh must load with a usable TMPDIR: ${out}"
