# A bulk that starts runs either the "bulk done" or the "bulk crashed" hook,
# however it ends. A dry run that ends well runs neither.
LISTPORTS="ports-mgmt/pkg misc/foo"
OVERLAYS="omnibus"
. ./common.bulk.sh

make_test_dir crashed-hook state || err 99 "make_test_dir"

# A plugin of its own that only acts on this test's builds. It stays after the
# test: removing it could race a hook run by another test.
plugin="${POUDRIERE_ETC:?}/poudriere.d/hooks/plugins/${MASTERNAME:?}"
mkdir -p "${plugin:?}" || err 99 "mkdir"
cat > "${plugin:?}/bulk.sh" <<-EOF || err 99 "write bulk.sh"
case "\${MASTERNAME-}" in
${MASTERNAME:?}) echo "\$*" >> "${state:?}/events" ;;
esac
EOF

for ends in command subshell err signal dry-run after-done; do
	echo "Ends by: ${ends:?}"
	# A function in poudriere.conf replaces poudriere's, which are defined
	# before it is read.
	flag=
	events="start crashed"
	case "${ends:?}" in
	command)
		ret=1
		conf='prepare_ports() { false; }'
		;;
	subshell)
		ret=1
		conf='prepare_ports() { ports="$(err 1 "In a subshell")"; }'
		;;
	err)
		ret=1
		conf='prepare_ports() { err 1 "In the main process"; }'
		;;
	signal)
		ret=1
		conf='prepare_ports() { kill -TERM "$$"; }'
		;;
	dry-run)
		ret=0
		conf=
		flag=-n
		events="start"
		;;
	after-done)
		# misc/foo fails, which is no crash either.
		ret=9
		conf='FP_BUILD_PKG_ERR_PKGNAMES=foo
enter_interactive() { err 9 "After bulk done"; }'
		flag=-i
		events="start done 1 1 0 0 0"
		;;
	esac
	cat > "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
	${conf?}
	EOF
	rm -f "${state:?}/events"

	do_bulk -c ${flag:+"${flag}"} ${LISTPORTS:?}
	assert "${ret:?}" "$?" "Exit status"
	assert "${events:?}" "$(paste -s -d ' ' "${state:?}/events")" "Events"
done
rm -rf "${state:?}" || :
