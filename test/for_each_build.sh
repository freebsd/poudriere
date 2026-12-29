set -e
. ./common.sh
set +e

# for_each_build, which logclean and status list builds with, selects with
# -z <set> the builds of that set and no other, and with -z 0 those without a
# set.

# Make the log directory of a build of the jail 14 and the ports tree default,
# as bulk does, and as the latest of its set. A setname of "" is no set.
# shellcheck disable=SC2034 # read by _log_path and bset
make_build() {
	[ $# -eq 2 ] || eargs make_build setname buildname
	local mb_setname="${1?}"
	local BUILDNAME="${2:?}"
	local MASTERNAME POUDRIERE_BUILD_TYPE SCRIPTNAME mb_log

	MASTERNAME="14-default${mb_setname:+-${mb_setname:?}}"
	POUDRIERE_BUILD_TYPE=bulk
	SCRIPTNAME=bulk.sh
	_log_path mb_log
	assert_true mkdir -p "${mb_log:?}"
	assert_true ln -sfh "${BUILDNAME:?}" "${mb_log:?}/../latest"
	assert_true bset setname "${mb_setname?}"
	assert_true bset buildname "${BUILDNAME:?}"
}

# Set POUDRIERE_DATA, which the caller makes local and removes, to a new
# directory, and make a build b1 of each set in it.
make_logs() {
	[ $# -ge 1 ] || eargs make_logs setname '[setname...]'
	local ml_dir ml_setname

	ml_dir=
	assert_true make_test_dir for_each_build ml_dir
	POUDRIERE_DATA="${ml_dir:?}"
	for ml_setname in "$@"; do
		make_build "${ml_setname?}" b1
	done
}

# The action for for_each_build: print the build's directory, as logclean does.
print_log() {
	echo "${log:?}"
}

# Print the builds that -z selects, of those whose name matches glob: "*" is
# logclean's default, and latest is status's.
# shellcheck disable=SC2034 # read by for_each_build
builds_of_set() {
	[ $# -eq 2 ] || eargs builds_of_set glob setname
	local BUILDNAME_GLOB="${1:?}"
	local SETNAME="${2:?}"
	local JAILNAME PTNAME POUDRIERE_BUILD_TYPE SHOW_FINISHED

	JAILNAME=
	PTNAME=
	POUDRIERE_BUILD_TYPE=bulk
	SHOW_FINISHED=1
	for_each_build print_log
}

# php80 is not php8, in either direction.
add_test_function test_set_ends_in_zero
test_set_ends_in_zero() {
	local POUDRIERE_DATA tsez_glob tsez_setname

	make_logs php8 php80
	for tsez_glob in "*" latest; do
		for tsez_setname in php8 php80; do
			assert_out 0 - builds_of_set "${tsez_glob:?}" "${tsez_setname:?}" <<-EOF
			14-default-${tsez_setname:?}/b1
			EOF
		done
	done
	rm -rf "${POUDRIERE_DATA:?}"
}

# With php80 alone, -z php8 and -z 0 find nothing.
add_test_function test_set_alone
test_set_alone() {
	local POUDRIERE_DATA

	make_logs php80
	assert_out 0 - builds_of_set "*" php80 <<-EOF
	14-default-php80/b1
	EOF
	assert_out 0 "" builds_of_set "*" php8
	assert_out 0 "" builds_of_set "*" 0
	rm -rf "${POUDRIERE_DATA:?}"
}

# 0 is no set, not a set named 0, and 00 is a name like any other.
add_test_function test_set_only_zeros
test_set_only_zeros() {
	local POUDRIERE_DATA tsoz_glob

	make_logs "" 0 00
	for tsoz_glob in "*" latest; do
		assert_out 0 - builds_of_set "${tsoz_glob:?}" 0 <<-EOF
		14-default/b1
		EOF
		assert_out 0 - builds_of_set "${tsoz_glob:?}" 00 <<-EOF
		14-default-00/b1
		EOF
	done
	rm -rf "${POUDRIERE_DATA:?}"
}

# An old build with no set name recorded is passed over, and the builds after
# it are still looked at.
add_test_function test_set_not_recorded
test_set_not_recorded() {
	local POUDRIERE_DATA

	make_logs php80
	assert_true rm \
	    "${POUDRIERE_DATA:?}/logs/bulk/14-default-php80/b1/.poudriere.setname"
	make_build php80 b2
	assert_out 0 - builds_of_set "*" php80 <<-EOF
	14-default-php80/b2
	EOF
	assert_out 0 "" builds_of_set "*" php8
	rm -rf "${POUDRIERE_DATA:?}"
}

run_test_functions
