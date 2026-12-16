set -e
. ./common.sh
set +e

TMPD="$(mktemp -d -t write_atomic)" || exit 99
test_cleanup() {
	rm -rf "${TMPD:?}"
}

# Count the temporary files write_atomic leaves in the directory.
tmpfiles_left() {
	# shellcheck disable=SC2010 # the names mktemp gives write_atomic's temp files
	ls -A "${TMPD:?}" | grep -c -e '^\.write_atomic-' -e '^\.tmp-'
}

# Data holding NUL bytes must be written byte-for-byte, as the
# packagesite.pkg tarball is.
{
	dest="${TMPD:?}/nul"
	expected="${TMPD:?}/nul.expected"
	printf 'a\000b\n\000\000\nlast\000' > "${expected:?}"
	assert_true write_atomic "${dest:?}" < "${expected:?}"
	assert_true cmp "${expected:?}" "${dest:?}"
	assert_true [ -s "${dest:?}" ]
	rm -f "${dest:?}"

	printf 'a\000b\n\000\000\nlast\000' | write_atomic "${dest:?}"
	assert 0 "$?" "pipe exit status"
	assert_true cmp "${expected:?}" "${dest:?}"
	rm -f "${dest:?}" "${expected:?}"
}

# More than one read of NUL and non-NUL data.
{
	dest="${TMPD:?}/big"
	expected="${TMPD:?}/big.expected"
	{
		dd if=/dev/zero bs=1024 count=100 2>/dev/null
		printf 'text\n'
		dd if=/dev/zero bs=1 count=3 2>/dev/null
	} > "${expected:?}"
	assert_true write_atomic "${dest:?}" < "${expected:?}"
	assert_true cmp "${expected:?}" "${dest:?}"
	rm -f "${dest:?}" "${expected:?}"
}

# Text, and an empty file, as the existing callers write them.
{
	dest="${TMPD:?}/text"
	write_atomic "${dest:?}" <<-EOF
	1
	2
	EOF
	assert 0 "$?"
	assert "1
2" "$(cat "${dest:?}")"
	write_atomic "${dest:?}" < /dev/null
	assert 0 "$?"
	assert_ret 1 [ -s "${dest:?}" ]
	assert_true [ -e "${dest:?}" ]
	rm -f "${dest:?}"
}

# An existing file is replaced and no tmpfile is left.
{
	dest="${TMPD:?}/replace"
	echo old > "${dest:?}"
	ino="$(stat -f %i "${dest:?}")"
	echo new | write_atomic "${dest:?}"
	assert 0 "$?" "pipe exit status"
	assert "new" "$(cat "${dest:?}")"
	assert_not "${ino:?}" "$(stat -f %i "${dest:?}")"
	assert 0 "$(tmpfiles_left)" "no tmpfile is left after a replace"
	rm -f "${dest:?}"
}

# write_atomic_cmp leaves an identical file alone, including with NULs.
{
	dest="${TMPD:?}/cmp"
	expected="${TMPD:?}/cmp.expected"
	printf 'x\000y\n' > "${expected:?}"
	assert_true write_atomic_cmp "${dest:?}" < "${expected:?}"
	assert_true cmp "${expected:?}" "${dest:?}"
	ino="$(stat -f %i "${dest:?}")"
	assert_true write_atomic_cmp "${dest:?}" < "${expected:?}"
	assert_true cmp "${expected:?}" "${dest:?}"
	assert "${ino:?}" "$(stat -f %i "${dest:?}")"
	assert 0 "$(tmpfiles_left)" "no tmpfile is left when the file is kept"
	printf 'x\000z\n' > "${expected:?}"
	assert_true write_atomic_cmp "${dest:?}" < "${expected:?}"
	assert_true cmp "${expected:?}" "${dest:?}"
	assert_not "${ino:?}" "$(stat -f %i "${dest:?}")"
	rm -f "${dest:?}" "${expected:?}"
}

# A destination that is a directory is not replaced: the write fails, the
# directory is as it was and no tmpfile is left.
{
	dest="${TMPD:?}/isdir"
	mkdir "${dest:?}"
	echo x > "${dest:?}/file"
	echo data | write_atomic "${dest:?}" 2>/dev/null
	assert_not 0 "$?" "write_atomic over a directory"
	assert_true [ -d "${dest:?}" ]
	assert "file" "$(ls -A "${dest:?}")"
	assert 0 "$(tmpfiles_left)" "no tmpfile is left after a failed write"
	rm -rf "${dest:?}"
}

# The mode follows the umask.
{
	oldumask="$(umask)"
	dest="${TMPD:?}/mode"
	umask 022
	write_atomic "${dest:?}" < /dev/null
	assert "100644" "$(stat -f %p "${dest:?}")"
	rm -f "${dest:?}"
	umask 066
	write_atomic "${dest:?}" < /dev/null
	assert "100600" "$(stat -f %p "${dest:?}")"
	rm -f "${dest:?}"
	umask "${oldumask:?}"
}

# A regular file on stdin is copied with copy_file_range(2), as cp(1)
# does, by the builtin and by the program /bin/sh runs.
{
	src="${TMPD:?}/cfr.src"
	dest="${TMPD:?}/cfr"
	kt="${TMPD:?}/cfr.ktrace"
	printf 'data\n' > "${src:?}" || err 99 "write ${src:?}"
	# shellcheck disable=SC2016 # the child shell expands them
	assert_true ktrace -i -t c -f "${kt:?}" \
	    "${SH:?}" -c 'write_atomic "${1:?}" < "${2:?}"' \
	    sh "${dest:?}" "${src:?}"
	assert_true cmp "${src:?}" "${dest:?}"
	kdump -f "${kt:?}" > "${kt:?}.txt"
	assert 0 "$?" "kdump"
	# shellcheck disable=SC2016 # awk's fields
	assert_true awk '
	    $3 == "CALL" && index($4, "copy_file_range(") == 1 { found = 1 }
	    END { exit !found }' "${kt:?}.txt"
	rm -f "${src:?}" "${dest:?}" "${kt:?}" "${kt:?}.txt"
}

# A regular file larger than one copy buffer arrives whole.
{
	src="${TMPD:?}/big8m.src"
	dest="${TMPD:?}/big8m"
	{
		dd if=/dev/random bs=1048576 count=8 2>/dev/null
		printf 'tail'
	} > "${src:?}"
	assert 8388612 "$(stat -f %z "${src:?}")" "source size"
	assert_true write_atomic "${dest:?}" < "${src:?}"
	assert_true cmp "${src:?}" "${dest:?}"
	rm -f "${src:?}" "${dest:?}"
}

# An empty regular file replaces the old content with an empty file.
{
	src="${TMPD:?}/emptyreg.src"
	dest="${TMPD:?}/emptyreg"
	: > "${src:?}" || err 99 "truncate ${src:?}"
	echo old > "${dest:?}" || err 99 "write ${dest:?}"
	write_atomic "${dest:?}" < "${src:?}"
	assert 0 "$?" "empty regular file"
	assert_true [ -e "${dest:?}" ]
	assert_ret 1 [ -s "${dest:?}" ]
	rm -f "${src:?}" "${dest:?}"
}

# A regular file already read from is copied from where it stands.
{
	src="${TMPD:?}/offset.src"
	dest="${TMPD:?}/offset"
	printf 'skip\nkeep\n' > "${src:?}" || err 99 "write ${src:?}"
	{ read -r skipped; write_atomic "${dest:?}"; } < "${src:?}"
	assert 0 "$?" "write_atomic after read"
	assert "skip" "${skipped:?}"
	assert "keep" "$(cat "${dest:?}")"
	rm -f "${src:?}" "${dest:?}"
}

# -T with a regular file on stdin still tees the bytes.
{
	src="${TMPD:?}/tee.src"
	dest="${TMPD:?}/tee"
	out="${TMPD:?}/tee.out"
	printf 'tee\000data\n' > "${src:?}" || err 99 "write ${src:?}"
	write_atomic -T "${dest:?}" < "${src:?}" > "${out:?}"
	assert 0 "$?" "write_atomic -T"
	assert_true cmp "${src:?}" "${dest:?}"
	assert_true cmp "${src:?}" "${out:?}"
	rm -f "${src:?}" "${dest:?}" "${out:?}"
}
