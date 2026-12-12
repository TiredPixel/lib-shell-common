SHELL := bash
.SHELLFLAGS := -Eeuo pipefail -O inherit_errexit -O failglob -c
# This repository is the library, so the upgrade moves no submodule.
UPGRADE_SUBMODULES =
UPGRADE_PIN_ARGS = Dockerfile .github/workflows/*.yml github/review.yml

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
