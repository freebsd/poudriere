set -e
. ./common.sh
set +e

test_mount_table() {
	local tmt_table tmt_bad

	tmt_table="$(mount_table)"
	assert 0 "$?" "mount_table should pass"

	# One device<TAB>path per mount, with no flags column.
	tmt_bad="$(printf '%s\n' "${tmt_table?}" | awk -F'\t' 'NF != 2 || $2 == "" || $2 ~ / \(/')"
	assert "" "${tmt_bad?}" "mount_table lines should each be device<TAB>path"

	printf '%s\n' "${tmt_table?}" | awk -F'\t' '$2 == "/" { found = 1 } END { exit !found }'
	assert 0 "$?" "mount_table should list /"
}

add_test_function test_mount_table

# mount_table fails when mount(8) does, rather than printing an empty table.
test_mount_table_fails() {
	local tmtf_out tmtf_ret

	tmtf_out="$(
		# shellcheck disable=SC2329 # stub called by mount_table
		mount() {
			echo "mount: getmntinfo: Cannot allocate memory" >&2
			return 1
		}
		mount_table 2>/dev/null
	)"
	tmtf_ret="$?"
	assert_not 0 "${tmtf_ret:?}" "mount_table should fail when mount fails"
	assert "" "${tmtf_out?}" "mount_table should print nothing when mount fails"
}
add_test_function test_mount_table_fails
run_test_functions
