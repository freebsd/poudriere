set -e
. common.sh
set +e

# When mktemp cannot make POUDRIERE_TMPDIR, loading common.sh must fail.
# An empty POUDRIERE_TMPDIR sends lock files and mktemp -t files to /.
# The children only load common.sh: they make nothing under /.
out="$(
	unset POUDRIERE_TMPDIR
	POUDRIERE_ETC="${POUDRIERE_ETC:?}" \
	    TMPDIR=/nonexistent/poudriere-tmpdir \
	    ${SH} -c '. "${SCRIPTPREFIX}/common.sh" || exit
		echo "LOADED POUDRIERE_TMPDIR=[${POUDRIERE_TMPDIR-unset}]"' 2>&1
)"
ret=$?
assert_not 0 "${ret}" "common.sh must fail without a usable TMPDIR: ${out}"
case "${out}" in
*"LOADED"*) assert "not loaded" "${out}" "common.sh went on without POUDRIERE_TMPDIR" ;;
esac
case "${out}" in
*POUDRIERE_TMPDIR*) ;;
*) assert "a message naming POUDRIERE_TMPDIR" "${out}" ;;
esac

# A usable TMPDIR still gives a directory.
out="$(
	unset POUDRIERE_TMPDIR
	POUDRIERE_ETC="${POUDRIERE_ETC:?}" \
	    ${SH} -c '. "${SCRIPTPREFIX}/common.sh" || exit
		[ -d "${POUDRIERE_TMPDIR:?}" ] || exit 3
		rm -rf "${POUDRIERE_TMPDIR:?}"' 2>&1
)"
assert 0 "$?" "common.sh must load with a usable TMPDIR: ${out}"

# A TMPDIR that poudriere.conf sets, without exporting it, gives the
# directory there, under SH=/bin/sh as under the bundled sh.
etc="$(mktemp -d -t tmpdir_unusable)" || exit 99
conf_tmpdir="$(mktemp -d -t tmpdir_unusable)" || exit 99
mkdir "${etc:?}/poudriere.d" || exit 99
cp "${POUDRIERE_ETC:?}/poudriere.d/poudriere.conf" "${etc:?}/poudriere.d/" ||
    exit 99
echo "TMPDIR=${conf_tmpdir:?}" >> "${etc:?}/poudriere.d/poudriere.conf" ||
    exit 99
out="$(
	unset POUDRIERE_TMPDIR TMPDIR
	# The child shell expands the script's variables.
	# shellcheck disable=SC2016
	SCRIPTNAME=tmpdir_unusable POUDRIERE_ETC="${etc:?}" \
	    "${SH:?}" -c '. "${SCRIPTPREFIX:?}/common.sh" || exit
		echo "LOADED POUDRIERE_TMPDIR=${POUDRIERE_TMPDIR:?}"
		rm -rf "${POUDRIERE_TMPDIR:?}"' 2>&1
)"
assert 0 "$?" "common.sh must load with TMPDIR in poudriere.conf: ${out?}"
case "${out?}" in
*"LOADED POUDRIERE_TMPDIR=${conf_tmpdir:?}/poudriere."*) ;;
*) assert "POUDRIERE_TMPDIR in ${conf_tmpdir:?}" "${out?}" \
    "POUDRIERE_TMPDIR must be in the TMPDIR that poudriere.conf sets" ;;
esac
rm -rf "${etc:?}" "${conf_tmpdir:?}"
