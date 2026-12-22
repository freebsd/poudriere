set -e
. ./common.sh
set +e

# The directory is made in POUDRIERE_TMPDIR, named from the prefix, and the
# variable holds its real path.
test_make_test_dir() {
	local tmtd_dir tmtd_real

	tmtd_real="$(realpath "${POUDRIERE_TMPDIR:?}")" || err 99 "realpath"
	assert_true make_test_dir mtd tmtd_dir
	assert_true [ -d "${tmtd_dir:?}" ]
	assert "${tmtd_real:?}/mtd" "${tmtd_dir%.*}" "made in POUDRIERE_TMPDIR"
	rmdir "${tmtd_dir:?}" || err 99 "rmdir ${tmtd_dir:?}"
}

# A directory that cannot be made fails, and sets nothing.
test_make_test_dir_fails() {
	local tmtdf_dir

	tmtdf_dir="unset"
	assert_false make_test_dir missing/mtd tmtdf_dir
	assert "unset" "${tmtdf_dir?}"
}

test_make_test_dir
test_make_test_dir_fails
