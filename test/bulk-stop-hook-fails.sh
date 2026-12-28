# Stop hooks that fail do not keep a run's cleanup from taking the jail and its
# mounts down, however the run ended.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

make_test_dir stop-hook-fails state || err 99 "make_test_dir"

# Without state the stop hooks do nothing, so that jail -k can take down what a
# failed test left.
test_cleanup() {
	rm -rf "${state:?}"
	leftover_jail_cleanup
}

# Two plugins of its own that only act on this test's builds.  They stay after
# the test: removing them could race a hook run by another test.
plugin="${POUDRIERE_ETC:?}/poudriere.d/hooks/plugins/${MASTERNAME:?}"
mkdir -p "${plugin:?}" "${plugin:?}-2" || err 99 "mkdir"
for hook in /builder /jail -2/jail; do
	cat > "${plugin:?}${hook:?}.sh" <<-EOF || err 99 "write ${hook:?}.sh"
	case "\${MASTERNAME-}:\${1-}" in
	${MASTERNAME:?}:stop)
		[ -d "${state:?}" ] || exit 0
		echo "${hook:?}" >> "${state:?}/stopped"
		exit 1
		;;
	esac
	EOF
done

# jail_start calls pwd_mkdb(8) when it has copied the jail.
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
pwd_mkdb() {
	case "\$(cat "${state:?}/ends")" in
	normally) command pwd_mkdb "\$@" ;;
	err) return 1 ;;
	signal) kill -TERM "\$\$" ;;
	esac
}
EOF

for ends in normally err signal; do
	echo "${ends:?}" > "${state:?}/ends" || err 99 "write ends"
	rm -f "${state:?}/stopped"

	do_bulk -c -n "${LISTPORTS:?}"
	assert 1 "$?" "The bulk should fail"
	assert "-2/jail /builder /jail" \
	    "$(LC_ALL=C sort -u "${state:?}/stopped" | paste -s -d ' ' -)" \
	    "Stop hooks that ran"
	assert_out 0 "" mounts_under "${MASTERMNTROOT:?}"
	assert_false [ -e "${MASTERMNTROOT:?}" ]
	assert_false jls -j "${MASTERNAME:?}" jid
	assert_false jls -j "${MASTERNAME:?}-n" jid
done
