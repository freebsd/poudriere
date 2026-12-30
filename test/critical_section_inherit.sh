# With critical_inherit a subshell of a critical section finishes its work
# although a signal comes, as a ^C does, for this shell and for the command it
# runs.  This shell gets its signal at the end of the section.
set -e
. ./common.sh
set +e

got_term=0
trap 'got_term=1' TERM

critical_start
out="$(
	critical_inherit || exit
	kill -TERM "$$" || exit
	sh -c 'kill -TERM "$$"' || exit
	echo out
)"
assert 0 "$?" "The command should outlive the signal"
assert out "${out?}" "The subshell should finish"
assert 0 "${got_term:?}" "critical_start should hold the signal back"
critical_end
assert 1 "${got_term:?}" "critical_end should deliver the signal"

# Outside of one it changes nothing.
(
	critical_inherit || exit
	sh -c 'kill -TERM "$$"'
)
assert 143 "$?" "The signal should end the command"
