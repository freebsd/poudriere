set -e
. ./common.sh
set +e

MASTER_DATADIR=$(mktemp -d) || exit 1
MASTERMNT="${MASTER_DATADIR}/mnt"
SHASH_VAR_PATH="${MASTER_DATADIR}/vars"
PACKAGES="${MASTER_DATADIR}/packages"
PACKAGES_PKG_CACHE="${MASTER_DATADIR}/cache"
mkdir -p "${MASTERMNT}/etc/pkg" "${SHASH_VAR_PATH}" "${PACKAGES}/All"
PORTSDIR=/usr/ports
PKG_EXT=pkg
PKG_BIN=/pkg-static
QEMU_EMULATING=0
P_PKG_PKGBASE=pkg
P_PKG_PKGNAME=pkg-1
P_PKG_ABI=FreeBSD:15:amd64
PACKAGE_FETCH_BRANCH=latest
PACKAGE_FETCH_WHITELIST='*'
IGNORE_OSVERSION=yes
DELETE_UNQUEUED_PACKAGES=no
PORTTESTING=0
ALL=1
NULLMOUNT=:
archive="${PACKAGES}/All/app-1.pkg"
echo 'app-1 misc/app listed' > "${MASTER_DATADIR}/all_pkgs_not_ignored"
shash_set originspec-pkgname misc/app app-1
shash_set originspec-pkgname misc/lib lib-2
shash_set pkgname-options app-1 +FOO
shash_set pkgname-run_deps app-1 /nonexistent/lib:misc/lib
shash_set pkgname-no_arch app-1 1

# Stand in for the jail and pkg. Archives contain options and a dependency.
was_a_testport_run() { return 1; }
pkgqueue_contains() { [ "$2" = app-1 ] || [ "$2" = lib-2 ]; }
check_moved() { return 1; }
test_port_origin_exist() { return 0; }
have_ports_feature() { [ "$1" != AUTO_LIB_DEPENDS ]; }
run_hook() {
	[ "$1" = delete_old_pkgs ] || return 0
	echo "$2" >> "${MASTER_DATADIR}/hooks"
	if [ "$2" = stop ] && [ -f "${archive}" ]; then
		cat "${archive}" >> "${MASTER_DATADIR}/hooks"
	fi
}
bset() { :; }
umountfs() { :; }
clear_pkg_cache() { :; }
pkg_get_originspec() {
	case "$2" in
	*/lib-1.pkg) setvar "$1" misc/lib ;;
	*) setvar "$1" misc/app ;;
	esac
}
pkg_get_shlib_required_count() {
	case "$(cat "$2")" in
	*' lib-1') setvar "$1" 1 ;;
	*) setvar "$1" 0 ;;
	esac
}
pkg_get_shlib_requires() { echo libold.so.1; }
pkg_get_arch() { setvar "$1" 'FreeBSD:15:*'; }
pkg_get_options() { setvar "$1" "$(cut -d ' ' -f 1 "$2")"; }
pkg_get_dep_origin_pkgnames() {
	[ "$3" != "${PACKAGES}/All/lib-1.pkg" ] || return 0
	[ -z "$1" ] || setvar "$1" misc/lib
	setvar "$2" "$(cut -d ' ' -f 2 "$3")"
}
injail() {
	case "$*" in
	*'update -f') [ "${offline:-0}" -eq 0 ] ;;
	*'config ABI') echo "${P_PKG_ABI}" ;;
	*'rquery -U %n pkg') echo pkg ;;
	*'rquery -U %v pkg') echo 1 ;;
	*'%n %n-%v %?O') echo 'app app-1 1' ;;
	*'%n %Ok %Ov') echo 'app FOO on' ;;
	*'%n %dn-%dv') echo 'app lib-2' ;;
	*'%n %q') echo 'app FreeBSD:15:*' ;;
	*'%n %p') echo 'app /usr/local' ;;
	*'-vv') echo 'url : "file:///repo"' ;;
	*'fetch -U')
		cat >> "${MASTER_DATADIR}/requests"
		echo "${remote_options} ${remote_dep:-lib-2}" > \
		    "${PACKAGES_PKG_CACHE}/app-1.pkg"
		;;
	*) err 1 "Unexpected injail: $*" ;;
	esac
}

reset_fetch() {
	rm -f "${MASTER_DATADIR}/pkg_fetch" "${MASTER_DATADIR}/requests" \
	    "${MASTER_DATADIR}/hooks"
}

# Without pkg, bootstrap and fetch before checking the entire repository.
mkdir -p "${MASTERMNT}/usr/local/sbin"
touch "${MASTERMNT}/usr/local/sbin/pkg-static"
chmod +x "${MASTERMNT}/usr/local/sbin/pkg-static"
remote_options=-FOO
assert_false ensure_pkg_installed
assert_true download_from_repo
assert_true ensure_pkg_installed
assert_true test -f "${archive}"
assert_true delete_old_pkgs 0
assert_false test -e "${archive}"
assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"

# A same-name stale archive must not hide a matching remote replacement.
for metadata in '-FOO lib-2' '+FOO lib-1'; do
	reset_fetch
	rm -f "${archive}"
	echo "${metadata}" > "${archive}"
	remote_options=+FOO
	assert_true delete_old_pkgs 1
	assert_true test -f "${archive}"
	assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"
	assert_out 0 '+FOO lib-2$' cat "${archive}"
	assert_out 0 - cat "${MASTER_DATADIR}/hooks" <<-EOF
	start
	stop
	+FOO lib-2
	EOF
done

# Keep a valid local candidate even if its dependency is not on disk yet.
reset_fetch
assert_true delete_old_pkgs 1
assert_true test -f "${archive}"
assert_false test -e "${MASTER_DATADIR}/requests"

# A queued dependency still missing after fetch must trigger recursive deletion.
assert_ret 65 sanity_check_pkg "${archive}"
assert_false test -e "${archive}"

# Do not trust the remote catalog in place of checking the fetched archive.
remote_options=-FOO
assert_true delete_old_pkgs 1
assert_false test -e "${archive}"
assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"

# A forced rebuild must not turn into a fetch after local deletion.
reset_fetch
FORCE_REBUILD_PACKAGES=app
echo '+FOO lib-2' > "${archive}"
assert_true delete_old_pkgs 1
assert_false test -e "${archive}"
assert_false test -e "${MASTER_DATADIR}/requests"
FORCE_REBUILD_PACKAGES=

shash_set pkgname-forbidden app-1 forbidden
assert_true delete_old_pkgs 1
assert_false test -e "${MASTER_DATADIR}/requests"
shash_unset pkgname-forbidden app-1

# Empty repository: check the fetched archive's dependencies, not just options.
reset_fetch
remote_options=+FOO
remote_dep=other-2
assert_true delete_old_pkgs 1
assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"
assert_false test -e "${archive}"
remote_dep=lib-2

# An unqueued archive is subject to the same policy in either pass.
reset_fetch
DELETE_UNQUEUED_PACKAGES=always
echo 'app-1 misc/app listed ignored' > "${MASTER_DATADIR}/all_pkgs_not_ignored"
assert_true delete_old_pkgs 1
assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"
assert_false test -e "${archive}"
assert_out 0 - cat "${MASTER_DATADIR}/hooks" <<-EOF
start
stop
EOF
DELETE_UNQUEUED_PACKAGES=no
echo 'app-1 misc/app listed' > "${MASTER_DATADIR}/all_pkgs_not_ignored"

# Existing files, not the current ports mapping, determine availability.
reset_fetch
touch "${PACKAGES}/All/lib-1.pkg"
echo '+FOO lib-1' > "${archive}"
assert_true delete_old_pkgs 1
assert_true test -f "${archive}"
assert_false test -e "${MASTER_DATADIR}/requests"
rm -f "${PACKAGES}/All/lib-1.pkg"

# Without fetching or with -S, leave version checks to the normal policy.
assert_true delete_old_pkgs
assert_true test -f "${archive}"
SKIP_RECURSIVE_REBUILD=1
assert_true delete_old_pkgs 1
assert_true test -f "${archive}"
assert_false test -e "${MASTER_DATADIR}/requests"
SKIP_RECURSIVE_REBUILD=0

# A failed update leaves a missing, obsolete dependency for a local rebuild.
offline=1
assert_true delete_old_pkgs 1
assert_false test -e "${archive}"
assert_false test -e "${MASTER_DATADIR}/requests"
offline=0

# A replacement without shared libraries must not inherit a pending inspection.
PKG_NO_VERSION_FOR_DEPS=yes
echo '+FOO lib-1' > "${archive}"
shash_set global baselibs libc.so.7
assert_true delete_old_pkgs 0
assert_true shash_exists pkgname-check_shlibs app-1
assert_true shash_exists pkgname-shlibs_required app-1
assert_true delete_old_pkgs 1
assert_out 0 '+FOO lib-2$' cat "${archive}"
assert_false shash_exists pkgname-check_shlibs app-1
assert_false shash_exists pkgname-shlibs_required app-1
rm -f "${archive}"

for dep in 'lib-(null)' lib-; do
	reset_fetch
	echo "+FOO ${dep}" > "${archive}"
	PKG_NO_VERSION_FOR_DEPS=yes
	assert_true delete_old_pkgs 1
	assert_true test -f "${archive}"
	assert_false test -e "${MASTER_DATADIR}/requests"
	PKG_NO_VERSION_FOR_DEPS=no
	assert_true delete_old_pkgs 1
	assert_out 0 'app-1$' cat "${MASTER_DATADIR}/requests"
	rm -f "${archive}"
done
rm -rf "${MASTER_DATADIR:?}"
