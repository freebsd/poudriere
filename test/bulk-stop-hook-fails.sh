# Stop hooks that fail do not keep a run's cleanup from taking the jail and its
# mounts down, however the run ended.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

_mastermnt MASTERMNT
make_test_dir stop-hook-fails state || err 99 "make_test_dir"

# Without state the stop hooks do nothing, so that jail -k can take down what a
# failed test left.
test_cleanup() {
	rm -rf "${state:?}"
	leftover_jail_cleanup
}

for hook in builder jail; do
	set_hook_plugin "${hook:?}.sh" <<-EOF
	case "\${MASTERNAME-}:\${1-}" in
	${MASTERNAME:?}:stop)
		[ -d "${state:?}" ] || exit 0
		echo "${hook:?}" >> "${state:?}/stopped"
		exit 1
		;;
	esac
	EOF
done

set_test_contexts - '' '' <<-EOF
ENDS normally err signal
EOF

while get_test_context; do
	# jail_start calls pwd_mkdb(8) when it has copied the jail.
	case "${ENDS:?}" in
	normally) pwd_mkdb= ;;
	err) pwd_mkdb='pwd_mkdb() { return 1; }' ;;
	signal) pwd_mkdb='pwd_mkdb() { kill -TERM "$$"; }' ;;
	esac
	set_poudriere_conf <<-EOF
	${pwd_mkdb?}
	EOF
	rm -f "${state:?}/stopped"

	expect_error_on_stderr do_bulk -c -n "${LISTPORTS:?}"
	assert 1 "$?" "The bulk should fail"
	assert "builder jail" "$(sorted "$(cat "${state:?}/stopped")")" \
	    "Stop hooks that ran"
	assert_out 0 "" mounts_under "${MASTERMNTROOT:?}"
	assert_false [ -e "${MASTERMNTROOT:?}" ]
	assert_false mastername_runs "${MASTERNAME:?}"
done
