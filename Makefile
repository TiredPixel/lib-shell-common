SHELL := bash
.SHELLFLAGS := -Eeuo pipefail -O inherit_errexit -O failglob -c
# This repository is the library, so the upgrade moves no submodule.
UPGRADE_SUBMODULES =
UPGRADE_PIN_ARGS = Dockerfile .github/workflows/*.yml github/review.yml
# The README's examples and docker/upgrade's tests and fixtures, which keep
# their pins as written.
UPGRADE_PIN_SKIP = README.md test/docker/upgrade.test \
	test/fixtures/docker/upgrade/Dockerfile \
	test/fixtures/docker/upgrade/workflow.yml

build:
	docker/build-compose --profile test
format:
	docker compose --profile test run --rm --build -T tooling format
lint:
	docker compose --profile test run --rm --build -T tooling_test lint
test:
	docker compose --profile test run --rm --build -T tooling_test test $(TESTS)
.PHONY: build format lint test
include upgrade.mk
