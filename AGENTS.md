# AGENTS.md

This file provides guidance for AI coding agents working in the contai repository.

## Project Overview

contai is a Docker-based sandbox for running AI CLI tools (OpenCode, GitHub Copilot,
OpenAI Codex, Google Gemini, Claude Code, RTK) in isolation. It's a minimal project
with shell scripts and a Dockerfile - no package.json, no TypeScript, no complex build
system.

Read README.md for complete project documentation including features and usage.

## Project Structure

```
contai/
├── .editorconfig          # shfmt/editor settings
├── .github/dependabot.yml # Weekly bumps of actions, hooks, pre-commit, Ubuntu
├── .github/shellcheck-matcher.json  # CI: shellcheck output to annotations
├── .github/workflows/     # CI: the pre-commit hooks, reported as annotations
├── .pre-commit-config.yaml  # shfmt and shellcheck hooks, pinned
├── AGENTS.md              # This file - AI agent instructions
├── README.md              # Project documentation
├── SECURITY.md            # Vulnerability reports, threat model and safe use
├── Dockerfile             # Container definition with dev tools
├── build.sh               # Build script with user permission handling
├── contai                 # Container runner script
├── contai-bootstrap       # Runtime container bootstrap: RTK setup, sidecar hooks
├── contai-oauth           # Completes browser logins from inside the container
├── contai-sidecar         # Manages the user-defined sidecars, on the host
├── sidecars/gpg/          # Sidecar that signs with GPG, users install a copy
├── requirements-pre-commit.txt  # pre-commit itself, pinned
└── agent-instructions.md  # Global agent instructions for end users
```

## Build Commands

| Command      | Description                                              |
|--------------|----------------------------------------------------------|
| `./build.sh` | Builds Docker image tagged as `contai:latest`            |
| `./contai`   | Runs the container with current directory mounted        |

### Building the Container

```sh
./build.sh
```

The build script passes host UID/GID to ensure proper file permissions inside the container.

### Running the Container

```sh
./contai opencode    # Run a specific AI tool
./contai             # Start container shell
```

## Testing

This project has no test suite. Changes should be verified by:
1. Building the container: `./build.sh`
2. Running the container and testing functionality: `./contai`
3. Verifying the AI tools work: `./contai opencode --version`
4. Verifying Claude Code is available to the mapped user: `./contai claude --version`
5. Verifying binary-installed tools work: `./contai rtk --version`
6. Verifying RTK bootstrap writes the expected runtime config for shipped tools
7. Verifying a browser login works, for a configured MCP server that needs OAuth:
   `./contai contai-oauth opencode mcp auth <server>`
8. Verifying sidecars work, with the `hello` example in the README:
   `./contai curl http://hello:8080/`, both when it has to start and when it's
   already running
9. Verifying the GPG sidecar, when changing it: the commands in "Checking It" in
   its README, and `docker exec contai-gpg contai-gpg-preset --check`, which
   exits with 0 when the passphrase is cached

## Linting

Shell scripts are checked by `shellcheck` and formatted by `shfmt`, both run
through [pre-commit](https://pre-commit.com/). `.pre-commit-config.yaml` pins
the version of each tool, and `shfmt` takes its settings from
`.editorconfig`. CI runs the same hooks on every pull request and push, and
on demand from the Actions tab, via `.github/workflows/lint.yml`, reporting
findings inline as annotations. To check and fix locally:

```sh
uv tool install -c requirements-pre-commit.txt pre-commit  # once, and after bumps
pre-commit run --all-files
pre-commit install  # optional, to run the hooks on every commit
```

The `shfmt` hook fixes formatting differences in place, so `git diff` normally
contains the fix. Parse errors also fail the hook without producing a diff.
Do not hand-format against it: what `shfmt` produces is the house style by
definition.

Dependabot bumps the hooks, pre-commit and the actions. A `shfmt` bump that
formats differently fails its own pull request: add the reformatting to it,
as a separate commit, before merging.

pre-commit finds the extensionless scripts by their shebang, but only when
they are executable: commit a new one with `chmod +x`, or it is silently
skipped. List it in `.editorconfig` too, which matches scripts by name.

The container also ships `shellcheck` and `shfmt`, plus Python linters
(`ruff`, `flake8`, `pylint`, `mypy`, `black`, `isort`), but from Ubuntu: their
versions can differ from the pinned ones, and a different `shfmt` can format
differently.

## Code Style Guidelines

### Shell Scripts

All shell scripts in this project follow these conventions:

#### Shebang and Error Handling
```sh
#!/bin/sh
set -eu
```
- Prefer `#!/bin/sh` (POSIX shell): these scripts run on the host, before
  the container exists, so the fewer things they need the better
- Use `#!/usr/bin/env bash` only when a script genuinely needs bash, and say
  why. `contai` does, for arrays: it builds lists of arguments of unknown
  length and has to keep every element quoted, which POSIX `sh` cannot express
  without either `eval` or juggling the positional parameters. Prefer `env`
  over `#!/bin/bash`, as bash is not at that path everywhere, and list the
  requirement in the README
- Always include `set -eu` immediately after the shebang
  - `-e`: Exit immediately on command failure
  - `-u`: Treat unset variables as errors
  - with bash, expand an array that may be empty as `"${a[@]+"${a[@]}"}"`.
    Plain `"${a[@]}"` is an unbound variable error under `-u` before bash
    4.4, and macOS still ships bash 3.2 as `/bin/bash`

#### Variable Naming
- Use lowercase with underscores: `data_dir`, `home_dir`, `env_file`
- Never use camelCase or UPPER_CASE for local variables

#### Quoting
- Always quote variables in strings: `"$home_dir"`
- Use double quotes for strings containing variables
- Single quotes for literal strings without variables

#### Command Substitution
- Use `$(command)` syntax, not backticks
- Example: `$(id -u)`, `$(basename "$0")`

#### Conditionals
- Use `test` command or `[` for conditions: `if test "$tool" = "contai"`
- Use `=` for string comparison, not `==`
- Keep `then` and `do` on the `if`/`while` line, as `shfmt` writes them

#### Indentation
- Use tabs for indentation, not spaces (set by `.editorconfig`)
- Indent continuation lines in multi-line commands

#### Line Continuation
- Use backslash `\` for multi-line commands
- Place backslash at end of line with no trailing whitespace

#### Example Shell Script Pattern
```sh
#!/bin/sh
set -eu

# Variables
data_dir=~/.local/share/contai
home_dir=$data_dir/home
container_home=$HOME

# Conditionals
if test -d "$home_dir"; then
	echo "Directory exists"
fi

# Multi-line commands
docker run \
	--rm \
	-it \
	-v "$home_dir:$container_home" \
	contai:latest
```

### Dockerfile

#### Base Image
- Use the latest Ubuntu LTS, with an explicit version: `ubuntu:26.04`. The other
  releases only get security updates for 9 months
- Never use `ubuntu:latest` - specify version number
- Write the version in `FROM`, not in an `ARG`, or Dependabot can't update it. It
  opens a pull request when the `latest` tag of the image moves to a new LTS

#### Build Arguments
```dockerfile
ARG UID
ARG USERNAME
ARG GID
ARG GROUPNAME
ARG HOME_DIR
```
- Use ARG for build-time configuration
- Always support UID/GID mapping for host compatibility

The container home is the host's home directory, passed in as the `HOME_DIR`
build argument and defaulting to `$HOME` in `build.sh`. It has to be the same
path in three places, or state written below it is silently lost when the
container exits: the account's home in `useradd`, `ENV HOME`, and the volume
destination in `contai`. Derive it from `$HOME` in the runner rather than
repeating a literal, and keep `$HOME/.local/bin` on `PATH` for tools installed
there by `pkgx`.

Resist replacing it with a fixed path such as `/home/contai`. It looks tidier
and is one less build argument, but it makes an absolute path mean two
different things on the two sides of the mount, and it invalidates the
absolute paths that existing persistent homes already record: `nix` profile
symlinks, virtualenv interpreters, and the project lists that the AI tools
keep in their own configuration.

#### RUN Commands
- Chain related commands with `&&` in single RUN layers
- Use backslash `\` for line continuation
- Indent continuation lines with tabs
- Group package installations logically

#### Package Installation Order
1. System packages via `apt-get`
2. Python packages via `pip` (with `--break-system-packages`)
3. Node.js setup and npm packages
4. Binary downloads and installations

Claude Code should use the system-wide npm package in the image. The native
installer writes its launcher below `$HOME/.local/bin`, which is not a suitable
image-wide location when the image is built as `root`.

#### Example Dockerfile Pattern
```dockerfile
FROM ubuntu:26.04

ARG UID
ARG GID

RUN apt-get update && apt-get install -y \
	package1 \
	package2 \
	package3

RUN pip install --break-system-packages \
	python-package1 \
	python-package2
```

## Data Directories

The container uses these host directories:
- `~/.local/share/contai/home`: Persistent home directory
- `~/.local/share/contai/env.list`: Environment variables for container
- `~/.local/share/contai/docker-run-opts.list`: Extra `docker run` options, one
  argument per line, appended after contai's own (see README.md)
- `~/.local/share/contai/sidecars/<name>/`: Sidecar definitions, trusted code
  that runs on the host (see README.md)
- `~/.local/share/contai/gpg`: Key store of the GPG sidecar. Never mount it into
  the AI container

## Adding New Features

When modifying this project:

1. **New shell scripts**: Follow the shell style guide above
2. **New Dockerfile layers**: Group related installations, maintain layer efficiency
3. **New AI tools**: Add to the appropriate Dockerfile install section
   (`npm install -g` for npm CLIs, release downloads for shipped binaries)
4. **New system tools**: Add to apt-get install section in Dockerfile
5. **Runtime tool initialization**: Keep startup logic in `contai-bootstrap`
   when it depends on the mounted container home or current project
6. **GitHub Actions**: pin every action to a full commit hash, with a trailing
   comment naming the version it resolves to, as in
   `uses: actions/checkout@3d3c42e... # v7.0.1`. Tags and branches can be
   moved to point at other code after review, so a tag is not a pin. Never
   write a version number into an action input, such as `reviewdog_version`:
   Dependabot only bumps the `uses:` line, so the number would never move

Automatic RTK initialization must never wait for input, as its output is
hidden and a prompt would hang startup silently. It sets
`RTK_TELEMETRY_DISABLED` to `1`, passes `--auto-patch` where the mode accepts
it, reads stdin from `/dev/null` so RTK takes the default answer to any other
prompt, and runs under `timeout`. Keep all of that when adding an init call.
The global setup only runs when `rtk --version` differs from the one recorded
in `~/.local/state/contai/rtk-init-version` after the last successful run;
the project-scoped Copilot setup still runs on every `copilot` launch. A
changed init call only reaches existing homes with the next RTK release, so
delete that file to test one.
Users can opt in to telemetry separately with `contai rtk telemetry enable`
from an interactive container.

`contai-sidecar` is generic: anything specific to one sidecar belongs in the
files of that sidecar. When changing it, keep these properties:
- With `up --print-opts`, only options reach standard output, as `contai` adds
  each line to `docker run`. Hooks and Compose write to standard error
- A sidecar that already works doesn't load `env.sh`, which may prompt for a
  secret. `down`, `status`, `opts` and `build` never load it
- A failing sidecar never stops `contai`, and gets no options
- `contai` finds it next to its own real path, never through `PATH` or the
  current directory, and prints nothing about it when no sidecar is installed

The sidecars included in this repository are in `sidecars/<name>/`, each with a
`README.md` that explains how to set it up, use it and remove it, and what it
protects and its limits in a "Security" section. The main README only lists
them.

Everything specific to GPG is in `sidecars/gpg/`, except the `gnupg` package in
the main `Dockerfile`. When changing it, keep these properties:
- The passphrase only travels through standard input, never through `env.sh`,
  the environment, an argument or a file
- `post-up` only asks the keyring when `contai-gpg-preset --check` exits with
  10, as `docker exec` uses other codes for its own errors
- `gpg-agent` keeps a separate cache for the restricted socket. The passphrase
  has to be loaded with `--restricted`, and `--forget` can't remove it from
  there, so check it in the normal cache first
- Never reload `gpg-agent` (`SIGHUP`, `RELOADAGENT`): it forgets command
  line options such as `--max-cache-ttl`
- The image has a pinentry, as `gpg-agent` depends on one.
  `--pinentry-program /bin/false` makes signing fail instead of waiting

`SECURITY.md` owns everything about security: what `contai` protects, its limits
and the rules to use it safely. Link to it from other files instead of repeating
it. The exception is what only applies to one included sidecar, which goes in its
own README. Update it when a change affects the mounts, the `docker run` options,
the checks before starting, the sidecars, or how the image gets its tools.

**Important**: When making any changes to the project, especially structural changes
(adding/removing files, changing build process, modifying project conventions), update
this AGENTS.md file to reflect those changes.

## Common Tasks

### Adding a New AI Tool
1. Determine whether the tool should be installed from npm or release binaries
2. Add it to the matching install section in Dockerfile
3. Rebuild: `./build.sh`
4. Test: `./contai <tool-name>`

### Adding System Packages
1. Add package to `apt-get install -y` section
2. Rebuild and test

### Debugging Container Issues
```sh
# Run container interactively
./contai bash

# Check installed tools
./contai which opencode
./contai node --version
```
