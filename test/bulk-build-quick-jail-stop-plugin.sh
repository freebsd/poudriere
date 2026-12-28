# A bulk that a signal, such as Ctrl-C's, ends while it copies a file tree
# still runs a plugin's "jail stop" hook.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

make_test_dir jail-stop state || err 99 "make_test_dir"

set_hook_plugin jail.sh <<-EOF
case "\${MASTERNAME-}:\${1-}" in
${MASTERNAME:?}:stop) echo stop > "${state:?}/stopped" || : ;;
esac
EOF
# cpdup makes the reference jail, with USE_TMPFS=all on ZFS too. The signal
# comes in its place, so that the run ends in the function that calls it.
set_poudriere_conf <<-EOF
USE_TMPFS=all
cpdup() {
	echo cpdup > "${state:?}/copying"
	kill -TERM "\$\$"
}
EOF

do_bulk "${LISTPORTS:?}"
assert 143 "$?" "The signal should end the bulk"
# Without the signal the check below proves nothing.
assert_true [ -f "${state:?}/copying" ]
assert_true [ -f "${state:?}/stopped" ]
rm -rf "${state:?}" || :
