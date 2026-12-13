set -e
. common.sh
. ${SCRIPTPREFIX}/common.sh
. ${SCRIPTPREFIX}/include/util.sh
. ${SCRIPTPREFIX}/include/hash.sh
. ${SCRIPTPREFIX}/include/shared_hash.sh
set +e

MASTERMNT=$(mktemp -d) || exit 1

echo "Working on ${MASTERMNT}"
SHASH_VAR_PATH="${MASTERMNT}"
assert_ret 1 shash_remove pkgname-origin "pkg-1.7" value
assert_ret 0 shash_unset pkgname-origin "pkg-1.7"
assert_ret 1 shash_get pkgname-origin "pkg-1.7" value
assert_ret 0 shash_set pkgname-origin "pkg-1.7" "ports-mgmt/pkg"
assert_ret 0 shash_get pkgname-origin "pkg-1.7" value
assert_ret 0 shash_exists pkgname-origin "pkg-1.7"
assert_ret 1 shash_exists pkgname-origin "pkg-1.8"
assert "ports-mgmt/pkg" "${value}" "Removed value should match"
value=
assert_ret 0 shash_remove pkgname-origin "pkg-1.7" value
assert "ports-mgmt/pkg" "${value}" "Removed value should match"
value=
assert_ret 1 shash_get pkgname-origin "pkg-1.7" value

# Test globbing
{
	assert_ret 1 shash_get pkgname-origin "pkg-*" value
	assert_ret 0 shash_set pkgname-origin "pkg-1.7" "ports-mgmt/pkg"
	assert_ret 0 shash_get pkgname-origin "pkg-1.7" value
	value=
	assert_ret 0 shash_get pkgname-origin "pkg-*" value
	assert "ports-mgmt/pkg" "${value}" "Removed value should match"
	assert_ret 0 shash_set pkgname-origin "pkg-2.0" "ports-mgmt/pkg2"
	value=
	assert_ret 0 shash_get pkgname-origin "pkg-*" value
	assert "ports-mgmt/pkg ports-mgmt/pkg2" "${value}" "Globbing shash_get should match"
	assert_ret 0 shash_unset pkgname-origin "pkg-*"
	assert_ret 1 shash_get pkgname-origin "pkg-1.7" value
	assert_ret 1 shash_get pkgname-origin "pkg-2.0" value
	assert_ret 1 shash_get pkgname-origin "pkg-*" value

	assert_ret 1 shash_get pkgname-origin "notfound-*" value
	assert "" "${value}" "globbed missing value"

	assert_ret 1 shash_get pkgname-origin "*-notfound" value
	assert "" "${value}" "globbed missing value"
}

# Test shash_remove_var
{
	assert_ret 0 shash_set foo-origin "a" A
	assert_ret 0 shash_set foo-origin "b" B
	assert_ret 0 shash_set foo-origin "c" C
	assert_ret 0 shash_set foo-origin "d" D
	assert_ret 0 shash_get foo-origin "a" value
	assert "A" "${value}" "A value should match"
	assert_ret 0 shash_get foo-origin "b" value
	assert "B" "${value}" "B value should match"
	assert_ret 0 shash_get foo-origin "c" value
	assert "C" "${value}" "C value should match"
	assert_ret 0 shash_get foo-origin "d" value
	assert "D" "${value}" "D value should match"

	assert_ret 0 shash_remove_var foo-origin
	assert_ret 1 shash_get foo-origin "a" value
	assert_ret 1 shash_get foo-origin "b" value
	assert_ret 1 shash_get foo-origin "c" value
	assert_ret 1 shash_get foo-origin "d" value

	assert_ret 1 shash_get pkgname-origin "pkg-1.7" value
	assert_ret 0 shash_set pkgname-origin "pkg-1.7" "ports-mgmt/pkg"
	assert_ret 0 shash_get pkgname-origin "pkg-1.7" value
	assert "ports-mgmt/pkg" "${value}" "pkg should match afer shash_remove_var"
}

# Test write / read
{
	shash_write pkgmetadata "annotations" <<-EOF
	1
	2 3
	3 4 5
	4 5 6 7
	EOF
	assert "0" "$?" "shash_write pkgmetadata annotations"

	lines=1
	shash_read pkgmetadata "annotations" |
	(
		set -e
		while mapfile_read_loop_redir value1 rest; do
			assert "${lines}" "${value1}" "shash_read pkgmetadata annotations line $lines bad value1"
			case "${value1}" in
			1) assert "" "${rest}" "shash_read pkgmetadata annotations line $lines bad" ;;
			2) assert "3" "${rest}" "shash_read pkgmetadata annotations line $lines bad" ;;
			3) assert "4 5" "${rest}" "shash_read pkgmetadata annotations line $lines bad" ;;
			4) assert "5 6 7" "${rest}" "shash_read pkgmetadata annotations line $lines bad" ;;
			*) assert 0 1 "shash_read pkgmetadata annotations found unexpected value: '${value1}${rest:+ ${rest}}'" ;;
			esac
			lines=$((lines + 1))
		done
		exit "${lines}"
	)
	assert 5 "$?" "shash_read pkgmetadata annotations ret != lines+1"

	lines=1
	assert_ret 0 shash_read_mapfile pkgmetadata "annotations" handle
	while mapfile_read "${handle}" value1 rest; do
		assert "${lines}" "${value1}" "shash_read_mapfile pkgmetadata annotations line $lines bad value1"
		case "${value1}" in
		1) assert "" "${rest}" "shash_read_mapfile pkgmetadata annotations line $lines bad" ;;
		2) assert "3" "${rest}" "shash_read_mapfile pkgmetadata annotations line $lines bad" ;;
		3) assert "4 5" "${rest}" "shash_read_mapfile pkgmetadata annotations line $lines bad" ;;
		4) assert "5 6 7" "${rest}" "shash_read_mapfile pkgmetadata annotations line $lines bad" ;;
		*) assert 0 1 "shash_read_mapfile pkgmetadata annotations found unexpected value: '${value1}${rest:+ ${rest}}'" ;;
		esac
		lines=$((lines + 1))
	done
	assert 5 "$lines" "shash_read_mapfile pkgmetadata annotations lines"
	assert_ret 0 mapfile_close "${handle}"

}

# An empty or unset SHASH_VAR_PATH must be an expansion error naming it, not a
# file at the root.
_varkey_empty() {
	(
		SHASH_VAR_PATH=
		_shash_varkey_file pkgname-origin "pkg-1.7"
	)
}
_varkey_unset() {
	(
		unset SHASH_VAR_PATH
		_shash_varkey_file pkgname-origin "pkg-1.7"
	)
}
for _varkey_case in _varkey_empty _varkey_unset; do
	_varkey_err="$(${_varkey_case} 2>&1)"
	assert 2 "$?" "${_varkey_case} exit status"
	case "${_varkey_err}" in
	*SHASH_VAR_PATH*) _varkey_err="names SHASH_VAR_PATH" ;;
	esac
	assert "names SHASH_VAR_PATH" "${_varkey_err}" \
	    "${_varkey_case} stderr"
done

rm -rf "${MASTERMNT:?}"
exit 0
