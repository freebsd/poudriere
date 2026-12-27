# A jail that jail -r removed but that is not gone yet, as one is while a
# socket or a tmpfs mounted from inside it still holds it, is listed by
# jls -d as dying.  It runs nothing and the kernel lets a new jail take its
# name, so a bulk of that MASTERNAME starts.
LISTPORTS="ports-mgmt/pkg"
. ./common.bulk.sh

skip_unless_root "Needs to run as root, without sudo"

OUT=
MP=

test_cleanup() {
	case "${MP:+set}" in
	set)
		umount "${MP:?}" 2>/dev/null || :
		rmdir "${MP:?}" 2>/dev/null || :
		;;
	esac
	case "${OUT:+set}" in
	set) rm -f "${OUT:?}" ;;
	esac
	jail -r "${MASTERNAME:?}" 2>/dev/null || :
}

OUT="$(mktemp "${POUDRIERE_TMPDIR:?}/jail-dying.XXXXXXXX")" || exit 99
MP="$(mktemp -d "${POUDRIERE_TMPDIR:?}/jail-dying.XXXXXXXX")" || exit 99

assert_true jail -c name="${MASTERNAME:?}" path=/ persist ip4=inherit \
    allow.mount allow.mount.tmpfs enforce_statfs=1
# A tmpfs mounted from inside the jail holds it until it is unmounted.
assert_true jexec "${MASTERNAME:?}" mount -t tmpfs tmpfs "${MP:?}"
assert_true jail -r "${MASTERNAME:?}"
# The setup: dying, and not listed as a live jail.
assert "true" "$(jls -d -j "${MASTERNAME:?}" dying)" \
    "The removed jail should be dying"
assert_false jls -j "${MASTERNAME:?}" jid

assert_true run_to_file "${OUT:?}" do_bulk -c -n "${LISTPORTS:?}"
assert_ret 1 grep -q "jail already running" "${OUT:?}"
assert_false mastername_runs "${MASTERNAME:?}"
