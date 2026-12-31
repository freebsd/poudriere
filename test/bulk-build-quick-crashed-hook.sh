# A bulk that starts runs either the "bulk done" or the "bulk crashed" hook,
# however it ends. A dry run that ends well runs neither.
LISTPORTS="ports-mgmt/pkg misc/foo"
OVERLAYS="omnibus"
. ./common.bulk.sh

make_test_dir crashed-hook state || err 99 "make_test_dir"

set_hook_plugin bulk.sh <<-EOF
case "\${MASTERNAME-}" in
${MASTERNAME:?}) echo "\$*" >> "${state:?}/events" ;;
esac
EOF

set_test_contexts - '' '' <<-EOF
ENDS command subshell err signal dry-run after-done
EOF

while get_test_context; do
	# A function in poudriere.conf replaces poudriere's, which are defined
	# before it is read.
	flag=
	events="start crashed"
	case "${ENDS:?}" in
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
		ret=143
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
	set_poudriere_conf <<-EOF
	${conf?}
	EOF
	rm -f "${state:?}/events"

	expect_error_on_stderr do_bulk -c ${flag:+"${flag}"} ${LISTPORTS:?}
	assert "${ret:?}" "$?" "Exit status"
	assert "${events:?}" "$(paste -s -d ' ' "${state:?}/events")" "Events"
done
rm -rf "${state:?}"
