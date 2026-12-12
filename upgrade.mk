# The upgrade targets, which a repository's Makefile includes after its first
# target, so that stays the default goal, as the README's "Upgrading the
# library" sets out. Each step runs in a make of its own, so a step after
# upgrade-pre reads the library upgrade-pre moved. The settings, read as each
# recipe runs: UPGRADE_SUBMODULES, the submodules checked out and moved, the
# library by default, or none, which leaves out each git submodule line, since
# given no path it acts on every submodule; UPGRADE_HOLD, those of them held
# back; UPGRADE_PIN_ARGS, the files docker/upgrade re-pins, or none, which
# leaves out the re-pinning, since given none it re-pins ./Dockerfile;
# UPGRADE_STEPS, the repository's own targets, run in turn after the re-pinning.
SHELL_COMMON := $(patsubst %/,%,$(dir $(lastword $(MAKEFILE_LIST))))
UPGRADE_SUBMODULES ?= $(SHELL_COMMON)
UPGRADE_PIN_ARGS ?= Dockerfile $(wildcard .github/workflows/*.yml .github/workflows/*.yaml)
upgrade_move = $(filter-out $(UPGRADE_HOLD),$(UPGRADE_SUBMODULES))

# One step at a time even under -j, since each needs the one before it done. A
# repository sweeping the projects .projects lists re-pins after the sweep,
# since project/upgrade-pull pulls the repository and would refuse a change to a
# file the re-pinning wrote.
upgrade:
	$(MAKE) upgrade-pre
	$(if $(wildcard .projects),$(MAKE) projects-upgrade)
	$(MAKE) upgrade-pin
	for step in $(UPGRADE_STEPS); do $(MAKE) "$$step" || exit; done
	$(MAKE) upgrade-post
# A clean index and tree first, since upgrade-commit commits every tracked
# change, and a clean library, since the upgrade runs it. Moved submodules are
# passed over, save in a repository sweeping projects, since a sweep from one
# holding this repository moves them first; git diff --cached still catches a
# staged pointer, which --ignore-submodules=all hides. The mark lets
# upgrade-post run only once an upgrade has begun.
upgrade-pre:
	git diff --cached --quiet && test -z "$$(git status --porcelain --untracked-files=normal $(if $(wildcard .projects),,--ignore-submodules=all))"
	$(if $(UPGRADE_SUBMODULES),git submodule sync $(UPGRADE_SUBMODULES) && git submodule update --init --checkout --recursive $(UPGRADE_SUBMODULES))
	test -z "$$(git -C $(SHELL_COMMON) status --porcelain --untracked-files=normal)"
	mkdir -p tmp && touch tmp/upgrading
	$(if $(upgrade_move),$(SHELL_COMMON)/project/submodule-upgrade $(upgrade_move))
upgrade-pin:
	$(if $(UPGRADE_PIN_ARGS),$(SHELL_COMMON)/docker/upgrade $(UPGRADE_PIN_ARGS))
upgrade-post:
	test -e tmp/upgrading
	$(MAKE) build
	$(MAKE) format
	$(MAKE) test
	$(MAKE) upgrade-commit
# Every tracked change, the format pass's and each file marked with git add -N
# included, but no other untracked file, nor the pointer of a project .projects
# lists, which a release commits.
upgrade-commit:
	git add -u -- . $(addprefix :!,$(if $(wildcard .projects),$(shell cat .projects)))
	git diff --cached --quiet || git commit -m 'Upgrade pins'
	rm tmp/upgrading
# git reset --hard also removes each file marked with git add -N that HEAD
# lacks.
upgrade-discard:
	git reset --hard
	$(if $(UPGRADE_SUBMODULES),git submodule update --checkout --recursive $(UPGRADE_SUBMODULES))
	rm -f tmp/upgrading
.PHONY: upgrade upgrade-pre upgrade-pin upgrade-post upgrade-commit upgrade-discard
