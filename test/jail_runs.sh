set -e
. ./common.sh
set +e

# jls(8) listing FAKE_JLS_NAMES.
jls() {
	echo "${FAKE_JLS_NAMES}"
}

add_test_function test_mastername_runs
test_mastername_runs() {
	local FAKE_JLS_NAMES

	FAKE_JLS_NAMES="$(printf '%s\n' \
	    13-default-set 13-default-set-n \
	    13-default-set-job-01 13-default-set-job-01-n \
	    13-stable-default-set)"

	assert_true mastername_runs "13-default-set"
	assert_true mastername_runs "13-stable-default-set"
	# Another MASTERNAME that this one is a prefix of is not it.
	assert_false mastername_runs "13-default"
	assert_false mastername_runs "13-other-set"
	assert_false mastername_runs "13-stable"
	FAKE_JLS_NAMES=
	assert_false mastername_runs "13-default-set"

	# Its network jail or a builder's alone mean it is running.
	for FAKE_JLS_NAMES in 13-default-set-n 13-default-set-job-01 \
	    13-default-set-job-12-n; do
		assert_true mastername_runs "13-default-set"
	done
	# Names that only look like its jails do not.
	for FAKE_JLS_NAMES in 13-default-set-nn 13-default-set-job \
	    13-default-set-job-x 13-default-set-job-01-x \
	    13-default-set-job-01-n-x 13-default-setx 13-default-set-foo; do
		assert_false mastername_runs "13-default-set"
	done
}

add_test_function test_jail_runs
test_jail_runs() {
	local FAKE_JLS_NAMES

	FAKE_JLS_NAMES="$(printf '%s\n' \
	    13-default-set 13-default-set-n 13-stable-default-set)"

	# Any ports tree or set of the jail counts (#1166).
	assert_true jail_runs "13"
	assert_true jail_runs "13-stable"
	assert_false jail_runs "1"
	assert_false jail_runs "14"
	FAKE_JLS_NAMES=
	assert_false jail_runs "13"
}

run_test_functions
