SHELL := bash
.SHELLFLAGS := -Eeuo pipefail -O inherit_errexit -O failglob -c

build:
	docker/build-compose --profile test
format:
	docker compose --profile test run --rm --build -T tooling format
lint:
	docker compose --profile test run --rm --build -T tooling_test lint
test:
	docker compose --profile test run --rm --build -T tooling_test test $(TESTS)
# A clean tree first, since upgrade-post commits every tracked change. The mark
# lets upgrade-post commit, and upgrade-discard remove untracked files, only
# once an upgrade has begun.
upgrade-pre:
	test -z "$$(git status --porcelain)"
	github/workflows-pending
	mkdir -p tmp && touch tmp/upgrading
	docker/upgrade Dockerfile .github/workflows/*.yml github/review.yml
# One step at a time even under -j, since each needs the one before it done.
upgrade:
	$(MAKE) upgrade-pre
	$(MAKE) upgrade-post
upgrade-post:
	$(MAKE) upgrade-check
	$(MAKE) build
	$(MAKE) format
	$(MAKE) test
	$(MAKE) upgrade-commit
# Refuses, listing it, an untracked file docker/upgrade does not write, such as
# a credential.
upgrade-check:
	test -e tmp/upgrading
	! git ls-files -o --exclude-standard -- Dockerfile.lock .github/workflows.new \
		| grep -Ev -e '^Dockerfile\.lock/[^/]+/(package(-lock)?\.json|requirements\.txt)$$' \
		-e '^\.github/workflows\.new/[^/.][^/]*\.ya?ml$$'
upgrade-commit:
	git add -A -- Dockerfile.lock $(wildcard .github/workflows.new)
	git diff --quiet HEAD || git commit -a -m 'Upgrade pins'
	rm tmp/upgrading
upgrade-discard:
	git reset --hard
	test ! -e tmp/upgrading || git clean -fd -- Dockerfile.lock .github/workflows.new
	rm -f tmp/upgrading
# On the host rather than in the image, since it asks on the terminal and
# pushes.
workflows-approve:
	github/workflows-approve
.PHONY: build format lint test upgrade-pre upgrade upgrade-post \
	upgrade-check upgrade-commit upgrade-discard workflows-approve
