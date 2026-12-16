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

test_gsub_all
test_gsub_all_paths
test_gsub_all_default_var
test_gsub_all_refusals
