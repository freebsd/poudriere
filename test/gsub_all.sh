set -e
. ./common.sh
set +e

test_gsub_all() {
	local tga_pair tga_squeezed

	for tga_pair in "a//b:a/b" "a///b:a/b" "a////b//c/d:a/b/c/d" "a/b:a/b" \
	    "//a:/a" "a//:a/" "x//y p//q///r:x/y p/q/r"; do
		_gsub_all "${tga_pair%%:*}" "//" "/" tga_squeezed
		assert "${tga_pair#*:}" "${tga_squeezed?}" "_gsub_all ${tga_pair%%:*}"
	done
	_gsub_all "" "//" "/" tga_squeezed
	assert "" "${tga_squeezed?}" "_gsub_all of nothing"
}

# Each case reaches one path of _gsub: literal, one char to one, one char
# deleted and glob.
test_gsub_all_paths() {
	local tgp_out

	_gsub_all "aaaa" "aa" "a" tgp_out
	assert "a" "${tgp_out?}" "literal multi-char"
	_gsub_all 'a**//b' "//" "/" tgp_out
	assert 'a**/b' "${tgp_out?}" "glob characters in the string are data"
	_gsub_all "a.b.c" "." "/" tgp_out
	assert "a/b/c" "${tgp_out?}" "one char to one"
	_gsub_all "aaa" "a" "a" tgp_out
	assert "aaa" "${tgp_out?}" "one char to itself stops"
	_gsub_all "a//b" "/" "" tgp_out
	assert "ab" "${tgp_out?}" "one char deleted"
	_gsub_all "a///b" "/[/]" "/" tgp_out
	assert "a/b" "${tgp_out?}" "glob pattern"
	_gsub_all "abc" "*" "x" tgp_out
	assert "xxx" "${tgp_out?}" "glob pattern of everything"
}

test_gsub_all_default_var() {
	local _gsub_all

	_gsub_all=
	_gsub_all "a//b" "//" "/"
	assert "a/b" "${_gsub_all?}" "three arguments"
	_gsub_all=
	_gsub_all "a//b" "//" "/" ""
	assert "a/b" "${_gsub_all?}" "empty var_return"
}

# The shell fallback ends the shell it runs in with err, so each runs in a
# subshell.
test_gsub_all_refusals() {
	( _gsub_all "a" )
	assert_not 0 "$?" "_gsub_all with one argument"
	( _gsub_all "a" "a" "b" "out" "extra" )
	assert_not 0 "$?" "_gsub_all with five arguments"
	( _gsub_all "a" "" "b" "out" )
	assert_not 0 "$?" "_gsub_all with an empty pattern"
}

test_gsub_all_print() {
	local tgpr_out

	assert "a/b" "$(gsub_all "a//b" "//" "/")" "prints with no var_return"
	assert "a/b" "$(gsub_all "a///b" "/[/]" "/" "")" \
	    "prints with an empty var_return"
	assert "" "$(gsub_all "" "//" "/")" "prints nothing but the newline"
	assert "aaa" "$(gsub_all "aaa" "a" "a")" "stops though it replaced"
	tgpr_out=
	assert "" "$(gsub_all "a//b" "//" "/" tgpr_out)" "prints nothing with var_return"
	gsub_all "a//b" "//" "/" tgpr_out
	assert "a/b" "${tgpr_out?}" "gsub_all var_return"
}

test_gsub_all_print_refusals() {
	( gsub_all "a" )
	assert_not 0 "$?" "gsub_all with one argument"
	( gsub_all "a" "a" "b" "out" "extra" )
	assert_not 0 "$?" "gsub_all with five arguments"
	( gsub_all "a" "" "b" )
	assert_not 0 "$?" "gsub_all with an empty pattern"
}

# gsub_all uses the caller's _gsub_all as scratch when printing: it must come
# back as it was, or still unset. Run in this shell, not in $(...), which would
# hide what the builtin does to the caller's variable.
test_gsub_all_print_keeps_var() {
	local _gsub_all

	_gsub_all=keep
	assert_ret 0 gsub_all "a//b" "//" "/" >/dev/null
	assert "keep" "${_gsub_all?}" "caller's _gsub_all kept"
	_gsub_all=
	assert_ret 0 gsub_all "a//b" "//" "/" >/dev/null
	assert "" "${_gsub_all-unset}" "empty _gsub_all kept empty"
	unset _gsub_all
	assert_ret 0 gsub_all "a//b" "//" "/" >/dev/null
	assert "" "${_gsub_all+set}" "unset _gsub_all stays unset"
}

# Prints "a/b" with gsub_all in a subshell, with no _gsub_all in scope.
# Returns: 90 gsub_all failed; 91 _gsub_all was left set; 134 the shell aborted
# unsetvar frees the variable, so the builtin must hold INTOFF around it: the
# bundled sh aborts with "Unsafe ckfree() call" otherwise.  A local _gsub_all
# is never freed, so nothing may be local here, and the subshell keeps an
# abort from ending the test.
_gsub_all_print_global() {
	(
		gsub_all "a//b" "//" "/" || exit 90
		case "${_gsub_all+set}" in
		set) exit 91 ;;
		esac
	)
}

test_gsub_all_print_global_unset() {
	assert_out 0 "a/b" _gsub_all_print_global
}

# A trapped signal ends the loop: the builtin returns 128+signal, the trap
# then runs and exits 3. "a" to "ab" never stops by itself. The job reports
# on a FIFO once its trap is set, just before the loop.
test_gsub_all_signal() {
	local tgas_fifo tgas_line tgas_pid

	tgas_fifo="$(mktemp -ut gsub_all)" || err 99 "mktemp"
	mkfifo "${tgas_fifo:?}" || err 99 "mkfifo"
	_gsub_all_signaled() {
		# shellcheck disable=SC2034 # set by name through _gsub_all, not read
		local gas_out

		trap 'exit 3' TERM
		write_pipe "${tgas_fifo:?}" "trapped"
		_gsub_all "a" "a" "ab" gas_out
		exit 4
	}
	_gsub_all_signaled &
	tgas_pid=$!
	read_pipe "${tgas_fifo:?}" tgas_line
	assert 0 "$?" "read_pipe"
	assert "trapped" "${tgas_line?}"
	kill -TERM "${tgas_pid:?}"
	assert 0 "$?" "kill -TERM the looping _gsub_all"
	if ! timed_wait 5 "${tgas_pid:?}"; then
		kill -9 "${tgas_pid:?}"
	fi
	wait "${tgas_pid:?}"
	assert 3 "$?" "_gsub_all ended by its TERM trap"
	rm -f "${tgas_fifo:?}"
}

# A var_return it cannot set fails, in both forms.  Each runs in a
# subshell, which keeps the read-only variable.
test_gsub_all_set_fails() {
	_gsub_all_readonly_var() {
		local garv_out=x

		# shellcheck disable=SC2034 # used by name: _gsub_all must fail to set it
		readonly garv_out
		_gsub_all "a//b" "//" "/" garv_out
	}
	_gsub_all_readonly_scratch() {
		local _gsub_all=x

		readonly _gsub_all
		gsub_all "a//b" "//" "/"
	}
	( _gsub_all "a//b" "//" "/" "1 bad" )
	assert_not 0 "$?" "_gsub_all into an invalid name"
	( gsub_all "a//b" "//" "/" "1 bad" )
	assert_not 0 "$?" "gsub_all into an invalid name"
	( _gsub_all_readonly_var )
	assert_not 0 "$?" "_gsub_all into a read-only variable"
	( _gsub_all_readonly_scratch )
	assert_not 0 "$?" "gsub_all with a read-only _gsub_all"
}

test_gsub_all
test_gsub_all_paths
test_gsub_all_default_var
test_gsub_all_refusals
test_gsub_all_print
test_gsub_all_print_refusals
test_gsub_all_print_keeps_var
test_gsub_all_print_global_unset
test_gsub_all_signal
test_gsub_all_set_fails
