set -e
. ./common.sh
set +e
set_pipefail

# A TERM noted before the running trap began does not stop rm.  Both signals
# come while the shell waits for the subshell, and it runs the PIPE trap, the
# lower number, with TERM still noted.
add_test_function test_rm_signal_before
test_rm_signal_before() {
	local trsb_dir

	assert_true make_test_dir builtins_rm trsb_dir
	assert_true mkdir -p "${trsb_dir:?}/d/sub"
	# shellcheck disable=SC2016 # the child shell expands them
	assert "0 term" "$("${SH:?}" -c '
		on_pipe() {
			rm -rf "${dir:?}"
			ret="$?"
		}
		on_term() {
			echo "${ret-unset} term"
		}
		dir="${1:?}"
		trap on_pipe PIPE
		trap on_term TERM
		(kill -TERM "$$"; kill -PIPE "$$")
	' sh "${trsb_dir:?}/d")" "rm's status in the PIPE trap, then the TERM trap"
	assert_false [ -e "${trsb_dir:?}/d" ]
	rm -rf "${trsb_dir:?}"
}

# A TERM whose trap runs once rm returns stops it, its status says so, and the
# shell is back in its own directory.  /bin/sh runs /bin/rm, which a signal to
# the shell alone does not reach.
if have_builtin rm; then
	add_test_function test_rm_signal_during
fi
test_rm_signal_during() {
	local trsd_dir

	assert_true make_test_dir builtins_rm trsd_dir
	assert_true mkdir "${trsd_dir:?}/d"
	assert_true mkfifo "${trsd_dir:?}/fifo"
	# 200 KB of names.  A FIFO holds 64 KB at most, so the first rm blocks
	# and cannot finish before the signal.
	jot -w "${trsd_dir:?}/d/%0100d" 2000 | xargs touch ||
	    err 99 "touch"
	# The second rm starts with TERM noted, and its isatty() of stdin sets
	# errno.  Without -f that must not pass for a failed fts_read().
	# shellcheck disable=SC2016 # the child shell expands them
	assert "143 term, 143 term, left" "$("${SH:?}" -c '
		cd "${1:?}" || exit
		trap "got=term" TERM
		{
			read -r _
			kill -TERM "$$"
			cat
		} < fifo > /dev/null &
		rm -rfv d > fifo
		first="$? ${got-}"
		wait
		got=
		rm -r d $(kill -TERM "$$") < /dev/null
		second="$? ${got-}"
		if [ -d d ]; then
			tree=left
		fi
		echo "${first:?}, ${second:?}, ${tree-gone}"
	' sh "${trsd_dir:?}")" "rm -rfv, then rm -r"
	rm -rf "${trsd_dir:?}"
}

run_test_functions
