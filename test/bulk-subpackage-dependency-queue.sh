# A port whose first dependency is another port's subpackage, without a
# FLAVOR: the gather queue for it is the gatherqueue, which must be set
# before the dependency is queued.
LISTPORTS="misc/subpkg-dep"
OVERLAYS="subpkg"
. ./common.bulk.sh

do_bulk -c -n ${LISTPORTS}
assert 0 $? "Bulk dry-run should pass"

# The subpackage dependency was gathered
ret=0
hash_get originspec-pkgname "misc/subpkg-plain~extra" pkgname || ret=$?
assert 0 "${ret}" "Cannot find pkgname for misc/subpkg-plain~extra"
assert_not "" "${pkgname}" "misc/subpkg-plain~extra has no pkgname"
