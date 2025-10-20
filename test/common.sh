echo "getpid: $$" >&2

# Duplicated from src/share/poudriere/util.sh because it is too early to
# include that file.
write_atomic_cmp() {
	local dest="$1"
	local tmp ret

	ret=0
	tmp="$(TMPDIR="${dest%/*}" mktemp -t ${dest##*/})" ||
		err $? "write_atomic_cmp unable to create tmpfile in ${dest%/*}"
	cat > "${tmp}" || ret=$?
	if [ "${ret}" -ne 0 ]; then
		rm -f "${tmp}"
		return "${ret}"
	fi

	if ! cmp -s "${dest}" "${tmp}"; then
		rename "${tmp}" "${dest}"
	else
		unlink "${tmp}"
	fi
}

CMD="${0##*/}"
IN_TEST=1
SCRIPTPATH="${SCRIPTPREFIX}/${CMD}"
: ${SCRIPTNAME:=runtest.sh}
: ${BASEFS:=/var/tmp/poudriere/test}
POUDRIERE_ETC="${BASEFS}/etc"

if [ ${_DID_TMPDIR:-0} -eq 0 ]; then
	# Some tests will assert that TMPDIR is empty on exit
	if [ "${TMPDIR%%/poudriere/test/*}" = "${TMPDIR}" ]; then
		: ${TMPDIR:=/tmp}
		TMPDIR=${TMPDIR:+${TMPDIR}}/poudriere/test
	fi
	mkdir -p ${TMPDIR}
	: "${DISTFILES_CACHE:="${TMPDIR:?}/distfiles"}"
	mkdir -p "${DISTFILES_CACHE:?}" || exit 99
	export TMPDIR
	TMPDIR=$(mktemp -d)
	export TMPDIR
	# This file may be included again
	_DID_TMPDIR=1
	POUDRIERE_TMPDIR="${TMPDIR}"
	cd "${POUDRIERE_TMPDIR}"
	echo "TMPDIR: ${POUDRIERE_TMPDIR}" >&2
	# Only the test itself may ask cleanup() to remove its leftovers.
	unset TEST_RM_LEFTOVER_TMPDIR
fi

mkdir -p ${POUDRIERE_ETC}/poudriere.d ${POUDRIERE_ETC}/run
rm -f "${POUDRIERE_ETC:?}/poudriere.conf"
write_atomic_cmp "${POUDRIERE_ETC}/poudriere.d/poudriere.conf" << EOF
NO_ZFS=yes
BASEFS=${BASEFS}
DISTFILES_CACHE=${DISTFILES_CACHE:?}
USE_TMPFS=all
USE_PROCFS=no
USE_FDESCFS=no
NOLINUX=yes
# jail -c options
NO_LIB32=yes
NO_SRC=yes
SHARED_LOCK_DIR="${POUDRIERE_ETC}/run"
: "\${IMMUTABLE_BASE:=nullfs}"
$(env | grep -q 'CCACHE_STATIC_PREFIX' && { env | awk '/^CCACHE/ {print "export " $0}'; } || :)
EOF
write_atomic_cmp "${POUDRIERE_ETC}/poudriere.d/make.conf" << EOF
DEFAULT_VERSIONS+=	ssl=base
PKG_NOCOMPRESS=		t
PKG_COMPRESSION_FORMAT=	tar
EOF

: ${VERBOSE:=1}
: ${PARALLEL_JOBS:=2}

msg() {
	echo "$@"
}
msg_debug() {
	if [ ${VERBOSE} -le 1 ]; then
		msg_debug() { }
		return 0
	fi
	msg "[DEBUG] $@" >&2
}

msg_warn() {
	msg "[WARN] $@" >&2
}

msg_dev() {
	if [ ${VERBOSE} -le 2 ]; then
		msg_dev() { }
		return 0
	fi
	msg "[DEV] $@" >&2
}

_assert() {
	local -; set +x
	[ $# -ge 3 ] || eargs assert lineinfo expected actual msg
	local lineinfo="$1"
	local expected="$2"
	local actual="$3"
	shift 3

	: ${EXITVAL:=0}

	if [ "${actual}" != "${expected}" ]; then
		EXITVAL=$((${EXITVAL:-0} + 1))
		aecho FAIL "${lineinfo}" "${expected}" "${actual}" "$@"
		exit ${EXITVAL}
	fi
	aecho OK "${lineinfo}" #"${msg}: expected: '${expected}', actual: '${actual}'"

	return 0

}
alias assert='_assert "$0:$LINENO"'

_assert_not() {
	local -; set +x
	[ $# -ge 3 ] || eargs assert_not lineinfo notexpected actual msg
	local lineinfo="$1"
	local notexpected="$2"
	local actual="$3"
	shift 3

	: ${EXITVAL:=0}

	if [ "${actual}" = "${notexpected}" ]; then
		EXITVAL=$((${EXITVAL:-0} + 1))
		aecho FAIL "${lineinfo}" "!${notexpected}" "${actual}" "$@"
		exit ${EXITVAL}
	fi
	aecho OK "${lineinfo}" # "${msg}: notexpected: '${notexpected}', actual: '${actual}'"

	return 0

}
alias assert_not='_assert_not "$0:$LINENO"'

_assert_list() {
	local lineinfo="$1"
	local expected_name="$2"
	local actual_name="$3"
	local reason="$4"
	local have_tmp=$(mktemp -t actual.${actual_name})
	local expected_tmp=$(mktemp -t expected.${expected_name})
	local ret=0
	local expected actual

	getvar "${expected_name}" expected || expected="null"
	getvar "${actual_name}" actual || actual="null"

	echo "${expected}" |
	    tr ' ' '\n' | env LC_ALL=C sort |
            sed -e '/^$/d' > "${expected_tmp}"
	echo "${actual}" |
	    tr ' ' '\n' | env LC_ALL=C sort |
	    sed -e '/^$/d' > "${have_tmp}"
	cmp -s "${have_tmp}" "${expected_tmp}" || ret=$?
	if [ "${ret}" -ne 0 ]; then
		diff -u "${expected_tmp}" "${have_tmp}" >&2
	fi

	rm -f "${have_tmp}" "${expected_tmp}"
	if [ "${ret}" -ne 0 ]; then
		aecho FAIL "${lineinfo}" "${reason}"
		_assert_failure
		return
	fi
	aecho OK "${lineinfo}" #"${msg}: expected: '${expected}', actual: '${actual}'"
}
alias assert_list='_assert_list "$0:$LINENO"'

_assert_failure() {
	[ "$#" -eq 0 ] || eargs _assert_failure

	EXITVAL=$((${EXITVAL:-0} + 1))
	if [ "${ASSERT_CONTINUE:-0}" -eq 1 ]; then
		return 1
	else
		exit "${EXITVAL}"
	fi
}
alias assert_failure='_assert_failure; return'

_assert_file() {
	[ "$#" -ge 4 ] || eargs assert_file 'expected-file|-' 'have-file'
	local -; set +x +e +u
	local lineinfo="$1"
	local unordered="$2"
	local expected="$3"
	local have="$4"
	local reason="${5-}"
	local ret=0
	local havetmp havesave expectedtmp expectedsave

	if [ ! -r "${have}" ]; then
		aecho FAIL "${lineinfo}" "Have file is missing? ${have}"
		assert_failure
	fi

	case "${expected}" in
	-)
		expected=$(mktemp -ut assert_file.expected)
		cat | grep -v '^#' > "${expected}"
		;;
	esac

	if [ "${unordered}" -eq 1 ]; then
		havetmp=$(mktemp -ut have)
		sort -o "${havetmp}" "${have}"
		havesave="${have}"
		have="${havetmp}"
		expectedtmp=$(mktemp -ut expected)
		sort -o "${expectedtmp}" "${expected}"
		expectedsave="${expected}"
		expected="${expectedtmp}"
	fi

	aecho TEST "${lineinfo}" "diff -u '${expected}' '${have}'"
	cmp -s "${have}" "${expected}" || ret=$?
	reason="${reason:+${reason} -}
HAVE:
$(cat -nvet "${have}")
EXPECTED:
$(cat -nvet "${expected}")"
	if [ "${ret}" -ne 0 ]; then
		aecho FAIL "${lineinfo}" "${reason}"
		diff -u "${expected}" "${have}" | cat -vet >&${REDIRECTED_STDERR_FD:-2}
		if [ "${unordered}" -eq 1 ]; then
			rm -f "${havetmp}" "${expectedtmp}"
			have="${havesave}"
			expected="${expectedsave}"
		fi
		assert_failure
	else
		if [ "${unordered}" -eq 1 ]; then
			rm -f "${havetmp}" "${expectedtmp}"
			have="${havesave}"
			expected="${expectedsave}"
		fi
		aecho OK "${lineinfo}"
		rm -f "${have}" "${expected}"
	fi
}
# shellcheck disable=SC2142 # $0 is the test file where the alias is used
alias assert_file='_assert_file "$0:${LINENO}" 0'
# shellcheck disable=SC2142 # $0 is the test file where the alias is used
alias assert_file_unordered='_assert_file "$0:${LINENO}" 1'


_assert_ret() {
	local lineinfo="$1"
	local expected="$2"
	shift 2
	local ret

	ret=0
	"$@" || ret=$?
	_assert "${lineinfo}" "${expected}" "${ret}" "Bad exit status: $@"
}
alias assert_ret='_assert_ret "$0:$LINENO"'
alias assert_true='assert_ret 0'

_assert_ret_not() {
	local lineinfo="$1"
	local expected="$2"
	shift 2
	local ret

	ret=0
	"$@" || ret=$?
	_assert_not "${lineinfo}" "${expected}" "${ret}" "Bad exit status: $@"
}
alias assert_ret_not='_assert_ret_not "$0:$LINENO"'
alias assert_false='assert_ret_not 0'

# Assert that a command fails as it should when func, a libc function it
# calls, fails: stub, the C line that defines func, replaces it through
# LD_PRELOAD.  It stands in for failures a real directory does not
# produce.  The command gets an empty directory as its last argument, and
# must exit want_status with func named on stderr.
assert_preload_fails() {
	[ $# -ge 4 ] || eargs assert_preload_fails func stub want_status \
	    command '[args...]'
	local apf_func="${1:?}"
	local apf_stub="${2:?}"
	local apf_want="${3:?}"
	local apf_tmp apf_err apf_ret
	shift 3

	apf_tmp="$(mktemp -dt preload)" || err 99 "mktemp"
	cat > "${apf_tmp:?}/stub.c" <<-EOF || err 99 "write ${apf_tmp:?}/stub.c"
	#include <dirent.h>
	#include <errno.h>
	${apf_stub:?}
	EOF
	assert_ret 0 cc -shared -fPIC -o "${apf_tmp:?}/stub.so" \
	    "${apf_tmp:?}/stub.c"
	mkdir "${apf_tmp:?}/dir" || err 99 "mkdir ${apf_tmp:?}/dir"
	# A preload that fails to load also exits nonzero, so the message
	# naming func proves the stub was used.
	apf_err="$(env LD_PRELOAD="${apf_tmp:?}/stub.so" \
	    "$@" "${apf_tmp:?}/dir" 2>&1)"
	apf_ret=$?
	assert "${apf_want:?}" "${apf_ret:?}" "$* exit status"
	printf '%s\n' "${apf_err?}" | grep -qF "${apf_func:?}"
	assert 0 "$?" "$* stderr: ${apf_err?}"
	rm -rf "${apf_tmp:?}"
}

# Make a scratch directory in POUDRIERE_TMPDIR, named from prefix, and set
# the variable to its real path, the form mount_table prints.
# Returns: nonzero if it cannot be made.
make_test_dir() {
	[ $# -eq 2 ] || eargs make_test_dir prefix var_return
	local mtd_prefix="${1:?}"
	local mtd_var="${2:?}"
	local mtd_dir

	mtd_dir="$(mktemp -d "${POUDRIERE_TMPDIR:?}/${mtd_prefix:?}.XXXXXXXX")" ||
	    return
	mtd_dir="$(realpath "${mtd_dir:?}")" || return
	setvar "${mtd_var:?}" "${mtd_dir:?}"
}

_assert_out() {
	local lineinfo="${1:?}"
	local expected_ret="${2:?}"
	local expected="${3?}"
	shift 3
	local out ret

	ret=0
	out="$("$@")" || ret=$?
	_assert "${lineinfo:?}" "${expected_ret:?}" "${ret:?}" \
	    "Bad exit status: $*"
	_assert "${lineinfo:?}" "${expected?}" "${out?}" "Bad output: $*"
}
alias assert_out='_assert_out "$0:$LINENO"'

aecho() {
	local -; set +x
	[ $# -ge 2 ] || eargs aecho result lineinfo expected actual msg
	local result="$1"
	local lineinfo="$2"
	local mypid

	: ${mypid:=$(sh -c 'echo $PPID')}

	if [ "$#" -gt 3 ]; then
		# Failure
		local expected="$3"
		local actual="$4"
		local INDENT
		shift 4
		INDENT=">>   "
		printf "%d> %-4s %s: %s\n${INDENT}expected '%s'\n${INDENT}actual '%s'\n" \
			"${mypid}" "${result}" "${lineinfo}" \
			"$(echo "$@" | cat -ev | sed '2,$s,^,	,')" \
			"$(echo "${expected}" | cat -ev | sed '2,$s,^,	,')" \
			"$(echo "${actual}" | cat -ev | sed '2,$s,^,	,')"
	elif [ "$#" -eq 3 ]; then
		printf "> %-4s %s: %s\n" "${result}" "${lineinfo}" "${3}"
	else
		printf "%d> %-4s %s\n" "${mypid}" "${result}" "${lineinfo}"
	fi >&2
}

# End the test as skipped, with status 77, saying why, unless it runs as root.
# Runs in: the test's main shell, as exit ends it.
skip_unless_root() {
	[ $# -eq 1 ] || eargs skip_unless_root reason
	local sur_reason="${1:?}"

	case "$(id -u)" in
	0) ;;
	*)
		echo "SKIP: ${sur_reason:?}" >&2
		exit 77
		;;
	esac
}

# Print the mount points at or under path, longest first, so each comes
# before the mounts it is under.  It calls none of the fs.sh code that
# tests check other than mount_table.
# Returns: nonzero if mount_table fails.
# Expects: path in the form it was mounted on, with no links or "//": names
# are matched exactly, so one that is not finds nothing.
mounts_under() {
	local -
	[ $# -eq 1 ] || eargs mounts_under path
	local mu_path="${1:?}"

	set_pipefail
	mount_table |
	    awk -F$'\t' -v path="${mu_path:?}" '
	    $2 == path || index($2, path "/") == 1 {
		print length($2) "\t" $2
	    }' |
	    sort -rn | cut -f 2-
}

# Unmount, forced, each mount point at or under path, each before the
# mounts it is under.  As with mounts_under, no code under test is used,
# so a test on a tree whose fix is reverted still cleans up.
umount_under() {
	[ $# -eq 1 ] || eargs umount_under path
	local uu_mnt

	mounts_under "${1:?}" | while IFS= read -r uu_mnt; do
		umount -f "${uu_mnt:?}" || :
	done
}

# Make path and mount a tmpfs on it.
mount_tmpfs_at() {
	[ $# -eq 1 ] || eargs mount_tmpfs_at path

	mkdir -p "${1:?}" || return
	mount -t tmpfs tmpfs "${1:?}"
}

rm() {
	local arg

	for arg in "$@"; do
		[ "${arg}" = "/" ] && err 99 "Tried to rm /"
		[ "${arg%/}" = "/COPYRIGHT" ] && err 99 "Tried to rm /*"
		[ "${arg%/}" = "/bin" ] && err 99 "Tried to rm /*"
	done

	command rm "$@"
}

_err() {
	local status="$1"
	shift
	echo "Error: $@" >&2
	exit ${status}
}
if ! type err >/dev/null 2>&1; then
	alias err=_err
fi

expand_test_contexts() {
	[ "$#" -eq 1 ] || eargs expand_test_contexts test_contexts_file
	local test_contexts_file="$1"

	case "${test_contexts_file}" in
	-) unset test_contexts_file ;;
	esac
	cat ${test_contexts_file:+"${test_contexts_file}"} | awk '
	function nest(varidx, nestlevel, combostr, n, i, pvar) {
		pvar = varsd[varidx]
		if (combostr && varidx == varn && nestlevel == varn) {
			print combostr
			return
		}

		for (n = varidx + 1; n <= varn; n++) {
			for (i = 0; i < combocount[pvar]; i++) {
				nest(n, nestlevel + 1, combostr ? (combostr " " combos[pvar, i]) : combos[pvar, i])
			}
		}
	}
	BEGIN {
		varn = 0
	}
	/^#/ { next }
	{
		var = $1
		varsd[varn] = var
		varn++
		combosidx = 0
		for (i = 2; i <= NF; i++) {
			if ($i ~ /^".*"$/) {
				value = substr($i, 2, length($i) - 2)
			} else if ($i ~ /^"/) {
				value = substr($i, 2, length($i) - 1)
				while (i != NF) {
					i++
					if ($i ~ /"$/) {
						value = value FS substr($i, 1,
						    length($i) - 1)
						    break
					} else {
						value = value FS $i
					}
				}
			} else {
				value = $i
			}
			combos[var, combosidx] = sprintf("%s=\"%s\";", var, value)
			combosidx++
		}
		combocount[var] = combosidx
	}
	END {
		nest(0, 0)
	}
	'
}

# set_test_contexts setup_str teardown_str <<env matrix
set_test_contexts() {
	[ "$#" -eq 3 ] || eargs set_test_contexts env_file setup_str teardown_str
	TEST_CONTEXTS="${1}"
	TEST_SETUP="${2}"
	TEST_TEARDOWN="${3}"
	local func_var func

	case "${TEST_CONTEXTS}" in
	-)
		TEST_CONTEXTS="$(mktemp -ut test_contexts)"
		expand_test_contexts - > "${TEST_CONTEXTS}" ||
		    err "${EX_DATAERR}" "Failed to expand test contexts"
		if [ ! -s "${TEST_CONTEXTS}" ]; then
			# If somehow no data is expanded we need at least 1
			# test case.
			echo ":" > "${TEST_CONTEXTS}"
		fi
		;;
	*)
		if [ ! -r "${TEST_CONTEXTS}" ]; then
			err "${EX_USAGE}" "set_test_contexts: test_context file unreadable: ${TEST_CONTEXTS}"
		fi
		;;
	esac
	for func_var in TEST_SETUP TEST_TEARDOWN; do
		getvar "${func_var}" func || func=
		case "${func:+set}" in
		set)
			if ! type "${func}" >/dev/null 2>&1; then
				err "${EX_USAGE}" "set_test_contexts: ${func_var} '${func}' missing"
			fi
			;;
		esac

	done
	TEST_CONTEXTS_TOTAL="$(grep -v '^#' "${TEST_CONTEXTS}" | wc -l)"
	TEST_CONTEXTS_TOTAL="${TEST_CONTEXTS_TOTAL##* }"
	: ${ASSERT_CONTINUE:=0}
	case "${TEST_CONTEXTS_NUM_CHECK:+set}" in
	set)
		echo "${TEST_CONTEXTS_TOTAL}"
		_DID_ASSERTS=1
		exit 0
		;;
	esac
}

_get_next_context() {
	unset TEST_CONTEXT
	case "${TEST_CONTEXTS_DATA+set}" in
	set)
		if [ "${TEST_CONTEXT_RAN:-0}" -eq 1 ]; then
			if [ -n "${TEST_TEARDOWN-}" ]; then
				msg "Running teardown: ${TEST_TEARDOWN}" >&${REDIRECTED_STDERR_FD:-2}
				eval ${TEST_TEARDOWN} >&${REDIRECTED_STDERR_FD:-2}
			fi
			TEST_CONTEXT_RAN=0
		fi
		;;
	*)
		case "${TEST_NUMS:+set}" in
		set)
			msg "Only testing contexts: ${TEST_NUMS}" >&${REDIRECTED_STDERR_FD:-2}
			;;
		esac
		TEST_CONTEXT_NUM=0
		msg "Opening: ${TEST_CONTEXTS}" >&${REDIRECTED_STDERR_FD:-2}
		TEST_CONTEXTS_DATA=
		TEST_CONTEXTS_LINENO=0
		while IFS= mapfile_read_loop "${TEST_CONTEXTS}" _line; do
			hash_set TEST_CONTEXTS_DATA "${TEST_CONTEXTS_LINENO}" \
			    "${_line}"
			TEST_CONTEXTS_LINENO="$((TEST_CONTEXTS_LINENO + 1))"
		done
		TEST_CONTEXTS_LINENO=0
		;;
	esac
	while :; do
		if ! hash_get TEST_CONTEXTS_DATA "${TEST_CONTEXTS_LINENO}" \
		    TEST_CONTEXT; then
			unset IFS
			unset TEST_CONTEXT
			unset TEST_CONTEXT_NUM
			unset TEST_CONTEXTS_LINENO
			TEST_CONTEXTS_DATA=
			unset TEST_CONTEXTS_TOTAL
			unset TEST_CONTEXT_PROGRESS
			unset TEST_CONTEXT_RAN
			return 1
		fi
		TEST_CONTEXTS_LINENO="$((TEST_CONTEXTS_LINENO + 1))"
		case "${TEST_CONTEXT}" in
		"#"*) continue ;;
		esac
		break
	done
	TEST_CONTEXT_NUM=$((TEST_CONTEXT_NUM + 1))
	TEST_CONTEXT_PROGRESS="${TEST_CONTEXT_NUM}/${TEST_CONTEXTS_TOTAL}"
}

get_test_context() {
	local IFS _line
	local -

	case "${TEST_CONTEXTS-}" in
	"")
		err "${EX_USAGE}" "Must call set_test_contexts with env to set"
		;;
	esac
	while :; do
		_get_next_context || return
		case " ${TEST_NUMS-null} " in
		" null ") ;;
		*" ${TEST_CONTEXT_NUM} "*) ;;
		*) continue ;;
		esac
		break
	done
	msg "Testing context ${TEST_CONTEXT_PROGRESS} with ${TEST_CONTEXT}" >&${REDIRECTED_STDERR_FD:-2}
	set -o noglob
	eval ${TEST_CONTEXT}
	if [ -n "${TEST_SETUP-}" ]; then
		msg "Running setup: ${TEST_SETUP}" >&${REDIRECTED_STDERR_FD:-2}
		eval ${TEST_SETUP} >&${REDIRECTED_STDERR_FD:-2}
	fi
	TEST_CONTEXT_RAN=1
}

# The test's exit handler, run on every exit: runs test_cleanup, then fails
# the test when POUDRIERE_TMPDIR is not empty, and removes it when it is
# empty or the test set TEST_RM_LEFTOVER_TMPDIR=1.
cleanup() {
	ret="$?"
	if [ -n "${OVERLAYSDIR}" ]; then
		rm -f "${OVERLAYSDIR}"
	fi
	if type test_cleanup >/dev/null 2>&1; then
		test_cleanup
	fi
	# Avoid recursively cleaning up here
	trap - EXIT SIGTERM
	# Ignore SIGPIPE for messages
	trap '' SIGPIPE
	# Ignore SIGINT while cleaning up
	trap '' SIGINT
	trap '' SIGHUP
	case "${TEST_CONTEXTS:+set}" in
	set)
		rm -f "${TEST_CONTEXTS}"
		;;
	esac
	msg_dev "cleanup($1)" >&2
	kill_jobs
	case "${_DID_TMPDIR:-0}:${POUDRIERE_TMPDIR-}" in
	1:*/poudriere/test/*)
		if [ -d "${POUDRIERE_TMPDIR:?}" ] &&
		    ! dirempty "${POUDRIERE_TMPDIR:?}"; then
			echo "${POUDRIERE_TMPDIR:?} was not empty on exit!" >&2
			find "${POUDRIERE_TMPDIR:?}" -ls >&2
			case "${EXITVAL:-0}" in
			0) ret=1 ;;
			esac
			case "${TEST_RM_LEFTOVER_TMPDIR:-0}" in
			1) rm -rf "${POUDRIERE_TMPDIR:?}" || ret=99 ;;
			esac
		else
			rm -rf "${POUDRIERE_TMPDIR:?}"
		fi
		;;
	esac
	case "${ret}" in
	0) ret="${EXITVAL:-0}" ;;
	esac
	msg_dev "exit(${ret})" >&2
	exit "${ret}"
}

trap 'msg_dev int;exit' INT
trap 'cleanup term' TERM
trap 'cleanup hup' HUP
trap 'cleanup pipe' PIPE
trap 'cleanup exit' EXIT

msg_debug "getpid: $$"

. ${SCRIPTPREFIX}/common.sh
post_getopts
