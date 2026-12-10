# lib-shell-common

Shell scripts a repository takes as a submodule to pin and upgrade its Dockerfile and workflows, lint, format and test its files, build and push its images, approve proposed workflows, gate merges on reviews, work across and release several projects together, check its Ansible, install Helm charts, and plan and apply its Terraform. The sections up to and including *Planning and applying Terraform* are for such a repository; *Working on this repository* covers working on this one.

## Adding the library to a repository

Bash 4.4 or newer, for `inherit_errexit`, first on `PATH`; `testing/run`, which `runner/test` runs, needs 5.1 or newer, for `wait -p` (Bash's NEWS, read 2026-12-10).

The scripts also run these, which a repository needs wherever it runs them:

- `docker/`: git, and the docker CLI with BuildKit and Compose v2; `docker/upgrade` also runs `curl` and `sha256sum`, and for a `# TRACK LOCK` line `jq` and a container of the image the lock resolves in, with network
- `github/`: git; `gh` and `jq` for `github/review-gate`; `base64` and `tr` for `github/tags-fetch`; git-lfs for `github/lfs-pointers`
- `lint/`: `diff`, and the tool it is given, for `lint/form-diff`; kubeconform for `lint/kubernetes`
- `project/`: git and `make`; the docker CLI with Compose v2 for `project/start` and `project/stop`, with a Compose whose `up` takes `--pull`, `--wait` and `--wait-timeout`, and whose `pull` takes `--ignore-buildable`, for `project/start`
- `runner/`: for each pass a repository's settings define, its tools: ShellCheck and shfmt, hadolint and dockerfmt, Compose, checkmake, yq and yamllint, actionlint, kubeconform, jq, taplo, mdformat, dotenv-linter, ruff, semistandard, Prettier and ansible-lint
- `testing/` and `shell/`: Bash alone, 5.1 or newer for `testing/run`
- `ansible/`: ansible-lint, and `jq` for `ansible/inventory-ssh-known-hosts`
- `helm/`: Helm 4 and kubectl
- `terraform/`: Terraform

The scripts assume POSIX utilities, and these forms beyond POSIX, some of them GNU's alone: `readlink -f`, `sort -V` and `sort -z`, `diff --label`, and `find`'s `-mindepth` and `-maxdepth`; and GNU's `nproc` and `truncate`. `docker/upgrade`, `github/workflows-pending`, `project/submodule-upgrade`, which `make upgrade-pre` runs, and `project/submodule-init` use none of them, so they run on macOS too.

`make upgrade-pre` runs on the host rather than in an image: `docker/upgrade` drives the Docker daemon, which a container would reach only through its socket, and the upgrade reads and writes the checkout's git state, which a repository's `.dockerignore` keeps out of its images.

A repository takes this one as a submodule at `lib/shell-common`:

```sh
git submodule add https://github.com/TiredPixel/lib-shell-common.git lib/shell-common
```

It calls the scripts by path from its root, such as `lib/shell-common/docker/build-compose --profile test` in its `make build`.

It links its runners to `runner/`, and its `make lint` runs `bin/lint` in its image, with `bin/` on the image's `PATH` (*Linting and formatting a repository*):

```sh
ln -s ../lib/shell-common/runner/format bin/format
ln -s ../lib/shell-common/runner/lint bin/lint
ln -s ../lib/shell-common/runner/test bin/test
```

```make
lint:
	docker compose --profile test run --rm --build -T tooling_test lint
```

## Linting and formatting a repository

`bin/lint` checks and writes nothing, and `bin/format` rewrites the same files with each tool's safe fixes. Both run from the repository's root, in its image, and read `bin/settings`, which the repository writes for itself and which is sourced after the library's defaults, so whatever it defines wins.

Each pass reads a set, a function in `bin/settings` printing NUL-separated paths. A set that is defined turns its pass on, and one left undefined leaves it off; a set that fails, or prints nothing, fails the run. The sets, and what their passes run:

- `shell_files`: ShellCheck and shfmt
- `envrc_files`: ShellCheck and shfmt on direnv files, read as bash
- `docker_files`: dockerfmt and hadolint
- `compose_files`: `docker-compose --profile '*' config -q` on each file alone, in `bin/lint` only
- `make_files`: checkmake, in `bin/lint` only
- `yaml_files`: yq with keys sorted, and yamllint
- `yaml_unsorted_files`: yq with keys in their own order, and yamllint
- `yaml_lint_files`: yamllint alone
- `workflow_files`: always on, `.github/workflows.new/` and `.github/workflows/` by default: yq with keys sorted, yamllint and actionlint; it may be empty, which runs none of them
- `kube_files`: `lint/kubernetes`, in `bin/lint` only
- `json_files` and `json_ordered_files`: jq, with keys sorted or in their own order
- `toml_files`: taplo
- `md_files`: mdformat
- `dotenv_files`: dotenv-linter
- `python_files`: ruff
- `js_files`: semistandard
- `css_files` and `html_files`: Prettier
- `ansible_files`: `ansible/test` and `ansible/format`; this set may print nothing, which gives ansible-lint no path, so it reads the whole tree

`files_sorted ARG...` prints what `find ARG...` finds, sorted, and `files_shebang LANG [--recursive] DIR...` prints each file in each `DIR` whose first line is a `LANG` shebang, or for bash a `# shellcheck shell=bash` directive, failing where a `DIR` holds none, so a set can name scripts that carry no suffix.

A hook is a function `bin/settings` may define: `lint_extra` and `format_extra` run after the passes, for passes of the repository's own.

The tools' arguments are variables `bin/settings` may set again: `shfmt_args`, `dockerfmt_args`, `jq_args`, `yq_args`, `yamllint_args`, `compose_cmd` and `ansible_env`, each set at the top of `runner/core`. Any function `runner/core` defines may be defined again too; a `workflow_files` of the repository's own extends the default by calling `workflow_files_found`.

`check NAME COMMAND...` runs a command as the pass `NAME`: a failure is recorded and the run goes on, so every pass reports, and the run ends by naming each pass that failed and exiting 1. A hook runs its commands through it:

```sh
lint_extra() {
    check links bin/links
}
```

`bin/format` writes to the tree through the mounts of the Compose service it runs in; what it writes anywhere else stays in the container's copy. The service mounts each directory and top-level file the format passes write, and `user: ${DC_BIND_USER:-}` lets rootless Docker write them as the host user:

```yaml
services:
  tooling:
    user: ${DC_BIND_USER:-}
    volumes:
      - ./Dockerfile:/home/x/r/Dockerfile
      - ./bin:/home/x/r/bin
      - ./src:/home/x/r/src
```

```make
format:
	docker compose run --rm --build -T tooling format
```

`bin/test [test/PATH.test...]` runs `bin/lint`, unless tests are named, then the tests through `testing/run`, as many at a time as there are CPUs, or as `PYTEST_XDIST_AUTO_NUM_WORKERS` gives. A test is an executable `test/PATH.test` that sources `testing/harness`, which gives it the scratch directory `$test_tmp` and the functions `test_check`, `test_usage`, `test_stub`, `test_calls`, `test_fail` and `test_finish`, each described where it is defined.

## Upgrading the library

A repository's `Makefile` moves its submodules and re-pins its own `Dockerfile` and workflows in `upgrade-pre`, runs any steps of its own, such as `upgrade-providers`, then builds, formats and tests in `upgrade-post` and commits the result as `Upgrade pins`; it never pushes:

```make
UPGRADE_SUBMODULES = lib/shell-common

# A clean tree first, since upgrade-post commits every tracked change. The mark
# lets upgrade-post commit, and upgrade-discard remove untracked files, only
# once an upgrade has begun.
upgrade-pre:
	test -z "$$(git status --porcelain --ignore-submodules=all)"
	git submodule sync $(UPGRADE_SUBMODULES) && git submodule update --init --checkout --recursive $(UPGRADE_SUBMODULES)
	lib/shell-common/github/workflows-pending
	mkdir -p tmp && touch tmp/upgrading
	lib/shell-common/project/submodule-upgrade $(UPGRADE_SUBMODULES)
	lib/shell-common/docker/upgrade Dockerfile .github/workflows/*.yml
upgrade-providers:
	lib/shell-common/terraform/upgrade linux_amd64 darwin_arm64
# One step at a time even under -j, since each needs the one before it done.
upgrade:
	$(MAKE) upgrade-pre
	$(MAKE) upgrade-providers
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
	git submodule update --checkout --recursive $(UPGRADE_SUBMODULES)
	test ! -e tmp/upgrading || git clean -fd -- Dockerfile.lock .github/workflows.new
	rm -f tmp/upgrading
```

`upgrade-pre` refuses a tree with changes, untracked files included, and a pending workflow proposal (*Approving workflows*). It passes over submodules, since a sweep from a repository holding this one moves them first (*Working across projects*). It marks the upgrade begun in `tmp/upgrading`, which the repository's `.gitignore` keeps out by naming `/tmp/`. The `git submodule` line checks each submodule out at the URL `.gitmodules` names, so a fresh clone has the library to run. `project/submodule-upgrade` moves each submodule, fast-forward only, to the head of its origin's default branch, and `docker/upgrade` re-pins the files named (*Pinning versions*).

A repository with no lock drops `Dockerfile.lock` from the `git add` line, since `git add` refuses a path matching nothing, and a step of the repository's own that writes a new file adds it in its own recipe.

Where a step of the repository's own stops, fix it, then rerun it and each step after it, then finish. Where the build or tests fail, fix them, then finish. To finish:

```sh
make upgrade-post
```

To abandon the upgrade instead, which discards every change to a tracked file, returns each submodule to the commit the tree records and removes what `docker/upgrade` wrote:

```sh
make upgrade-discard
```

An upgrade re-pins the workflows a repository already has and adds none, so it never adds or refreshes the review gate's workflow: a repository copies `github/review.yml` when it adopts the gate (*Setting a repository up*), and again whenever the template changes other than in its two `# TRACK USES` pins.

A repository that also sweeps projects orders these steps differently (*Working across projects*).

### Keeping a repository's own files in step

An upgrade never edits these files, so a repository brings them into line by hand at its next upgrade:

- the `Makefile`'s upgrade targets, as *Upgrading the library* gives them
- `.dockerignore`, without which an image's `COPY . .` can take an untracked nested dot path such as `src/.netrc`, holds:
  - `**/.*` in place of both `/.*` and `**/.git`, so a dot path is kept out at every depth, a nested repository's `.git` with it
  - `/.github/**/.*` after any `!/.github`, since letting `.github` in lets in all it holds
  - `/lib/shell-common/**/.*` after the last rule letting in a path from `lib/shell-common`, for the same reason, and not `/lib/**/.*`, which would also cancel a rule naming a file of another submodule, such as `!/lib/design-tools/.shellcheckrc`
  - each tracked nested dot file its image needs, let back in by name after `**/.*`, such as a Terraform repository's `!/*/.envrc.example` and `!/*/.terraform.lock.hcl`
- `.hadolint.yaml` ignores neither DL3013 nor DL3016 (*Locking Python and npm tools*)
- a `# TRACK LOCK` line in a file with more than one `# TRACK FROM` names its image with `from=` (*Locking Python and npm tools*)
- `.github/workflows/review.yml`, in a repository with the review gate, is the template `github/review.yml` apart from its two pins

To confirm that no tracked file left the build context, run this from the root before and after changing `.dockerignore`. It prints each tracked file the context leaves out, and the two lists must match:

```sh
mkdir -p tmp
printf 'FROM scratch\nCOPY . /\n' | docker build -q -f - -o - . | tar -t |
    sed 's|/$||' | LC_ALL=C sort -u >tmp/context
git ls-files | LC_ALL=C sort | LC_ALL=C comm -23 - tmp/context
```

## Pinning versions

`docker/upgrade [FILE...]` re-pins each `# TRACK` comment line of each file named, `Dockerfile` by default, and rewrites the file where a pin moved: in place, except a workflow in `.github/workflows/`, which is proposed whole as `.github/workflows.new/NAME` (*Approving workflows*), the run failing where that proposal is already pending. `--workflows` before the files changes nothing. A file named, or its `FILE.lock`, that is a symbolic link fails the run. A `# TRACK` line not of these forms, or a comment such as `# track from` that reads as a mistyped one, fails the run, as does one that finds nothing, matches no line or tracks what another already does:

- `# TRACK FROM IMAGE:TAG`: each `FROM IMAGE`, in any case, with or without options such as `--platform` before it, takes `IMAGE@DIGEST`, the digest `docker pull IMAGE:TAG` gives now; any other `FROM` of `IMAGE`, such as one with no tag, and any `FROM` continued over lines fail the run
- `# TRACK ARG VAR github:OWNER/REPO`: `ARG VAR=` takes the tag of the repository's latest GitHub release, its leading `v` dropped
- `# TRACK ARG VAR sha256:URL`: `ARG VAR=` takes the SHA-256 of what `URL` serves
- `# TRACK ARG VAR sha256:URL SUMS`: `ARG VAR=` takes the hash the checksums file at `SUMS` gives for the file `URL` names, in `sha256sum`'s form or BSD's
- `# TRACK USES OWNER/REPO@REF`: each `uses:` of that repository's action, or of an action or reusable workflow in it, `OWNER/REPO` in any case, takes the commit the tag `REF` names now or, where there is no such tag, the commit its branch `REF` holds, dropping any comment after it, which would go stale; any other line holding `uses:` that names `OWNER/REPO`, such as a quoted one, fails the run
- `# TRACK LOCK NAME [from=IMAGE:TAG] KIND:PACKAGE...`: the lock `NAME` (*Locking Python and npm tools*)

A `${VAR}` in a `# TRACK` line takes the value of `ARG VAR` in the file, after its own pin has moved it, so a `sha256:` pin keeps step with its version:

```dockerfile
# TRACK ARG ACTIONLINT_SHA256_ARM64 sha256:https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_arm64.tar.gz https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_checksums.txt
# TRACK ARG ACTIONLINT_VERSION github:rhysd/actionlint
```

A workflow, or an action of the repository's own, names each action it follows the same way:

```yaml
# TRACK USES actions/checkout@v7
```

## Locking Python and npm tools

A tool installed from PyPI or npm brings dependencies of its own, which a pin on the tool alone leaves to resolve afresh at every uncached build. A Dockerfile therefore installs such a tool from a hashed lock committed beside it, so a plain `docker build` installs exactly what the lock holds. hadolint's DL3013 and DL3016 refuse a `pip install` or `npm install` naming a package without its version; the installs below name none.

A `# TRACK LOCK` line names a lock and the packages it holds, each with its registry, `pypi` or `npm`, one registry to a line, a line mixing them failing the run:

```dockerfile
# TRACK FROM docker.io/library/debian:13
# TRACK LOCK js npm:semistandard npm:snazzy
# TRACK LOCK mdformat pypi:mdformat pypi:mdformat-frontmatter pypi:mdformat-gfm
```

At each upgrade, `docker/upgrade` rebuilds each lock whole from its `# TRACK LOCK` line into `FILE.lock/NAME/` beside the file, such as `Dockerfile.lock/mdformat/`. A Python lock is a `requirements.txt` holding every package pip would install from PyPI, wheels only, as `name==version` with the SHA-256 of every wheel PyPI lists for that version, so any architecture's wheel passes. An npm lock is a `package.json` depending on each package and the `package-lock.json` npm writes for it from registry.npmjs.org, with no install script run.

A lock resolves in a container of the image that will install it, with that image's own pip or npm, or one apt-get or dnf installs, an older pip lacking `--dry-run --report` upgraded first, so it sees the Python or Node the build will. Without `from=`, that is the image the file's one `# TRACK FROM` pins; with `from=IMAGE:TAG`, it is the image the line `# TRACK FROM IMAGE:TAG` pins:

```dockerfile
# TRACK FROM docker.io/library/node:24-slim
# TRACK FROM docker.io/library/python:3.13-slim
# TRACK LOCK js from=docker.io/library/node:24-slim npm:semistandard npm:snazzy
# TRACK LOCK mdformat from=docker.io/library/python:3.13-slim pypi:mdformat pypi:mdformat-gfm
```

npm resolves with `--engine-strict`, so a lock is refused where a package it holds declares `engines` the image's Node or npm do not meet, as `npm ci --engine-strict` would refuse it at the build; the package, or the whole lock, is then held back (*Holding a pin back*), or the image moved to a newer Node or npm.

`docker/upgrade` writes the first lock, as it moves every other pin, and the lock is committed with the `Dockerfile`:

```sh
lib/shell-common/docker/upgrade Dockerfile
```

The build reads the lock through a bind mount from the build context, so nothing of it lands in a layer. The mount's `source=` is the lock directory's path from the context's root, such as `docker/app.Dockerfile.lock` for `docker/app.Dockerfile` built from `.`, and the project's `.dockerignore` must let that directory in.

## Installing a locked Python tool

A locked Python tool takes two stages. The first downloads the locked wheels, each checked against its hash:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS wheels

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        python3-pip \
    && rm -rf /var/lib/apt/lists/*

RUN --mount=type=bind,source=Dockerfile.lock,target=/lock \
    python3 -m pip download --disable-pip-version-check --require-hashes \
        --no-deps --only-binary=:all: -d /wheels \
        -r /lock/mdformat/requirements.txt
```

The second installs from them into a venv with no network, so pip can take only the locked versions. Its `FROM` names the same image, which the one `# TRACK FROM` moves with the first:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS dev

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        python3-venv \
    && rm -rf /var/lib/apt/lists/*

RUN --network=none \
    --mount=type=bind,from=wheels,source=/wheels,target=/wheels \
    --mount=type=bind,source=Dockerfile.lock,target=/lock \
    python3 -m venv /opt/mdformat \
    && /opt/mdformat/bin/python -m pip install --disable-pip-version-check \
        --no-index --find-links=/wheels -r /lock/mdformat/requirements.txt \
    && ln -s /opt/mdformat/bin/mdformat /usr/local/bin/
```

Under `--no-index`, pip finds nothing but the wheels the first stage checked, so the install needs no `--require-hashes` of its own.

On Fedora, each `apt-get` install above takes the `dnf` form, `python3-pip` being its package name too, `python3` standing in for `python3-venv`, since Fedora's carries `venv`, and `npm` for the npm tool below:

```dockerfile
RUN dnf install -y --setopt=install_weak_deps=False --setopt='*.countme=0' \
        python3-pip \
    && dnf clean all
```

## Installing a locked npm tool

An npm tool installs with `npm ci`, the one npm command that installs a lock as given. The mount is read-only, so the lock files are linked into a directory of their own:

```dockerfile
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        npm \
    && rm -rf /var/lib/apt/lists/*

RUN --mount=type=bind,source=Dockerfile.lock,target=/lock \
    mkdir /opt/js \
    && ln -s /lock/js/package.json /lock/js/package-lock.json /opt/js/ \
    && npm ci --prefix /opt/js --engine-strict --ignore-scripts --no-audit \
        --no-fund --no-update-notifier

ENV PATH=/opt/js/node_modules/.bin:$PATH
```

`--engine-strict` makes npm refuse a package whose `engines` the image's Node or npm do not meet, which it otherwise installs with only a warning, so the build fails on one as `docker/upgrade` does in resolving the lock. `--no-update-notifier` keeps npm from asking the registry for a newer npm (*Turning off update checks and self-upgrades*).

## Turning off update checks and self-upgrades

An image built from these patterns supplies each tool at a pinned version with its automatic behaviours off: a check for a newer release reaches the network for nothing the build needs and, where the network is absent, fails quietly or with a traceback, and a self-upgrade moves a version no pin names. Where a pattern installs the tool or a script of this library runs it, the switch sits in that pattern or script; the other entries are for a repository that installs the tool itself, and nothing here enforces them. Each entry ends with the documentation or source it was read from:

- pipx: `PIPX_DISABLE_SHARED_LIBS_AUTO_UPGRADE=1` in the installing `RUN`, from pipx 1.13, or `--skip-maintenance` on each call, from 1.16, stops pipx upgrading its shared venv's pip from PyPI; Debian 13's 1.7.1 ignores the variable (pipx's `shared_libs.py` and changelog, read 2026-11-20).
- npm: `--no-update-notifier` on each command (*Installing a locked npm tool*), as `docker/upgrade` passes, or `npm_config_update_notifier=false` stops npm asking the registry for a newer npm (npm's `lib/cli/update-notifier.js` and *config* reference, read 2026-11-20).
- pip: `--disable-pip-version-check` on each call, as the patterns and `docker/upgrade` pass, or `PIP_DISABLE_PIP_VERSION_CHECK=1` stops pip asking its index for a newer pip; `--no-index` implies it (pip's `self_outdated_check.py`, read 2026-11-20).
- Terraform: `CHECKPOINT_DISABLE=1`, which the `terraform/` scripts export (*Planning and applying Terraform*), or `disable_checkpoint = true` in the CLI configuration file stops Terraform asking HashiCorp's Checkpoint service for a newer release (Terraform's *Basic CLI Features*, developer.hashicorp.com, read 2026-11-20).
- ansible-lint: `--offline`, which `ansible/test` and `ansible/format` pass (*Checking Ansible*), from 24.9.0 also stops its check for a newer ansible-lint (ansible-lint's `config.py`, read 2026-11-20).
- gh: `GH_TELEMETRY=false` and `GH_NO_UPDATE_NOTIFIER=1`, which `github/review-gate` exports (*Gating merges on reviews*), stop the telemetry gh sends from 2.91 and its check for a newer gh (gh's *environment* manual and `internal/update/update.go`, read 2026-11-20).
- dotenv-linter: `DOTENV_LINTER_SKIP_UPDATES=true`, which this repository's `Dockerfile` sets, stops its check for a newer release; it refuses `1` (dotenv-linter's `dotenv-cli/src/cli.rs`, read 2026-11-20).
- taplo: `[schema]` with `enabled = false` in `.taplo.toml` or the file `TAPLO_CONFIG` names stops taplo fetching the schema a file names, which `--no-schema` does not (taplo's *Configuration File* page and `crates/taplo-cli/src/lib.rs`, read 2026-11-20).
- dnf: `--setopt='*.countme=0'` on each `dnf install` (*Installing a locked Python tool*), which `docker/upgrade` passes, stops dnf flagging metadata requests to be counted. Fedora's repository files set `countme=1`, which `countme=0` under `[main]` does not override; the glob covers every repository, since dnf 5 refuses an id matching nothing (libdnf's `Repo.cpp` and dnf5's `dnf5.conf(5)`, read 2026-11-20).
- tflint: `TFLINT_DISABLE_VERSION_CHECK=1` stops `tflint --version` asking GitHub for a newer release (tflint's *Environment Variables* guide, read 2026-11-20).
- k9s: `skipLatestRevCheck: true` under `k9s:` in its `config.yaml` stops k9s asking GitHub for a newer release (k9s's *Configuration* page, k9scli.io, read 2026-11-20).

Docker's CLI and Compose, git, curl, jq, yq, actionlint, hadolint, dockerfmt, checkmake, ShellCheck, shfmt, yamllint, mdformat and ansible-core check for no newer release and send nothing of their own; Compose exports traces only where an `OTEL_` variable ending `ENDPOINT` or the Docker context names an endpoint, and Docker's CLI metrics and traces only where `DOCKER_CLI_OTEL_EXPORTER_OTLP_ENDPOINT` or the Docker context does, as Docker Desktop's does.

## Holding a pin back

A `FROM` is held back by removing its `# TRACK FROM` line, which frees every `FROM` of that image, and writing a comment beside it saying why. A lock resolving in that image then stops the upgrade, so it is held back too, by removing its `# TRACK LOCK` line (below).

A version is held back by removing its `# TRACK ARG` line and writing a comment beside its `ARG` saying why; each `sha256:` pin naming it as `${VAR}` then keeps to it.

An action is held back by removing its `# TRACK USES` line, which frees every `uses:` of it in that file, and writing a comment above saying why.

A package is held back by `==VERSION` for PyPI or `@VERSION` for npm on its `# TRACK LOCK` line, with a comment above saying why:

```dockerfile
# snazzy held at 9.0.0: REASON.
# TRACK LOCK js npm:semistandard npm:snazzy@9.0.0
```

A whole lock is held back by removing its `# TRACK LOCK` line and writing a comment beside its install saying why; `docker/upgrade` then neither reads nor writes its directory. That is also how a project keeps settings of its own in a lock, such as an npm `overrides` entry or a pip `--extra-index-url` line, since an upgrade rebuilds a tracked lock whole and keeps nothing else of it.

## Updating a pin by hand

Every pin is plain text in the `Dockerfile`, its lock, a workflow or an action, so any one may be moved by hand or with another tool, without an upgrade across everything, and a plain `docker build` installs exactly what it names. A value written by hand stays until the next upgrade moves it to what its `TRACK` line names then, unless it is held back. `make upgrade-pre` refuses a tree with changes, so a hand edit is committed first.

A `FROM` takes the digest its tag names now, which the registry gives:

```sh
docker buildx imagetools inspect docker.io/library/debian:13 --format '{{json .Manifest}}' | jq -r .digest
```

A `# TRACK ARG` version is the release's version, its leading `v` dropped, and each `sha256:` pin beside it moves with it, since the build refuses an asset whose hash differs. The hash for each architecture is on the asset's line in the release's checksums file, where the `TRACK ARG` line names one:

```sh
curl -fsSL https://github.com/rhysd/actionlint/releases/download/vVERSION/actionlint_VERSION_checksums.txt | grep -F linux_arm64.tar.gz
```

Otherwise it is the hash of the asset itself:

```sh
curl -fsSL https://github.com/rhysd/actionlint/releases/download/vVERSION/actionlint_VERSION_linux_arm64.tar.gz | sha256sum
```

A `# TRACK USES` action takes the commit its tag names now, or, where there is no tag of that name, the commit its branch of that name holds. Take the peeled `^{}` line where `git ls-remote` gives one:

```sh
git ls-remote --heads --tags https://github.com/actions/checkout refs/tags/v7 'refs/tags/v7^{}' refs/heads/v7
```

A hand edit to a tracked lock lasts until the next upgrade, which rebuilds the lock whole from its `# TRACK LOCK` line (*Holding a pin back*). A package in a Python lock is its line in `requirements.txt`, as `name==version` with `--hash=sha256:` for every wheel PyPI lists for that version, which PyPI's JSON gives:

```sh
curl -fsSL https://pypi.org/pypi/mdformat/1.0.0/json | jq -r '"mdformat==1.0.0 " + ([.urls[] | select(.packagetype == "bdist_wheel") | "--hash=sha256:" + .digests.sha256] | sort | join(" "))'
```

A package in an npm lock is moved by editing its version in `package.json`, then rewriting `package-lock.json` in the lock's own directory, since npm names the lock after it:

```sh
npm install --prefix Dockerfile.lock/js --package-lock-only --engine-strict --ignore-scripts --no-audit --no-fund --no-update-notifier
```

`--engine-strict` refuses a package whose `engines` the Node or npm running it do not meet, so it answers for the build only when run in the image that installs the lock.

## Checking a file's form

`lint/form-diff TOOL ARG...` reads NUL-separated paths on stdin and, for each file that differs from what `TOOL ARG... FILE` writes of it, prints a unified diff from the file to that form; it never writes, and fails where any file differs or the tool cannot read it. `runner/lint` runs it with `yq "${yq_args[@]}"` or `yq -P .` for YAML, and `jq "${jq_args[@]}"` or `jq .` for JSON, so an override binds the check and the formatter alike. Sorting YAML keys needs mikefarah's yq, since the Python yq has no `sort_keys`.

```sh
git ls-files -z '*.yml' '*.yaml' | lib/shell-common/lint/form-diff yq -P 'sort_keys(..)'
git ls-files -z '*.json' | lib/shell-common/lint/form-diff jq --sort-keys .
```

## Checking Kubernetes manifests

`lint/kubernetes` reads NUL-separated manifest paths on stdin and gives each to kubeconform on its stdin, so a file with no `.yml`, `.yaml` or `.json` suffix, such as a secrets example, is checked too, under `-strict`, which refuses a duplicated key. It names each manifest kubeconform fails, and fails where any does.

```sh
git ls-files -z '*.yaml' | lib/shell-common/lint/kubernetes
```

kubeconform reads its schemas from `/opt/kube-schemas/` in the image, one JSON file per kind, API group and version, as `KIND-GROUP-VERSION.json`, `GROUP` the first part of the group's name and absent for the core group, such as `deployment-apps-v1.json` and `service-v1.json`. A repository's Dockerfile writes them in a stage of its own, each download checked against its hash, and copies `/opt/kube-schemas/` into the image that lints, so the lint needs no network: the schemas of its Kubernetes release from the `vVERSION-standalone-strict/` directory of [yannh/kubernetes-json-schema](https://github.com/yannh/kubernetes-json-schema), pinned to a commit, and those of the custom resource definitions its manifests use from kubeconform's `openapi2jsonschema.py`, with `FILENAME_FORMAT='{kind}-{fullgroup}-{version}'`, a name `lint/kubernetes` looks up first, so two whose groups share a first part never share a file:

```sh
curl -fsSL https://raw.githubusercontent.com/yannh/kubernetes-json-schema/COMMIT/vVERSION-standalone-strict/deployment-apps-v1.json -o /opt/kube-schemas/deployment-apps-v1.json
```

## Checking a release version

`lint/version-assert [--parts 2 | 3]` fails unless `VERSION` names a release a mobile client can publish to both app stores: plain integers as major.minor, or major.minor.patch with `--parts 3`, never the `0.0` or `0.0.0` placeholder, and small enough for the build number derived from it, as the head of `lint/version-assert` gives.

```sh
VERSION=1.2.3 lib/shell-common/lint/version-assert --parts 3
```

## Checking files stay in Git LFS

`github/lfs-pointers BASE` fails where a commit in `BASE..HEAD` stores a raw file at a path its `.gitattributes` route to Git LFS, as `git lfs fsck --pointers` finds it. It checks every commit, since a file committed raw and removed later stays in the history, and an all-zero `BASE`, which a push event gives for a new branch, checks the whole history. It refuses a shallow clone. A workflow runs it after a checkout that takes submodules and sets `fetch-depth: 0`, passing a pull request's base commit or, on a push, the branch's commit before it:

```yaml
- name: Check out
  uses: actions/checkout@SHA
  with:
    fetch-depth: 0
    persist-credentials: false
    submodules: recursive
- name: Check files stay in Git LFS
  run: lib/shell-common/github/lfs-pointers "$BASE"
  env:
    BASE: ${{ github.event.pull_request.base.sha || github.event.before }}
```

On a push, a run checks only the commits that push added, so commits whose run fails or is cancelled are not checked by the next push's run.

## Approving workflows

An agent's GitHub credential may be set up without the `workflow` scope or the Workflows permission, so that no push it makes can touch `.github/workflows/` (GitHub's documentation, *Scopes for OAuth apps* and *Permissions required for GitHub Apps*, read 2026-11-20); a change to a workflow is therefore proposed as the whole file in `.github/workflows.new/`, which the lint covers as it does the live workflows. CI fails while a proposal is pending, through `github/workflows-pending`, which lists each pending file. A repository runs it as its build job's last step, so the job's other results still report beside a pending proposal, after a checkout that takes submodules, since without them `lib/shell-common` is an empty directory:

```yaml
- name: Check out
  uses: actions/checkout@SHA
  with:
    persist-credentials: false
    submodules: recursive
- name: Test
  run: make test
- name: Check no workflow is pending
  run: lib/shell-common/github/workflows-pending
```

`github/workflows-approve` shows each proposal as a diff against its live workflow, asks on the terminal whether to approve it, moves each approved file into place, commits that move as `Approve workflows` and pushes; what it refuses is at the top of `github/workflows-approve`. It needs only bash and git, so it runs from a fresh clone of the pushed branch. A repository's `Makefile` runs it on the host rather than in an image, since it asks on the terminal and pushes:

```make
workflows-approve:
	lib/shell-common/github/workflows-approve
```

```sh
make workflows-approve
```

## Gating merges on reviews

`github/review-gate OWNER/REPO NUMBER` posts the check runs `review/codex/code` and `review/codex/security` on the head commit of a pull request, from what Codex has posted on it, so a ruleset requiring them blocks a merge until each review is clean on the latest commit. Each run reads the pull request afresh and posts those the base branch's rules require, and none where they require neither. Each check waits while Codex has made no review of the head or one is running, or while another open pull request shares the head, passes once Codex's review of its kind came back clean on the head, and fails otherwise, including after someone else edits a Codex comment, until it is deleted, or once the pull request's base has changed; the details are at the top of `github/review-gate`.

The gate starts no review: a person comments `@codex review` on the pull request, or `@codex security review` for the security review alone, as the check's summary says.

A check run counts towards a required check only when it comes from the GitHub App the rule names, which a workflow's own token is not, so the checks are posted with a token of a review app allowed to write checks and read pull requests and metadata, and nothing else.

### Setting a repository up

A repository adopting the gate needs a review app to post the checks, Codex reviewing its pull requests, a ruleset requiring the checks, and a copy of the workflow. It already takes this library as a submodule at `lib/shell-common` (*Adding the library to a repository*) and approves workflows with `make workflows-approve` (*Approving workflows*).

Create a GitHub App, owned by the account or organisation owning the repository, with only the repository permissions Checks: Read & write, Pull requests: Read-only and Metadata: Read-only, and no webhook, its Active box cleared. Install it on the repository.

Generate a private key for the app, and store it as the Actions secret `REVIEW_APP_PRIVATE_KEY`, and the client id its settings page shows as the Actions variable `REVIEW_APP_CLIENT_ID`. Each may be the repository's own, as here, or an organisation's that reaches the repository:

```sh
gh secret set REVIEW_APP_PRIVATE_KEY < PRIVATE_KEY.pem
gh variable set REVIEW_APP_CLIENT_ID --body CLIENT_ID
```

Connect the repository to Codex, whose GitHub app, `chatgpt-codex-connector`, then posts its reviews, and turn on code review for the repository in Codex's code review settings, at `https://chatgpt.com/settings/code-review`; without either, an `@codex review` comment starts no review.

Add a ruleset on each branch pull requests target, such as the default branch, requiring the status checks `review/codex/code` and `review/codex/security`, each from the review app, so that no other source can pass them. The workflow's own job posts a check named `review` too, which the ruleset may also require.

Copy the workflow as a proposal:

```sh
mkdir -p .github/workflows.new
cp lib/shell-common/github/review.yml .github/workflows.new/review.yml
```

Once that is committed and pushed, approve it:

```sh
make workflows-approve
```

GitHub runs a `pull_request_target` or `issue_comment` workflow only from the default branch, so the gate starts once the approval reaches it. The workflow runs, always from the default branch's code, never the pull request's, when a pull request is opened, reopened, edited, marked ready for review or pushed to, and when a comment on it is created, edited or deleted.

That is why the gate takes `pull_request_target` rather than `pull_request`: under `pull_request`, GitHub runs the pull request's own copy of the workflow, which its author could change to take the review app's key, and gives a pull request from a fork no secrets at all.

A public repository therefore needs an Actions event policy that explicitly allows `pull_request_target`. GitHub adds a default policy blocking that event on each public repository with no applicable event policy of its own, enforced from 2 December 2026 according to GitHub's [*Securely using `pull_request_target`*](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target) (read 2026-11-20). While it blocks the event, each run of the gate fails to start, as `startup_failure`, so neither its `review` check nor the review checks arrive, and a ruleset requiring them blocks every merge. A private or internal repository is unaffected.

Add the policy under the repository's Settings, Actions, Policies, or an organisation's for the repositories it owns, or through the REST endpoints `/repos/OWNER/REPO/actions/policies` or `/orgs/ORG/actions/policies`, as a rule of type `restrict_action_events`. Such a rule lets workflows run only on the events it allows, so its `allowed_events` lists every event any of the repository's workflows uses, not `pull_request_target` alone: the gate's `pull_request_target` and `issue_comment`, and each other workflow's, such as `push`, `pull_request`, `schedule` or `workflow_dispatch`. The fields are in GitHub's [*REST API endpoints for GitHub Actions policies*](https://docs.github.com/en/rest/actions/policies). GitHub's documentation does not say whether a repository a personal account owns has the Policies page or its endpoint; where neither is there, the policy comes from an organisation owning the repository, so transferring it to one, or asking GitHub Support, is what remains.

The workflow is copied rather than shared because GitHub reads workflows only from the repository's own tree, where a submodule is only a commit id. The copy is a workflow, which only a person may change, while the submodule's pin changes with an ordinary commit, so neither of its steps runs code from the submodule. The token step mints the token by an action pinned by full SHA, so the private key never leaves the workflow. The last step runs the gate as the composite action `github/review/action.yml` from this library pinned by full SHA: it holds the token, enough to post passing review checks on any open pull request, so a change to the gate's code reaches a repository only through a workflow approval. The copy's `# TRACK USES` lines let `docker/upgrade` propose both pins moved with the repository's other workflows (*Upgrading the library*), while any other change to the template reaches a repository only when it copies the template again.

## Checking out private submodules in CI

A workflow's own token reads only its own repository, so a repository whose submodules include private repositories checks them out with a token of a GitHub App that can read them. A token covers one installation, so the private submodules, nested ones included, belong to one account or organisation.

Create a GitHub App, owned by that account or organisation, with only the repository permissions Contents: Read-only and Metadata: Read-only, and no webhook, its Active box cleared. Install it on only the private submodules' repositories, and on the repository itself where it is private too, since the checkout fetches the repository with the same token.

Generate a private key for the app, and store it as the Actions secret `SUBMODULES_APP_PRIVATE_KEY`, and the client id its settings page shows as the Actions variable `SUBMODULES_APP_CLIENT_ID`. Each may be the repository's own, as here, or an organisation's that reaches the repository:

```sh
gh secret set SUBMODULES_APP_PRIVATE_KEY < PRIVATE_KEY.pem
gh variable set SUBMODULES_APP_CLIENT_ID --body CLIENT_ID
```

In each workflow that checks out the submodules, a step mints the token before the checkout, with `owner` naming the account owning the submodules and `repositories` listing the private repositories the checkout reads, the repository's own included where it is private; `permission-contents: read` limits the token to reading, whatever the app is later granted. The checkout takes the token and `submodules: recursive`, and with `persist-credentials: false` keeps no credential in the job once it has fetched, so no later step can use it:

```yaml
- name: Mint submodules token
  id: submodules-token
  uses: actions/create-github-app-token@SHA
  with:
    client-id: ${{ vars.SUBMODULES_APP_CLIENT_ID }}
    owner: OWNER
    permission-contents: read
    private-key: ${{ secrets.SUBMODULES_APP_PRIVATE_KEY }}
    repositories: |
      SUBMODULE_REPO
      NESTED_SUBMODULE_REPO
- name: Check out
  uses: actions/checkout@SHA
  with:
    persist-credentials: false
    submodules: recursive
    token: ${{ steps.submodules-token.outputs.token }}
```

The checkout fetches a submodule whose URL in `.gitmodules` begins `git@github.com:` over HTTPS, so the token serves whichever form the URL takes. The token is revoked when the job ends.

The job then runs the branch's own code, such as its build and tests, with the private submodules' files already in the workspace, where that code can print or upload them; removing the credential does not remove the files. So the recipe gives everyone who can push a branch to the repository, people and apps alike, read access to every repository the token lists, and suits a repository where all of them may read those repositories. Where some may not, the private submodules are fetched only in a job that runs no code a pull request controls, such as one on a push to the default branch. A pull request from a fork gets no secret, so its author gains nothing, unless a private repository's Actions settings turn on "Send secrets to workflows from pull requests" among its fork pull request workflow options, which hands the key to the fork's author; this recipe needs that option off.

The step stays in each workflow, by an action pinned by full SHA, and never moves into an action in a submodule, for the reason the review app's token step stays in the gate's copy (*Setting a repository up*): a pull request's workflow runs the pull request's own submodule pin, which an ordinary commit can move to any commit, so code there would receive the key, while the workflow itself only a person may change.

The workflow names the tag each action follows, so `docker/upgrade` re-pins the token step and the checkout with the repository's other workflows (*Pinning versions*):

```yaml
# TRACK USES actions/checkout@v7
# TRACK USES actions/create-github-app-token@v3
```

## Building and pushing images

The `docker/` scripts that build or push tagged images, `docker/build` and `docker/build-tags`, read the image repository, such as `ghcr.io/OWNER/NAME`, from a `.dockerrepo` file at the calling repository's root.

They run from that root, building the `Dockerfile` there, and tag each image from the branch checked out. On a detached HEAD, as in a pull request or a tag push, the tag is the first of CircleCI's `CIRCLE_BRANCH` and `CIRCLE_TAG`, then GitHub Actions' `GITHUB_HEAD_REF` and `GITHUB_REF_NAME`, that is set and not empty. With none, a run with `--push` fails before building, so a registry collects no image for every commit built, while one without tags the image by the short commit id, so a project's tests still build during a bisect or a rebase.

The name, like a pull request's base branch, is fitted to Docker's tag grammar: each character other than an ASCII letter, a digit, `_`, `.` or `-` is written as `-`, so `feature/a+b` tags as `feature-a-b`; any leading `.` or `-` is dropped; and the tag is cut to the length Docker allows, with room left for any `.STAGE` suffix.

Each build passes the `GIT_DESCRIBE` build argument, which a `Dockerfile` reads with `ARG GIT_DESCRIBE` to stamp the image with the commit it was built from. Every script takes it from `docker/describe`: what `git describe` prints, with `-dirty` added for a tree with changes, untracked files and submodules included, or empty where no tag describes HEAD, any other git failure stopping the build. A `Dockerfile` that needs a version refuses an empty `GIT_DESCRIBE` where it stamps the image.

In GitHub Actions, `actions/checkout` can leave a tag lightweight that is annotated on the remote (actions/checkout#290), so `git describe` passes it over. `github/tags-fetch`, run straight after the checkout, fetches every tag again with `--force`. It authenticates that fetch alone, with `GH_TOKEN`, so the checkout keeps no credential: it sets `persist-credentials: false`, since a kept one would send a second authorisation header. It does not recurse into submodules, which the workflow's token cannot read where they are private. On a tag ref it then fails unless `git describe` names the tag, so nothing built from it is stamped with another release:

```yaml
- uses: actions/checkout@SHA
  with:
    persist-credentials: false
- run: lib/shell-common/github/tags-fetch
  env:
    GH_TOKEN: ${{ github.token }}
```

`project/version` prints the version a build stamps outside an image, such as a Makefile's `VERSION`: what `docker/describe` gives with the `-` before its count of commits past the tag made a `.`, so `1.2-3-gabcdef0` reads as `1.2.3-gabcdef0`, a later version than `1.2`, and a tree with changes as `1.2-dirty`, or nothing where no tag describes HEAD, any other git failure stopping it:

```make
VERSION = $(shell lib/shell-common/project/version)
```

With `--exact-match`, only a tag on HEAD itself answers, for a store's version field, which takes no between-release form (*Checking a release version*), so an untagged build keeps the project's own default. Nor does a tag on HEAD where the tree has changes, a note on stderr saying so.

Each build also passes the `IMAGE_SOURCE` build argument, the building checkout's own repository as `https://github.com/OWNER/REPO`, which a `Dockerfile` reads with `ARG IMAGE_SOURCE` for its `org.opencontainers.image.source` label, so an image built from a `Dockerfile` another repository wrote names the repository that built and pushed it. A default of the `Dockerfile`'s own repository, as in `ARG IMAGE_SOURCE=https://github.com/OWNER/REPO`, keeps the label on a build that passes nothing. Every script takes it from `docker/image-source`, whose header says how.

`docker/build-compose` runs `docker compose build`, its arguments going before `build` as Compose's own options, and tags nothing itself, so it needs no `.dockerrepo`:

```sh
lib/shell-common/docker/build-compose --profile test
```

`docker/build STAGE` builds the `Dockerfile`'s stage `STAGE` as `REPO:TAG.STAGE`, taking its build cache from the branch's own `.dev` and `.STAGE` images and, in a GitHub pull request, from those of its base branch, which GitHub Actions names in `GITHUB_BASE_REF`; `--push` then pushes it. Each image carries its cache inline, so a later build reads it from the registry.

```sh
lib/shell-common/docker/build prd --push
```

`docker/build-tags` builds the `Dockerfile`'s last stage, tags it `REPO:TAG` and, where HEAD is exactly on an annotated tag and the tree has no changes, also with that release, taking its build cache from those tags, the branch's own `.dev` and `.prd` images and, in a GitHub pull request, its base branch's `.dev`, `.prd` and plain images. A release of digits and dots with an optional leading `v` adds each shorter prefix of it too, so `v1.2.3` adds `v1.2.3`, `v1.2` and `v1`; any other, such as the prerelease `v1.2.3-rc.1`, is added under its full tag alone. `--push` then pushes each tag, and fails before building where no annotated tag is reachable from HEAD. It prints `REPO:TAG` on stdout, with the build's and pushes' output on stderr, so a workflow can run the image it built.

```sh
lib/shell-common/docker/build-tags --push
```

## Working across projects

The `project/` scripts work on a repository that holds several projects as submodules, released together under one version. Its `.projects` file, at the root, lists the projects they sweep, one submodule path per line. A submodule that is third-party, or versioned on its own, is left out, so it is neither built nor tagged.

`.projects`:

```text
api
web
```

`project/each` runs a command in every listed project, then in the repository itself, and `project/each-without-project` in the listed projects alone. Both run from the top level wherever they are called, and check every entry they sweep before running anything: one that is not a submodule, or not checked out, stops the sweep. Each names the project on stderr before running the command there, so stdout carries only the command's output. Without `.projects`, `project/each` runs the command in the repository alone, and `project/each-without-project` fails rather than sweep nothing. `--from PROJECT`, given to `project/each-without-project` first, starts the sweep at `PROJECT`, named as `.projects` lists it.

```sh
lib/shell-common/project/each git status --short
```

`project/submodule-init` checks out each submodule not yet checked out, at the commit the repository records, and brings the URL of each initialised submodule in line with `.gitmodules`.

`project/pull` fast-forwards the repository, then checks out every submodule, recursively, at the commit its parent records, initialising any added upstream. A diverged branch, or uncommitted work in a submodule that the checkout would overwrite, stops it.

`project/upgrade-pull` fast-forwards the repository, then every submodule, listed or not and recursively, to the default branch its origin names at the time, initialising any added upstream. A branch with no upstream, or whose upstream is gone, as a merged pull request's, follows origin's default branch instead. A diverged branch or a detached HEAD stops it. Run from a branch other than the repository's default, it checks out a branch of the same name in each listed project, ready for a pull request: a local one as it stands, else a new one from origin's default branch, with no upstream. Any submodule already on a branch of that name stays there. A branch of that name only on a project's origin stops it before any submodule moves, since the sweep would run that branch's `Makefile`; check it out by hand once reviewed. Nothing is pushed.

`project/start` brings up the Compose services of the repository and of each listed project that has any, waiting for each to run or turn healthy, then lists its containers; `project/stop` stops them. It starts the images present, so it runs what `make build` has just built; `--pull` first pulls each image Compose does not build. A Compose file Compose cannot read stops the sweep. `DC_WAIT_TIMEOUT` sets, in seconds, how long it waits on each project.

The repository builds and upgrades its projects from its own `Makefile`. Each listed project declares every target swept, empty where it has nothing to do, so a missing one fails in make. `projects-build` builds the commits the repository records; `projects-upgrade` first moves every submodule on, and pulls the images Compose does not build:

```make
SWEEP = lib/shell-common/project/each-without-project

projects-build:
	$(SWEEP) $(MAKE) build
	lib/shell-common/project/start
	lib/shell-common/project/stop
projects-upgrade:
	lib/shell-common/project/upgrade-pull
	$(SWEEP) $(MAKE) upgrade
	$(MAKE) projects-upgrade-post
projects-upgrade-post:
	$(SWEEP) $(MAKE) build
	lib/shell-common/project/start --pull
	lib/shell-common/project/stop
```

Where one project's upgrade stops the sweep, finish that project with its own `make upgrade-post` once fixed, then resume from the next listed project, or, where it was the last, run only the second line:

```sh
lib/shell-common/project/each-without-project --from web make upgrade
make projects-upgrade-post
```

A repository that also pins a `Dockerfile` and workflows of its own (*Upgrading the library*) re-pins them after the sweep, in a target of its own, rather than in `upgrade-pre`: `project/upgrade-pull` pulls the repository, and a proposed workflow is the whole file, built from the live one, so one built before the pull would undo origin's newer edits once approved, and the pull would refuse a change to a file the re-pinning has just written.

```make
UPGRADE_SUBMODULES = lib/shell-common

upgrade-pre:
	test -z "$$(git status --porcelain)"
	mkdir -p tmp && touch tmp/upgrading
	git submodule sync $(UPGRADE_SUBMODULES) && git submodule update --init --checkout --recursive $(UPGRADE_SUBMODULES)
	lib/shell-common/project/submodule-upgrade $(UPGRADE_SUBMODULES)
upgrade-pin:
	lib/shell-common/github/workflows-pending
	lib/shell-common/docker/upgrade Dockerfile .github/workflows/*.yml
upgrade:
	$(MAKE) upgrade-pre
	$(MAKE) projects-upgrade
	$(MAKE) upgrade-pin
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
	git add -u -- . $(addprefix :!,$(shell cat .projects))
	git add -A -- Dockerfile.lock $(wildcard .github/workflows.new)
	git diff --cached --quiet || git commit -m 'Upgrade pins'
	rm tmp/upgrading
```

The sweep's start and stop then run the repository's own services on the old pins; `upgrade-post`, as in *Upgrading the library*, builds, formats and tests the new ones, and commits all but the listed projects' moved pointers, which point at their unpushed sweep commits until a release pushes the projects and commits the pointers as `Release TAG` (*Releasing*). Where a listed project's upgrade stops the sweep, `make upgrade-pin` and `make upgrade-post`, the rest of `upgrade`, run once the resumed sweep completes.

## Releasing

`project/release BRANCH [TAG]`, run on `BRANCH`, such as `latest`, `main` or `master`, releases `HEAD` there as `TAG` in every project `.projects` lists and in the repository itself, and given no `TAG` takes the one `project/tag-next` prints, naming it on stderr. A repository names its branch in its own `Makefile`, so `make release` or `make release TAG=1.2` releases it:

```make
release:
	lib/shell-common/project/release latest $(TAG)
```

Before anything moves, a release refuses a tree carrying anything but the pointers of the projects `.projects` lists, printing it, such as a submodule's own work, nested submodules' included, whatever `submodule.<name>.ignore` says; and, in any of them, a merge, cherry-pick, revert, rebase or `git am` in progress, a `TAG`, there or on its origin, that is not on the commit to release, and a `BRANCH` its origin lacks or would not take as a fast-forward, so nothing is pulled in. It names on stderr the submodules `.projects` does not list, which it does not release.

It then commits the pointers the repository's tree has moved as `Release TAG`, signs the tag with `git tag -s` wherever it is not on `HEAD`, so a signing key must be available, and pushes the tag with `HEAD` as `BRANCH` to each origin in one atomic push, so an origin that refuses either takes neither. Projects are pushed one after another, the repository last, so a refusal leaves those pushed before it released. Each step passes over what is done, so running a failed release again with the same `TAG` finishes it.

`project/tag-list` lists the latest tags across every project.

```sh
lib/shell-common/project/tag-list
```

`project/tag-next` prints the tag after the newest `MAJOR.MINOR` tag across every project, its minor raised by one, so `1.9` is followed by `1.10`, and fails where there is none, so the first release names its tag:

```sh
lib/shell-common/project/tag-next
```

## Checking Ansible

`ansible/test` runs ansible-lint, which also syntax-checks each playbook, and `ansible/format` applies its fixes, both from the repository's root with the same options: offline (*Turning off update checks and self-upgrades*), warnings failing, the current directory as the project root, and `lib/` and vault files left out. Each takes the paths to lint, the whole tree when given none, and an Ansible setting the run needs, such as `ANSIBLE_CONFIG` where `ansible.cfg` is not at the root, comes from the environment; `ansible/format` passes when ansible-lint exits 8, having fixed every finding.

```sh
lib/shell-common/ansible/test
```

ansible-lint caches in `./.ansible/` where it can write there, and no option moves it. In a container that mounts the source by path, the cache stays in the container; a repository that runs the scripts on the host lists `/.ansible/` in its `.gitignore`.

`ansible/inventory-ssh-known-hosts` is a dynamic inventory listing every host in a `known_hosts` file whose first name ends in `.DOMAIN`. Ansible passes an inventory only `--list` or `--host`, so a wrapper script of the repository's own gives the file and domain before them. Each host is listed once, and one ssh records on another port, as `[host.example.com]:2222`, gets that port as `ansible_port`; a host on two ports, a bare name counting as port 22, fails the run, as does `--list` with no host matched. A wildcard or negated name, a hashed name and a `@cert-authority` or `@revoked` line name no single host, so none is listed:

```sh
lib/shell-common/ansible/inventory-ssh-known-hosts ~/.ssh/known_hosts example.com --list
```

## Installing Helm charts

`helm/upgrade REPO URL CHART RELEASE NAMESPACE VERSION [HELM_ARG...]` adds the chart repository `URL` as `REPO`, updates it, then installs or upgrades `RELEASE` in `NAMESPACE`, creating the namespace where it is missing, at chart `VERSION`, passing each `HELM_ARG`, such as `--values FILE`, to `helm upgrade` before `--version`. `VERSION` is an exact chart version or a Helm semver constraint, such as `'^1'` for the newest stable 1.x. It names the kubeconfig's current context on stderr first and lists the release with `helm list` last, so a run shows which cluster it touched and the chart version it installed; a `HELM_ARG` such as `--kube-context` that aims `helm upgrade` at another cluster is not reflected in either. It passes `--wait` and `--rollback-on-failure`:

```sh
lib/shell-common/helm/upgrade example https://charts.example.com app app apps 1.2.3 --values values.yml
lib/shell-common/helm/upgrade example https://charts.example.com app app apps '^1' --values values.yml
```

## Planning and applying Terraform

Each `terraform/` script exports `CHECKPOINT_DISABLE=1` before running Terraform (*Turning off update checks and self-upgrades*).

`terraform/format` formats every Terraform file under the directory it is called from.

```sh
lib/shell-common/terraform/format
```

`terraform/upgrade PLATFORM...` moves each provider of the configuration there to the newest version its constraints admit, initialising with no backend, so it needs no credentials, and locks each for every platform given; `git diff .terraform.lock.hcl` shows what moved:

```sh
lib/shell-common/terraform/upgrade linux_amd64 darwin_arm64
```

`terraform/test-cli` checks the configuration without reading any state: it fails on any unformatted file, showing the diff, then initialises with no backend and the dependency lock file, `.terraform.lock.hcl`, read-only, validates and runs `terraform test`. Initialising fails where the committed lock would change, such as where a version constraint no longer admits the provider version locked, or no lock is committed for a provider the configuration needs, since only `terraform/upgrade` moves a provider. It saves no plan, and first removes any `.terraform.plan` in the directory it runs from, so that `terraform/deploy-cli` cannot apply a plan left by an earlier run. `terraform test` runs what the repository's test files declare, which can create real infrastructure where a `run` block applies without mocked providers.

```sh
lib/shell-common/terraform/test-cli
```

`terraform/plan-cli` removes any earlier `.terraform.plan`, initialises with the lock file read-only, failing as `terraform/test-cli` does where the committed lock would change, so that `terraform/deploy-cli` applies no provider version that was never committed, and plans, saving the plan as `.terraform.plan` in the directory it runs from. A failed run leaves no earlier plan behind. The repository's `.gitignore` names `/.terraform.plan`, so the plan is never committed.

```sh
lib/shell-common/terraform/plan-cli
```

`terraform/deploy-cli`, run later in the same directory, applies that saved plan and nothing else.

```sh
lib/shell-common/terraform/deploy-cli
```

`terraform/test-cloud` checks formatting, initialises with the lock file read-only, failing as `terraform/test-cli` does where the committed lock would change, and plans for Terraform Cloud, but saves no plan, and no script applies one; the comment above its plan says why.

```sh
lib/shell-common/terraform/test-cloud
```

## Working on this repository

### Setting up a working copy

Working on this repository needs:

- Docker Engine or Docker Desktop with Compose v2
- `git`
- GNU make 3.82 or newer, whose recipes run under Bash 4.4 or newer
- for `make upgrade` and `make workflows-approve`, which run on the host, the tools *Adding the library to a repository* lists for `docker/` and `github/`

```sh
git clone https://github.com/TiredPixel/lib-shell-common.git
cd lib-shell-common
```

It works with no `.env`. `.env.example` lists each setting `docker-compose.yml` reads, each commented out with its default or an example; copy it to `.env` only to change one:

```sh
cp .env.example .env
```

`make format` writes to the tree as the container's user, whose ids default to those `.env.example` lists. Where Docker is rootless, uid 0 in the container is the host user, so set this in `.env`:

```sh
DC_BIND_USER=0:0
```

Where Docker is rootful and the host user's uid or gid differs from those defaults, leave `DC_BIND_USER` unset and instead set the host user's ids in `.env`, as `id -g` and `id -u` print them, then rebuild with `make build`:

```sh
DC_GID=1001
DC_UID=1001
```

### Testing

`make test` runs the lint, then the tests:

```sh
make test
```

Named tests skip the lint:

```sh
make test TESTS=test/docker/upgrade.test
```

CI runs `make test` on each pull request to `latest` and each push to it.

A script's test is `test/PATH.test`, built on `testing/harness`, and a script with no test of its own is tested through those that run or source it; a test prints nothing unless a case fails, and names each case that does.

### Formatting

`make format` rewrites the tree in place with each tool's safe fixes:

```sh
make format
```

### Linting

`make lint` runs the lint alone and writes nothing:

```sh
make lint
```

### Building the images

```sh
make build
```

### Upgrading

`make upgrade` refuses a tree with changes or a pending workflow proposal, re-pins each `# TRACK` line in the `Dockerfile`, the workflows and `github/review.yml`, proposing each workflow that moves in `.github/workflows.new/`, then builds, formats and tests and commits the result as `Upgrade pins`, refusing an untracked file in `Dockerfile.lock/` or `.github/workflows.new/` that the upgrade did not write; it never pushes:

```sh
make upgrade
```

Where the build or tests fail, fix them, then finish the upgrade:

```sh
make upgrade-post
```

To abandon the upgrade instead, `make upgrade-discard` discards every change to a tracked file and removes what the upgrade wrote:

```sh
make upgrade-discard
```

### Reviewing pull requests

`.github/workflows/review.yml` posts Codex's code and security reviews of a pull request's head commit as the checks `review/codex/code` and `review/codex/security`, through this repository's own `github/review` action; *Gating merges on reviews* says how the checks are read. A comment on the pull request starts the reviews:

```text
@codex review
```

## Licence

Copyright © [Nicolas Williams](https://tiredpixel.com). It is free software, released under the BSD 3-Clause licence, and may be redistributed under the terms specified in `LICENSE`.
