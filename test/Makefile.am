MOSTLYCLEANFILES=
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log.truss)
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log)
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log.lock)
MOSTLYCLEANFILES+=	prep.sh.trs prep.sh.log

AM_TESTS_FD_STDERR=   4
AM_TESTS_FD_REDIRECT= $(AM_TESTS_FD_STDERR)>&2

EXTRA_DIST= $(TESTS) \
	    $(JAIL_TESTS) \
	    common.bulk.sh \
	    common.locked_mkdir.sh \
	    common.sh \
	    prep.sh \
	    runtest.sh

XFAIL_TESTS= \
	bulk-build-inc-pkgclean-subpackage.sh \
	bulk-build-inc-subpackage-deleted-subpackage.sh \
	distclean-overlays.sh \
	err.sh \
	options-overlays.sh

TESTS=\
	adjust_timeout.sh \
	alarm.sh \
	array.sh \
	build_jail_json.sh \
	builtins.sh \
	builtins-cp.sh \
	builtins-cut.sh \
	builtins-mv.sh \
	builtins-paste.sh \
	builtins-sed.sh \
	builtins-tr.sh \
	builtins-wc.sh \
	cache.sh \
	cache_pipe.sh \
	calculate_duration.sh \
	count_lines.sh \
	critical_section_inherit.sh \
	critical_section_retry.sh \
	critical_section_retry_cmdsubst.sh \
	display.sh \
	dirname.sh \
	dirwatch.sh \
	distclean-badorigin.sh \
	distclean-overlays.sh \
	distclean-smoke.sh \
	do_clone.sh \
	encode_args.sh \
	err.sh \
	err_catch.sh \
	err_catch_framework.sh \
	err_pipe_delayed.sh \
	getpid.sh \
	getvar.sh \
	git_get_hash_and_dirty.sh \
	git_tree_dirty.sh \
	globmatch.sh \
	gsub.sh \
	hash_basic.sh \
	hash_stack.sh \
	in_dir.sh \
	jail_runs.sh \
	jobs.sh \
	list.sh \
	locked_mkdir.sh \
	locked_mkdir_waiters.sh \
	locked_mkdir_waiters_all_lose.sh \
	locked_mkdir_waiters_kill.sh \
	locks.sh \
	locks_critical_section.sh \
	locks_critical_section_nested.sh \
	logging.sh \
	mapfile.sh \
	mktemp.sh \
	options-badorigin.sh \
	options-overlays.sh \
	options-smoke.sh \
	originspec.sh \
	parallel_run.sh \
	pipe_func.sh \
	pipe_hold.sh \
	pkg_version.sh \
	pkgqueue_basic.sh \
	pkgqueue_build_and_test.sh \
	pkgqueue_failure_cleanup.sh \
	pkgqueue_find_all_pool_references.sh \
	pkgqueue_get_next_race.sh \
	pkgqueue_mutually_exclusive.sh \
	pkgqueue_prioritize.sh \
	pkgqueue_remove_many_pipe.sh \
	pkgqueue_trimmed_misordered.sh \
	port_var_fetch.sh \
	prefix_output.sh \
	pwait.sh \
	read_blocking.sh \
	read_blocking_line.sh \
	read_pipe.sh \
	read_file.sh \
	read_line.sh \
	readarray.sh \
	readlines.sh \
	relpath.sh \
	relpath_common.sh \
	remove_many.sh \
	remove_many_file.sh \
	remove_many_pipe.sh \
	required_env.sh \
	setup_traps.sh \
	setvar.sh \
	shash-basic.sh \
	shash-noclobber.sh \
	shash-noclobber-piped.sh \
	shash-race.sh \
	shash-race-noclobber.sh \
	shash-race-piped.sh \
	shash-race-piped-noclobber.sh \
	shellcheck.sh \
	stack.sh \
	stripansi.sh \
	test_contexts.sh \
	test_contexts_expand.sh \
	time_bounded_loop.sh \
	timeout.sh \
	timespec.sh \
	timestamp.sh \
	tmpdir_unusable.sh \
	trap_ignore_block.sh \
	trap_save.sh \
	trap_save_block.sh \
	trim.sh \
	write_atomic.sh \
	write_atomic-piped.sh \
	write_atomic_cmp.sh \
	write_atomic_cmp-piped.sh \
	$(JAIL_TESTS)

JAIL_TESTS= \
	bulk-MOVED-default.sh \
	bulk-MOVED-flavor-all.sh \
	bulk-MOVED-flavor.sh \
	bulk-MOVED-to-default-flavor.sh \
	bulk-MOVED-to-specific-flavor.sh \
	bulk-bad-dep-pkgname.sh \
	bulk-build-FORCE_REBUILD_PACKAGES.sh \
	bulk-build-MOVED-BLACKLIST-flavor-all.sh \
	bulk-build-MOVED-default.sh \
	bulk-build-MOVED-flavor-all.sh \
	bulk-build-MOVED-flavor.sh \
	bulk-build-broken.sh \
	bulk-build-ignored.sh \
	bulk-build-inc-delete_old_pkg-changed-dep-pkgname.sh \
	bulk-build-inc-nested-dep-middle-unneeded-with-recursive-delete.sh \
	bulk-build-inc-nested-dep-middle-unneeded-without-recursive-delete-misordered.sh \
	bulk-build-inc-nested-dep-middle-unneeded-without-recursive-delete.sh \
	bulk-build-inc-pkg_no_version_for_deps_switch.sh \
	bulk-build-inc-pkgclean-flavor-default.sh \
	bulk-build-inc-pkgclean-flavor.sh \
	bulk-build-inc-pkgclean-origin.sh \
	bulk-build-inc-pkgclean-subpackage.sh \
	bulk-build-inc-shlibs-buildrun-deps.sh \
	bulk-build-inc-shlibs-lib-deps.sh \
	bulk-build-inc-shlibs.sh \
	bulk-build-inc-subpackage-deleted-subpackage.sh \
	bulk-build-inc-subpackage-new-dep.sh \
	bulk-build-inc-subpackage.sh \
	bulk-build-inc-trim_orphaned_build_deps-RUN-and-BUILD.sh \
	bulk-build-inc-trim_orphaned_build_deps-RUN.sh \
	bulk-build-inc-trim_orphaned_build_deps-double-dep.sh \
	bulk-build-inc-trim_orphaned_build_deps-listed-dep.sh \
	bulk-build-inc-trim_orphaned_build_deps.sh \
	bulk-build-multiple-eligible-in-queue.sh \
	bulk-build-origin_has_pkgbase.sh \
	bulk-build-porttesting.sh \
	bulk-build-queue-race-double-job_done.sh \
	bulk-build-quick-1-dep.sh \
	bulk-build-quick-crashed-builder-err.sh \
	bulk-build-quick-crashed-builder-sete.sh \
	bulk-build-quick-crashed-builder-trap.sh \
	bulk-build-quick-jail-runs.sh \
	bulk-build-quick-pkg.sh \
	bulk-build-self-immutable-base-no.sh \
	bulk-build-self-immutable-base-nullfs.sh \
	bulk-build-self-immutable-base-schg.sh \
	bulk-build-self-immutable-base-yes.sh \
	bulk-build-self-inc-build_as_non_root-no.sh \
	bulk-build-self-inc-build_as_non_root-yes.sh \
	bulk-build-skips-crashed-builder.sh \
	bulk-build-skips.sh \
	bulk-build-specific-bad-flavor.sh \
	bulk-build-ulimits.sh \
	bulk-flavor-FLAVORS-misordered.sh \
	bulk-flavor-all-and-specific.sh \
	bulk-flavor-default-dep-and-specific-listed.sh \
	bulk-flavor-default-dep.sh \
	bulk-flavor-ignore-all.sh \
	bulk-flavor-ignore-vs-skip-listed-all-depignored-other.sh \
	bulk-flavor-ignore-vs-skip-listed-all-depignored.sh \
	bulk-flavor-ignore-vs-skip-listed-all.sh \
	bulk-flavor-ignore-vs-skip-listed-default-all.sh \
	bulk-flavor-ignore-vs-skip-listed-default-depignored-other.sh \
	bulk-flavor-ignore-vs-skip-listed-default-depignored.sh \
	bulk-flavor-ignore-vs-skip-listed-default-ignored-other.sh \
	bulk-flavor-ignore-vs-skip-listed-default-ignored.sh \
	bulk-flavor-ignore-vs-skip-listed-default.sh \
	bulk-flavor-ignore-vs-skip-listed-flavor-ignored.sh \
	bulk-flavor-ignore-vs-skip-listed-flavor.sh \
	bulk-flavor-main-dep-and-default-listed.sh \
	bulk-flavor-main-dep-and-specific-listed.sh \
	bulk-flavor-main-dep.sh \
	bulk-flavor-metadata-queue-ordering-multi-pass.sh \
	bulk-flavor-metadata-queue-ordering.sh \
	bulk-flavor-nonexistent.sh \
	bulk-flavor-specific-dep-and-default-listed.sh \
	bulk-flavor-specific-dep-and-default-shorthand-listed.sh \
	bulk-flavor-specific-dep-and-main-listed_default_all_off.sh \
	bulk-flavor-specific-dep-and-main-listed_default_all_off_w_@all.sh \
	bulk-flavor-specific-dep-and-main-listed_default_all_on.sh \
	bulk-flavor-specific-dep-and-multi-listed.sh \
	bulk-flavor-specific-dep-and-multi-no-main-listed.sh \
	bulk-flavor-specific-dep-and-specific-listed-nonexistent.sh \
	bulk-flavor-specific-dep-and-specific-listed.sh \
	bulk-flavor-specific-dep-nonexistent.sh \
	bulk-flavor-specific-dep.sh \
	bulk-ignore-and-skipped.sh \
	bulk-ignore-dep-skipped.sh \
	bulk-ignore-listed-dep.sh \
	bulk-ignore-listed-skipped-dep.sh \
	bulk-ignore-listed.sh \
	bulk-ignore-one-dep-but-not-other.sh \
	bulk-listed-flavor-all-skip-to-double-ignore.sh \
	bulk-listed-flavor-double-skip.sh \
	bulk-no-overlay-specific.sh \
	bulk-overlay-all.sh \
	bulk-overlay-specific.sh \
	bulk-skipped-and-needed-dep.sh \
	bulk-subpackage-dependency-queue.sh \
	bulk-subpackage-all.sh \
	bulk-subpackage-specific-port.sh \
	distclean-badorigin.sh \
	distclean-overlays.sh \
	distclean-smoke.sh \
	options-badorigin.sh \
	options-overlays.sh \
	options-smoke.sh \
	testport-all-flavors-failure.sh \
	testport-build-after-bulk.sh \
	testport-build-MOVED-default.sh \
	testport-build-MOVED-flavor.sh \
	testport-build-MOVED-to-default-flavor.sh \
	testport-build-MOVED-to-different-flavor.sh \
	testport-build-broken.sh \
	testport-build-custom-PREFIX.sh \
	testport-build-default-flavor-default.sh \
	testport-build-default-flavor.sh \
	testport-build-ignored.sh \
	testport-build-no-deps.sh \
	testport-build-porttesting.sh \
	testport-build-quick-1-dep.sh \
	testport-build-quick-pkg.sh \
	testport-build-specific-flavor.sh \
	testport-build-specific-port.sh \
	testport-build-ulimits.sh \
	testport-default-all-flavors-failure.sh \
	testport-specific-bad-flavor-failure.sh

# Depend bulk tests on jail setup
TESTS+=	prep.sh
$(JAIL_TESTS:.sh=.sh.log): prep.sh.log

if ADDRESS_SANITIZER
TIMEOUT_SAN_MULTIPLIER=	2
endif

run_env= env \
	 am_abs_top_builddir="$(abs_top_builddir)" \
	 am_abs_top_srcdir="$(abs_top_srcdir)" \
	 am_bindir="$(bindir)" \
	 am_pkglibexecdir="$(pkglibexecdir)" \
	 am_pkgdatadir="$(pkgdatadir)" \
	 am_VPATH="$(VPATH)" \
	 am_check=1 \
	 TIMEOUT_SAN_MULTIPLIER=$(TIMEOUT_SAN_MULTIPLIER) \
	 AM_TESTS_FD_STDERR=$(AM_TESTS_FD_STDERR)
RUNTEST_SH ?= $(abs_top_builddir)/sh
LOG_COMPILER=	$(run_env) $(RUNTEST_SH) $(srcdir)/runtest.sh

.PHONY: prep
prep:
	@echo "Prepping test jail"
	@$(LOG_COMPILER) $(srcdir)/prep.sh
#TEST_EXTENSIONS=.sh
#SH_LOG_COMPILER=$(run_env) $(SHELL) runtest.sh

SH ?= @BUILD_SH@
