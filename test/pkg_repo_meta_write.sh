set -e
. ./common.sh
set +e

MASTERMNT=$(mktemp -d)
SHASH_VAR_PATH="${MASTERMNT}"
DEST="${MASTERMNT}/pkgmeta"
USER_META="${MASTERMNT}/user-meta.conf"
HASH="0123456789abcdef0123456789abcdef01234567"
PKG_REPO_LIST_FILES=no

# No git hash and no user meta file: nothing to pass to pkg repo.
assert_ret 1 pkg_repo_meta_write "${DEST}" ""
assert_false [ -e "${DEST}" ]
assert_ret 1 pkg_repo_meta_write "${DEST}" "/nonexistent"
assert_false [ -e "${DEST}" ]

# User meta file only: copied unchanged.
cat > "${USER_META}" <<-EOF
version = 2;
packing_format = "tzst";
EOF
assert_ret 0 pkg_repo_meta_write "${DEST}" "${USER_META}"
# assert_file removes both files on success, so compare copies.
cp "${DEST}" "${DEST}.have"
cp "${USER_META}" "${DEST}.expected"
assert_file "${DEST}.expected" "${DEST}.have"
assert_true [ -e "${USER_META}" ]

# Git hash only: a minimal v2 meta with the extra object.
assert_ret 0 shash_set ports_metadata top_git_hash "${HASH}"
assert_ret 0 shash_set ports_metadata top_unclean "no"
assert_ret 0 pkg_repo_meta_write "${DEST}" ""
cp "${DEST}" "${DEST}.have"
assert_file - "${DEST}.have" <<-EOF
version = 2;

extra {
  ports_top_git_hash = "${HASH}";
  ports_top_checkout_unclean = "no";
}
EOF

# Rewriting replaces the old file, even though it is read-only.
assert_ret 0 shash_set ports_metadata top_unclean "yes"
assert_ret 0 pkg_repo_meta_write "${DEST}" ""
cp "${DEST}" "${DEST}.have"
assert_file - "${DEST}.have" <<-EOF
version = 2;

extra {
  ports_top_git_hash = "${HASH}";
  ports_top_checkout_unclean = "yes";
}
EOF

# With PKG_REPO_LIST_FILES pkg is given its own names for the file listing.
PKG_REPO_LIST_FILES=yes
assert_ret 0 pkg_repo_meta_write "${DEST:?}" ""
PKG_REPO_LIST_FILES=no
cp "${DEST:?}" "${DEST:?}.have"
assert_file - "${DEST:?}.have" <<-EOF
version = 2;
filesdb = "files.db";
filesdb_archive = "filesdb";

extra {
  ports_top_git_hash = "${HASH:?}";
  ports_top_checkout_unclean = "yes";
}
EOF

# A meta file that cannot be written is fatal, not left out.
assert_ret "${EX_IOERR:?}" catch_err pkg_repo_meta_write \
    "${MASTERMNT:?}/missing/pkgmeta" ""

# Git hash with a user meta file, which has its own extra object.
# pkg merges the two extra objects.
cat > "${USER_META}" <<-EOF
version = 2;
extra { foo = "bar"; };
EOF
assert_ret 0 shash_unset ports_metadata top_unclean
assert_ret 0 pkg_repo_meta_write "${DEST}" "${USER_META}"
cp "${DEST}" "${DEST}.have"
assert_file - "${DEST}.have" <<-EOF
version = 2;
extra { foo = "bar"; };

extra {
  ports_top_git_hash = "${HASH}";
}
EOF

# NO_GIT skips the hash.
NO_GIT=1
assert_ret 1 pkg_repo_meta_write "${DEST}" ""
assert_false [ -e "${DEST}" ]
assert_ret 0 pkg_repo_meta_write "${DEST}" "${USER_META}"
cp "${DEST}" "${DEST}.have"
cp "${USER_META}" "${DEST}.expected"
assert_file "${DEST}.expected" "${DEST}.have"
unset NO_GIT

rm -rf "${MASTERMNT}"
