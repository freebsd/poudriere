set -e
. ./common.bulk.sh
set +e

# set_hook_plugin writes the body it reads into the test's plugin directory,
# in one atomic write, and leaves no other file there.
add_test_function test_set_hook_plugin
test_set_hook_plugin() {
	local dir name plugin inode

	dir="${POUDRIERE_ETC:?}/poudriere.d/hooks/plugins/${MASTERNAME:?}"
	name="set_hook_plugin-test.sh"
	plugin="${dir:?}/${name:?}"
	rm -rf "${dir:?}"

	set_hook_plugin "${name:?}" <<-EOF
	echo one
	EOF
	assert 0 "$?" "set_hook_plugin"
	assert "echo one" "$(cat "${plugin:?}")" "plugin body"
	assert "${name:?}" "$(ls "${dir:?}")" "files in the dir"

	# A body that has not changed keeps its file.
	inode="$(stat -f %i "${plugin:?}")"
	set_hook_plugin "${name:?}" <<-EOF
	echo one
	EOF
	assert 0 "$?" "set_hook_plugin same body"
	assert "${inode:?}" "$(stat -f %i "${plugin:?}")" "same body kept"

	# A changed body replaces it with a new file.
	set_hook_plugin "${name:?}" <<-EOF
	echo two
	EOF
	assert 0 "$?" "set_hook_plugin new body"
	assert "echo two" "$(cat "${plugin:?}")" "plugin new body"
	assert_not "${inode:?}" "$(stat -f %i "${plugin:?}")" \
	    "new body renamed into place"
	assert "${name:?}" "$(ls "${dir:?}")" "files after"

	rm -rf "${dir:?}"
}

run_test_functions
