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
