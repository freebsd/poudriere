# A bulk that a signal, such as Ctrl-C's, ends while it copies a file tree
# still runs a plugin's "jail stop" hook.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

make_test_dir jail-stop state || err 99 "make_test_dir"

# A plugin of its own that only acts on this test's builds. It stays after the
# test: removing it could race a hook run by another test.
hookdir="${POUDRIERE_ETC:?}/poudriere.d/hooks/plugins/${MASTERNAME:?}"
mkdir -p "${hookdir:?}" || err 99 "mkdir"
cat > "${hookdir:?}/jail.sh" <<-EOF || err 99 "write hook"
case "\${MASTERNAME-}:\${1-}" in
${MASTERNAME:?}:stop) echo stop > "${state:?}/stopped" || : ;;
esac
EOF
# cpdup makes the reference jail, with USE_TMPFS=all on ZFS too. The signal
# comes in its place, so that the run ends in the function that calls it.
cat >> "${POUDRIERE_ETC:?}/poudriere.d/${SETNAME:?}-poudriere.conf" <<-EOF || err 99 "poudriere.conf"
USE_TMPFS=all
cpdup() {
	echo cpdup > "${state:?}/copying"
	kill -TERM "\$\$"
}
EOF

do_bulk "${LISTPORTS:?}"
assert 1 "$?" "The signal should end the bulk"
# Without the signal the check below proves nothing.
assert_true [ -f "${state:?}/copying" ]
assert_true [ -f "${state:?}/stopped" ]
rm -rf "${state:?}" || :
