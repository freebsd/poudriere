MOSTLYCLEANFILES=
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log.truss)
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log)
MOSTLYCLEANFILES+=	$(TEST_LOGS:.log=*.log.lock)
MOSTLYCLEANFILES+=	prep.sh.trs prep.sh.log

EXTRA_DIST= $(TESTS) \
	    $(JAIL_TESTS) \
	    common.bulk.sh \
	    common.locked_mkdir.sh \
	    common.sh \
	    prep.sh \
	    runtest.sh

XFAIL_TESTS= \
	tmpdir_leftover.sh

TESTS=\
	builtins.sh \
	builtins-rm.sh \
	cache.sh \
	calculate_duration.sh \
	clonefs_status.sh \
	command_not_found.sh \
	createfs.sh \
	critical_section_inherit.sh \
	dirempty.sh \
	dirempty_unreadable.sh \
	display.sh \
	do_clone.sh \
	encode_args.sh \
	err_exit_handler.sh \
	for_each_build.sh \
	get_data_dir.sh \
	getpid.sh \
	getvar.sh \
	gsub.sh \
	gsub_all.sh \
	globmatch.sh \
	hash_basic.sh \
	is_mount_name.sh \
	is_mount_name_nullfs.sh \
	list.sh \
	jobctl_notty.sh \
	sh_vfork.sh \
	locks.sh \
	locks_critical_section.sh \
	locks_critical_section_nested.sh \
	locks_exit_handler.sh \
	locked_mkdir.sh \
	locked_mkdir_waiters.sh \
	locked_mkdir_waiters_kill.sh \
	locked_mkdir_waiters_all_lose.sh \
	make_test_dir.sh \
	mapfile.sh \
	mount_table.sh \
	mounts_under.sh \
	nohang.sh \
	pkg_version.sh \
	port_var_fetch.sh \
	prefix_output.sh \
	read_blocking.sh \
	read_file.sh \
	relpath.sh \
	relpath_common.sh \
	rm_rf_below.sh \
	shash_basic.sh \
	skip_unless_root.sh \
	stop_builders_pids.sh \
	stripansi.sh \
	test_contexts.sh \
	test_contexts_expand.sh \
	timespec.sh \
	timestamp.sh \
	tmpdir_leftover.sh \
	tmpdir_unusable.sh \
	trap_save.sh \
	umountfs.sh \
	write_atomic.sh \
	$(JAIL_TESTS)

JAIL_TESTS= \
	bulk-build-portbuild-user-jail-only.sh \
	bulk-build-quick-crashed-builder-err.sh \
	bulk-build-quick-crashed-builder-kill.sh \
	bulk-build-quick-crashed-hook.sh \
	bulk-build-quick-jail-stop-plugin.sh \
	bulk-build-self-immutable-base-nullfs.sh \
	bulk-build-self-immutable-base-schg.sh \
	bulk-build-self-immutable-base-yes.sh \
	bulk-flavor-FLAVORS-misordered.sh \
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
	leftover_jail_cleanup.sh \
	bulk-ignore-and-skipped.sh \
	bulk-ignore-dep-skipped.sh \
	bulk-ignore-listed-dep.sh \
	bulk-ignore-listed-skipped-dep.sh \
	bulk-ignore-listed.sh \
	bulk-jail-stop-unmounts.sh \
	bulk-no-overlay-specific.sh \
	bulk-overlay-all.sh \
	bulk-overlay-specific.sh \
	bulk-skipped-and-needed-dep.sh \
	bulk-stop-hook-fails.sh \
	bulk-subpackage-dependency-queue.sh \
	create-cleanup.sh \
	image-pool-exists.sh \
	image-whitespace.sh \
	image-workdir-fails.sh

# Depend bulk tests on jail setup
TESTS+=	prep.sh
$(JAIL_TESTS:.sh=.sh.log): prep.sh.log

run_env= env \
	 abs_top_builddir="$(abs_top_builddir)" \
	 abs_top_srcdir="$(abs_top_srcdir)" \
	 bindir="$(bindir)" \
	 pkglibexecdir="$(pkglibexecdir)" \
	 pkgdatadir="$(pkgdatadir)" \
	 VPATH="$(VPATH)" \
	 am_check=1
LOG_COMPILER=	$(run_env) $(SHELL) $(srcdir)/runtest.sh

.PHONY: prep
prep:
	@echo "Prepping test jail"
	@$(LOG_COMPILER) $(srcdir)/prep.sh
#TEST_EXTENSIONS=.sh
#SH_LOG_COMPILER=$(run_env) $(SHELL) runtest.sh

SH ?= @BUILD_SH@
