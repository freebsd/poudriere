set -e
. ./common.sh
set +e

set_pipefail

{
	TMP=localfile
	assert_false [ -e "${TMP}" ]
	assert_true write_atomic "${TMP}" "1"
	assert_file - "${TMP}" <<-EOF
	1
	EOF
	rm -f "${TMP}"
}

{
	TMP=$(mktemp -t mapfile)
	TMP2=$(mktemp -t mapfile)
	TMP3=$(mktemp -ut mapfile)

	generate_data > "${TMP}"

	# This pattern is testing that the file is not written until close.
	# And that teeing does not happen.
	write_atomic "${TMP2}" "$(cat "${TMP}"; rm -rf "${TMP2:?}")" > "${TMP3}"
	assert 0 "$?" "pipe exit status"
	assert_ret 0 diff -u "${TMP}" "${TMP2}"
	assert_ret 1 [ -s "${TMP3}" ]
	rm -f "${TMP3}"

	# Test that a new write happens with a new inode
	tmp2_ino=$(stat -f %i "${TMP2}")
	assert_ret 0 write_atomic "${TMP2}" "$(cat "${TMP}")"
	assert_ret 0 diff -u "${TMP}" "${TMP2}"
	assert_not "${tmp2_ino}" "$(stat -f %i "${TMP2}")"

	rm -f "${TMP}" "${TMP2}"
}

# Test noclobber
{
	TMP=$(mktemp -t mapfile)
	TMP2=$(mktemp -t mapfile)

	generate_data > "${TMP}"

	echo "noclobber" > "${TMP2}"

	# With noclobber we should get no modification to TMP2.
	expect_error_on_stderr noclobber write_atomic "${TMP2}" "$(cat "${TMP}")"
	assert 1 "$?" "pipe exit status"
	assert_file - "${TMP2}" <<-EOF
	noclobber
	EOF
	rm -f "${TMP}"
}

# Test teeing.
{
	TMP=$(mktemp -t mapfile)
	TMP2=$(mktemp -t mapfile)
	TMP3=$(mktemp -t mapfile)

	generate_data > "${TMP}"

	# This pattern is testing that the file is not written until close.
	# And that teeing does happen.
	write_atomic -T "${TMP2}" "$(cat "${TMP}"; rm -rf "${TMP2:?}")" > "${TMP3}"
	assert 0 "$?" "pipe exit status"
	assert_ret 0 diff -u "${TMP}" "${TMP2}"
	assert_ret 0 diff -u "${TMP}" "${TMP3}"
	rm -f "${TMP}" "${TMP2}" "${TMP3}"
}

# Test multi-param data
{
	TMP="$(mktemp -t mapfile)"
	TMP3="$(mktemp -t mapfile)"
	write_atomic -T "${TMP}" "1" "2" > "${TMP3}"
	assert 0 "$?"
	assert_file - "${TMP}" <<-EOF
	1 2
	EOF
	assert_file - "${TMP3}" <<-EOF
	1 2
	EOF
	rm -f "${TMP3}"
}

# Test multi-param data
{
	TMP="$(mktemp -t mapfile)"
	TMP3="$(mktemp -t mapfile)"
	write_atomic -T "${TMP}" "1" "2" > "${TMP3}"
	assert 0 "$?"
	assert_file - "${TMP}" <<-EOF
	1 2
	EOF
	assert_file - "${TMP3}" <<-EOF
	1 2
	EOF
	rm -f "${TMP3}"
}

# Ensure mode is proper based on umask
{
	# local oldumask
	oldumask=$(umask)

	TMP="$(mktemp -t destfile)"
	umask 022
	write_atomic "${TMP}" ""
	assert_true [ -e "${TMP}" ]
	assert "100644" "$(stat -f%p "${TMP}")"
	rm -f "${TMP}"

	umask 066
	TMP="$(mktemp -t destfile)"
	write_atomic "${TMP}" ""
	assert_true [ -e "${TMP}" ]
	assert "100600" "$(stat -f%p "${TMP}")"
	rm -f "${TMP}"

	umask "${oldumask}"
}

# A regular file on stdin is copied with copy_file_range(2), as cp(1)
# does, by the builtin and by the program /bin/sh runs.
{
	SRC="$(mktemp -t cfr)" || err 99 "mktemp"
	DEST="$(mktemp -t cfr)" || err 99 "mktemp"
	KT="$(mktemp -t cfr)" || err 99 "mktemp"
	printf 'data\n' > "${SRC:?}" || err 99 "write ${SRC:?}"
	# shellcheck disable=SC2016 # the child shell expands them
	assert_true ktrace -i -t c -f "${KT:?}" \
	    "${SH:?}" -c 'write_atomic "${1:?}" < "${2:?}"' \
	    sh "${DEST:?}" "${SRC:?}"
	assert_true cmp "${SRC:?}" "${DEST:?}"
	kdump -f "${KT:?}" > "${KT:?}.txt"
	assert 0 "$?" "kdump"
	# shellcheck disable=SC2016 # awk's fields
	assert_true awk '
	    $3 == "CALL" && index($4, "copy_file_range(") == 1 { found = 1 }
	    END { exit !found }' "${KT:?}.txt"
	rm -f "${SRC:?}" "${DEST:?}" "${KT:?}" "${KT:?}.txt"
}

# A regular file larger than one copy buffer arrives whole.
{
	SRC="$(mktemp -t cfr)" || err 99 "mktemp"
	DEST="$(mktemp -t cfr)" || err 99 "mktemp"
	{
		dd if=/dev/random bs=1048576 count=8 2>/dev/null
		printf 'tail'
	} > "${SRC:?}"
	assert 8388612 "$(stat -f %z "${SRC:?}")" "source size"
	assert_true write_atomic "${DEST:?}" < "${SRC:?}"
	assert_true cmp "${SRC:?}" "${DEST:?}"
	rm -f "${SRC:?}" "${DEST:?}"
}

# An empty regular file replaces the old content with an empty file.
{
	SRC="$(mktemp -t cfr)" || err 99 "mktemp"
	DEST="$(mktemp -t cfr)" || err 99 "mktemp"
	: > "${SRC:?}" || err 99 "truncate ${SRC:?}"
	echo old > "${DEST:?}" || err 99 "write ${DEST:?}"
	write_atomic "${DEST:?}" < "${SRC:?}"
	assert 0 "$?" "empty regular file"
	assert_true [ -e "${DEST:?}" ]
	assert_false [ -s "${DEST:?}" ]
	rm -f "${SRC:?}" "${DEST:?}"
}

# A regular file already read from is copied from where it stands.
{
	SRC="$(mktemp -t cfr)" || err 99 "mktemp"
	DEST="$(mktemp -t cfr)" || err 99 "mktemp"
	printf 'skip\nkeep\n' > "${SRC:?}" || err 99 "write ${SRC:?}"
	{ read -r SKIPPED; write_atomic "${DEST:?}"; } < "${SRC:?}"
	assert 0 "$?" "write_atomic after read"
	assert "skip" "${SKIPPED:?}"
	assert_file - "${DEST:?}" <<-EOF
	keep
	EOF
	rm -f "${SRC:?}" "${DEST:?}"
}

# -T with a regular file on stdin still tees the bytes.
{
	SRC="$(mktemp -t cfr)" || err 99 "mktemp"
	DEST="$(mktemp -t cfr)" || err 99 "mktemp"
	OUT="$(mktemp -t cfr)" || err 99 "mktemp"
	printf 'tee\000data\n' > "${SRC:?}" || err 99 "write ${SRC:?}"
	write_atomic -T "${DEST:?}" < "${SRC:?}" > "${OUT:?}"
	assert 0 "$?" "write_atomic -T"
	assert_true cmp "${SRC:?}" "${DEST:?}"
	assert_true cmp "${SRC:?}" "${OUT:?}"
	rm -f "${SRC:?}" "${DEST:?}" "${OUT:?}"
}
