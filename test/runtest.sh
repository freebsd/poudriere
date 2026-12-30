set -e
set -u

TEST=$(realpath "$1")
: ${am_check:=0}
: ${am_installcheck:=0}

PATH="/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/sbin:/usr/local/bin:${PATH}"

if [ "${am_check}" -eq 1 ] &&
	[ "${am_installcheck}" -eq 0 ]; then
	LIBEXECPREFIX="${abs_top_builddir}"
	export SCRIPTPREFIX="${abs_top_srcdir}/src/share/poudriere"
	export POUDRIEREPATH="poudriere"
	export PATH="${LIBEXECPREFIX}:${PATH}"
elif [ "${am_check}" -eq 1 ] &&
	[ "${am_installcheck}" -eq 1 ]; then
	LIBEXECPREFIX="${pkglibexecdir}"
	export SCRIPTPREFIX="${pkgdatadir}"
	#export POUDRIEREPATH="${bindir}/poudriere"
	export POUDRIEREPATH="poudriere"
	export PATH="${bindir}:${LIBEXECPREFIX}:${PATH}"
else
	if [ -z "${abs_top_srcdir-}" ]; then
		: ${VPATH:="$(realpath "${0%/*}")"}
		abs_top_srcdir="$(realpath "${VPATH}/..")"
		abs_top_builddir="${abs_top_srcdir}"
	fi
	LIBEXECPREFIX="${abs_top_builddir}"
	export SCRIPTPREFIX="${abs_top_srcdir}/src/share/poudriere"
	export POUDRIEREPATH="${abs_top_builddir}/poudriere"
	export PATH="${LIBEXECPREFIX}:${PATH}"
fi
if [ -z "${LIBEXECPREFIX-}" ]; then
	echo "ERROR: Could not determine POUDRIEREPATH" >&2
	exit 99
fi
: ${VPATH:=.}
: ${SH:=sh}
if [ "${SH}" = "sh" ]; then
	SH="${LIBEXECPREFIX}/sh"
fi

BUILD_DIR="${PWD}"
# source dir
THISDIR=${VPATH}
THISDIR="$(realpath "${THISDIR}")"
cd "${THISDIR}"

case "${1##*/}" in
prep.sh) : ${TIMEOUT:=1800} ;;
bulk*build*.sh) : ${TIMEOUT:=900} ;;
bulk*.sh) : ${TIMEOUT:=300} ;;
locked_mkdir.sh) : ${TIMEOUT:=120} ;;
esac
case "${1##*/}" in
*build*)
	if [ -n "${TESTS_SKIP_BUILD-}" ]; then
		exit 77
	fi
	;;
esac
: ${TIMEOUT:=90}
case "${CCACHE_DIR:+set}" in
set) ;;
*)
	: "${TIMEOUT_NO_CCACHE_MULTIPLER:=2}"
	TIMEOUT="$((TIMEOUT * TIMEOUT_NO_CCACHE_MULTIPLER))"
	;;
esac

[ "${am_check}" -eq 0 ] && [ -t 0 ] && export FORCE_COLORS=1
exec < /dev/null

# Need to trim environment of anything that may taint our top-level port var
# fetching.
while read var; do
	unset ${var}
done <<-EOF
$(env | egrep '^(WITH_|PORT|MAKE|TESTS_SKIP_BUILD)'|grep -vF '.MAKE'|cut -d= -f1)
EOF

echo "Using SH=${SH}" >&2

rm -f "${TEST}.log.truss"

# Print the lines of a test's log that say a command was not found, such as a
# helper this branch lacks: without set -e the test goes on past one.
# Returns: nonzero if there are none, or no log.
show_commands_not_found() {
	local log="${1:?}"
	local lines

	# How sh ends the message, be it the one built here, /bin/sh or a jail's.
	lines="$(grep -s ': not found$' "${log:?}")" || return
	printf 'COMMAND NOT FOUND:\n%s\n' "${lines:?}"
}

# timeout passes a signal on to the test: wait for the test to clean up.
trap : HUP INT TERM
ret=0
# With truss use --foreground to prevent process reaper and ptrace deadlocking.
# The full path avoids the timeout this tree builds.
/usr/bin/timeout ${TRUSS:+--foreground} "${TIMEOUT:?}" \
    "${LIBEXECPREFIX}/timestamp" -t \
    env \
    THISDIR="${THISDIR}" \
    SH="${SH}" \
    ${TRUSS:+truss -ae -f -s512 -o${TEST}.log.truss} \
    "${SH:?}" "${TEST:?}" || ret="$?"
# In every test, whatever its status: a missing command may be why it skips or
# fails as expected. Only make check writes a log.
# XXX: make prep sets am_check too, so it reads what an earlier make check left.
if [ "${am_check:?}" -eq 1 ] &&
    show_commands_not_found "${BUILD_DIR:?}/${TEST##*/}.log"; then
	ret=99
fi
exit "${ret:?}"
