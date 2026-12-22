# lib-shell-common

Shell scripts a repository takes as a submodule to pin and upgrade its Dockerfile and workflows, lint, format, and test its files, build and push its images, gate merges on Codex's reviews, work across and release several projects together, check its Ansible, install Helm charts, and plan and apply its Terraform.

## Adding the Library to a Repository

Bash 4.4 or newer, for `inherit_errexit`, first on `PATH`; `testing/run`, which `runner/test` runs, needs 5.1 or newer, for `wait -p` (Bash's NEWS, read 10 Dec 2026).

The scripts also run these, which a repository needs wherever it runs them:

- `docker/`: git, and the docker CLI with BuildKit and Compose v2; `docker/upgrade` also runs `curl` and `sha256sum`, and for a `# TRACK LOCK` line `jq` and a container of the image the lock resolves in, with network, and for a `debian:`, `ubuntu:`, or `fedora:` one `tar` and that image's variants for each architecture the lock names, amd64 and arm64 by default
- `github/`: git; `gh` and `jq` for `github/review-gate`; `base64` and `tr` for `github/pins-reachable`; git-lfs for `github/lfs-pointers`, and `gh` for the step that runs it
- `lint/`: `diff`, and the tool it is given, for `lint/form-diff`; kubeconform for `lint/kubernetes`; mikefarah's yq and jq for `lint/repeat-keys`, and yq for `lint/misread-keys`, `lint/uses-pins`, `lint/needs-skipped`, and `lint/packages-write`; zizmor for `lint/artipacked`; `python3`, 3.11 or newer, and jinja2 for `lint/jinja-parse`
- `project/`: git and `make`; the docker CLI with Compose v2 for `project/start` and `project/stop`, with a Compose whose `up` takes `--pull`, `--wait`, and `--wait-timeout`, and whose `pull` takes `--ignore-buildable`, for `project/start`
- `runner/`: for each pass that runs, its tools: ShellCheck and shfmt, hadolint and dockerfmt, Compose, checkmake, yq and yamllint, actionlint and pyflakes, zizmor, kubeconform, jq, taplo, Terraform, mdformat, dotenv-linter, ruff, semistandard, Prettier, tsc, expat's xmlwf, ansible-lint, and `python3` with jinja2; git where the tree holds `.gitmodules`; and jq for the TOML pass where the repository has a taplo config
- `testing/` and `shell/`: Bash alone, 5.1 or newer for `testing/run`
- `ansible/`: ansible-lint, and `jq` for `ansible/inventory-ssh-known-hosts`
- `helm/`: Helm 4 and kubectl, and `jq` for an `https://` chart repository
- `terraform/`: Terraform, and `jq` for `terraform/test-cli`

The scripts assume POSIX utilities, and these forms beyond POSIX, some of them GNU's alone: `readlink -f`, `realpath`'s `-e`, `-m`, `-s`, and `-z`, `sort -V` and `sort -z`, `diff --label`, and `find`'s `-mindepth`, `-maxdepth`, and `-printf`; and GNU's `nproc` and `truncate`. Of the scripts that `make upgrade-pre` and `make upgrade-pin` run, `docker/upgrade` uses none of these forms, so it runs on macOS too, and `project/submodule-update` and `project/submodule-upgrade`, like `project/submodule-init`, use only `readlink -f`.

`make upgrade` runs on the host rather than in an image: `docker/upgrade` drives the Docker daemon, which a container would reach only through its socket, and the upgrade reads and writes the checkout's git state, which a repository's `.dockerignore` keeps out of its images.

A repository takes this one as a submodule at `lib/shell-common`:

```sh
git submodule add https://github.com/TiredPixel/lib-shell-common.git lib/shell-common
```

It calls the scripts by path from its root, such as `lib/shell-common/docker/build-compose --profile test` in its `make build`.

The scripts take as each repository's own remote, a submodule's included, the one git's `clone.defaultRemoteName` names there, `origin` by default, as `git clone` names it, and the branch its `HEAD` names as the default. `project/pull`, `project/submodule-init`, `project/submodule-update`, and `project/submodule-upgrade`, and so a sweep and `upgrade.mk`'s targets, refuse a submodule at any depth whose own remote is not at the URL its parent records from `.gitmodules`, which `git submodule sync` can write to another remote, so a URL `.gitmodules` dropped is never fetched from; a submodule whose `origin` is a fork passes once `clone.defaultRemoteName`, set inside it, names the remote at the URL `.gitmodules` gives. That includes a submodule not checked out whose git directory git keeps, after `git submodule deinit` or a move upstream, and would take up again, but not one git counts inactive by its `submodule.<name>.active` or by `submodule.active` that no `PATH` names, nor one `project/submodule-upgrade` leaves where it is, which none of them fetches. Both URLs are compared as written, so a mirror that git's `url.BASE.insteadOf` names passes. The library tags no releases, so an upgrade takes the head of its default branch, `latest`; *Upgrading the Library* says how to hold it back or follow another branch.

It links its runners to `runner/`, and its `make lint` runs `bin/lint` in its image, with `bin/` on the image's `PATH` (*Linting and Formatting a Repository*):

```sh
ln -s ../lib/shell-common/runner/format bin/format
ln -s ../lib/shell-common/runner/lint bin/lint
ln -s ../lib/shell-common/runner/test bin/test
```

```make
lint:
	docker compose --profile test run --rm --build -T tooling_test lint
```

## Linting and Formatting a Repository

`bin/lint` checks and writes nothing, and `bin/format` rewrites the same files with each tool's safe fixes. Both run from the repository's root, in its image. Each sources the library's defaults, then the `settings` beside the path it was run as, such as `bin/settings` for `bin/lint`, so whatever the repository defines there wins.

Each pass reads a set, a function in `bin/settings` printing NUL-separated paths. A set that is defined turns its pass on; a set that fails, or prints nothing, fails the run. So does a set naming a symbolic link, or a path whose real path lies outside the tree, naming each, since a formatter writes through a link, and in the image writes a path outside the tree only to the container's copy: a repository names such a file by its real path in the tree, or defines `in_tree() { :; }` in `bin/settings` to turn the check off. A set left undefined leaves its pass off. Where the list below gives a search, the function `SET_found`, such as `md_found` for `md_files`, finds the set's files, and the set may call it, as `md_files() { md_found; }`. A search finds regular files, links left out, anywhere in the tree but the paths `skip_paths` names. `workflow_found` and `vault_found` alone search only their own directories, below, whatever `skip_paths` names, and `vault_found` follows links, as the glob `group_vars/*/*vault.yml` would. The sets, their searches, and what their passes run:

- `shell_files`: `shell_found` finds each `*.sh` and `*.bash`, and each other file but `.envrc` and `.envrc.example` whose first line is a bash or sh shebang or ShellCheck's `shell=bash` or `shell=sh` directive: ShellCheck and shfmt
- `envrc_files`: `envrc_found` finds each `.envrc` and `.envrc.example`: ShellCheck and shfmt on direnv files, read as bash
- `docker_files`: `docker_found` finds each `Dockerfile`, `Dockerfile.*`, and `*.Dockerfile` but `*.dockerignore`: dockerfmt and hadolint, and in `bin/lint` `lint/dockerfile-pins`, which names each image a `FROM`, `COPY --from=`, or `RUN --mount=...from=` takes other than by `@sha256:` digest, `scratch`, or an earlier stage, each `# syntax=` line naming its frontend image other than by `@sha256:` digest, and each `# syntax=`, `# check=`, or `# escape=` parser directive below a line other than one, a leading `#!` line aside, since BuildKit reads it there as a comment; `lint/lock-unused`, which names each `# TRACK LOCK` line whose lock no instruction names (*Locking Python and npm Tools*); and `lint/lock-installs`, which names each `RUN` installing a locked `.deb` or `.rpm` file without checking it (*Installing Locked Fedora Packages*)
- `compose_files`: `compose_found` finds each `compose.yaml`, `compose.yml`, `docker-compose.yaml`, and `docker-compose.yml`: `docker-compose --profile '*' config -q` on each file alone, in `bin/lint` only, failing where Compose writes anything to stderr, since it only warns, exiting 0, of an obsolete `version:` key and of an unset variable with no default, which it blanks
- `make_files`: `make_found` finds each `GNUmakefile`, `makefile`, `Makefile`, and `*.mk`: checkmake, and, as `upgrade-include`, outside the library itself, a check failing, naming each, where a file of the set defines an `upgrade` target and none includes `upgrade.mk`, both in `bin/lint` only
- `yaml_files`: `yaml_found` finds each `*.yml` and `*.yaml` but those that `workflow_files`, `yaml_unsorted_files`, `yaml_lint_files`, `ansible_files`, and `vault_files` name, or that lie in a directory one names, and, where `vault_files` is undefined, those `vault_found` finds, and none where `ansible_files` names nothing: yq with keys sorted, and yamllint
- `yaml_unsorted_files`: yq with keys in their own order, and yamllint
- `yaml_lint_files`: yamllint alone
- `workflow_files`: `workflow_found` finds each `*.yml` and `*.yaml` directly in `.github/workflows.new/` and `.github/workflows/`: yq, by default with keys sorted, yamllint, and actionlint, run from a temporary directory linking each top-level path and holding a `.git`, since actionlint checks local actions and reusable workflows only where it finds `.git`, which the image leaves out; and under `-verbose`, which alone reports a pyflakes or ShellCheck rule actionlint turns off because the command is missing, each such rule failing the pass, and the rest of its stderr, `-debug` output included, dropped where it exits 0 or 1 and printed whole otherwise, since its verbose lines interleave; and in `bin/lint` `lint/uses-pins`, which names each `uses:` of a job or step taking an action or reusable workflow other than by full 40-digit commit SHA, save a `./` path, and each `docker://` image it takes other than by `@sha256:` digest; and `lint/needs-skipped`, which names each job whose `if` names no status function, such as `!cancelled()`, `success()`, or `always()`, where a job it waits on, directly or through others, has an `if` of its own, since GitHub then adds `success()`, which a skipped job it waits on fails, so the job is skipped unseen, and a skipped job passes a required check; and `lint/artipacked`, zizmor's `artipacked` audit alone, offline, which names each `actions/checkout` step not setting `persist-credentials: false`, since the token it leaves in `.git/config` can be read by the job's later steps, its build and tests among them, and taken by an image or artifact; a step suppresses it with `# zizmor: ignore[artipacked]` on its `uses:` line, and zizmor reads the repository's own config, such as `.github/zizmor.yml`; and `lint/packages-write`, which names each grant of `packages: write`, `write-all` included, in a workflow `pull_request` or `pull_request_target` runs, at its top or in a job whose `if` names none of `github.event_name`, `github.ref_type`, and `github.ref`, since the token would let a pull request's code, its dependencies' install scripts included, overwrite the images later builds take cache layers from
- `action_files`: `action_found` finds each `action.yml` and `action.yaml`, which `yaml_found` finds too: `lint/uses-pins`, in `bin/lint` only, on each `uses:` of a composite action's steps and a Docker action's `docker://` image
- `kube_files`: `lint/kubernetes`, in `bin/lint` only
- `json_files`: `json_found` finds each `*.json` but `package-lock.json`; those `jsonc_found` finds and `jsonc_files` names, which allow comments jq refuses; and those `json_ordered_files` names: jq with keys sorted, and in `bin/lint` a check, as `json-values`, that each file holds one JSON value, since jq reads a stream of values, so an empty file or JSON Lines passes it
- `json_ordered_files`: jq with keys in their own order, and `json-values`
- `jsonc_files`: `jsonc_found` finds each `tsconfig.json`, `tsconfig.*.json`, `jsconfig.json`, `jsconfig.*.json`, `.eslintrc.json`, `devcontainer.json`, `.devcontainer.json`, `deno.json`, `biome.json`, `turbo.json`, and `.vscode/*.json`, which allow comments: Prettier, as for `css_files`, choosing a parser by each file's name
- `toml_files`: `toml_found` finds each `*.toml`: taplo, whose `taplo lint`, in `bin/lint` only, fetches any schema a file or the config names unless the config turns schemas off, which `--no-schema` does not do. Its config is the file `TAPLO_CONFIG` names, else each `.taplo.toml` and `taplo.toml` in the nearest directory holding either, from the root up, as taplo finds it. Where there is none, `taplo lint` takes the library's `runner/taplo-lint.toml`, which turns schemas off; where any does not set `enabled = false` under `[schema]`, `bin/lint` fails, as `taplo-schemas`, naming each, and runs no `taplo lint`
- `hcl_files`: `hcl_found` finds each `*.tf`, `*.tfvars`, `*.tftest.hcl`, `*.tfmock.hcl`, and `*.tfquery.hcl` outside a dot path, such as `.terraform/`: `terraform fmt`, given each file on stdin, so the set may also name another HCL file, such as `.tflint.hcl`
- `md_files`: `md_found` finds each `*.md`: mdformat, after a check, as `mdformat-config`, of the `.mdformat.toml` it reads for each file, below
- `dotenv_files`: `dotenv_found` finds each `.env.example` and `*.env.example`: dotenv-linter
- `python_files`: `python_found` finds each `*.py`, and each other file whose first line is a `python` or `python3` shebang: ruff
- `js_files`: `js_found` finds each `*.js` and `*.mjs`: semistandard, which in `bin/lint` also fails on a warning, though semistandard passes one, such as a rule it warns of, like `no-var`, or a named file it ignores without linting it, like one under `vendor/` or a `*.min.js`
- `css_files`: `css_found` finds each `*.css`: Prettier, which reads neither `.gitignore` nor `.prettierignore` and takes a file under `node_modules/` too, so the set alone picks the files
- `html_files`: `html_found` finds each `*.html`: Prettier, as for `css_files`
- `ts_files`: `ts_found` finds each `*.ts`, `*.tsx`, `*.mts`, and `*.cts`: Prettier, as for `css_files`
- `tsconfig_files`: `tsconfig_found` finds each `tsconfig.json`: `tsc --noEmit -p` on each file alone, in `bin/lint` only, type-checking the files that project covers, with `--tsBuildInfoFile /dev/null`, since tsc writes the build info of a project setting `incremental` or `composite` even under `--noEmit`; tsc fails a project whose config extends a file the tree lacks, such as types a tool writes outside Git, so the set leaves such a project out or the image provides the file
- `xml_files`: xmlwf, in `bin/lint` only, since XML's whitespace can be content
- `ansible_files`: `ansible/test` and `ansible/format`; this set may print nothing, which gives ansible-lint no path, so it reads the whole tree
- `jinja_files`: `jinja_found` finds each `*.j2`: `lint/jinja-parse`, in `bin/lint` only (*Checking Ansible*)
- `vault_files`: `vault_found` finds each `group_vars/*/*vault.yml`, the files `ansible_lint_args` leaves out: `lint/vault-encrypted`, in `bin/lint` only, which also fails, as `vault-unnamed`, where the set is undefined and `vault_found` finds a file (*Checking Ansible*)

`bin/format` runs `lint/repeat-keys` on each file of `yaml_files`, `yaml_unsorted_files`, `workflow_files`, `json_files`, and `json_ordered_files` before rewriting it, and refuses, without writing it, one that repeats a key, failing the pass `repeat-keys`, since sorting YAML keys or rewriting JSON keeps one value of the key. `bin/lint` runs it on the same sets, since yamllint passes a repeated `<<` merge key, which sorting keys loses, and jq refuses none (*Checking a File's Form*). A repository whose file must repeat a key leaves it out of those sets, putting a YAML one in `yaml_lint_files`, which yamllint alone reads.

yq writes a mapping key's quotes as `-P` does, whatever style `yq_restyle` sets, so `bin/format` and `bin/lint` also run `lint/misread-keys` on each file of `yaml_files`, `yaml_unsorted_files`, and `workflow_files`, refusing, as the pass `misread-keys`, one holding a key that yq writes plain and `yaml_misread` matches; `bin/format` leaves it unwritten. A repository whose file must hold such a key puts it in `yaml_lint_files`. `runner/core` builds `yq_restyle` from `yaml_misread` before reading `bin/settings`, so setting `yaml_misread` there changes this pass alone, and `yaml_misread=` turns it off.

`files_sorted ARG...` prints what `find ARG...` finds, sorted, and `files_shebang LANG [--recursive] [--may-be-empty] DIR...` prints each file in each `DIR` whose first line is a `LANG` shebang, or for bash a `# shellcheck shell=bash` directive, failing, unless `--may-be-empty` is given, where a `DIR` holds none. `found TEST...` prints each file a search with the `find` tests given finds, and `found_scripts REGEX TEST...` also each other whose first line matches the extended regex `REGEX`.

`skip_paths` holds what every search leaves out, each word a path from the root, or a glob as `find -path` reads one, left out with all below it: by default `.git`; `lib` and each submodule `.gitmodules` names, each checked in its own repository; each `*.lock`, which a tool writes whole, as `docker/upgrade` writes its `FILE.lock/`; and each `.terraform`, which `terraform init` writes. Where the tree holds no `.gitmodules`, as in an image whose `.dockerignore` leaves out dot paths, a submodule outside `lib/` needs a word of its own. `bin/settings` may add to it, such as `skip_paths+=(config)`, or set it whole, `skip_paths=('*')` turning every search off.

A set names fixed files with `printf '%s\0'` and found ones with these helpers:

```sh
md_files() {
    printf '%s\0' README.md
    files_sorted doc -name '*.md'
}
shell_files() {
    files_shebang bash bin
}
```

A hook is a function `bin/settings` may define: `lint_extra` and `format_extra` run after the passes, for passes of the repository's own. A step that must run before the passes goes in the make target, ahead of `bin/lint` or `bin/format`.

`skip_checks`, empty by default, names checks for `check` to skip, each as a failed run names it, such as `skip_checks=(hadolint dockerfile-pins)`, the rest of each pass still running. A name covers every check of that name, a hook's included: `yamllint` runs in four passes, `repeat-keys` in each pass yq or jq lays out, `misread-keys` in each yq lays out, `json-values` in each jq lays out, `shellcheck` and `shfmt` in the shell and direnv passes, `uses-pins` in the workflow and action passes, `needs-skipped`, `artipacked`, and `packages-write` in the workflow pass, `prettier` in the JSON with comments, CSS, HTML, and TypeScript passes, `mdformat-config` in each runner's Markdown pass, and in `bin/format` `yq` in the YAML and unsorted YAML passes and `jq` in the JSON and ordered JSON passes, the workflow pass naming its yq `workflow-yq`. `bin/lint` also runs two checks outside any set: `vault-unnamed` (*Checking Ansible*), and `review-copy`, which compares `.github/workflows.new/review.yml` where a proposal is pending, or else `.github/workflows/review.yml` where it exists, with the library's `github/review.yml` (*Setting a Repository Up*). `bin/lint`'s Dockerfile pass runs `lint/dockerfile-pins` as `dockerfile-pins`, `lint/lock-unused` as `lock-unused`, and `lint/lock-installs` as `lock-installs`. In `bin/format`, `format-sandbox` names the checks before any pass that the container has no network and can write no make file the host runs, and a skipped `repeat-keys` or `misread-keys` holds back no rewrite, and in `bin/lint` a skipped `taplo-schemas` lets `taplo lint` run under a config that leaves schemas on, such as one naming a schema the image holds, and a skipped `taplo-lint` skips `taplo-schemas` too. A repository whose `upgrade` target is unrelated to the library's, such as a database's, skips `upgrade-include`.

`bin/settings` may set again, or add to with `+=`, these arrays, which `runner/core` sets first:

```sh
shellcheck_args=(-x -P SCRIPTDIR)
shfmt_args=(-i 4)
dockerfmt_args=(--newline)
jq_args=(--sort-keys .)
jq_ordered_args=(.)
yq_args=("sort_keys(..) | $yq_restyle")
yq_unsorted_args=("$yq_restyle")
yamllint_args=(--strict)
actionlint_args=(-ignore '^unexpected key "queue" for "concurrency" section\.')
mdformat_args=()
ruff_args=(--extend-select 'PERF,RUF100,E501')
compose_cmd=(docker-compose)
ansible_env=()
ansible_lint_args=(--strict --exclude lib/ --exclude 'group_vars/*/*vault.yml')
kubeconform_args=()
xmlwf_args=(-n -k)
tsc_args=(--strict)
```

`shellcheck_args` serves `shell_files` and `envrc_files`, following each sourced file, found from the sourcing script's own directory, so a repository needs no `.shellcheckrc` for either. ShellCheck still reads a repository's `.shellcheckrc` alongside it: its directives apply, a `source-path` there adds to `SCRIPTDIR`, and `external-sources=false` there turns `-x` off. `jq_args` serves `json_files`, `jq_ordered_args` `json_ordered_files`, `yq_args` `yaml_files`, and `yq_unsorted_args` `yaml_unsorted_files`. `workflow_yq_args` serves `workflow_files`; where `bin/settings` leaves it as it is or unsets it, `runner/core` sets it to `yq_args` once `bin/settings` has run, so a change to `yq_args` reaches the workflows too. Until then it holds a placeholder, so the runners refuse a `bin/settings` adding to it, and a repository sets it whole from another array, such as `workflow_yq_args=("${yq_unsorted_args[@]}")`, which keeps the workflows' keys in their own order, or `workflow_yq_args=(-I4 "${yq_args[@]}")`. Each yq array runs `yq_restyle`, which resets every style as `-P` does, then double-quotes each string the regex `yaml_misread` matches, one PyYAML or Ruby's Psych reads as another type, such as `1:20` or `:sym`, so `bin/format` keeps the quotes `-P` would drop and `bin/lint` calls such a value written plain unformatted. A repository adds an option to any of them by putting it first, such as `yq_args=(-I4 "${yq_args[@]}")`, and drops the quoting by setting the array without `yq_restyle`, such as `yq_args=(-P 'sort_keys(..)')`. `actionlint_args` ignores a `queue` key under `concurrency`, which GitHub documents and actionlint rejects (rhysd/actionlint#654), and also holds `-config-file` naming `.github/actionlint.yaml` or else `.github/actionlint.yml` where one exists, since actionlint finds a config only beside `.git`, which the image leaves out; setting the array whole drops both. A repository whose pyflakes command has another name, such as Debian's `pyflakes3`, gives it as `actionlint_args+=(-pyflakes pyflakes3)`, and one turning the rule off gives `-pyflakes ''`, or `-shellcheck ''` for ShellCheck's. `yamllint_args` also holds `-d` with yamllint's default config, save that one space may come before an inline comment, as yq writes it, where the repository has no `.yamllint`, `.yamllint.yaml`, or `.yamllint.yml` at its root and `YAMLLINT_CONFIG_FILE`, in the environment or exported by `bin/settings`, is unset or empty, since `-d` makes yamllint ignore such a file and the one the variable names; a repository with either sets `comments: {min-spaces-from-content: 1}` under its `rules` to accept the same. yamllint refuses `-d` beside `-c`, so a repository giving `-c` sets the array whole, which drops the `-d`. `mdformat_args` holds `--wrap no`, one paragraph per line, where the repository has no `.mdformat.toml` at its root, since mdformat's options override its config; a repository with one sets `wrap = "no"` there to keep the same, mdformat's own default being `keep`. mdformat reads the `.mdformat.toml` nearest each file, so a repository keeping one only below its root sets the array whole, such as `mdformat_args=()`, to leave it in force. A repository wanting lines wrapped sets `wrap` to a width in its `.mdformat.toml`, or the array to `(--wrap 80)`. Since an option overrides a config unseen, and a config setting no `wrap` takes mdformat's default, `keep`, which passes any wrapping, the Markdown pass fails, as `mdformat-config`, on each `.mdformat.toml` mdformat reads for a file of the set, the nearest above it, that sets `wrap` where `mdformat_args` holds `--wrap`, or that sets none where it holds none, reading each with `python3`, 3.11 or later; such a config writes out `wrap = "no"`, or `wrap = "keep"` where any wrapping is meant. `ruff_args`, which `bin/lint` gives `ruff check` and `bin/format` `ruff check --fix-only`, adds ruff's performance rules, its check for unused `# noqa` directives, and its line-length check to what the repository's ruff config selects. Since ruff's options override its config, an `ignore` there cannot drop them; a repository drops one by setting the array, such as `ruff_args=(--extend-select 'PERF,RUF100')`, or all three with `ruff_args=()`. `tsc_args`, which `bin/lint` gives tsc before `-p`, holds `--strict`, which overrides any `strict` setting in a project's config; a repository drops it with `tsc_args=()`. `compose_cmd` runs the standalone Compose. `ansible_env` holds `NAME=VALUE` words for ansible-lint's environment, such as `ANSIBLE_CONFIG=play/ansible.cfg`, and `ansible_lint_args` the options `ansible/test` and `ansible/format` give it before the paths: warnings failing, and `lib/` and `group_vars/*/*vault.yml` left out (*Checking Ansible*). `kubeconform_args`, empty by default, is what `bin/lint` gives `lint/kubernetes`, any word of it replacing that script's defaults, so it must give `-strict` and `-schema-location` (*Checking Kubernetes Manifests*). Every other argument is fixed, but a function `bin/settings` defines in a tool's name runs in its place wherever `check` runs that tool by name, such as `hadolint() { command hadolint --ignore DL3008 "$@"; }`.

Any function `runner/core` defines may be defined again too. `bin/settings` sets no variable the runners keep for their own: `prog`, `settings`, `lib`, `failed`, `check_job`, `yamllint_default`, `f`, `project`, `yq_yaml`, `t`, `tests`, `listed`, and each set's name without `_files`, such as `md`; nor does it define a function the runners define after reading it, which would replace its own, so the runners refuse one, naming it: `unrepeated`, `unmisread`, `terraform_fmt`, and `main` in `bin/format`, and `misread_keys`, `actionlint_in`, `vault_unnamed`, `semistandard_strict`, `compose_config`, `json_values`, `upgrade_include`, `taplo_lint`, `review_form`, and `review_copy` in `bin/lint`.

`check NAME COMMAND...` runs a command as the pass `NAME`, its stdout and stderr those of the run: a failure is recorded and the run goes on, so every pass reports, and the run ends by naming each pass that failed and exiting 1. The command reads `check`'s own stdin and runs as a background job, so errexit applies: a function run through it fails at its first failing step, and nothing it sets reaches the run. A `check` within the command that fails ends it, failing the outer pass, since its own record would end with the job. Where `check` itself runs from an `if` or left of `||`, bash keeps errexit off even in the job, so a function run so tests each of its own steps. taplo runs at `RUST_LOG=warn`, which hides its log lines at `INFO`.

`say FORMAT [ARG...]` prints a heading, such as `lint: checking 2 link file(s)`, through `printf`, after a blank line, so what the pass before it printed never runs into it. A hook prints its headings through it and runs its commands through `check`:

```sh
lint_extra() {
    say 'checking links'
    check links bin/links
}
```

`collect ARRAY [--may-be-empty] COMMAND...` runs the command, such as a set, in a subshell and reads its NUL-separated output into the array named `ARRAY`, whose name must not start with `collect_`. It ends the run where the command fails or, without `--may-be-empty`, prints nothing.

`rewrite FILE COMMAND...` runs the command with the file on stdin and writes its output back only where it differs, through the same inode, so a mount of the file alone sees the change. It returns 1 where the command or the write fails, restoring the original after a failed write or naming the copy that holds it. A format hook runs it through `check`, as `check NAME rewrite FILE COMMAND...`.

`bin/format` writes to the tree through the mounts of the Compose service it runs in; what it writes anywhere else stays in the container's copy. The service mounts each directory and top-level file the format passes write, `.github` among them where the repository has workflows. A formatter can read anything mounted, so the service has no network and mounts no directory holding an untracked credential; and it can write anything mounted, so each make file inside a mounted directory is mounted again read-only, since the host's next `make` runs it:

```yaml
services:
  tooling:
    network_mode: none
    volumes:
      - ./.github:/home/x/r/.github
      - ./Dockerfile:/home/x/r/Dockerfile
      - ./bin:/home/x/r/bin
      - ./src:/home/x/r/src
      - ./src/Makefile:/home/x/r/src/Makefile:ro
```

Before any pass, `bin/format` checks the network and the make files, failing as `format-sandbox`, and formatting nothing, where `/sys/class/net`, which lists only `lo` in a service with `network_mode: none`, is missing or lists another network device, or where a make file, a name make reads by default or a `*.mk`, that the searches find, or in `lib/` or a submodule, since the host's `make` includes `upgrade.mk` from `lib/`, is writable on its mount, as `/proc/self/mountinfo` tells, unless that mount is the container's root, which holds the image's copy, a tmpfs, or a Docker volume, naming the `:ro` line to add for each. A repository leaves a make file it does not keep, such as one under `node_modules`, out through `skip_paths`, and one running `bin/format` outside a container sets `skip_checks+=(format-sandbox)`.

A format pass must write each file it formats, so other files the host runs stay writable where a pass rewrites them, such as the Compose file, the `Dockerfile`, and scripts a make target runs. That is a risk taken knowingly: a buggy or compromised formatter could change them, and `make upgrade` builds and runs them in `make test` straight after `make format`, before anyone reviews the change.

```make
format:
	docker compose run --rm --build -T tooling format
```

`bin/test [TEST...]` runs `test_lint`, by default the `lint` beside the path it was run as, `bin/lint` for `bin/test`, unless tests are named, then through `testing/run` the tests the set `test_files` lists, or those of them named, refusing any other, as many at a time as there are CPUs, or as `PYTEST_XDIST_AUTO_NUM_WORKERS` gives. A test is an executable file. `bin/test` refuses, before the lint or any test runs, a `test_files` naming a symbolic link or a path whose real path lies outside the tree, naming each, as `bin/lint` and `bin/format` refuse such a set. `test_files`, by default every `test/**/*.test`, dot paths included, and `test_lint` may be defined again in the `settings` beside the runner, which `bin/test` reads as `bin/lint` does:

```sh
test_files() {
    files_sorted spec -name '*_test.sh'
}
```

`test_lint() { :; }` there runs the tests alone, such as where CI runs the lint as a job of its own.

A repository whose tests are not executable files, or that has none, writes its own `bin/test` in place of the link. It may source `runner/core` for the settings, `check`, and `say`, ending with `finish`, which exits 1 naming each pass that failed.

A test sources `testing/harness`, which gives it the scratch directory `$test_tmp`, removed on exit, with `$test_tmp/path` first on `PATH`, runs any `test_cleanup` it defines on exit, then exits 1 in place of 0 where any case failed, even in a subshell or a pipeline or in a test that exits before `test_finish`, and gives it these functions:

- `test_check CASE STATUS STDOUT STDERR COMMAND...`: runs the command with no stdin and fails the case unless it exits `STATUS` with that stdout and stderr, each compared whole, trailing newlines aside
- `test_usage CASE USAGE COMMAND...`: fails the case unless the command exits 2 with no stdout, nothing but `Usage: USAGE` on stderr, and no call to any fake
- `test_stub [--stdin] NAME [CODE]`: writes a fake `NAME` on `PATH` that logs each call's arguments, shell-quoted, as a line of `$test_tmp/NAME.calls`, then runs the Bash code `CODE`; with `--stdin` it also appends its stdin to `$test_tmp/NAME.stdin`
- `test_calls CASE NAME [LINE...]`: fails the case unless the calls logged for `NAME` are exactly the lines given, then empties the log
- `test_fail CASE MESSAGE`: reports a failure of the case at once and records the case in `$test_tmp/.failures`
- `test_finish`: exits 1 where any case failed, else 0

## Upgrading the Library

`make upgrade` runs four steps in turn. First, `upgrade-pre` moves the submodules. Next, `upgrade-pin` re-pins the repository's own `Dockerfile` and workflows. Next, each target that `UPGRADE_STEPS` names runs. These targets are the repository's own steps, such as `upgrade-providers` in the block below, and the library's `upgrade-workflows-propose` where the repository opts in. Last, `upgrade-post` runs the repository's own `build`, `format`, and `test` targets, each of which must exist, empty where it has nothing to do, and be phony where a path of its name is at the root, such as a `test/` directory, since make would otherwise take it as up to date, then commits the result with the message `UPGRADE_MESSAGE` gives. The steps after `upgrade-pre` run in a make that reads the make files afresh, `upgrade-rest`, so where `upgrade-pre` moves the library, or another submodule whose make files the `Makefile` includes, those steps and the targets `UPGRADE_STEPS` names come from the new commit. `make upgrade` never pushes.

A repository's `Makefile` takes these targets from the library's `upgrade.mk` through the block below. Place the block after the `Makefile`'s first target, so that target stays the default goal. Placed before it, the block would have a bare `make` build nothing or run a whole upgrade, so make fails as it reads `upgrade.mk` unless a target before the block, or `.DEFAULT_GOAL` set before the `include`, has given the default goal:

```make
UPGRADE_STEPS = upgrade-providers

# Checks the library out on a fresh clone, since make first runs the rule for an
# included file that is missing. The -c settings refuse to fetch it unencrypted,
# as the library's own scripts do. Under make -B, which runs it every time, the
# test leaves a checkout already there alone.
lib/shell-common/upgrade.mk:
	test -e lib/shell-common/.git || git -c protocol.http.allow=never -c protocol.git.allow=never -c protocol.ftp.allow=never submodule update --init lib/shell-common
include lib/shell-common/upgrade.mk
upgrade-providers:
	git update-index --add --cacheinfo \
		"100644,$$(git hash-object -w --stdin </dev/null),.terraform.lock.hcl"
	lib/shell-common/terraform/upgrade linux_amd64 darwin_arm64
```

Each setting may go before or after the `include`:

- `UPGRADE_SUBMODULES`: the submodules `upgrade-pre` checks out and moves, the library alone by default
- `UPGRADE_HOLD`: the submodules held back, each named from the top exactly as git spells its path, as `lib/x` or `api/lib/x`, never `./lib/x` or `lib/x/`. `upgrade-pre` checks out each one `UPGRADE_SUBMODULES` also names, with or without a leading `./` or trailing `/`, but does not move it, and refuses one that is not then a checked-out submodule's root, so a mistyped one holds nothing back unseen. A repository sweeps projects where `UPGRADE_PROJECTS` names any. In such a repository, `projects-upgrade` also passes each held submodule to `project/upgrade-pull` as `--hold`, which refuses, before anything moves, a hold that no `--hold` names, and a hold is set in the `Makefile`, since one given on make's command line reaches each listed project's `make upgrade` too, in place of the project's own, and its `upgrade-pre` reads it from the project's top
- `UPGRADE_PIN_ARGS`: the files `upgrade-pin` re-pins with `docker/upgrade`, by default `Dockerfile` and each workflow in `.github/workflows/`; set empty, `upgrade-pin` re-pins nothing, so a step of the repository's own can run before the re-pinning, named in `UPGRADE_STEPS` ahead of a target of its own running `lib/shell-common/docker/upgrade`
- `UPGRADE_PIN_SKIP`: the tracked files holding a `# TRACK` line that `upgrade-pin` leaves as they are, such as a document's examples, empty by default
- `UPGRADE_STEPS`: the targets run in turn after the re-pinning
- `UPGRADE_MESSAGE`: the message `upgrade-post` commits the result with, `Upgrade pins` by default
- `UPGRADE_PROJECTS`: whether the repository sweeps projects, on by default where its `.projects` file lists any (*Working across Projects*). On, it names every listed project, in any order, `make upgrade` runs `projects-upgrade`, `upgrade-pre` refuses a submodule checked out at a commit other than the one the repository records, and `upgrade-post` leaves each listed project's moved pointer uncommitted. Set empty, none of the three applies, so a repository that keeps `.projects` only for `project/each` or `project/release` upgrades itself alone, as one without `.projects` does. Each of the three refuses any other value, since the sweep moves every listed project, so a subset would commit a swept project's pointer before its own commits merge

`upgrade-pre` refuses a tree with changes, staged or untracked included. The repository may itself be a project that another repository sweeps (*Working across Projects*). That sweep moves the project's submodules before it runs `make upgrade` in the project. So `upgrade-pre` passes over a submodule checked out at a commit other than the one the repository records. A repository that sweeps projects refuses such a submodule instead, whatever `ignore` setting `.gitmodules` or Git's configuration gives. `upgrade-pre` also refuses changes inside each submodule, at any depth, staged or untracked included, whatever `ignore` setting `.gitmodules` or Git's configuration gives, since the upgrade builds and tests them but commits only the commit the repository records. It refuses a held submodule's work in progress too, and the directory a nested submodule leaves behind once its parent moves to a commit that drops it: delete that directory by hand. It refuses, too, a submodule inside a submodule checked out at a commit other than the one its parent records, since no commit of the repository's can record that commit, save inside a submodule `UPGRADE_SUBMODULES` names, where it then checks each one out at the commit recorded. `upgrade-pre` then checks out each submodule `UPGRADE_SUBMODULES` names, and each inside it, at the URL `.gitmodules` gives, so a fresh clone has them. It refuses one whose remote is not at that URL, held or not, and changes inside `lib/shell-common`, since the upgrade runs it. It then creates the file `lib-shell-common/upgrading` in Git's directory for the worktree, which `git rev-parse --git-path lib-shell-common/upgrading` names. `upgrade-post` refuses to run without this file, so `upgrade-post` runs only once an upgrade has begun in that worktree. Last, `project/submodule-upgrade` moves each submodule not held, fast-forward only, to the head of its own remote's default branch, or of the branch `.gitmodules` names for it, as `git config -f .gitmodules submodule.lib/shell-common.branch BRANCH` sets. A branch of `.`, which git reads as the repository's current branch, counts as none, since a sweep runs on feature branches whose pushes no review has passed. `upgrade-pin` then re-pins the files `UPGRADE_PIN_ARGS` names with `docker/upgrade` (*Pinning Versions*). First, unless `UPGRADE_PIN_ARGS` is empty, it refuses, naming each, a file git tracks outside any submodule that holds a `# TRACK` line but that neither `UPGRADE_PIN_ARGS` nor `UPGRADE_PIN_SKIP` names, so no file's pins freeze unseen.

`upgrade-post` commits every change to a tracked file, which is any file in the index, but no untracked file, and refuses, naming each, an untracked file the ignore rules do not exclude, since `upgrade-pre` refused any at the start, so the upgrade wrote it. `docker/upgrade` puts each lock file in the index before writing it (*Pinning Versions*). A step of the repository's own must likewise put each file it creates in the index, as an empty file, before creating it, with `git update-index --add --cacheinfo "100644,$(git hash-object -w --stdin </dev/null),PATH"`, `PATH` being from the repository's root, as `upgrade-providers` does. The file is then committed with the pins or removed by `upgrade-discard`, wherever the step stops.

`upgrade-workflows-propose`, named last in `UPGRADE_STEPS` so it takes each step's changes, moves each change the upgrade made to a workflow in `.github/workflows/` into a proposal. It is for an upgrade pushed by one who cannot change `.github/workflows/`, such as with a credential lacking GitHub's `workflow` scope, named in `UPGRADE_STEPS` where every upgrade is pushed so, or else run for one upgrade taken a step at a time, after the targets `UPGRADE_STEPS` names and before `make upgrade-post`. It writes the workflow whole to the same path in `.github/workflows.new/`, putting the proposal in the index first so `upgrade-post` commits it, then restores the workflow. `github/workflows-pending` then fails CI until the proposal is moved into place (*Checking for Workflow Proposals in CI*). Where a changed workflow's proposal is already there, committed or untracked, the step stops, changing nothing: carry the workflow's changes into the proposal by hand and restore the workflow with `git checkout HEAD -- .github/workflows/NAME`, then rerun the step, which moves each other workflow's changes, then finish.

Where a step of the repository's own stops, fix it, then rerun it and each step after it, then finish. Where the build or tests fail, fix them, then finish. To finish:

```sh
make upgrade-post
```

To abandon the upgrade instead, run `upgrade-discard`. It discards every change to a tracked file, removing each new file in the index, such as a lock file `docker/upgrade` wrote. It then returns each submodule `UPGRADE_SUBMODULES` names, and each inside it, to the commit its parent records, refusing one whose remote is not at the URL `.gitmodules` gives:

```sh
make upgrade-discard
```

`upgrade-discard` leaves each untracked file. A step of the repository's own leaves one where it stops after writing a file but before putting it in the index. The next `upgrade-pre` refuses while one is there, unless `.gitignore` ignores it.

An upgrade re-pins the workflows a repository already has and adds none, so it never adds or refreshes the review gate's workflow: a repository copies `github/review.yml` when it adopts the gate (*Setting a Repository Up*), and again whenever the template changes other than in its two `# TRACK USES` pins, `bin/lint` failing until it does (*Setting a Repository Up*).

In a repository that sweeps projects, `make upgrade` runs the sweep, `projects-upgrade`, between `upgrade-pre` and `upgrade-pin` (*Working across Projects*).

### Replacing Removed Scripts and Settings

A `Makefile` written before the library had `upgrade.mk` defines its own upgrade targets. Those that run a script now gone, such as `docker/upgrade-guard`, or give `docker/upgrade` an option it no longer takes, such as `--record`, stop `make upgrade` just after it has moved the submodules. Those that do not stop it still need replacing (*Keeping a Repository's Own Files in Step*). In a repository that sweeps projects, each listed project needs the same changes, since the sweep runs each project's own `make upgrade`. Each dropped name, and what replaces it:

- the `Makefile`'s own upgrade targets: the `include` and settings that *Upgrading the Library* shows, with each step of the repository's own named in `UPGRADE_STEPS`; in a repository that sweeps projects, also the `projects-upgrade` target that *Working across Projects* shows; delete the old `upgrade`, `upgrade-pre`, `upgrade-pin`, `upgrade-post`, `upgrade-check`, `upgrade-commit`, and `upgrade-discard` targets and their `.PHONY` entries
- `docker/upgrade-guard`, `docker/upgrade-commit`, `docker/upgrade-discard`, and `docker/upgrade --record RECORD`, which those targets ran: as for the targets, above
- `STEP | docker/upgrade-record RECORD PATH...`, in a step of the repository's own: `STEP`, each `PATH` first put in the index as *Upgrading the Library* shows; name the step's target in `UPGRADE_STEPS`
- `lib/shell-common/runner/NAME` run by path, from a wrapper `bin/NAME`, a `Makefile`, or a Compose command: `bin/NAME` as a link to it beside `bin/settings`, anything a wrapper set up moving into `bin/settings`, since a runner reads the `settings` beside the path it was run as
- `runner/format-host RUN_OPTION... -- SERVICE COMMAND...`: `docker compose run --rm RUN_OPTION... SERVICE COMMAND...`, the service mounting each directory and top-level file `COMMAND` writes, which `runner/format-host` bound by itself (*Linting and Formatting a Repository*)
- `docker/build-dev-latest-nopush` and `docker/build-dev-stable-nopush`: `docker/build dev`
- `docker/build-dev-latest` and `docker/build-dev-stable`: `docker/build dev --push`
- `docker/build-prd-latest` and `docker/build-prd-stable`: `docker/build prd --push`
- `docker/build-tags`, which pushed: `docker/build-tags --push`
- `docker/build-tags-nopush`: `docker/build-tags --no-push`
- `docker/login`: `printf '%s' "$DOCKER_PASSWORD" | docker login -u "$DOCKER_USERNAME" --password-stdin REGISTRY`, `REGISTRY` the registry host `.dockerrepo` names, left out for Docker Hub
- a package's *Inherit access from repository* turned off and the repository given only Read under *Manage Actions access*, as the old image-push advice had it: Write for the repository there again, or the workflow token's pushes fail (*Building and Pushing Images*)
- `lint/dockerfile-locks`: none; delete its `# dockerfile-locks ignore:` lines
- `stage=STAGE` on a `# TRACK LOCK` line: `from=IMAGE:TAG`, as the stage's `# TRACK FROM` line names it, or nothing in a file with one `# TRACK FROM`; a lock in an image whose `# TRACK FROM` is held back is held back too (*Holding a Pin Back*)
- `lint/yaml-keys [--keep-order | -- YQ_ARG...]`: `lint/form-diff yq -p yaml -o yaml` followed by `"${yq_args[@]}"`, `"${yq_unsorted_args[@]}"`, or `YQ_ARG...`, as `runner/lint` runs it (*Checking a File's Form*)
- `lint/json-keys [--keep-order | -- JQ_ARG...]`: `lint/form-diff jq --sort-keys .`, `jq .`, or `jq JQ_ARG...`
- `testing/run PROGRAM` naming no test: `bin/test`, linked to `runner/test`, or `testing/run PROGRAM TEST...` naming each
- `ansible/test [PATH...]` and `ansible/format [PATH...]` run other than by `bin/lint` and `bin/format`: `ansible/test --strict --exclude lib/ --exclude 'group_vars/*/*vault.yml' -- [PATH...]`, the options the runners pass as `ansible_lint_args`, and the same for `ansible/format`
- `lint/markdown-links`: none
- `md_links_files` and `format_before` in `bin/settings`, which the runners refuse: delete both; a `format_before` step moves into the `format` target, ahead of `bin/format`
- the default `workflow_files` and `vault_files`, which ran where `bin/settings` left them undefined: `workflow_files() { workflow_found; }` in a repository with workflows and `vault_files() { vault_found; }` in one with `group_vars/*/*vault.yml` files; a definition printing nothing, such as `workflow_files() { :; }`, now fails the run, so delete it (*Linting and Formatting a Repository*)
- `workflow_files_found`, the search a `workflow_files` of the repository's own called: `workflow_found`
- `kubernetes/schemas SWAGGER DIR`: none; the `Dockerfile` fetches the `vVERSION-standalone-strict/` schemas (*Checking Kubernetes Manifests*)
- `project/build`: the `projects-build` target, each listed project declaring `build`, empty where it has nothing to do (*Working across Projects*)
- `project/upgrade`: the `projects-upgrade` target, each listed project declaring `upgrade` too; with `--from PROJECT`, `project/each-without-project --from PROJECT make upgrade`, then `make projects-upgrade-post`; with `--skip-upgrade`, `make projects-upgrade-post`
- `project/release-create-latest [TAG]`: `project/release latest [TAG]` (*Releasing*)
- `project/release-create-stable [TAG]`: once pull requests have merged `HEAD` into `testing` and `stable`, `project/release --check testing [TAG]`, then `project/release stable [TAG]`, from that `HEAD`
- `project/release-assert`, `project/release-branch-ready --check BRANCH`, and `project/tag-create --check TAG`: `project/release --check BRANCH TAG`
- `project/tag-create TAG`: `project/release BRANCH TAG`
- `project/release-branch-ready BRANCH` and `project/release-commit-submodules TAG`: a pull request merging `HEAD`, with the moved pointers committed, into `BRANCH` (*Releasing*)
- `project/tag-create --no-push TAG`: `project/each git tag -s TAG -m TAG`, since `project/release` pushes
- `project/tag-list-origin`: `git ls-remote --refs --tags origin`
- `github/workflows-approve`: none
- `github/tags-fetch`: `github/tag-describe`, its checkout taking `fetch-depth: 0` and no `GH_TOKEN` (*Building and Pushing Images*)
- `review/codex/code` and `review/codex/security` required on a branch other than the default: `review/codex/code@BRANCH` and `review/codex/security@BRANCH`, in a ruleset of that branch's own (*Setting a Repository Up*); until then the review gate fails the checks there
- the review action's `app` and `checks` inputs, and `github/review-gate`'s `APP`: none; the action fails when given either, so copy the template again during the upgrade, as set out below this list

A repository whose review workflow gives the action `app` or `checks` copies `github/review.yml` again during the upgrade. Run the upgrade's steps one at a time in place of `make upgrade`. First, run `make upgrade-pre`, then, in a repository that sweeps projects, `make projects-upgrade`. Next, copy `github/review.yml` to `.github/workflows/review.yml` (*Setting a Repository Up*). Then run `make upgrade-pin`, each target that `UPGRADE_STEPS` names, and `make upgrade-post`. `upgrade-pin` re-pins the new copy, and `upgrade-post` commits it with the pins.

The new copy reads the review app's private key from the secret `REVIEW_APP_PRIVATE_KEY` of the `review` environment. Generate a new private key for the app and store it there before the upgrade's commit is merged (*Setting a Repository Up*), since any branch's workflow could read the old one, and anyone holding it can post passing review checks. Once that commit is merged, delete the repository secret `REVIEW_APP_PRIVATE_KEY`, whose presence fails the new copy's `key` job, so that its `review` job runs; the `review` environment keeps its own secret of that name. Once every repository the app serves holds the new key, delete the old one on the app's settings page. Also delete the variable `REVIEW_GATE_CHECKS`, and drop from the ruleset each check that `checks` named, since nothing posts those checks now.

### Passing the Checks an Upgrade Adds

These checks are new or stricter:

- `bin/lint` fails, as `vault-unnamed`, where `vault_found` finds a `group_vars/*/*vault.yml` file and `bin/settings` leaves `vault_files` undefined (*Checking Ansible*): define `vault_files() { vault_found; }`, or, where the files are plain YAML with values encrypted one by one, set `skip_checks+=(vault-unnamed)`
- `bin/lint` fails, as `review-copy`, where `.github/workflows/review.yml`, or a proposal of it pending in `.github/workflows.new/`, differs from the library's `github/review.yml` in more than its commit pins, showing the difference (*Setting a Repository Up*): copy the template again, or, where the difference is meant, set `skip_checks+=(review-copy)`
- `bin/lint`'s Dockerfile pass runs `lint/dockerfile-pins` (*Linting and Formatting a Repository*): pin each `FROM` by digest, under a `# TRACK FROM` line where `docker/upgrade` is to move it, take a `COPY --from=` or mount's image through a stage so pinned, and drop any `# syntax=` line not pinning its frontend image by digest, for BuildKit's built-in frontend; `make upgrade` re-pins only `FROM` lines, so a pinned `# syntax=` stays as committed
- `bin/lint` fails, as `upgrade-include`, where a file of `make_files` defines an `upgrade` target and none includes `upgrade.mk`, as a `Makefile` keeping upgrade targets of its own does, which skip every check `upgrade-pre` makes (*Replacing Removed Scripts and Settings*): replace them with the block *Upgrading the Library* shows, or, where the target is unrelated, such as a database's, set `skip_checks+=(upgrade-include)`
- `lint/dockerfile-pins` names a `# syntax=`, `# check=`, or `# escape=` parser directive below a line other than one, a leading `#!` line aside, since BuildKit reads it there as a comment (*Linting and Formatting a Repository*): move it above every other line but a leading `#!` one
- `bin/lint`'s Dockerfile pass fails, as `lock-unused`, a `# TRACK LOCK` line whose lock no instruction names (*Locking Python and npm Tools*): install from the lock by its path, as the patterns do, drop the line, or, where an instruction builds the lock's path from a variable, such as `/lock/$NAME`, set `skip_checks+=(lock-unused)`
- `bin/lint`'s Dockerfile pass fails, as `lock-installs`, a `RUN` in a Dockerfile with a Debian, Ubuntu, or Fedora lock that installs a `.deb` or `.rpm` file without `sha256sum` or, for a `.rpm` file, `_pkgverify_level all` (*Installing Locked Fedora Packages*): check the files against the lock as the patterns do, or, where a step of the repository's own checks them otherwise, set `skip_checks+=(lock-installs)`
- `bin/lint`'s workflow pass runs `lint/uses-pins`, as does the action pass `action_files() { action_found; }` turns on (*Linting and Formatting a Repository*): pin each `uses:` by full commit SHA, under a `# TRACK USES` line where `docker/upgrade` is to move it, and each `docker://` image by digest, by hand, since `make upgrade` re-pins no image there
- `bin/lint`'s workflow pass runs `lint/needs-skipped` (*Linting and Formatting a Repository*): give each job it names an `if` testing its needs' results, as `!cancelled() && needs.X.result == 'success'`, or, where a job it waits on directly is meant to be skipped at times, as `build` waits on `cache`, `!cancelled() && (needs.cache.result == 'success' || needs.cache.result == 'skipped')` (*Building and Pushing Images*); or write `success()` where being skipped along with it is meant
- `bin/lint`'s workflow pass runs `lint/artipacked`, which runs zizmor (*Linting and Formatting a Repository*): install zizmor in the image, from a lock such as `# TRACK LOCK zizmor pypi:zizmor` (*Installing a Locked Python Tool*), and set `persist-credentials: false` on each checkout it names, or, where a later step needs the checkout's token, put `# zizmor: ignore[artipacked]` on its `uses:` line
- `bin/lint`'s workflow pass runs `lint/packages-write` (*Linting and Formatting a Repository*): grant `packages: write` only in a job whose `if` limits it by `github.event_name`, `github.ref_type`, or `github.ref`, such as to a push, as *Building and Pushing Images* lays out, or, where the repository pushes images from pull requests, such as previews, set `skip_checks+=(packages-write)`
- `bin/lint` and `bin/format` refuse a set, and `bin/test` its `test_files`, naming a symbolic link or a path outside the tree (*Linting and Formatting a Repository*): name the file by its real path in the tree, leave it out, or define `in_tree() { :; }` to turn the check off
- `bin/lint` and `bin/format` refuse a YAML or JSON file of their sets that repeats a key, which `bin/format` leaves unwritten (*Linting and Formatting a Repository*): drop the repeat, or leave the file out of those sets, a YAML one in `yaml_lint_files`
- `bin/lint` and `bin/format` refuse a YAML file of their sets holding a key that yq writes plain and `yaml_misread` matches, such as `1:20`, which `bin/format` leaves unwritten (*Linting and Formatting a Repository*): put the file in `yaml_lint_files`, or set `yaml_misread=` to turn the check off
- `bin/lint` fails the `semistandard` pass on a warning, such as a rule semistandard warns of, like `no-var`, or a named file it ignores without linting it, like one under `vendor/` or a `*.min.js` (*Linting and Formatting a Repository*): fix what it warns of, and leave such files out of `js_files`, through `skip_paths` or a set of the repository's own
- `bin/lint` and `bin/format` have Prettier take every file of `css_files` and `html_files`, where it skipped one that `.gitignore` or `.prettierignore` matches or under `node_modules/`, so `bin/lint` fails, and `bin/format` rewrites, such a file out of form, such as build output (*Linting and Formatting a Repository*): leave it out of those sets, through `skip_paths` or a set of the repository's own
- `bin/lint` fails a Compose file on any warning Compose writes, such as of a `version:` key or of a `${VAR}` unset in the image with no default (*Linting and Formatting a Repository*): drop the `version:` key, and give each variable a default, as `${VAR:-1000}`, or `${VAR:-}` where blank is meant, since `${VAR:?}` fails wherever it is unset, the image's lint included
- `bin/lint` fails, as `json-values`, a file of `json_files` or `json_ordered_files` holding no JSON value or several, such as an empty file or JSON Lines named `*.json` (*Linting and Formatting a Repository*): leave it out of those sets, through `skip_paths` or a set of the repository's own
- `bin/lint` fails the `kubeconform` pass where `kubeconform_args` leaves out `-strict` or `-schema-location` (*Checking Kubernetes Manifests*): restate the default, or opt out with `-strict=false` or `-schema-location default`
- `bin/lint` fails, as `taplo-schemas`, where the taplo config `TAPLO_CONFIG` names, or else a `.taplo.toml` or `taplo.toml` in the nearest directory holding one, from the root up, leaves schemas on, running no `taplo lint`, which would fetch any schema a file names (*Linting and Formatting a Repository*): set `enabled = false` under `[schema]`, or, where the lint needs a schema the image holds, set `skip_checks+=(taplo-schemas)`; where the repository has such a config, the pass now runs jq, so add jq to the image that lints
- `bin/lint`'s workflow pass fails where actionlint turns its pyflakes or ShellCheck rule off because the command is missing (*Linting and Formatting a Repository*): install the command in the image, for pyflakes such as Debian's `pyflakes3` with `actionlint_args+=(-pyflakes pyflakes3)`, or turn the rule off with `actionlint_args+=(-pyflakes '')` or `actionlint_args+=(-shellcheck '')`
- `bin/lint` and `bin/format` add ruff's `PERF`, `RUF100`, and `E501` rules to what the repository's ruff config selects (*Linting and Formatting a Repository*): fix what they find, or set `ruff_args` to drop them
- `bin/lint`, `bin/format`, and `bin/test` refuse a `bin/settings` defining a function the runners define after reading it, such as `main` or `unrepeated`, which replaced its own unseen (*Linting and Formatting a Repository*): rename it
- `bin/lint`, `bin/format`, and `bin/test` refuse a `bin/settings` adding to `workflow_yq_args`, as `workflow_yq_args+=(-I4)`, which dropped `yq_args`, and so key sorting and quoting, from the workflows unseen (*Linting and Formatting a Repository*): set it whole, as `workflow_yq_args=(-I4 "${yq_args[@]}")`
- `bin/lint` gives yamllint no `-d` where `YAMLLINT_CONFIG_FILE` is set and not empty, so the config it names applies, where the default did (*Linting and Formatting a Repository*): set `comments: {min-spaces-from-content: 1}` under that config's `rules`, as yq writes one space before an inline comment
- `bin/lint` and `bin/format` fail, as `mdformat-config`, an `.mdformat.toml` setting `wrap` that `--wrap` in `mdformat_args` overrides, such as one below the root where the root has none, and, where `mdformat_args` holds no `--wrap`, one setting no `wrap`, which took mdformat's default, `keep`, passing any wrapping (*Linting and Formatting a Repository*): drop such a `wrap`, or set `mdformat_args` without `--wrap`, as `mdformat_args=()`; write out `wrap = "no"`, or `wrap = "keep"` where any wrapping is meant; they read each config with `python3`, so the image needs Python 3.11 or later
- a function a hook runs through `check` fails at its first failing step, where it passed unless it tested each step itself, and a failing `check` inside it fails the outer pass, whose record was lost; a variable it sets no longer reaches the run (*Linting and Formatting a Repository*): fix the step, test one allowed to fail, as `STEP || :`, and set the variable outside `check`
- `bin/format` fails, as `format-sandbox`, where its container has a network, or can write a make file in the tree through a host mount (*Linting and Formatting a Repository*): give the Compose service it runs in `network_mode: none`, and add the `:ro` line the failure names for each such make file, or leave one the repository does not keep out through `skip_paths`, or, where it runs outside a container, set `skip_checks+=(format-sandbox)`
- `docker/build --push` and `docker/build-tags --push` refuse a tree with changes or untracked files `.gitignore` does not exclude, a submodule's changes included whatever its `ignore` setting, a Dockerfile, `Dockerfile.dockerignore`, or context git does not track, and a branch named like a release, such as `v1` or `1.2`, or like its image of a stage, such as `v1.2.dev`, or starting with `.`, `+`, or `-`, or whose image name, once fitted, or image of a stage `docker/build` pushes, is a Git tag's or its image of a stage's, such as `api-v1.2` or `api-v1.2.dev` where a tag `api/v1.2` exists, or `api`'s `api.dev` where a tag `api.dev` exists (*Building and Pushing Images*)
- `docker/build --push` and `docker/build-tags --push` refuse an ignore file, the one docker reads for the build, that is missing, has no `**/.*` line, has a `!` line naming a directory of the context, such as `!/.github`, with no line after it keeping out the dot paths below it, such as `/.github/**/.*`, or has a `!` line holding a pattern, such as `!**/.env` (*Building and Pushing Images*): add the lines, as the example there shows, and let each path in by name
- `docker/describe`, and so each `docker/` build script and `project/version` without `--exact-match`, fails in a shallow clone where no tag describes HEAD, as a default `actions/checkout` leaves it (*Building and Pushing Images*): check out with `fetch-depth: 0`
- `github/pins-reachable` checks a submodule's pin against the branch `.gitmodules` names for it, an upgrade moves it there, and `project/release` releases a listed project from it (*Upgrading the Library*): drop a `branch` the repository does not mean to follow
- `github/pins-reachable` fails a submodule `HEAD` records that `.gitmodules` does not name (*Checking Pins Are Reachable*): add its entry, remove it with `git rm --cached PATH`, or hold it with `--hold PATH`
- `github/pins-reachable` given `FILE`s fails where they leave out a workflow `HEAD` records, such as a `.yaml` one where the job gives `.github/workflows/*.yml`, as the README's did (*Checking Pins Are Reachable*): give it no `FILE`, so it takes every workflow, or name each one
- `project/release BRANCH` given no `TAG` refuses a `HEAD` already released, or part-way, its tags first fetched from its own remote, so a release made from another clone counts, naming the tag that finishes it (*Releasing*)
- `project/release` refuses, in the repository or any listed project, a `HEAD` that `BRANCH` on its own remote lacks, and a moved pointer, since it now commits and pushes no branch, only the tag: merge each commit a release would have committed or pushed, such as a sweep's, the moved pointers, or a release step's own, through a pull request first (*Releasing*)
- the `project/` scripts and `upgrade.mk`'s targets refuse a submodule URL at any depth, fetch, or push over `http://`, `git://`, or `ftp://`, the `terraform/` scripts a module source over `http://`, `git://`, or `ftp://` and, during `terraform init`, plain HTTP to any but a loopback address or a host `TERRAFORM_INIT_NO_PROXY` names, a backend's and a cloud instance's metadata service's included (*Planning and Applying Terraform*), and `helm/upgrade` a chart URL starting neither `https://` nor `oci://`, and a `--plain-http` or `--insecure-skip-tls-verify` `HELM_ARG`
- `terraform/plan-cli` fails where git does not ignore `.terraform.plan` in the directory it runs from (*Planning and Applying Terraform*): name `/.terraform.plan` in that directory's `.gitignore`, and remove any plan committed; it now runs `git`, so add git to the image that runs it
- `terraform/deploy-cli` fails where `.terraform.lock.hcl` in the directory it runs from is untracked, ignored, or differs from `HEAD` (*Planning and Applying Terraform*): commit the lock, then run `terraform/plan-cli` again; it now runs `git`, so add git to the image that runs it
- `terraform/test-cli` fails where `terraform validate` warns, such as of a provider's deprecation (*Planning and Applying Terraform*): change the configuration, or upgrade or replace the module the warning comes from; it now runs `jq`, so add jq to the image that runs it
- `terraform/test-cli` fails where `terraform test` runs no test, finding no test file or only files holding no `run` block (*Planning and Applying Terraform*): write tests, or set `TERRAFORM_TEST=0` to skip them
- `helm/upgrade` fails where `REPO`'s entry in Helm's repository config skips the server certificate check or is not found, as for a name holding a line break or a character that is not printable, and refuses a `--repository-config` or `--repository-cache` `HELM_ARG` (*Installing Helm Charts*): add the repository again without `--insecure-skip-tls-verify`, as `helm repo add --force-update REPO URL`, or under a name without such a character, and set `HELM_REPOSITORY_CONFIG` or `HELM_REPOSITORY_CACHE` in place of those arguments
- `lint/version-assert` refuses every version whose parts are all zero, such as `00.0`, not only `0.0` and `0.0.0` (*Checking a Release Version*): stamp the release's version
- `project/pull`, `project/submodule-init`, `project/submodule-update`, and `project/submodule-upgrade`, and so a sweep and `upgrade.mk`'s targets, refuse a submodule at any depth whose remote, the one `clone.defaultRemoteName` names there, `origin` by default, is not at the URL `.gitmodules` names, one not checked out whose git directory git would take up again, or one `UPGRADE_HOLD` holds, included
- `upgrade-pin` refuses a tracked file holding a `# TRACK` line that `UPGRADE_PIN_ARGS` does not name, such as `action.yml` or `docker/app.Dockerfile` (*Upgrading the Library*): name it in `UPGRADE_PIN_ARGS`, or, where its pins stay as written, such as a document's examples, in `UPGRADE_PIN_SKIP`
- `upgrade-post` refuses a `build`, `format`, or `test` target that `.PHONY` does not name where a path of that name is at the root, such as a `build/` or `test/` directory, which had make take the target as up to date and the upgrade commit without building or testing (*Upgrading the Library*): add the target to `.PHONY`
- `upgrade-post` refuses an untracked file the upgrade wrote, such as one a step of the repository's own creates without first putting it in the index (*Upgrading the Library*): put it in the index, as `upgrade-commit`, which it runs, names the command, change the step to do so before creating it, and run `make upgrade-post` again, or delete it
- make fails as it reads `upgrade.mk` where the `include` comes before the `Makefile`'s first target, or before `.DEFAULT_GOAL` is set (*Upgrading the Library*): move the block after that target, or set `.DEFAULT_GOAL` before the `include`
- `project/upgrade-pull`, run from `upgrade.mk`'s targets, refuses an `UPGRADE_HOLD` word that no `--hold` names, as in a `projects-upgrade` written before holds were passed on (*Working across Projects*): give `$(addprefix --hold ,$(UPGRADE_HOLD))`, as the target there does
- `upgrade-pre` refuses an `UPGRADE_HOLD` word that is not a checked-out submodule's root, written exactly from the top (*Upgrading the Library*): name the submodule as git spells its path, as `lib/x` for `./lib/x` or `lib/x/`, or drop a hold naming none; in a repository that sweeps projects, set a hold in its `Makefile`, not on make's command line, which passes it to each listed project's `make upgrade` too
- `testing/harness` fails a test that fails a case in a subshell or a pipeline, or that exits 0 before `test_finish` once a case failed, where such a test passed (*Linting and Formatting a Repository*): fix the case, or the test's exit
- `docker/upgrade` refuses a named file, or its `FILE.lock`, that is a symbolic link, a `FROM` continued over lines in a file with a `# TRACK FROM`, a lock whose image lacks pip or npm and has neither apt-get nor dnf to install it, and a Debian lock whose image has no `/etc/apt/sources.list.d/debian.sources`, such as Debian 11's, which keeps its sources in `/etc/apt/sources.list`
- the review gate fails a head Codex submitted a findings review on until a new commit, or a later clean review of the same kind with Codex reporting no finding unresolved, fails until Codex's next review once Codex posts its failure comment or a comment the gate does not know, and fails a pull request for good once a Codex comment other than a review comment is deleted, or a Codex comment, review, or review comment is edited by anyone else, so the change moves to a new pull request, the old one closed; once a pull request closes unmerged or a push moves it to another commit, the review checks on the commit it left fail where no other open pull request into the same base is on it
- the review gate fails the review checks a base's rules require, exiting 1, where a ruleset requires one of them from any source, which any workflow can pass (*Setting a Repository Up*): require each from the review app
- the review gate fails the review checks a base's rules require, exiting 1, where its rulesets lack a pull request rule requiring every conversation resolved, one approval, or approval of the most recent push, or a rule blocking force pushes, restricting deletions, or restricting creations, naming each (*Setting a Repository Up*): add the rules

A build takes its cache from the branch's own images and, in a pull request, its base branch's (*Building and Pushing Images*), not from the `latest`, `testing`, and `stable` images whatever the branch, so the first CI builds after upgrading run colder.

### Keeping a Repository's Own Files in Step

An upgrade never edits these files, so a repository brings them into line by hand at its next upgrade:

- the `Makefile` includes `upgrade.mk` in place of upgrade targets of its own, as *Upgrading the Library* shows. The `include` reads `upgrade.mk` from the library, so make this change only once an upgrade has moved the library to a commit that holds the file. Where the old targets stop that upgrade, make the change before running `make upgrade` again (*Replacing Removed Scripts and Settings*). Otherwise, make it once that upgrade has committed. In a repository that sweeps projects, `projects-upgrade` also matches the target *Working across Projects* shows
- `.dockerignore` lets `lib/shell-common` and `.github` into the image, since `make lint` and `make test` run in it, and keeps out every dot path at any depth and everything `.gitignore` excludes, those below a directory it lets in included (*Building and Pushing Images*)
- the Compose service `bin/format` runs in mounts `.github` where the repository has workflows (*Linting and Formatting a Repository*)
- a locked npm tool installs with no network from a stage that downloads it (*Installing a Locked npm Tool*)
- `.github/workflows/review.yml` fails, running no gate, while a repository or organisation secret `REVIEW_APP_PRIVATE_KEY` exists, as `github/review.yml` does: copy the template again, delete that secret, and delete the key it held on the review app's settings page once every repository the app serves holds a new one (*Setting a Repository Up*)
- a workflow running `github/workflows-pending` as a step of its build job runs it in a job of its own instead, which the ruleset requiring the build job's check requires too (*Checking for Workflow Proposals in CI*)
- each check a ruleset requires, such as `workflows` or `pins`, has a CI job reporting it (*Checking for Workflow Proposals in CI*, *Checking Pins Are Reachable*), since an upgrade adds no job, and until the repository adds one by hand its pull requests wait on a check that never arrives
- the CI workflow is `.github/workflows/ci.yml`, its `build` job waits for its `cache` job, and jobs waiting on `build` test their own needs' results (*Building and Pushing Images*), unless the repository lays out its CI otherwise
- each Dockerfile opens with `# check=error=true`, so BuildKit's build checks fail the build rather than warn, since BuildKit reads a parser directive only at the top; a repository may skip a check by name, as `# check=skip=CHECK;error=true`, or leave the line out

## Pinning Versions

`docker/upgrade [FILE...]` re-pins each `# TRACK` comment line of each file named, `Dockerfile` by default, and rewrites the file in place where a pin moved. Before creating each lock file that the index lacks, it puts the file there as an empty file, so Git treats it as tracked: `git add -u` stages a new lock file, and `git reset --hard` removes it, wherever the run stops. Until the upgrade is committed or discarded, `git diff --cached` therefore shows each new lock file the run wrote. A lock file under a path git ignores fails the run before it is written or put in the index, since the index entry would commit a file the repository keeps out. `--workflows` before the files changes nothing. The run fails where a file named or its `FILE.lock` is a symbolic link, or `FILE.lock` is or holds a submodule, which would keep the lock it pins. A `# TRACK` line not of these forms, or a comment such as `# track from` that reads as a mistyped one, fails the run, as does one that finds nothing, matches no line, or tracks what another already does:

- `# TRACK FROM IMAGE:TAG`: each `FROM IMAGE`, in any case, with or without options such as `--platform` before it, takes `IMAGE@DIGEST`, the digest `docker pull IMAGE:TAG` gives now; any other `FROM` of `IMAGE`, such as one with no tag, and any `FROM` continued over lines fail the run
- `# TRACK ARG VAR github:OWNER/REPO[@VERSION]`: `ARG VAR=` takes the tag of the repository's latest GitHub release, its leading `v` dropped, or with `@VERSION` the highest of its tags that is `VERSION` or starts with it and a dot, a pre-release never (*Holding a Pin Back*)
- `# TRACK ARG VAR sha256:URL`: `ARG VAR=` takes the SHA-256 of what `URL` serves
- `# TRACK ARG VAR sha256:URL SUMS`: `ARG VAR=` takes the hash the checksums file at `SUMS` gives for the file `URL` names, in `sha256sum`'s form or BSD's
- `# TRACK USES OWNER/REPO@REF`: each `uses:` of that repository's action, or of an action or reusable workflow in it, `OWNER/REPO` in any case, takes the commit the tag `REF` names now or, where there is no such tag, the commit its branch `REF` holds, dropping any comment after it, which would go stale; since a `uses:` can take other YAML forms, which this cannot re-pin, any other line naming `OWNER/REPO`, with or without `.git`, save a comment, fails the run, as does any line opening a double-quoted value that holds an escape
- `# TRACK LOCK NAME [KEY=VALUE...] REGISTRY:SPEC...`: the lock `NAME`, `REGISTRY` one of `pypi`, `npm`, `debian`, `ubuntu`, and `fedora` on each line, and each `SPEC` a package in its tool's own syntax, held back there by a version or range (*Holding a Pin Back*), with no space and never an option, a URL, or a path; and each `KEY=VALUE`, given at most once, `from=` or `dir=`, or for a Debian or Ubuntu lock `arch=`, `components=`, or `suites=`, or for a Fedora one `arch=` or `repo=` (*Locking Python and npm Tools*, *Locking Distribution Packages*)

`URL` and `SUMS` start `https://`, and curl and git fetch over https alone, redirects included.

A `${VAR}` in a `sha256:` pin's URLs takes the value of `ARG VAR` in the file, after its own pin has moved it, so the pin keeps step with its version:

```dockerfile
# TRACK ARG ACTIONLINT_SHA256_ARM64 sha256:https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_arm64.tar.gz https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_checksums.txt
# TRACK ARG ACTIONLINT_VERSION github:rhysd/actionlint
```

A workflow, or an action of the repository's own, names each action it follows the same way:

```yaml
# TRACK USES actions/checkout@v7
```

## Locking Python and npm Tools

A Dockerfile installs a PyPI or npm tool from a hashed lock committed beside it, so a plain `docker build` installs exactly what the lock holds.

A `# TRACK LOCK` line names a lock and the packages it holds, each with its registry, `pypi` or `npm`, one registry to a line, a line mixing them failing the run:

```dockerfile
# TRACK FROM docker.io/library/debian:13
# TRACK LOCK js npm:semistandard npm:snazzy
# TRACK LOCK mdformat pypi:mdformat pypi:mdformat-frontmatter pypi:mdformat-gfm
```

At each upgrade, `docker/upgrade` rebuilds each lock whole from its `# TRACK LOCK` line into `FILE.lock/NAME/` beside the file, such as `Dockerfile.lock/mdformat/`. A Python lock is a `requirements.txt` holding every package pip would install from PyPI, wheels only, as `name==version` with the SHA-256 of every wheel PyPI lists for that version, so any architecture's wheel passes. An npm lock is a `package.json` depending on each package and the `package-lock.json` npm writes for it from registry.npmjs.org, with no install script run. Both registries are fixed, and neither pip nor npm reads a user or global configuration file, so a lock resolves alike wherever it runs; one needing another index is held back whole (*Holding a Pin Back*).

A lock resolves in a container of the image that will install it, with that image's own pip or npm, or one apt-get or dnf installs, an older pip lacking `--dry-run --report` upgraded first, so it sees the Python or Node the build will. Without `from=`, that is the image the file's one `# TRACK FROM` pins; with `from=IMAGE:TAG`, it is the image the line `# TRACK FROM IMAGE:TAG` pins:

```dockerfile
# TRACK FROM docker.io/library/node:24-slim
# TRACK FROM docker.io/library/python:3.13-slim
# TRACK LOCK js from=docker.io/library/node:24-slim npm:semistandard npm:snazzy
# TRACK LOCK mdformat from=docker.io/library/python:3.13-slim pypi:mdformat pypi:mdformat-gfm
```

With `from=IMAGE@sha256:DIGEST`, a lock resolves in that image as given, which no `# TRACK FROM` need pin, so a lock still moves in an image the file pins by hand. A `from=` that names neither a digest nor a `# TRACK FROM`, or no `from=` in a file without exactly one `# TRACK FROM`, fails the run.

`dir=PATH` writes the lock to `PATH`, from the file's directory, in place of `FILE.lock/NAME/`, such as `dir=../locks/mdformat` for Dockerfiles sharing one directory of locks. Since the run rebuilds the directory whole, `dir=` fails the run where the directory is outside the repository, its root, or another lock's, or holds the file or a file Git does not track; where a symbolic link on the way would carry the write elsewhere; and where the directory is, lies in, or holds a submodule, which would keep the lock it pins. A directory no `*.lock` path holds takes a `skip_paths` word of its own, such as `skip_paths+=(locks)`, so the searches leave the lock as written (*Linting and Formatting a Repository*).

npm resolves with `--engine-strict`, so a lock is refused where a package it holds declares `engines` the image's Node or npm does not meet, as `npm ci --engine-strict` would refuse it at the build.

`docker/upgrade` writes the first lock, as it moves every other pin, and the lock is committed with the `Dockerfile`:

```sh
lib/shell-common/docker/upgrade Dockerfile
```

The build reads the lock through a bind mount from the build context, so nothing of it lands in a layer. The mount's `source=` is the lock directory's path from the context's root, such as `docker/app.Dockerfile.lock` for `docker/app.Dockerfile` built from `.`, and the project's `.dockerignore` must let that directory in.

`bin/lint` fails, as `lock-unused`, a `# TRACK LOCK` line whose lock no instruction names, since a lock renamed, or added without an install from it, otherwise passes unread while the image installs another lock or whatever the distribution serves that day. An instruction, its heredocs included, names a lock where it holds the last two parts of the lock's path from the file's directory, or its one part, such as `Dockerfile.lock/tools`, or `locks/tools` for `dir=../locks/tools`, or mounts the directory above it, such as `Dockerfile.lock`, and holds the mount's target followed by the lock's last part, such as `/lock/tools`.

## Installing a Locked Python Tool

A locked Python tool takes two stages, each first installing its distribution packages from a lock (*Installing Locked Debian Packages*): `python3-pip` in the first and `python3-venv` in the second. The first downloads the locked wheels, each checked against its hash:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS wheels

RUN --mount=type=bind,source=Dockerfile.lock,target=/lock \
    python3 -m pip download --disable-pip-version-check --require-hashes \
        --no-deps --only-binary=:all: -d /wheels \
        -r /lock/mdformat/requirements.txt
```

The second installs from them into a venv with no network, so pip can take only the locked versions. Its `FROM` names the same image, which the one `# TRACK FROM` moves with the first:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS dev

RUN --network=none \
    --mount=type=bind,from=wheels,source=/wheels,target=/wheels \
    --mount=type=bind,source=Dockerfile.lock,target=/lock \
    python3 -m venv /opt/mdformat \
    && /opt/mdformat/bin/python -m pip install --disable-pip-version-check \
        --no-index --find-links=/wheels -r /lock/mdformat/requirements.txt \
    && ln -s /opt/mdformat/bin/mdformat /usr/local/bin/
```

Under `--no-index`, pip finds nothing but the wheels the first stage checked, so the install needs no `--require-hashes` of its own.

## Installing a Locked npm Tool

A locked npm tool takes two stages, each first installing `npm` from a lock (*Installing Locked Debian Packages*). The first downloads the locked packages into npm's cache with `npm ci`, each checked against the hash its lock gives. The mount is read-only, so the lock files are linked into a directory of their own:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS npm

RUN --mount=type=bind,source=Dockerfile.lock,target=/lock \
    mkdir /tmp/js \
    && ln -s /lock/js/package.json /lock/js/package-lock.json /tmp/js/ \
    && npm ci --prefix /tmp/js --cache /npm --ignore-scripts --no-audit \
        --no-fund --no-update-notifier
```

The second installs from that cache with no network, so npm can take only what the first stage checked, and fails where the cache lacks a package:

```dockerfile
RUN --network=none \
    --mount=type=bind,from=npm,source=/npm,target=/npm \
    --mount=type=bind,source=Dockerfile.lock,target=/lock \
    mkdir /opt/js \
    && ln -s /lock/js/package.json /lock/js/package-lock.json /opt/js/ \
    && npm ci --prefix /opt/js --cache /npm --offline --engine-strict \
        --ignore-scripts --no-audit --no-fund --no-update-notifier

ENV PATH=/opt/js/node_modules/.bin:$PATH
```

## Locking Distribution Packages

A Dockerfile installs Debian, Ubuntu, or Fedora packages from a lock committed beside it, as it does Python and npm tools, so an uncached build installs what the lock holds rather than what the distribution serves that day. A `# TRACK LOCK` line naming `debian:`, `ubuntu:`, or `fedora:` packages locks what installing them in the image would add or upgrade, dependencies included and recommended or weak ones left out:

```dockerfile
# TRACK FROM docker.io/library/debian:13
# TRACK LOCK tools debian:git debian:jq
```

At each upgrade, `docker/upgrade` rebuilds the lock whole into `FILE.lock/NAME/amd64` and `FILE.lock/NAME/arm64`, named as Docker's `TARGETARCH` names them, each line a package's exact version and the SHA-256 of its file. `arch=` names other architectures, comma-separated, as `TARGETARCH` names them, such as `arch=amd64,ppc64le`, which apt and dnf are given by their own names, such as `ppc64el` and `x86_64`:

```text
git=1:2.47.3-0+deb13u1 8c6b1e96b226211260d7814472215a8a1ed38ee37400c421d454391c1807cb5a
```

Each architecture's package database is copied out of that variant of the image without running it, and resolved in a container of the variant the Docker daemon runs, so neither needs emulation. A tool that fails while a lock resolves fails the run, whatever it printed first.

A Debian lock resolves over HTTPS against the newest runs of snapshot.debian.org at least an hour old, of both `debian` and `debian-security`, since snapshot can list a run before it serves it; `apt-get update` checks the signatures of their indices, which give each SHA-256. apt is told to accept a run's indices once they expire, so over HTTP it could be handed an older index Debian signed. The lock's `snapshot.sources` names those runs, so a build still finds a version deb.debian.org has since replaced.

An Ubuntu lock resolves the same way over HTTPS against snapshot.ubuntu.com as it was an hour before the upgrade. The service serves the archive as it was at any time from 1 Mar 2023, but as it is now for a time still to come, so a run an hour old no longer changes (snapshot.ubuntu.com, read 13 Dec 2026). One run holds every suite and architecture. The lock takes the components the image's own sources enable, `main`, `restricted`, `universe`, and `multiverse`, and its suites save `-backports`, from which apt installs only when asked, with every phased update. Ubuntu's indices never expire, so over HTTP apt could be handed an older one Ubuntu signed. The lock's `snapshot.sources` names the run, so a build still finds a version the archive has since replaced.

`UPGRADE_DEBIAN_RUN` and `UPGRADE_SECURITY_RUN`, given together, and `UPGRADE_UBUNTU_RUN`, each set in the environment to a run as `snapshot.sources` names it, such as `20261201T000000Z`, take the place of the newest runs, so each lock resolves against the archive as it was then. `UPGRADE_HOST`, set to an architecture as `TARGETARCH` names it, has each lock resolve in that variant in place of the one the Docker daemon runs.

A Debian lock takes the component `main` of the suites `CODENAME`, `CODENAME-updates`, and `CODENAME-security`, `CODENAME` the image's, and an Ubuntu lock those above. `components=` and `suites=`, each comma-separated, replace them, such as `components=main,contrib` or `suites=trixie,trixie-updates,trixie-security,trixie-backports`; a Debian suite ending in `-security` comes from `debian-security`, and the rest from `debian`.

A Fedora lock resolves against Fedora's `fedora` and `updates` repositories, each package downloaded and its signature checked against a key the image trusts before it is hashed. The lock's `fedora.repo` names those repositories, with mirror lists of HTTPS mirrors alone, and Fedora's Updates Archive, which keeps every update Fedora has published, so a build still finds a version `updates` has since replaced.

`repo=PATH` names, from the file's directory, a repository file of the repository's own, against whose every enabled repository, in place of Fedora's, a Fedora lock resolves, and which the lock's `fedora.repo` copies. The run fails unless each repository in it sets `gpgcheck=1` and no other value of `gpgcheck`, `pkg_gpgcheck`, or `sslverify`, each `metalink` or `mirrorlist` asks for `protocol=https`, and every URL in it is `https://`, save that a `gpgkey` may be `file:///`, a key read from the image rather than fetched; a value continued over lines fails it too. Each package is still checked against a key the image trusts.

### Supported

- *Debian*: from Debian's snapshot archive, e.g. `debian:jq`
- *Ubuntu*: from Ubuntu's snapshot archive, e.g. `ubuntu:jq`
- *Fedora*: from Fedora's Updates Archive, e.g. `fedora:jq`

### Not Supported

- *Alpine*: no repository archives are available

## Installing Locked Debian Packages

Locked packages take two stages. The first downloads the locked versions over HTTPS, from deb.debian.org where it still serves them and from snapshot.debian.org where not, each checked against the signed indices. The image has no CA certificates, so the stage first installs `ca-certificates` from the image's own sources, over Debian's signed HTTP; nothing installed in this stage reaches the image, whose packages come from the lock alone. `--` ends apt-get's options, so each lock line is read as a package, never an option:

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS debs

SHELL ["/bin/bash", "-Eeuo", "pipefail", "-c"]

ARG TARGETARCH

WORKDIR /debs

# ca-certificates, from the image's own sources over Debian's signed http, so
# the rest comes over https; nothing installed here reaches the image.
# hadolint ignore=DL3008
RUN --mount=type=bind,source=Dockerfile.lock/tools,target=/lock \
    apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
    && sed -i 's|http://|https://|' /etc/apt/sources.list.d/debian.sources \
    && cp /lock/snapshot.sources /etc/apt/sources.list.d/ \
    && apt-get update \
    && chown _apt . \
    && cut -d ' ' -f 1 "/lock/$TARGETARCH" | xargs apt-get download -- \
    && rm -rf /var/lib/apt/lists/*
```

The second installs them with no network, refusing a file whose SHA-256 the lock lacks and a locked file missing. `apt-get` checks no signature or hash of a file it is given, so the lock's hashes alone stop a file changed since the first stage, such as by a build cache taken from a registry (*Building and Pushing Images*):

```dockerfile
FROM docker.io/library/debian@sha256:DIGEST AS dev

SHELL ["/bin/bash", "-Eeuo", "pipefail", "-c"]

ARG TARGETARCH

RUN --network=none \
    --mount=type=bind,from=debs,source=/debs,target=/debs \
    --mount=type=bind,source=Dockerfile.lock/tools,target=/lock \
    sha256sum /debs/*.deb | awk 'NR == FNR { want[$2]; n++; next } \
        !($1 in want) || seen[$1]++ { print "not in the lock: " $2; bad = 1; next } \
        { got++ } END { if (got != n) print n " locked, " got + 0 " here"; exit bad || got != n }' \
        "/lock/$TARGETARCH" - \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        /debs/*.deb
```

## Installing Locked Ubuntu Packages

Ubuntu takes the same two stages, the second as for Debian. The first downloads from the image's own sources over HTTPS, which Ubuntu's archive serves too, where they still serve a version, and from snapshot.ubuntu.com where not. An image of Ubuntu 22.04 keeps its sources in `/etc/apt/sources.list` rather than `/etc/apt/sources.list.d/ubuntu.sources`:

```dockerfile
FROM docker.io/library/ubuntu@sha256:DIGEST AS debs

SHELL ["/bin/bash", "-Eeuo", "pipefail", "-c"]

ARG TARGETARCH

WORKDIR /debs

# ca-certificates, from the image's own sources over Ubuntu's signed http, so
# the rest comes over https; nothing installed here reaches the image.
# hadolint ignore=DL3008
RUN --mount=type=bind,source=Dockerfile.lock/tools,target=/lock \
    apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
    && sed -i 's|http://|https://|' /etc/apt/sources.list.d/ubuntu.sources \
    && cp /lock/snapshot.sources /etc/apt/sources.list.d/ \
    && apt-get update \
    && chown _apt . \
    && cut -d ' ' -f 1 "/lock/$TARGETARCH" | xargs apt-get download -- \
    && rm -rf /var/lib/apt/lists/*
```

## Installing Locked Fedora Packages

Fedora takes the same two stages. The first downloads the locked versions from the repositories of the lock's `fedora.repo` alone, over HTTPS, from Fedora's mirrors where `updates` still serves them and from the Updates Archive where not. `--` ends dnf's options, as for Debian:

```dockerfile
FROM docker.io/library/fedora@sha256:DIGEST AS rpms

SHELL ["/bin/bash", "-Eeuo", "pipefail", "-c"]

ARG TARGETARCH

WORKDIR /rpms

RUN --mount=type=bind,source=Dockerfile.lock/tools,target=/lock \
    cut -d ' ' -f 1 "/lock/$TARGETARCH" | xargs dnf download --setopt=reposdir=/lock -- \
    && dnf clean all
```

The second installs them with no network, checking the lock's hashes as for Debian, and each package's signature against a key the image trusts:

```dockerfile
FROM docker.io/library/fedora@sha256:DIGEST AS dev

SHELL ["/bin/bash", "-Eeuo", "pipefail", "-c"]

ARG TARGETARCH

RUN --network=none \
    --mount=type=bind,from=rpms,source=/rpms,target=/rpms \
    --mount=type=bind,source=Dockerfile.lock/tools,target=/lock \
    sha256sum /rpms/*.rpm | awk 'NR == FNR { want[$2]; n++; next } \
        !($1 in want) || seen[$1]++ { print "not in the lock: " $2; bad = 1; next } \
        { got++ } END { if (got != n) print n " locked, " got + 0 " here"; exit bad || got != n }' \
        "/lock/$TARGETARCH" - \
    && rpm -Uvh --excludedocs --define '_pkgverify_level all' /rpms/*.rpm
```

`_pkgverify_level all` makes rpm refuse a package without a valid signature, which Fedora 44's rpm otherwise only warns of.

`bin/lint` fails, as `lock-installs`, a `RUN` in a Dockerfile with a Debian, Ubuntu, or Fedora lock that gives apt, apt-get, dpkg, rpm, dnf, dnf5, or yum a `.deb` or `.rpm` file later in the same command but runs no `sha256sum`, or that gives one a `.rpm` file without `_pkgverify_level all`, since the install otherwise takes a changed package silently. The check reads each `RUN` with its continued lines joined, as text split into commands at `;`, `|`, `&&`, and `||`, so it passes a `sha256sum` that checks nothing and misses an install in a heredoc.

## Turning Off Update Checks and Self-upgrades

Each entry gives the switch that turns off an automatic behaviour of a tool the library's scripts and patterns run, and ends with the documentation or source it was read from:

- npm: `--no-update-notifier` on each command (*Installing a Locked npm Tool*), as `docker/upgrade` passes, stops npm asking the registry for a newer npm (npm's `lib/cli/update-notifier.js` and *config* reference, read 20 Nov 2026).
- pip: `--disable-pip-version-check` on each call, as the patterns and `docker/upgrade` pass, stops pip asking its index for a newer pip (pip's `self_outdated_check.py`, read 20 Nov 2026).
- Terraform: `CHECKPOINT_DISABLE=1`, which the `terraform/` scripts export (*Planning and Applying Terraform*), and `runner/lint` and `runner/format` set for `terraform fmt`, each where it is unset, so that setting it empty keeps the check, stops Terraform asking HashiCorp's Checkpoint service for a newer release (Terraform's *Basic CLI Features*, developer.hashicorp.com, read 20 Nov 2026).
- ansible-lint: `--offline`, which `ansible/test` and `ansible/format` pass (*Checking Ansible*), from 24.9.0 also stops its check for a newer ansible-lint (ansible-lint's `config.py`, read 20 Nov 2026).
- gh: `GH_TELEMETRY=false` and `GH_NO_UPDATE_NOTIFIER=1`, which `github/review-gate` exports (*Gating Merges on Reviews*), each where it is unset, so that a value the caller sets, such as in its workflow's `env`, wins, stop the telemetry gh sends from 2.91 and its check for a newer gh (gh's *environment* manual and `internal/update/update.go`, read 20 Nov 2026).
- dotenv-linter: `DOTENV_LINTER_SKIP_UPDATES=true`, `true` alone since it refuses `1`, which `runner/lint` and `runner/format` set for dotenv-linter where it is unset, so that a value the caller sets wins, and this library's `Dockerfile` sets too, stops `dotenv-linter check`, which `bin/lint` runs, asking crates.io once a day for a newer release (dotenv-linter's `dotenv-cli/src/cli.rs`, read 20 Nov 2026).
- taplo: `[schema]` with `enabled = false` in `.taplo.toml` or the file `TAPLO_CONFIG` names, as `runner/lint` gives `taplo lint` in `runner/taplo-lint.toml` where the repository has no taplo config and requires of one it has (*Linting and Formatting a Repository*), stops taplo fetching the schema a file names, which `--no-schema` does not (taplo's *Configuration File* page and `crates/taplo-cli/src/lib.rs`, read 20 Nov 2026).
- dnf: `--setopt='*.countme=0'` on each `dnf install` `docker/upgrade` makes in resolving a Python or npm lock, and `countme=0` in each repository of the `fedora.repo` it writes unless `repo=` names a file of the repository's own, which a distribution lock's resolving and downloading read alone (*Installing Locked Fedora Packages*), stops dnf flagging metadata requests to be counted. Fedora's repository files set `countme=1`, which `countme=0` under `[main]` does not override; the glob covers every repository, since dnf 5 refuses an id matching nothing (libdnf's `Repo.cpp` and dnf5's `dnf5.conf(5)`, read 20 Nov 2026).

## Holding a Pin Back

A pin is held back by narrowing its `# TRACK` line and released by widening it again; the line stays, so the pin is still seen to be tracked, and each upgrade moves it within what the line allows:

- an image by a narrower tag, such as `# TRACK FROM docker.io/library/debian:13.2`
- an action by a narrower tag, such as `# TRACK USES actions/checkout@v7.1.0`
- a version by a version prefix, such as `# TRACK ARG ACTIONLINT_VERSION github:rhysd/actionlint@1.7`, each `sha256:` pin naming it as `${VAR}` keeping step
- a lock's package by a version or range in its tool's own syntax: pip's `==`, `~=`, or `>=0.7,<0.8`, npm's `@9.0.0` or `@^9`, apt's `=VERSION`, and dnf's `-VERSION-RELEASE` or a pattern such as `-1.8*`

```dockerfile
# TRACK LOCK js npm:semistandard npm:snazzy@^9
# TRACK LOCK tools debian:git debian:jq=1.7.1-6+deb13u3 debian:libjq1=1.7.1-6+deb13u3
```

A held Debian or Ubuntu version is one the newest runs list or one the lock already holds: a line holding a version resolves against the runs the lock's `snapshot.sources` named too, and the new `snapshot.sources` keeps an older run only while a locked file comes from it. Any other version is found once the URI of a run that lists it is added by hand to a `URIs:` line of the lock's `snapshot.sources`. A version is therefore held before an upgrade replaces it, or after `make upgrade-discard` undoes one that did (*Upgrading the Library*). apt takes an older version of a dependency only where it is held too, so a held package's dependencies that require its exact version, such as `jq`'s `libjq1`, are held on the same line. A Fedora spec giving a version or pattern resolves against the Updates Archive too, so an older version is still found.

A value edited by hand, in the file or its lock, builds as committed until the next upgrade rewrites it. A pin with no `# TRACK` line stays as committed, which `lint/dockerfile-pins` and `github/pins-reachable` accept, so deleting its line freezes it, and a step of the repository's own in `UPGRADE_STEPS` moves one no `# TRACK` form reads, such as a tag with a prefix. A lock with settings of its own, such as an npm `overrides` entry or a pip `--extra-index-url` line, or holding what `docker/upgrade` refuses, such as a package PyPI serves no wheel of or one whose `engines` the image fails, has no `# TRACK LOCK` line, since an upgrade rebuilds a tracked lock whole and keeps nothing else of it; `docker/upgrade` then neither reads nor writes its directory.

## Checking a File's Form

`lint/form-diff [--stdin] TOOL ARG...` reads NUL-separated paths on stdin and, for each file that differs from what `TOOL ARG... FILE` writes of it, or with `--stdin` what `TOOL ARG...` writes given the file on stdin, prints a unified diff from the file to that form; it never writes, and fails where any file differs or the tool cannot read it. `runner/lint` runs it with `yq -p yaml -o yaml` followed by `"${yq_args[@]}"`, `"${yq_unsorted_args[@]}"`, or `"${workflow_yq_args[@]}"` for YAML and `jq "${jq_args[@]}"` or `jq "${jq_ordered_args[@]}"` for JSON, so an override binds the check and the formatter alike; `-p yaml -o yaml` has yq read each file as YAML whatever its name, as `runner/format` does. Sorting YAML keys needs mikefarah's yq, since the Python yq has no `sort_keys`.

```sh
git ls-files -z '*.yml' '*.yaml' | lib/shell-common/lint/form-diff yq -P 'sort_keys(..)'
git ls-files -z '*.json' | lib/shell-common/lint/form-diff jq --sort-keys .
```

`lint/repeat-keys yaml|json` reads NUL-separated paths on stdin and prints, as `FILE: PATH`, each key a mapping in a file holds more than once, `PATH` the key's path as JSON, naming on stderr each file that repeats one; it never writes, and fails where any key repeats or the tool, mikefarah's yq for YAML or jq for JSON, cannot read a file; yq reads each file as YAML whatever its name. yq reaches only the last value of a repeated YAML key, so a repeat within an earlier one goes unnamed, the key itself being named. `yq -P 'sort_keys(..)'` writes the last value under every copy of a repeated key, and jq keeps one copy, so a rewrite loses the others without a word: `runner/format` runs it on each YAML and JSON file it formats, refusing one that repeats a key, and `runner/lint` on the same files, since yamllint passes a repeated `<<` merge key.

```sh
git ls-files -z '*.json' | lib/shell-common/lint/repeat-keys json
```

`lint/misread-keys REGEX` reads NUL-separated paths on stdin and prints, as `FILE: PATH`, each mapping key in a file that yq writes plain and the regex `REGEX`, in Go's syntax, matches, `PATH` the key's path as JSON, naming on stderr each file that holds one; it never writes, and fails where any key is named or yq cannot read a file, which it reads as YAML whatever its name. `runner/format` and `runner/lint` give it `yaml_misread`.

## Checking Kubernetes Manifests

`lint/kubernetes [ARG...]` reads NUL-separated manifest paths on stdin and gives each to kubeconform on its stdin, so a file with no `.yml`, `.yaml`, or `.json` suffix, such as a secrets example, is checked too. kubeconform takes each `ARG` or, where given none, `-strict`, which refuses a duplicated key, and the schemas in `/opt/kube-schemas/` below; `bin/lint` gives it `kubeconform_args`. Since any `ARG` replaces every default, it fails, checking nothing, where the `ARG`s leave out `-strict` or `-schema-location`, in each form Go's flags take, such as `--strict` or `-strict=false`, as kubeconform without `-strict` passes a duplicated key and without `-schema-location` fetches its schemas over the network; `-strict=false` or `-schema-location default` opts out. It names each manifest kubeconform fails, and fails where any does.

```sh
git ls-files -z '*.yaml' | lib/shell-common/lint/kubernetes
```

kubeconform reads its schemas from `/opt/kube-schemas/` in the image, one JSON file per kind, API group, and version, as `KIND-GROUP-VERSION.json`, `GROUP` the first part of the group's name and absent for the core group, such as `deployment-apps-v1.json` and `service-v1.json`. A repository's Dockerfile writes them into the image that lints, so the lint needs no network: the schemas of its Kubernetes release from the `vVERSION-standalone-strict/` directory of [yannh/kubernetes-json-schema](https://github.com/yannh/kubernetes-json-schema), pinned to a commit, and those of the custom resource definitions its manifests use from kubeconform's `openapi2jsonschema.py`, with `FILENAME_FORMAT='{kind}-{fullgroup}-{version}'`, a name `lint/kubernetes` looks up first, so two whose groups share a first part never share a file:

```sh
curl -fsSL --proto =https --proto-redir =https https://raw.githubusercontent.com/yannh/kubernetes-json-schema/COMMIT/vVERSION-standalone-strict/deployment-apps-v1.json -o /opt/kube-schemas/deployment-apps-v1.json
```

Schemas kept elsewhere, or other kubeconform options, take every argument in `kubeconform_args`, restating any default still wanted, `-strict` and `-schema-location` among them:

```sh
kubeconform_args=(-strict
    -schema-location 'kube/schemas/{{.ResourceKind}}-{{.Group}}-{{.ResourceAPIVersion}}.json'
    -schema-location 'kube/schemas/{{.ResourceKind}}{{.KindSuffix}}.json')
```

## Checking a Release Version

`lint/version-assert [--parts 2 | 3]` fails unless `VERSION` names a release a mobile client can publish to both app stores: plain integers as major.minor, or major.minor.patch with `--parts 3`, never a version whose parts are all zero, such as the `0.0` or `0.0.0` placeholder. Leading zeros aside, the major is at most 209999 and the minor 9999, or with `--parts 3` the major at most 2099 and the minor and patch 999, so the build number a client derives, `major*10000+minor` or `major*1000000+minor*1000+patch`, stays unique and within Play's `versionCode` limit of 2 100 000 000 (Android's *Version your app*, read 10 Dec 2026).

```sh
VERSION=1.2.3 lib/shell-common/lint/version-assert --parts 3
```

## Checking Files Stay in Git LFS

`github/lfs-pointers BASE` fails where a commit in `BASE..HEAD` stores a raw file at a path its `.gitattributes` route to Git LFS, as `git lfs fsck --pointers` finds it. It checks every commit, since a file committed raw and removed later stays in the history, and an all-zero `BASE` checks the whole history. A workflow runs it after a checkout that takes submodules and sets `fetch-depth: 0`, passing a pull request's base commit or, on a push, the head of this workflow's newest passing push run on the branch, so commits whose run failed or was cancelled are checked again. Where there is no such run, or the checkout lacks its head, as after a force push, it passes the default branch's tip, or on the default branch itself an all-zero `BASE`. Its job grants the token `actions: read`, to find that run, and `contents: read`:

```yaml
permissions:
  actions: read
  contents: read
steps:
  - name: Check out
    uses: actions/checkout@SHA
    with:
      fetch-depth: 0
      persist-credentials: false
      submodules: recursive
  - name: Check files stay in Git LFS
    run: |
      base=$PR_BASE
      if [ -z "$base" ]; then
          workflow=${GITHUB_WORKFLOW_REF%"@$GITHUB_REF"}
          base=$(gh api -X GET \
              "repos/$GITHUB_REPOSITORY/actions/workflows/${workflow##*/}/runs" \
              -f branch="$GITHUB_REF_NAME" -f event=push -f status=success \
              -F per_page=1 --jq '.workflow_runs[0].head_sha // empty')
          if [ -z "$base" ] ||
              ! git rev-parse -q --verify "$base^{commit}" >/dev/null; then
              default=$(gh api "repos/$GITHUB_REPOSITORY" --jq .default_branch)
              if [ "$GITHUB_REF" = "refs/heads/$default" ]; then
                  base=0000000000000000000000000000000000000000
              else
                  base=origin/$default
              fi
          fi
      fi
      lib/shell-common/github/lfs-pointers "$base"
    env:
      GH_TOKEN: ${{ github.token }}
      PR_BASE: ${{ github.event.pull_request.base.sha }}
```

A passing run counts as checked even where this step was skipped, and renaming the workflow's file or the default branch makes the default branch's next run check the whole history. A repository whose history already holds a raw file passes a commit after it in place of the all-zero `BASE`.

## Checking for Workflow Proposals in CI

`github/workflows-pending` fails while anything is in `.github/workflows.new/`, listing each entry, so a workflow proposal, a workflow left there to be moved into `.github/workflows/` by hand where whoever pushes cannot change that directory, such as with a credential lacking GitHub's `workflow` scope, cannot pass CI. A repository runs it in a job of its own, after a checkout that takes submodules, so its check fails within seconds of a proposal while the build and test still report. A ruleset requiring the build job's check does not cover this one, so the ruleset requires this job's check too:

```yaml
workflows:
  permissions:
    contents: read
  runs-on: ubuntu-latest
  steps:
    - name: Check out
      uses: actions/checkout@SHA
      with:
        persist-credentials: false
        submodules: recursive
    - name: Check for workflow proposals
      run: lib/shell-common/github/workflows-pending
  timeout-minutes: 5
```

## Checking Pins Are Reachable

`github/pins-reachable [--hold PATH]... [FILE...]` fails where a pinned commit is not reachable from what it tracks, naming each such pin on stdout. A pin can name a commit that only a fork of the repository holds, which a reviewer sees as just an id, yet which runs in CI. It requires:

- in each `FILE`, by default each workflow `HEAD` records, `.github/workflows/*.yml` or `*.yaml`, each `uses:` of a repository a `# TRACK USES OWNER/REPO@REF` line names (*Pinning Versions*) to pin by full commit id an ancestor of `REF`, taken as `docker/upgrade` takes it, the tag `REF` or else the branch; since a `uses:` can take other YAML forms, which this cannot read, any other line naming the repository, with or without `.git`, save a comment, fails, as does any line opening a double-quoted value that holds an escape, which can be written single-quoted or as a block scalar instead
- each submodule the repository records in `HEAD` to be pinned to a commit on the branch an upgrade moves it to (*Upgrading the Library*), the one `.gitmodules` names for it, else the default branch, of the URL `.gitmodules` gives it, a relative URL resolved against the repository's own remote; for `lib/shell-common` that is `latest`, unless `.gitmodules` names another. A submodule `.gitmodules` does not name, such as a repository added by accident, fails, since it has no URL to check against. A nested submodule is not checked, since the commit its parent pins fixes it

Given `FILE`s, it fails naming each such workflow the worktree holds that they leave out, before anything is fetched, so none goes unchecked, as a `.yaml` one would under a glob for `*.yml`; other files, such as a workflow template, may be given beside them.

It fetches each tracked ref's commits alone, so it needs network, and refuses to fetch over `http://`, `git://`, or `ftp://`, which are unencrypted. `GH_TOKEN`, where set, authenticates each fetch from `https://github.com/`, a submodule URL beginning `git@github.com:` fetched there too, so the token *Checking Out Private Submodules in CI* mints lets it read private submodules. A fetch from another host, or over `ssh://`, takes the credentials git's global configuration or `GIT_CONFIG_*` in its environment gives, since it fetches into a scratch repository, which reads no configuration of the repository's own.

A pin deliberately on a fork's commit, such as a fix awaiting upstream, fails until that commit reaches the tracked ref, as does a pin whose tracked tag has moved to a commit not descending from it, until an upgrade re-pins it. A `uses:` with no `# TRACK USES` line is not checked.

`--hold PATH`, given once for each before any `FILE`, leaves unchecked the submodule at `PATH`, named from the top as `HEAD` records it, such as one deliberately on a fork's commit or on a host the job cannot reach; giving it in the workflow's step keeps the hold where a reviewer sees it. A `PATH` naming no submodule `HEAD` records stops it before anything is fetched, so a mistyped one holds nothing back unseen.

A pull request moving the library's pin also moves this script, so a job of its own first checks that pin with git alone, then runs the script, after a checkout that takes submodules; a ruleset requiring the job's check blocks a merge on such a pin. The checkout leaves the submodule shallow, holding `latest`'s head without its history, so the pin check fetches `latest` at git's greatest depth, 2147483647, which, unlike `--unshallow`, also serves a submodule checked out whole; a repository following another branch of the library fetches that one:

```yaml
pins:
  permissions:
    contents: read
  runs-on: ubuntu-latest
  steps:
    - name: Check out
      uses: actions/checkout@SHA
      with:
        persist-credentials: false
        submodules: recursive
    - name: Check the library's pin
      run: |
        git -C lib/shell-common fetch -q --depth=2147483647 https://github.com/TiredPixel/lib-shell-common.git latest
        git -C lib/shell-common merge-base --is-ancestor HEAD FETCH_HEAD
    - name: Check pins are reachable
      run: lib/shell-common/github/pins-reachable
  timeout-minutes: 5
```

## Gating Merges on Reviews

`github/review-gate OWNER/REPO NUMBER [LEFT]` posts the check runs `review/codex/code` and `review/codex/security`, or `review/codex/code@BRANCH` and `review/codex/security@BRANCH` for a base branch other than the default, on the head commit of a pull request, from what Codex has posted on it, so a ruleset requiring them blocks a merge until each review is clean on the latest commit. Each run reads the pull request afresh and posts those the base branch's rules require, and none where they require neither. Each check waits while Codex has made no review of the head or one is running. It passes once Codex's review of its kind comes back clean on the head, and otherwise fails, including:

- until a new commit, or a later clean review of the check's kind on the head with Codex reporting no finding unresolved, once Codex submits a review with findings on the head
- until Codex's next review, once Codex posts its failure comment or a comment the gate does not know
- for good, once anyone deletes a Codex comment other than a review comment, whose deletion GitHub does not show, or someone else edits a Codex comment, review, or review comment, since what Codex posts is the review's record, or once the pull request's base changes, since a review read the diff against the base of its time; a new pull request is the remedy

A check run belongs to a commit, not a pull request, so a base other than the default branch has checks named for it: a pass for one base never counts for another, whose diff from the head differs. Open pull requests on the same head into the same base share its checks and their diff, so the gate judges the head from each of them: a check fails where Codex's findings or a failed review fail it for any of them, and otherwise passes where any passes. A failure belonging to one pull request alone, such as a change of its base or a deleted comment, fails no other.

Given `LEFT`, a commit the pull request left, as the action passes the head it closed on unmerged in the run for its close alone, or the commit a push moved it from, the gate first judges that commit again from the other open pull requests into the base on it, failing its checks where there are none, since a pull request opened on it would otherwise carry them. A merged pull request's head keeps its checks: GitHub opens no pull request into the base on a commit the base holds, and another base's checks have names of their own.

The details, and the windows the gate cannot close, are at the top of `github/review-gate`.

Codex reports a review by posting it on the pull request, and OpenAI's documentation of its GitHub integration describes no check, commit status, or approving review from it (read 11 Dec 2026), so no ruleset can require a clean one; the gate reads what Codex posts and turns it into checks a ruleset can require, a clean review of each kind on the exact commit to be merged, lost with each new commit. What Codex posts is thus the review's record: a deletion by anyone, as far as GitHub shows it and names Codex as the comment's author, or an edit by anyone but Codex, fails the checks for good.

The gate starts no review.

A check run counts towards a required check only when it comes from the GitHub App the rule names, which a workflow's own token is not, so the checks are posted with a token of a review app allowed to write checks and read pull requests and metadata, and nothing else.

### Setting a Repository Up

A repository adopting the gate needs a review app to post the checks, Codex reviewing its pull requests, a ruleset requiring the checks, and a copy of the workflow. It already takes this library as a submodule at `lib/shell-common` (*Adding the Library to a Repository*).

Create a GitHub App, owned by the account or organisation owning the repository, with only the repository permissions Checks: Read & write, Pull requests: Read-only, and Metadata: Read-only, and no webhook. Install it on the repository.

Create an environment named `review` in the repository's settings, its deployment branches set to *Selected branches and tags* with one rule, naming the default branch alone, since a workflow any branch carries can read a repository secret on a push; that is the branch the gate's `pull_request_target` and `issue_comment` runs are checked against, the rule being matched against a run's `GITHUB_REF`, which is the default branch for both (GitHub's changelog *Actions pull_request_target and environment branch protections changes* and docs *Deployments and environments* and *Events that trigger workflows*, read 11 Dec 2026). *Protected branches only* will not do: in a repository with no branch protection rule, as one kept by rulesets alone may be, it admits every branch (GitHub's *Deployments and environments*, read 13 Dec 2026). Generate a private key for the app and store it as that environment's secret `REVIEW_APP_PRIVATE_KEY`, and the client id its settings page shows as the Actions variable `REVIEW_APP_CLIENT_ID`, the repository's own, as here, or an organisation's that reaches the repository:

```sh
gh secret set REVIEW_APP_PRIVATE_KEY --env review < PRIVATE_KEY.pem
gh variable set REVIEW_APP_CLIENT_ID --body CLIENT_ID
```

An environment's secret hides a repository or organisation secret of the same name, so a key left at either would work unseen while any branch's workflow could read it. So the workflow's `key` job, run with no environment, fails while either holds a `REVIEW_APP_PRIVATE_KEY`, and its `review` job waits on it: delete that secret, storing a new key in the environment where that held the same, and delete the old key on the app's settings page once every repository the app serves holds the new one.

Connect the repository to Codex, whose GitHub app, `chatgpt-codex-connector`, then posts its reviews, and turn on code review for the repository in Codex's code review settings, at `https://chatgpt.com/settings/code-review`. The security check passes a clean review whether the merge gate Codex's security review reports is on or off, and whatever blocking severity threshold, `P0`--`P3`, it reports, since a pass needs no findings anyway.

Add a ruleset on the default branch requiring the status checks `review/codex/code` and `review/codex/security`, and one on each other branch pull requests target, such as a release branch, requiring `review/codex/code@BRANCH` and `review/codex/security@BRANCH`, `BRANCH` its name, each check from the review app, so that no other source can pass them; the gate fails the checks where a ruleset requires one from any source. The gate reads the checks required from rulesets alone, since reading a branch protection rule would also need the review app to read the repository's contents (GitHub's *Permissions required for GitHub Apps*, read 17 Dec 2026), so it posts no check that branch protection alone requires, and a pull request waits on it for good or, for a bare name on a branch other than the default, takes a pass for the default branch. A ruleset requires the same checks on each branch it covers, so each branch other than the default needs one of its own. The gate fails the checks of such a branch whose rules require a bare name, which a pass for the default branch meets. Each ruleset also requires a pull request with every conversation resolved before merging, allows no bypass, blocks force pushes and deletion, and restricts creating the branches it covers, so no change reaches them without the checks. A repository wanting a way past a finding it judges false lets its admins bypass these rulesets instead, a bypass covering every rule each holds. Codex posts its findings as review comments, each opening a conversation, so a findings review it submits on a head that already passes blocks the merge too, though the gate reads it only at the pull request's next event or comment. The workflow's own jobs post checks named `key` and `review` too, which the ruleset may also require.

A writer can steer Codex's review, such as by a request `@codex review for ...`, an `AGENTS.md` their pull request adds, or its title, description, commit messages, or code comments, and the gate counts any clean review. So a second ruleset on the same branches requires one approval, of the most recent push, with repository admins allowed to bypass it, a bypass covering its whole ruleset: no app or other writer, nor a leaked credential of either, then merges alone, while an admin can approve others' pull requests, or bypass for their own where no one else can approve. The gate fails the checks where the base's rulesets lack any of these rules, the conversations resolved, the approval, and the rules on force pushes, deletion, and creation, naming each missing.

Copy the workflow:

```sh
cp lib/shell-common/github/review.yml .github/workflows/review.yml
```

GitHub runs a `pull_request_target` or `issue_comment` workflow only from the default branch, so the gate starts once the copy reaches it. The workflow runs, always from the default branch's code, never the pull request's, when a pull request is opened, reopened, edited, marked ready for review, pushed to, or closed, and when a comment on it by Codex, or by an owner, member, or collaborator of the repository, is created, edited, or deleted, but for Codex posting its refusal of an account not linked to Codex. Any account can comment on a public repository's pull request, and each run spends the review app's API allowance, so a comment by anyone else runs nothing, though their `@codex review` still reaches Codex, whose reply runs the gate. A run skipped this way takes no place in the pull request's queue of runs.

That is why the gate takes `pull_request_target` rather than `pull_request`: under `pull_request`, GitHub runs the pull request's own copy of the workflow, which its author could change to take the review app's key, and gives a pull request from a fork no secrets at all.

A public repository therefore needs an Actions event policy that explicitly allows `pull_request_target`. GitHub adds a default policy blocking that event on each public repository with no applicable event policy of its own, enforced from 2 Dec 2026 according to GitHub's [*Securely using `pull_request_target`*](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target) (read 11 Dec 2026). While it blocks the event, each run of the gate fails before it starts, with the conclusion `startup_failure`, so neither its `review` check nor the review checks arrive, and a ruleset requiring them blocks every merge. A private or internal repository is unaffected.

The policy allows the gate's `pull_request_target` and `issue_comment`, and every event the repository's other workflows use, since it lets workflows run on no other.

The workflow is copied rather than shared because GitHub reads workflows only from the repository's own tree, where a submodule is only a commit id. A change to the copy shows in the pull request's diff, while the submodule's pin moves with an ordinary commit that shows only its id, so none of its steps runs code from the submodule. The token step mints the token by an action pinned by full SHA, so the private key never leaves the workflow. The last step runs the gate as the composite action `github/review/action.yml` from this library pinned by full SHA: it holds the token, enough to post passing review checks on any open pull request, so a change to the gate's code reaches a repository only through a change to its copy. The copy's `# TRACK USES` lines let `docker/upgrade` move both pins with the repository's other workflows (*Upgrading the Library*), while any other change to the template reaches a repository only when it copies the template again. An upgrade re-pins the copy but never refreshes it, so `bin/lint` fails, as `review-copy`, where the copy differs from the template in more than its commit pins, showing the difference, since a stale copy runs without what the template has since gained. A proposal of the copy pending in `.github/workflows.new/` (*Checking for Workflow Proposals in CI*) is compared in place of the copy, since it is what runs once moved into place. A repository whose copy is meant to differ, such as in its runner or the names of its secret and variable, sets `skip_checks+=(review-copy)`, losing that check, and takes a later template by applying the template's changes to its copy rather than copying it whole. Its `review` environment, its `pull_request_target` trigger, and its pins by full SHA keep the key safe, so those stay.

## Checking Out Private Submodules in CI

A workflow's own token reads only its own repository, so a repository whose submodules include private repositories checks them out with a token of a GitHub App that can read them. A token covers one installation, so the private submodules, nested ones included, and the repository itself where it is private, belong to one account or organisation.

Create a GitHub App, owned by that account or organisation, with only the repository permissions Contents: Read-only and Metadata: Read-only, and no webhook. Install it on only the private submodules' repositories, and on the repository itself where it is private too, since the checkout fetches the repository with the same token.

Generate a private key for the app, and store it as the Actions secret `SUBMODULES_APP_PRIVATE_KEY`, and the client id its settings page shows as the Actions variable `SUBMODULES_APP_CLIENT_ID`. Each may be the repository's own, as here, or an organisation's that reaches the repository:

```sh
gh secret set SUBMODULES_APP_PRIVATE_KEY < PRIVATE_KEY.pem
gh variable set SUBMODULES_APP_CLIENT_ID --body CLIENT_ID
```

In each job that checks out the submodules, a step mints the token before the checkout, with `owner` naming the account owning the submodules and `repositories` listing the private repositories the checkout reads, the repository's own included where it is private; `permission-contents: read` limits the token to reading, whatever the app is later granted. The checkout takes the token and `submodules: recursive`, and with `persist-credentials: false` leaves git no credential once it has fetched, so no later git command can use it, though a later step can still name the token step's output until the job ends:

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

The checkout fetches a submodule whose URL in `.gitmodules` begins `git@github.com:` over HTTPS, so the token serves that form as well as `https://github.com/`, though not one beginning `ssh://`. The token is valid for an hour (GitHub's *Authenticating as a GitHub App installation*, read 12 Dec 2026), and the token action revokes it when the job ends.

The job then runs the branch's own code, such as its build and tests, with the private submodules' files already in the workspace, where that code can print or upload them; removing the credential does not remove the files. So the recipe gives everyone who can push a branch to the repository, people and apps alike, read access to every repository the token lists, and suits a repository where all of them may read those repositories. Where some may not, the private submodules are fetched only in a job that runs no code a pull request controls, such as one on a push to the default branch. Anyone with write access to the repository can read the key itself (GitHub's *Secure use reference*, read 12 Dec 2026), as can, with an organisation's secret, anyone with write access to any repository it reaches, and so keep read access to every repository the app is installed on until the key is rotated.

In a private repository's Actions settings, leave the fork pull request workflow option "Send secrets to workflows from pull requests" off, since it hands the key to a fork's author, who otherwise gets no secret (GitHub's documentation, *Managing GitHub Actions settings for a repository*, read 11 Dec 2026).

A run from a fork's pull request, in a public repository or with that option off, and any run Dependabot starts, which gets Dependabot's secrets alone, have no key, so their token steps fail; storing the key as a Dependabot secret as well would hand it to the dependency versions those runs build.

In a public repository, anyone can read a run's logs and download its artifacts, and every pull request's runs can restore the default branch's caches, so a job that prints, uploads, or caches files from the private submodules publishes them.

Keep the token step in each workflow, by an action pinned by full SHA, never in an action in a submodule: a pull request's workflow runs the pull request's own submodule pin, which an ordinary commit showing only its id can move to any commit, so code there would receive the key, while a change to the workflow itself shows in the pull request's diff. The review gate's token step stays in its copy for the same reason (*Setting a Repository Up*).

The workflow names the tag each action follows on comment lines at its top, where it does not already, so `docker/upgrade` moves both pins with the repository's other workflows (*Upgrading the Library*):

```yaml
# TRACK USES actions/checkout@v7
# TRACK USES actions/create-github-app-token@v3
```

## Building and Pushing Images

The `docker/` scripts that build or push tagged images, `docker/build` and `docker/build-tags`, read the image repository, such as `ghcr.io/OWNER/NAME`, from a `.dockerrepo` file at the calling repository's root, unless `--repo` names it.

They run from that root, building the `Dockerfile` there unless `--file` or `--context` names another, and tag each image from the branch checked out, unless `--tag` names it. On a detached HEAD, as in a pull request or a tag push, the tag is the first of CircleCI's `CIRCLE_BRANCH` and `CIRCLE_TAG`, then GitHub Actions' `GITHUB_HEAD_REF` and `GITHUB_REF_NAME`, that is set and not empty; another CI exports its branch or tag name as `GITHUB_REF_NAME`, with `GITHUB_REF_TYPE=tag` for a tag push. With none, a run with `--push` fails before building, so a registry collects no image for every commit built, while one without tags the image by the short commit id, so a project's tests still build during a bisect or a rebase. A run with `--push` also fails before building, listing them, where the tree has changes or untracked files `.gitignore` does not exclude, so no pushed image takes a change or file its commit lacks. For the same reason it fails unless git, counting a checked-out submodule's files, tracks the Dockerfile, which is `--file` or else the context's `Dockerfile`, or its `dockerfile` where that is missing, as docker picks; the `FILE.dockerignore` beside `--file`, or else the context's `Dockerfile.dockerignore`, which docker reads even where it builds `dockerfile`, where one exists, since it replaces the context's `.dockerignore`, which needs no check, as the tree check catches a change to a tracked one and an untracked one where none is tracked can only keep more out; and a path at or below the context; each with links resolved. That check passes over a file `.gitignore` excludes, such as `.env`, `dist/`, or a stray credential, which still enters the build context, so a repository's `.dockerignore` keeps every dot path out at any depth and lets back in by name each one its image needs; then, since letting a directory in lets in all it holds, it keeps out everything its `.gitignore` files exclude, each pattern written as Docker matches it, from the context's root, as `**/dist` for a `dist` at any depth, and again the dot paths below each directory it lets in, as `/lib/shell-common/**/.*`, all after every `!` line:

```text
**/.*
!/.github
/.github/**/.*
```

A run with `--push` also fails before building, pointing here, unless the ignore file docker reads, the `FILE.dockerignore` or `Dockerfile.dockerignore` above where one exists, else the context's `.dockerignore`, exists, holds a `**/.*` line, and, after each `!` line naming a directory of the context, such as `!/.github`, holds a line keeping out the dot paths below it, `/.github/**/.*`, the same for a directory holding it, or `**/.*`; a `!` line naming a file, such as `!/.env.example`, needs none. It fails too where a `!` line holds `*`, `?`, or `[`, as `!**/.env`, since a pattern lets in each path it matches, dot paths below included, docker's `*` matching a leading dot, so each path goes in by name. As docker does, each line has the white space around it, a carriage return included, and a leading `/` dropped. No setting turns this off, since a `!` line naming it lets in any dot path an image needs.

The name, like `--tag`'s and a pull request's base branch, is fitted to Docker's tag grammar (distribution/reference's `regexp.go`, read 17 Dec 2026): each character other than an ASCII letter, a digit, `_`, `.`, or `-` is written as `-`, so `feature/a+b` tags as `feature-a-b`; any leading `.` or `-` is dropped; and the tag is cut to the length Docker allows, with room left for any `.STAGE` suffix. A script that pushes refuses a branch or `--tag` named like a release, such as `v1` or `1.2`, or like the image of a stage `docker/build` names on a release's tag push, such as `v1.2.dev`, or starting with `.`, `+`, or `-`, since its image would overwrite a release's or another branch's, and one whose name, once fitted, or image of a stage `docker/build` pushes, is that of any Git tag the checkout holds, fitted alike, or of its image of a stage, so a branch `api-v1.2` or `api-v1.2.dev` pushes nothing where a tag `api/v1.2` exists, nor a branch `api` its `dev` stage where a tag `api.dev` exists; a tag push is named by its tag as usual.

Each build passes the `GIT_DESCRIBE` build argument, which a `Dockerfile` reads with `ARG GIT_DESCRIBE` to stamp the image with the commit it was built from. Every script takes it from `docker/describe`: what `git describe` prints, with `-dirty` added for a tree with changes, untracked files and submodules included, or empty where no tag describes HEAD, save in a shallow clone, which can lack the tag; that, any other git failure, or a tag holding more than letters, digits, and `@._+/-` stops the build. A `Dockerfile` that needs a version refuses an empty `GIT_DESCRIBE` where it stamps the image; one that stamps from elsewhere leaves it unread and reads an `ARG` of its own, passed with `--build-arg`. `--describe-match PATTERN`, repeatable, which every script and `project/version` take, counts only the tags matching a pattern, as `git describe --match` does, so a repository whose annotated tags include deploy markers, or a monorepo's prefixed ones such as `api/v1.2`, chooses which stamp its images and, for `docker/build-tags`, which are releases.

In GitHub Actions, `github/tag-describe`, run straight after the checkout, fails on a tag ref unless `git describe` names the tag, so nothing built from it is stamped with another release. It needs `actions/checkout` v6.0.2 or newer, since older releases leave a tag lightweight that is annotated on the remote, which `git describe` passes over (actions/checkout#290, read 12 Dec 2026). The checkout fetches the whole history, every tag included, with `fetch-depth: 0`, since otherwise the tag describing HEAD can lie past its depth, and keeps no credential, which nothing after it needs. Its job grants the token `contents: read` alone, all the checkout needs:

```yaml
permissions:
  contents: read
steps:
  - uses: actions/checkout@SHA
    with:
      fetch-depth: 0
      persist-credentials: false
  - run: lib/shell-common/github/tag-describe
```

`project/version` prints the version a build stamps other than as `GIT_DESCRIBE`: what `docker/describe` gives with the `-` before its count of commits past the tag made a `.`, so `1.2-3-gabcdef0` reads as `1.2.3-gabcdef0`, a later version than `1.2`, and a tree with changes as `1.2-dirty`, or nothing where no tag describes HEAD, save in a shallow clone, which stops it as any other git failure does. A Makefile runs it in the recipe that needs it, since `$(shell)` passes over a failure, leaving the version empty:

```make
build:
	version=$$(lib/shell-common/project/version) && \
		docker build --build-arg VERSION="$$version" .
```

With `--exact-match`, only a tag on HEAD itself answers, for a store's version field, which takes no between-release form (*Checking a Release Version*), so an untagged build keeps the project's own default. Nor does a tag on HEAD where the tree has changes, a note on stderr saying so. A shallow clone does not stop it, since it looks at HEAD alone.

Each build also passes the `IMAGE_SOURCE` build argument, the building checkout's own repository as `https://github.com/OWNER/REPO`, which a `Dockerfile` reads with `ARG IMAGE_SOURCE` for its `org.opencontainers.image.source` label, so an image built from a `Dockerfile` another repository wrote names the repository that built and pushed it. Every script, `docker/build-compose` included, takes it from the repository's own remote (*Adding the Library to a Repository*), whose URL must be `https://github.com/OWNER/REPO` or `git@github.com:OWNER/REPO`, with or without `.git`; any other, or none, fails the build without printing the URL, which can carry a credential. `--image-source URL`, which `docker/build`, `docker/build-tags`, and `docker/build-compose` each take, the last only before its other arguments, passes `URL` instead, unchecked, as for a repository hosted elsewhere.

`docker/build-compose [--image-source URL] [--describe-match PATTERN]...` runs `docker compose build`, its other arguments going before `build` as Compose's own options, save those after a `--`, such as services or `--no-cache`, which go after `build`. A `--build-arg` there naming `GIT_DESCRIBE` or `IMAGE_SOURCE` is refused, since the script sets those two, overriding any the Compose file sets. It tags nothing itself, so it needs no `.dockerrepo`:

```sh
lib/shell-common/docker/build-compose --profile test
```

`docker/build STAGE` builds the `Dockerfile`'s stage `STAGE` as `REPO:TAG.STAGE`, taking its build cache from the branch's own `.STAGE` image and those of its cache stages, `dev` unless `--cache-stage` names others, and, in a pull request, from those of its base branch, which GitHub Actions names in `GITHUB_BASE_REF`, as another CI may export it; `--push` then pushes it. Each image carries its cache inline, so a later build reads it from the registry.

```sh
lib/shell-common/docker/build prd --push
```

`docker/build-tags` builds the `Dockerfile`'s last stage, or the one `--target STAGE` names, tags it `REPO:TAG` and, where HEAD is exactly on an annotated tag and the tree has no changes, also with that release, taking its build cache from those tags, the branch's own images of its cache stages, `dev` and `prd` unless `--cache-stage` names others, and, in a GitHub pull request, its base branch's images of those stages and its plain image. A release of digits and dots with an optional leading `v` adds each shorter prefix of it too, so `v1.2.3` adds `v1.2.3`, `v1.2`, and `v1`, unless `--no-prefix-tags`; any other, such as the prerelease `v1.2.3-rc.1`, is added under its full tag alone. It takes exactly one of `--push`, which pushes each tag, the branch's alone where no annotated tag is reachable from HEAD, and `--no-push`, which pushes nothing. It prints `REPO:TAG` on stdout, with the build's and pushes' output on stderr, so a workflow can run the image it built.

```sh
lib/shell-common/docker/build-tags --push
```

Both take these options before their other arguments, so a second image, or one whose stages have other names, is built by the same scripts:

- `--file FILE`: the Dockerfile, by default the context's `Dockerfile`
- `--context DIR`: the build context, by default `.`; a `FILE.dockerignore` beside `--file`, or else the context's `Dockerfile.dockerignore`, replaces the context's `.dockerignore`, so it repeats the rules above
- `--repo REPO`: the image repository, in place of `.dockerrepo`'s
- `--tag NAME`: the name each image is tagged under, in place of the branch's or the CI's, so a detached HEAD outside CI, or a branch named like a release, such as a maintenance branch `v2`, pushes under a name of its own
- `--cache-stage STAGE`, repeatable: a stage whose branch images are cache, in place of the defaults above; `docker/build-tags` takes those `docker/build` pushes
- `--build-arg NAME=VALUE`, repeatable: a build argument docker passes to the `Dockerfile`, other than `GIT_DESCRIBE`, which comes from git, `IMAGE_SOURCE`, which comes from `--image-source`, `BUILDKIT_SYNTAX` other than by `@sha256:` digest, which would take a frontend image by tag past `lint/dockerfile-pins`, and `BUILDKIT_INLINE_CACHE`, since the build writes the inline cache later builds read
- `--image-source URL`: the `IMAGE_SOURCE` build argument, in place of the one from the repository's own remote, unchecked
- `--describe-match PATTERN`, repeatable: a pattern the tags that stamp `GIT_DESCRIBE` match, as above
- `--no-registry-cache`: takes no build cache from the image repository's images
- `--cache-from SPEC`, repeatable: a further build cache source, as `docker build --cache-from` takes it, save one holding a quote or line break, a carriage return included, which docker's CSV parsing reads otherwise, a `registry.insecure` field reading as true, such as `true` or `1`, which reaches the registry over plain HTTP, or a `url`, `url_v2`, `endpoint_url`, or `account_url` field starting `http://`, which reaches its cache server over plain HTTP
- `--cache-to SPEC`, repeatable: a further build cache export beside the inline one, as `docker build --cache-to` takes it; without `--push`, only of type `local`, since others, such as `gha` or `registry`, which a bare reference takes, upload the build, an untracked file in its context included, past the push checks; with it, on a branch, not to a ref whose tag, `latest` where it names none, a branch's image could not take, as above; and none that `--cache-from` would refuse
- `--secret SPEC` and `--ssh SPEC`, each repeatable, `--pull`, `--no-cache`, and `--platform PLATFORMS`: passed to `docker build`; no other option is, since one such as `-t` or `--output` would get round the push checks

```sh
lib/shell-common/docker/build --file docker/worker.Dockerfile --repo ghcr.io/OWNER/worker prd --push
```

Both take layers from the registry's images as build cache, so anyone able to push a tag under the image repository controls what a cached step produces in a later build, unless `--no-registry-cache` keeps them out. Push with the workflow's own token, granting `packages: write` only in jobs that run on a push to the default branch or of a release tag, so no branch pushes images of its own, and a pull request's build takes its cache from its base branch's; `bin/lint` fails, as `packages-write`, a grant in a workflow pull requests run that no job's `if` limits by event or ref. That leaves a gap: anyone with write access can push a branch whose own workflow grants itself `packages: write` and pushes images. In an organisation's private or internal repositories on the Team or Enterprise Cloud plan, a push ruleset restricting the path `.github/workflows/**` to those who may bypass it closes the gap; GitHub offers push rulesets nowhere else, so not on public repositories or a personal account's (GitHub's *About rulesets*, read 13 Dec 2026). `docker/build-tags` takes any annotated tag for a release, so a tag ruleset lets only the releaser create, move, or delete release tags.

A repository's CI workflow takes this layout, unless its own requirements need another: a `build` job, granting `packages: read`, builds and tests; a `cache` job, granting `packages: write`, pushes the default branch's `dev` image with `docker/build dev --push` on a push, the workflow taking no other branch's pushes; and `build` waits for `cache`, so it takes the layers just pushed, running where `cache` is skipped and skipped where it fails:

```yaml
build:
  if: |-
    !cancelled() &&
    (needs.cache.result == 'success' || needs.cache.result == 'skipped')
  needs: cache
cache:
  if: github.event_name == 'push' && github.ref_type == 'branch'
```

A job waiting on `build`, such as a publish job on tags, tests its own needs' results, since a condition with no status check function gets the default `success()`, which holds only where every job it needs, directly or through others, succeeded, and `cache` is skipped on tags and pull requests; `bin/lint` fails such a job, as `needs-skipped`:

```yaml
publish:
  if: |-
    !cancelled() && needs.build.result == 'success' &&
    github.ref_type == 'tag'
  needs: build
```

## Working across Projects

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

`project/submodule-init` checks out each submodule not yet checked out, at the commit the repository records, and brings the URL of each initialised submodule in line with `.gitmodules`. It, `project/submodule-update`, `project/submodule-upgrade`, `project/pull`, and `project/upgrade-pull`, and so `upgrade.mk`'s targets, refuse to fetch over `http://`, `git://`, or `ftp://`, which are unencrypted, and to take a submodule URL using any of them from a `.gitmodules` at any depth, even one needing no fetch. Their fetches never recurse into submodules, so each level is checked before anything is fetched for it. `project/release` refuses to fetch or push over any of them.

`project/pull` fast-forwards the repository, or pulls it as `branch.<name>.rebase`, `pull.rebase`, or `pull.ff` says where any is set, then checks out every submodule, recursively, at the commit its parent records, initialising any added upstream. A diverged branch, where none is set, or uncommitted work in a submodule that the checkout would overwrite, stops it.

`project/submodule-init`, and so `project/upgrade-pull`, check out no submodule that git counts inactive by its `submodule.<name>.active` or by `submodule.active`, or whose `submodule.<name>.update` is `none`, and `project/pull` neither checks out nor moves one, nor any submodule inside it. `project/pull`, `project/submodule-init`, and `project/upgrade-pull` initialise no submodule whose `submodule.<name>.active` is `false`, though `git submodule init`, given no path, makes it `true` where `submodule.active` is unset. `project/submodule-update` takes each `PATH` it is given whatever these say, as does `project/submodule-upgrade` with an initialised submodule. Given a checked-out one with no URL in its parent's configuration, `project/submodule-upgrade` initialises it as `project/submodule-update` does, then moves it, save one whose `update` is `none` or that its `submodule.<name>.active` or `submodule.active` makes inactive, which it leaves where it is. Both leave such a one inside it as `project/pull` does. `project/upgrade-pull` leaves a checked-out submodule whose `update` is `none`, and every submodule inside it, where it is, as `--hold` does (below), and one git counts inactive as `project/pull` does, and checks out no branch in such a listed project. All of them, and so `upgrade.mk`'s targets, refuse a submodule its parent records but its parent's `.gitmodules` does not list, at each level they check, even where `submodule.active` has `git submodule init` pass it over.

`project/upgrade-pull` fast-forwards the repository, then each submodule of the repository and of each listed project, listed or not, to the branch its parent's `.gitmodules` names for it, else to the default branch its own remote names at the time, as *Upgrading the Library* says, and checks each deeper one out at the commit its parent records, since no commit of the repository's or a project's can record a move of it, initialising any added upstream. A branch with no upstream, or whose upstream is gone, as a merged pull request's, follows its own remote's default branch instead. A diverged branch or a detached HEAD stops it, as does uncommitted work in a deeper submodule that its checkout would overwrite. Run from a branch other than the repository's default, it checks out a branch of the same name in each listed project, ready for a pull request: a local one as it stands, else a new one from the branch the project follows, with no upstream. Any submodule already on a branch of that name stays there. A branch of that name only on a project's own remote stops it before any submodule moves, since the sweep would run that branch's `Makefile`. For the same reason, on a branch other than the default, commits its upstream holds that it lacks stop it before anything moves. Nothing is pushed.

`--hold PATH`, given once for each, holds back the submodule at `PATH`, named from the top as `lib/shell-common` or `api/lib/x`, and every submodule inside it, leaving them where they are. A `PATH` that is not a checked-out submodule's root, written exactly, or that `.projects` lists, since a release moves a listed project anyway, stops the sweep before anything moves, as does one inside a submodule `.projects` does not list, which the sweep checks out at the commit its parent records, since holding it elsewhere would leave a commit nothing can record; both are checked again against the `.projects` the repository fast-forwards to, before any submodule moves. `project/submodule-init` still checks the remote of a held submodule and of each inside it, so one not at the URL `.gitmodules` names stops the sweep until it is fixed (*Passing the Checks an Upgrade Adds*). A repository names the submodules it holds in `UPGRADE_HOLD` (*Upgrading the Library*), which its `projects-upgrade` (below) passes on as `--hold`. `upgrade.mk` also exports `UPGRADE_HOLD` as `upgrade_hold`, and where that is set, `project/upgrade-pull` refuses, before anything moves, each word of it that no `--hold` names, so a `projects-upgrade` passing no holds moves no held submodule. A listed project's own `UPGRADE_HOLD` holds back only a submodule its `UPGRADE_SUBMODULES` names, which its `upgrade-pre` returns to the commit it records, so the repository holds any other in its own, as `api/lib/x`.

`--no-pull` leaves the repository where it is, fetching nothing there, so a local branch with commits of its own and no upstream, or one gone, does not stop the sweep once its remote's default branch moves on; the default branch is then the one the repository's last fetch saw. `--branch NAME` names the branch each listed project takes, as above, in place of the repository's own, and from the repository's default branch too; `--no-project-branch` leaves each to follow its own branch, as a sweep from the default branch does. A repository passes these from its own `projects-upgrade` (below).

`project/start` brings up the Compose services of the repository and of each listed project that has any, waiting for each to run or turn healthy, then lists its containers; `project/stop` stops them. A one-shot service that exits fails `project/start`, unless a service staying up depends on its completing or it lies in a profile left off. It starts the images present, so it runs what `make build` has just built; `--pull` first pulls each image Compose does not build. A Compose file Compose cannot read stops the sweep. `DC_WAIT_TIMEOUT` sets, in seconds, how long it waits on each project, 300 by default. A project has services where the files `COMPOSE_FILE` names, in the environment or the project's `.env`, else its `compose.yaml`, `compose.yml`, `docker-compose.yaml`, or `docker-compose.yml`, hold a service outside any profile, or in one `COMPOSE_PROFILES` turns on.

The repository builds and upgrades its projects from its own `Makefile`, which includes `upgrade.mk` (*Upgrading the Library*). Each listed project declares every target swept, empty where it has nothing to do, so a missing one fails in make. `projects-build` builds the commits the repository records; `projects-upgrade` first moves the submodules on, as `project/upgrade-pull` does, and pulls the images Compose does not build:

```make
SWEEP = lib/shell-common/project/each-without-project

projects-build:
	$(SWEEP) $(MAKE) build
	lib/shell-common/project/start
	lib/shell-common/project/stop
projects-upgrade:
	lib/shell-common/project/upgrade-pull $(addprefix --hold ,$(UPGRADE_HOLD))
	$(SWEEP) $(MAKE) upgrade
	$(MAKE) projects-upgrade-post
projects-upgrade-post:
	$(SWEEP) $(MAKE) build
	lib/shell-common/project/start --pull
	lib/shell-common/project/stop
```

Where one project's upgrade stops the sweep, its `make upgrade` runs `upgrade-pre`, `upgrade-pin`, each target the project's `UPGRADE_STEPS` names, then `upgrade-post`, in that order. In the project, rerun the target that stopped with `make TARGET`, then each target after it. Then resume the sweep from the next listed project, or, where the stopped project was the last listed, run only the second line:

```sh
lib/shell-common/project/each-without-project --from web make upgrade
make projects-upgrade-post
```

Because `UPGRADE_PROJECTS` takes the projects `.projects` lists, the repository's `make upgrade` runs `projects-upgrade` after `upgrade-pre`, and `upgrade-pin` only once `projects-upgrade` is done, since `project/upgrade-pull` pulls the repository and would refuse a change to a file the re-pinning had written. Its `upgrade-pre` refuses a submodule checked out at a commit other than the one the repository records, as well as other changes (*Upgrading the Library*). The sweep's start and stop then run the repository's own services on the old pins; `upgrade-post` builds, formats, and tests the new ones, and commits all but the listed projects' moved pointers, which point at their sweep commits until those have merged (*Releasing*). Where a listed project's upgrade stopped the sweep, finish the repository's own upgrade by hand once the commands above complete: run `make upgrade-pin`, each target its `UPGRADE_STEPS` names, then `make upgrade-post`.

## Releasing

`project/release [--check] BRANCH [TAG]` releases `HEAD`, such as `latest`'s, as `TAG` in every project `.projects` lists and in the repository itself, once `BRANCH`, such as `latest`, `main`, or `master`, holds it on each one's own remote, a project taking in its place any branch `.gitmodules` names for it, as *Upgrading the Library* reads it, and given no `TAG` takes the one `project/tag-next` prints, naming it on stderr, having first fetched each one's tags from its own remote, so a release made from another clone counts. A repository names its branch in its own `Makefile`, so `make release` or `make release TAG=1.2` releases it:

```make
release:
	lib/shell-common/project/release latest $(TAG)
```

A release commits and pushes no branch, so where a branch takes changes only through reviewed pull requests (*Setting a Repository Up*), every commit it releases reaches `BRANCH` that way first: in each listed project, a sweep's commits; in the repository, the listed projects' pointers, moved to the commits those merged as, and any commit of its own release steps, such as one stamping the version into its files. A sweep run from a branch other than the default leaves each listed project's commits on a branch of that name, ready for a pull request (*Working across Projects*). Once a project's pull request has merged, check out its default branch in it, and its own submodules at the commits that records:

```sh
cd api
git switch latest
../lib/shell-common/project/pull
```

Then commit the moved pointers on the repository's branch, and merge that through a pull request too. Once it has merged, `project/pull` on the repository's default branch checks every project out at the commit to release.

Before anything moves, a release refuses a tree carrying any change, printing it, a moved pointer included, whatever `submodule.<name>.ignore` says, and a submodule's own work, nested submodules' included, unless its `submodule.<name>.ignore` hides that from `git status`; and, in the repository or any listed project, a merge, cherry-pick, revert, rebase, `git am`, or bisect in progress, a `TAG`, there or on its own remote, that is not on `HEAD` or that `git verify-tag` refuses, and a `HEAD` that `BRANCH` on its own remote lacks, naming the commits to merge into it first, or a `BRANCH` the remote lacks. It names on stderr the submodules `.projects` does not list, which it does not release. Given `--check`, it stops once these checks pass, having fetched from each project's own remote but signed and pushed nothing, so a repository's own release steps can run it before they commit.

It then signs the tag with `git tag -s`, its name as its message, by the key git's `user.signingkey` and `gpg.format` choose, wherever it is not on `HEAD`, the repository first, so a signing key must be available, and pushes the tag alone to each project's own remote. Projects are pushed one after another, the repository last, so a refusal leaves those pushed before it released. Each step passes over what is done, so running a failed release again with the same `TAG` finishes it, and a `TAG` signed beforehand on `HEAD`, with a message of its own, is taken as it is. Given no `TAG`, it refuses a `HEAD` already released or part-way through its release, one with a `MAJOR.MINOR` tag here or on its own remote, since `project/tag-next` would tag the same commits again. It names that tag, with which running again finishes the release.

`project/tag-list` lists the ten highest tags by version across every project, each once, highest last.

```sh
lib/shell-common/project/tag-list
```

`project/tag-next` prints the tag after the newest `MAJOR.MINOR` tag across every project, its minor raised by one, so `1.9` is followed by `1.10`, and fails where there is none, so the first release names its tag. It takes any such tag for a release, so a tag ruleset lets only the releaser create, move, or delete release tags:

```sh
lib/shell-common/project/tag-next
```

A repository whose tags follow another scheme gives `TAG` to every release.

## Checking Ansible

`ansible/test [OPTION...] -- [PATH...]` runs ansible-lint, which also syntax-checks each playbook, and `ansible/format [OPTION...] -- [PATH...]` applies its fixes, both from the repository's root, offline (*Turning Off Update Checks and Self-upgrades*), and with the current directory as the project root, then with each `OPTION`, on each `PATH`, the whole tree when given none. The `--` is required, since `--exclude` takes every word after it. ansible-lint takes the last of two options that conflict, so `--no-offline` turns the network back on. `runner/lint` and `runner/format` pass `ansible_lint_args`, by default warnings failing and `lib/` and `group_vars/*/*vault.yml` left out; an `exclude_paths` in `.ansible-lint` adds to the excludes, and without `--strict` its `strict` decides (ansible-lint's `cli.py`, read 11 Dec 2026). `ansible/format` passes when ansible-lint exits 8, having fixed every finding. It gives ansible-lint `--fix=all`, beside which ansible-lint refuses another `--fix`; a `write_list` in `.ansible-lint` takes its place, naming the fixes to apply, or `[none]` for none (ansible-lint's `cli.py`, read 17 Dec 2026).

```sh
lib/shell-common/ansible/test --strict --exclude lib/ --
```

`lint/jinja-parse` reads NUL-separated paths on stdin and parses each file as a Jinja template without rendering it, with the options Ansible's template module defaults to, `trim_blocks` on and no extension. A first line starting `#jinja2:` sets the template's options as Ansible reads that line, comma-separated `key: value` pairs, each value a Python literal, as `#jinja2: variable_start_string: '[%', variable_end_string: '%]'`; a header Ansible refuses, such as one naming an option it does not take, fails the file, and the line parses as blank, so line numbers stay true. ansible-lint reads Jinja only inside YAML, so a role template's syntax error otherwise shows only once Ansible renders it on a host. It names each syntax error on stdout as `FILE:LINE: message`, and on stderr each file it cannot read as UTF-8; it never writes, tries every file, and fails where any fails. It runs `python3 -P -W error`, so no module in the directory it runs from shadows jinja2, and any warning is an error, such as Python's for an invalid escape in a string. `bin/lint` runs it on `jinja_files`, which a repository defines to list its templates, such as each file in its roles' `templates/`, or each `*.j2` with `jinja_files() { jinja_found; }`:

```sh
jinja_files() {
    files_sorted roles/*/templates -type f
}
```

A repository leaves out of the set a template Ansible renders otherwise, such as one whose task sets Jinja options, as `variable_start_string`, or one using the extensions its `ansible.cfg` turns on with `jinja2_extensions`, and parses it, where it wants, in a `lint_extra` of its own.

`lint/vault-encrypted` reads NUL-separated paths on stdin and names on stderr, as `FILE: not encrypted`, each file whose first line does not start with the `$ANSIBLE_VAULT;` header ansible-vault writes, printing nothing of the file. ansible-lint leaves the vault files out, and `make upgrade` commits every tracked change, so a vault left decrypted would otherwise reach a commit unseen. It never writes, tries every file, stopping only at one it cannot open, and fails where any fails. `bin/lint` runs it on `vault_files`, which a repository defines to list its vault files, such as each `group_vars/*/*vault.yml`, the files `ansible_lint_args` leaves out, with `vault_files() { vault_found; }`. Where the set is undefined, `bin/lint` fails, as the check `vault-unnamed`, naming each file `vault_found` finds, so a repository taking up vault files cannot go unchecked unseen. A repository keeping its vault files elsewhere lists them, and one whose vault files are plain YAML with values encrypted one by one, as `ansible-vault encrypt_string` writes, leaves them out of the set, or, where it has no other vault file, leaves the set undefined and sets `skip_checks+=(vault-unnamed)`:

```sh
vault_files() {
    files_sorted inventory -name 'vault*.yml'
}
```

`ansible/inventory-ssh-known-hosts` is a dynamic inventory listing every host in a `known_hosts` file whose first name ends in `.DOMAIN`. Ansible passes an inventory only `--list` or `--host`, so a wrapper script of the repository's own gives the file and domain before them. Each host is listed once, and one ssh records on another port, as `[host.example.com]:2222`, gets that port as `ansible_port`; a host on two ports, a bare name counting as port 22, fails the run, as does `--list` with no host matched. A wildcard or negated name, a hashed name, and a `@cert-authority` or `@revoked` line name no single host, so none is listed:

```sh
lib/shell-common/ansible/inventory-ssh-known-hosts ~/.ssh/known_hosts example.com --list
```

## Installing Helm Charts

`helm/upgrade REPO URL CHART RELEASE NAMESPACE VERSION [HELM_ARG...]` adds the chart repository `URL`, which starts `https://`, as `REPO`, unless `REPO` is there at `URL` already, updates it, then installs or upgrades `RELEASE` in `NAMESPACE`, creating the namespace where it is missing, at chart `VERSION`, passing each `HELM_ARG`, such as `--values FILE`, to `helm upgrade` before `--version`. The caller adds a repository needing `helm repo add` options, such as credentials, with them first, as `REPO` at `URL`. Given a `URL` starting `oci://`, it installs the chart `URL/CHART` from that registry instead, adding and updating no repository, and `REPO` names nothing. `VERSION` is an exact chart version or a Helm semver constraint, such as `'^1'` for the newest stable 1.x. It names the kubeconfig's current context on stderr first and lists the release with `helm list` last, so a run shows which cluster it touched and the chart version it installed. So that both name where `helm upgrade` acted, only `KUBECONFIG`, which kubectl and Helm both read, aims a run: it refuses a `HELM_ARG` starting `--kube`, such as `--kube-context` or `--kubeconfig`, and a non-empty `HELM_KUBE*` variable, such as `HELM_KUBECONTEXT`, each of which retargets Helm or changes how it authenticates or trusts the server. It refuses a `--namespace` or `-n` `HELM_ARG` too, since `NAMESPACE` names the namespace, a `--plain-http` one, which fetches an `oci://` chart unencrypted, and an `--insecure-skip-tls-verify` one, which turns off the check of the chart server's certificate that HTTPS relies on. For the same reason, it fails where `REPO`'s entry in Helm's repository config, the file `helm env HELM_REPOSITORY_CONFIG` names, skips that check, as `helm repo add --insecure-skip-tls-verify` has it do, or where it finds no entry there for `REPO`, as for a name holding a line break or a character that is not printable, which Helm writes over several lines or escaped, and refuses a `--repository-config` or `--repository-cache` `HELM_ARG`, which would have `helm upgrade` read an entry or index other than those checked and updated; `HELM_REPOSITORY_CONFIG` and `HELM_REPOSITORY_CACHE` move both. It passes `--install`, `--create-namespace`, `--wait`, and `--rollback-on-failure`, which a `HELM_ARG` overrides, since it comes after them, such as `--create-namespace=false`:

```sh
lib/shell-common/helm/upgrade example https://charts.example.com app app apps 1.2.3 --values values.yml
lib/shell-common/helm/upgrade example https://charts.example.com app app apps '^1' --values values.yml
lib/shell-common/helm/upgrade example oci://registry.example.com/charts app app apps 1.2.3 --values values.yml
```

`--verify --keyring FILE` among the `HELM_ARG`s has helm refuse a chart whose provenance file is missing or not signed by a key in `FILE`.

## Planning and Applying Terraform

Each `terraform/` script exports `CHECKPOINT_DISABLE=1`, where it is unset, before running Terraform (*Turning Off Update Checks and Self-upgrades*). Each that initialises runs `terraform init` with git refusing `http://`, `git://`, and `ftp://` module sources, and with `HTTP_PROXY` and `http_proxy` naming an address that refuses connections and `NO_PROXY` and `no_proxy` holding only the hosts `TERRAFORM_INIT_NO_PROXY` names, none by default, so Terraform fetches no module over plain HTTP from any other host, whether its source names an `http://` URL, a registry returns one as its download URL, or an `https://` source hands on to one by a redirect or `X-Terraform-Get`; such a fetch fails with `proxyconnect tcp: dial tcp 127.0.0.1:9: connect: connection refused`. Terraform proxies nothing on a loopback address, so the script then fails, naming it, where a module's source is still `http://`, `git://`, or `ftp://`, such as `http://127.0.0.1/...`, fetched unencrypted by then. HTTPS still goes through any proxy `HTTPS_PROXY` names, save to a host `TERRAFORM_INIT_NO_PROXY` names, since `NO_PROXY` governs HTTPS too. During init the refusal also stops a backend reached over plain HTTP, or whose credentials come from a cloud instance's metadata service, such as EC2's at `http://169.254.169.254`, in `terraform/plan-cli` and `terraform/test-cloud`, the two that initialise one; a provider package at a plain `http://` download URL; and a proxy the caller's own `HTTP_PROXY` names. Naming `169.254.169.254` in `TERRAFORM_INIT_NO_PROXY`, in `NO_PROXY`'s form, lets a backend take its credentials from that metadata service; a variable of its own names the hosts, so that a `NO_PROXY` set for other ends opens nothing. A module from such a host can then come over plain HTTP, unseen where a registry's download URL or a redirect leads there; a source naming it as `http://` still fails the run.

Every script but `terraform/upgrade` takes no arguments; Terraform's `TF_CLI_ARGS_init` and `TF_CLI_ARGS_plan` add others, such as `-backend-config=FILE` or `-var-file=FILE`, ahead of the script's own flags, so the script's own win where they clash (Terraform's *Environment Variables*, developer.hashicorp.com, read 11 Dec 2026). `TF_DATA_DIR` moves `.terraform`, the module-source check following it.

`terraform/format` formats every Terraform file under the directory it is called from.

```sh
lib/shell-common/terraform/format
```

`terraform/upgrade PLATFORM...` moves each provider of the configuration there to the newest version its constraints admit, initialising with no backend, so it needs no credentials, and locks each for every platform given:

```sh
lib/shell-common/terraform/upgrade linux_amd64 darwin_arm64
```

`terraform/test-cli` checks the configuration without reading any state: it fails on any unformatted file, showing the diff, unless `TERRAFORM_FMT_CHECK` is `0`, then initialises with no backend and the dependency lock file, `.terraform.lock.hcl`, read-only, validates, failing on any warning too, such as a provider's deprecation, and runs `terraform test`, unless `TERRAFORM_TEST` is `0`, failing where it sums up `0 passed, 0 failed`, as where it finds no test file, wherever `TF_CLI_ARGS_test` points `-test-directory`, or finds only files holding no `run` block. Initialising fails where the committed lock would change, such as where a version constraint no longer admits the provider version locked, or no lock is committed for a provider the configuration needs, since only `terraform/upgrade` moves a provider. It saves no plan, and first removes any `.terraform.plan` in the directory it runs from, so that `terraform/deploy-cli` cannot apply a plan left by an earlier run. `terraform test` runs what the repository's test files declare, which can create real infrastructure where a `run` block applies without mocked providers. A repository that commits no lock, such as a reusable module, runs `terraform/upgrade` first, which writes one, taking provider versions nobody reviewed.

```sh
lib/shell-common/terraform/test-cli
```

`terraform/plan-cli` removes any earlier `.terraform.plan`, initialises with the lock file read-only, failing as `terraform/test-cli` does where the committed lock would change, so that `terraform/deploy-cli` applies no provider version that was never committed, and plans, saving the plan as `.terraform.plan` in the directory it runs from. A failed run leaves no earlier plan behind. Since a saved plan can hold secrets in plain text, it fails before running Terraform where git does not ignore `.terraform.plan` in the directory it runs from, so the `.gitignore` there names `/.terraform.plan`; a pattern in the root's `.gitignore` starting with `/` misses a subdirectory's plan. To keep plans of several workspaces or var-files from one directory, move `.terraform.plan` aside after each `terraform/plan-cli` and back before `terraform/deploy-cli`.

```sh
lib/shell-common/terraform/plan-cli
```

`terraform/deploy-cli`, run later in the same directory, applies that saved plan and nothing else. Since a plan reads the lock on disk, so that it can preview a provider upgrade before it is committed, `terraform/deploy-cli` first fails where `.terraform.lock.hcl` there is untracked, ignored, or differs from `HEAD`, telling you to commit it and plan again, so that no provider version that was never committed is applied.

```sh
lib/shell-common/terraform/deploy-cli
```

`terraform/test-cloud` checks formatting, unless `TERRAFORM_FMT_CHECK` is `0`, initialises with the lock file read-only, failing as `terraform/test-cli` does where the committed lock would change, and plans for Terraform Cloud, but saves no plan, and no script applies one; the comment above its plan says why.

```sh
lib/shell-common/terraform/test-cloud
```

Code on a branch can use every credential its CI job holds: `terraform/test-cli`'s `terraform test` can apply, and an HCP Terraform token whose team may apply can start an apply directly. So a branch's jobs get a plan-only HCP Terraform token and credentials no stronger than branch code may hold, a `terraform/test-cloud` workspace's own variables included, since a plan runs the configuration's code with them. Credentials that can apply go in an environment limited to the default branch alone, as the `review` environment is (*Setting a Repository Up*), for the job running `terraform/plan-cli` and `terraform/deploy-cli`.

## Working on This Repository

### Setting Up a Working Copy

Working on this repository needs:

- Docker Engine or Docker Desktop with Compose v2
- `git`
- GNU make 3.82 or newer, whose recipes run under Bash 4.4 or newer
- for `make upgrade`, which runs on the host, the tools *Adding the Library to a Repository* lists for `docker/`

It works with no `.env`. `.env.example` lists each setting `docker-compose.yml` reads, each commented out with its default or an example; copy it to `.env` only to change one:

```sh
cp .env.example .env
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

CI runs `make test` on each pull request to `latest` and each push to it, and `github/pins-reachable` on the workflows and `github/review.yml` (*Checking Pins Are Reachable*).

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

### Building the Images

```sh
make build
```

### Upgrading

`make upgrade` refuses a tree with changes, re-pins each `# TRACK` line in the `Dockerfile`, the workflows, and `github/review.yml` (*Pinning Versions*), then builds, formats, tests, and commits the result as `Upgrade pins`. It runs the targets of `upgrade.mk`, which this repository's `Makefile` includes. Another repository includes the same file as `lib/shell-common/upgrade.mk` (*Upgrading the Library*). `make upgrade` commits no untracked file but the locks `docker/upgrade` writes, refuses to commit while any other untracked file is left that the ignore rules do not exclude, and never pushes:

```sh
make upgrade
```

Where the build or tests fail, fix them, then finish the upgrade:

```sh
make upgrade-post
```

To abandon the upgrade instead, `make upgrade-discard` discards every change to a tracked file and removes each new lock file `docker/upgrade` wrote:

```sh
make upgrade-discard
```

### Reviewing Pull Requests

`.github/workflows/review.yml` posts Codex's code and security reviews of a pull request's head commit as the checks `review/codex/code` and `review/codex/security`, through this repository's own `github/review` action; *Gating Merges on Reviews* says how the checks are read. A comment on the pull request starts the reviews:

```text
@codex review
```

## Licence

Copyright © [Nicolas Williams](https://tiredpixel.com). It is free software, released under the BSD 3-Clause licence, and may be redistributed under the terms specified in `LICENSE`.
