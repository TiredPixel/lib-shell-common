# The upgrade targets, as the README's "Upgrading the Library" sets out. A
# repository's Makefile includes this file after the Makefile's own first
# target, so that target stays the default goal. upgrade runs each step in a
# separate make, and each make reads the make files afresh. upgrade itself runs
# upgrade-pre, then hands the rest to upgrade-rest, a make that likewise reads
# them afresh. Where upgrade-pre moves the library, the steps after it, and
# which steps run, then follow the make files of the library's new commit.
#
# Each setting is read only as a recipe runs, so a Makefile may set it before or
# after the include. UPGRADE_SUBMODULES names the submodules upgrade-pre checks
# out and moves, the library by default. upgrade-pre checks out but does not
# move those UPGRADE_HOLD also names. Where UPGRADE_SUBMODULES is empty,
# upgrade-pre and upgrade-discard skip project/submodule-update, which refuses
# to run given no path. UPGRADE_PIN_ARGS names the files upgrade-pin re-pins
# with docker/upgrade. Where it is empty, upgrade-pin skips docker/upgrade,
# since docker/upgrade given no file would re-pin ./Dockerfile. Otherwise
# upgrade-pin first refuses each tracked file holding a # TRACK line that
# neither UPGRADE_PIN_ARGS nor UPGRADE_PIN_SKIP names, so no file's pins freeze
# unseen; UPGRADE_PIN_SKIP names those left as they are. UPGRADE_STEPS
# names the targets run in turn after upgrade-pin: the repository's own, and
# upgrade-workflows-propose where the repository opts in. UPGRADE_MESSAGE is the
# message upgrade-commit commits with, Upgrade pins by default. UPGRADE_PROJECTS
# turns the sweep on or off: by default it names every project a .projects file
# lists, and upgrade runs projects-upgrade, upgrade-pre refuses a submodule
# checked out at a commit other than the one recorded, and upgrade-commit leaves
# the projects' pointers out. Where it is empty, none of the three applies,
# since the refusal and the exclusion guard only the sweep. Each of the three
# refuses any other value, since the sweep moves every listed project, so a
# subset would commit a swept project's pointer before its own commits merge.
#
# SHELL_COMMON is the library's path, taken from where this file was included:
# lib/shell-common in a repository, . in the library itself.
SHELL_COMMON := $(patsubst %/,%,$(dir $(lastword $(MAKEFILE_LIST))))
# make takes the first target it reads as its default goal, so an include before
# the Makefile's first target would have a bare make run upgrade, or, after the
# README's rule checking the library out, take upgrade.mk as up to date and
# build nothing. The include must come after a target, which is the default goal
# by then, or after .DEFAULT_GOAL is set.
$(if $(filter-out $(lastword $(MAKEFILE_LIST)),$(.DEFAULT_GOAL)),,$(error Included before the Makefile's first target, which make takes as its default goal; place the include after that target))
UPGRADE_SUBMODULES ?= $(SHELL_COMMON)
UPGRADE_PIN_ARGS ?= Dockerfile $(wildcard .github/workflows/*.yml .github/workflows/*.yaml)
UPGRADE_MESSAGE ?= Upgrade pins
upgrade_listed = $(strip $(if $(wildcard .projects),$(shell cat .projects)))
UPGRADE_PROJECTS ?= $(upgrade_listed)
# upgrade_projects is UPGRADE_PROJECTS once checked to be empty or to name the
# projects upgrade_listed names, in any order: the two sorted are the same
# string, as two strings are where each contains the other.
upgrade_projects = $(if $(strip $(UPGRADE_PROJECTS)),$(if $(and $(findstring $(sort $(UPGRADE_PROJECTS)),$(sort $(upgrade_listed))),$(findstring $(sort $(upgrade_listed)),$(sort $(UPGRADE_PROJECTS)))),$(UPGRADE_PROJECTS),$(error UPGRADE_PROJECTS must be empty or every project .projects lists)))
# upgrade_move is each UPGRADE_SUBMODULES word UPGRADE_HOLD does not name,
# compared with any leading ./ or trailing / dropped, as git takes it, since
# upgrade-pre takes a hold only as git spells the path.
upgrade_move = $(foreach s,$(UPGRADE_SUBMODULES),$(if $(filter $(UPGRADE_HOLD),$(patsubst ./%,%,$(patsubst %/,%,$(s)))),,$(s)))
# upgrade_message carries UPGRADE_MESSAGE to upgrade-commit's git commit through
# the environment, so quotes and line breaks reach git as they are. It is
# exported under its own name since an exported UPGRADE_MESSAGE would reach the
# make of each project a sweep upgrades, overriding the default there.
export upgrade_message = $(UPGRADE_MESSAGE)
# upgrade_hold carries UPGRADE_HOLD to project/upgrade-pull through the
# environment, so that it refuses a projects-upgrade recipe giving no --hold for
# a hold, which would move the held submodule. It is lowercase for the reason
# upgrade_message is, and each project's make sets its own from its upgrade.mk.
export upgrade_hold = $(UPGRADE_HOLD)
# upgrade_pin_unnamed fails, naming each, where a file git tracks outside any
# submodule holds a # TRACK line and neither UPGRADE_PIN_ARGS nor
# UPGRADE_PIN_SKIP names it, each word compared with any leading ./ dropped.
# --no-recurse-submodules keeps git grep out of submodules where the user sets
# submodule.recurse. It is a variable of its own since its text holds commas,
# which $(if) would split.
upgrade_pin_unnamed = { t=$$(git -c core.quotePath=false grep --no-recurse-submodules -lE '^\# TRACK ') || [ $$? -eq 1 ]; } && printf '%s\n' "$$t" | { r=0; while IFS= read -r f; do [ -n "$$f" ] || continue; for p in $(UPGRADE_PIN_ARGS) $(UPGRADE_PIN_SKIP); do [ "$$f" != "$${p\#./}" ] || continue 2; done; echo "upgrade-pin: $$f: holds a \# TRACK line UPGRADE_PIN_ARGS does not name; name it there, or in UPGRADE_PIN_SKIP to leave its pins as they are" >&2; r=1; done; exit $$r; }

# One step at a time even under -j, since each needs the one before it done.
# make expands a recipe from the make files as it read them, before upgrade-pre
# moves anything, so upgrade-rest, a make of its own, chooses and runs the steps
# after upgrade-pre: where upgrade-pre moves the library, or another submodule
# whose make files the Makefile includes, UPGRADE_STEPS and the rest then come
# from the new commit. The make leaving a library runs that library's upgrade
# recipe, so each later commit keeps upgrade-rest. A repository that sweeps
# projects, where UPGRADE_PROJECTS names any, runs projects-upgrade before
# upgrade-pin, since project/upgrade-pull pulls the repository and would refuse
# a change to a file the re-pinning wrote.
upgrade:
	$(MAKE) upgrade-pre
	$(MAKE) upgrade-rest
upgrade-rest:
	$(if $(upgrade_projects),$(MAKE) projects-upgrade)
	$(MAKE) upgrade-pin
	for step in $(UPGRADE_STEPS); do $(MAKE) "$$step" || exit; done
	$(MAKE) upgrade-post
# A clean index and tree first, since upgrade-commit commits every tracked
# change, and a clean library, since the upgrade runs it. git diff --cached
# refuses any staged change. Its --ignore-submodules=none overrides any ignore
# setting in .gitmodules or the user's configuration, which would otherwise hide
# a staged change to a submodule's recorded commit. The git status test refuses
# any other change, untracked files included. The including repository may be a
# project that another repository lists in its .projects file. That other
# repository's sweep moves each project's submodules, then runs make upgrade in
# each project. So, where UPGRADE_PROJECTS is empty, --ignore-submodules=all
# makes the git status test pass over a submodule checked out at a commit other
# than the one the repository records. A repository that sweeps projects refuses
# such a submodule instead, through --ignore-submodules=none, which likewise
# overrides any ignore setting. --ignore-submodules=all also hides from git
# status a staged change to a submodule's recorded commit, but git diff --cached
# still refuses that change. git submodule foreach then runs both tests in each
# submodule, at any depth, since the upgrade builds and tests a submodule's
# changes but commits only the commit the repository records. There,
# --ignore-submodules=dirty refuses a submodule each holds checked out at a
# commit other than the one it records, which no commit of the repository's can
# record, and passes over the submodule's own files, which foreach tests in
# turn. Inside each submodule UPGRADE_SUBMODULES names, with or without a
# leading ./ or trailing / as git takes it, --ignore-submodules=all passes over
# that commit instead, since project/submodule-update then checks each submodule
# there out at the commit its parent records. Both --ignore-submodules options
# there likewise override any ignore setting. The tests refuse a held
# submodule's work in progress too, and the directory a nested submodule leaves
# behind once its parent moves to a commit that drops it, until it is deleted by
# hand. Each UPGRADE_HOLD word must then name a checked-out submodule's root
# exactly, from the top, as project/upgrade-pull's --hold must, so a mistyped
# one holds nothing back unseen. The file lib-shell-common/upgrading, created in
# Git's directory for the worktree once the checks pass, lets upgrade-post run
# only once an upgrade has begun. Kept there, it marks this worktree's upgrade
# alone and needs no ignore rule, and its directory, named for the library,
# keeps it apart from Git's own files.
upgrade-pre:
	git diff --cached --quiet --ignore-submodules=none && test -z "$$(git status --porcelain --untracked-files=normal $(if $(upgrade_projects),--ignore-submodules=none,--ignore-submodules=all))" && UPGRADE_SUBMODULES='$(UPGRADE_SUBMODULES)' git submodule foreach -q --recursive 'i=dirty; for s in $$UPGRADE_SUBMODULES; do s=$${s#./}; case $$displaypath/ in "$${s%/}"/*) i=all ;; esac; done; git diff --cached --quiet --ignore-submodules=none && test -z "$$(git status --porcelain --untracked-files=normal --ignore-submodules=$$i)"'
	$(if $(UPGRADE_SUBMODULES),$(SHELL_COMMON)/project/submodule-update $(UPGRADE_SUBMODULES))
	test -z "$$(git -C $(SHELL_COMMON) status --porcelain --untracked-files=normal)"
	t=$$(git rev-parse --show-toplevel) && for p in $(UPGRADE_HOLD); do if [ "$$(git -C "$$t/$$p" rev-parse --show-toplevel)" != "$$t/$$p" ] || [ -z "$$(git -C "$$t/$$p" rev-parse --show-superproject-working-tree)" ]; then echo "upgrade-pre: $$p: not a checked-out submodule" >&2; exit 1; fi; done && m=$$(git rev-parse --git-path lib-shell-common/upgrading) && mkdir -p "$${m%/*}" && touch "$$m"
	$(if $(upgrade_move),$(SHELL_COMMON)/project/submodule-upgrade $(upgrade_move))
upgrade-pin:
	$(if $(UPGRADE_PIN_ARGS),$(upgrade_pin_unnamed))
	$(if $(UPGRADE_PIN_ARGS),$(SHELL_COMMON)/docker/upgrade $(UPGRADE_PIN_ARGS))
# Opt-in, named in UPGRADE_STEPS, last so it takes each step's changes: moves
# each change to a workflow in .github/workflows/ into a proposal in
# .github/workflows.new/, put in the index so upgrade-commit commits it.
upgrade-workflows-propose:
	$(SHELL_COMMON)/github/workflows-propose
# upgrade-pre at the library's earlier commits marked an upgrade begun with
# tmp/upgrading, or with upgrading at the top of Git's directory, which an
# upgrade moving the library from such a commit leaves, so upgrade-post moves
# either mark to its place first. It then refuses a build, format, or test
# target that is not phony where a path of that name is at the root, since make
# would take the target as up to date and the upgrade would commit unbuilt or
# untested. make tells which targets are phony only in its database, printed
# with -p, here for a goal of no recipe given with --eval, so that -q runs no
# recipe, not even one calling $(MAKE).
upgrade-post:
	m=$$(git rev-parse --git-path lib-shell-common/upgrading) && for o in tmp/upgrading "$$(git rev-parse --git-path upgrading)"; do if [ -e "$$o" ]; then mkdir -p "$${m%/*}" && mv "$$o" "$$m" || exit; fi; done && test -e "$$m" && d=$$($(MAKE) -pq --eval=.upgrade-phony: .upgrade-phony) && p=$$(printf '%s\n' "$$d" | sed -n 's/^\.PHONY: //p') && for t in build format test; do if [ -e "$$t" ]; then case " $$p " in *" $$t "*) ;; *) echo "upgrade-post: $$t: a path of that name is at the root and the target is not phony, so make would take it as up to date; add $$t to .PHONY" >&2; exit 1 ;; esac; fi; done
	$(MAKE) build
	$(MAKE) format
	$(MAKE) test
	$(MAKE) upgrade-commit
# Commits every change to a tracked file, those make format made included, and
# each new file marked intent-to-add with git add -N, but no other untracked
# file. upgrade-commit does not stage the change to the recorded submodule
# commit of each project UPGRADE_PROJECTS names, which is committed once the
# project's own commits have merged, at the commit they merged as. It first
# refuses, naming each, an untracked file the ignore rules do not exclude, since
# upgrade-pre refused any such file, so the upgrade wrote it, and the commit
# would leave it out.
upgrade-commit:
	u=$$(git -c core.quotePath=false ls-files --others --exclude-standard) && printf '%s\n' "$$u" | { r=0; while IFS= read -r f; do [ -n "$$f" ] || continue; echo "upgrade-commit: $$f: untracked; put it in the index with git update-index --add --cacheinfo \"100644,\$$(git hash-object -w --stdin </dev/null),$$f\" as a step creating it does first, or delete it" >&2; r=1; done; exit $$r; }
	git add -u -- . $(addprefix :!,$(upgrade_projects))
	git diff --cached --quiet || git commit -m "$$upgrade_message"
	rm "$$(git rev-parse --git-path lib-shell-common/upgrading)"
# git reset --hard discards every change to a tracked file and removes each new
# file marked intent-to-add with git add -N; an unmarked untracked file stays.
# Each submodule UPGRADE_SUBMODULES names, and each inside it, then returns to
# the commit its parent records. Each mark of an upgrade begun, the earlier
# commits' included, goes too.
upgrade-discard:
	git reset --hard
	$(if $(UPGRADE_SUBMODULES),$(SHELL_COMMON)/project/submodule-update $(UPGRADE_SUBMODULES))
	rm -f tmp/upgrading "$$(git rev-parse --git-path upgrading)" "$$(git rev-parse --git-path lib-shell-common/upgrading)"
.PHONY: upgrade upgrade-rest upgrade-pre upgrade-pin upgrade-workflows-propose \
	upgrade-post upgrade-commit upgrade-discard
