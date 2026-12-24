# Contain AI! 📦🤖

`contai` is a very opinionated Docker-based sandbox for running AI CLI tools
for people paranoid enough to not wanting to give them access to their whole
system (i.e. normal people).

## Features

- **Sandboxed Environment**: Runs AI CLI tools in an isolated Docker container
  to protect your host system
- **Pre-installed AI CLI Tools**: Includes [OpenCode](https://opencode.ai/),
  [OpenAI Codex](https://developers.openai.com/codex/cli/),
  [GitHub Copilot](https://github.com/features/copilot/cli),
  [Google Gemini](https://github.com/google-gemini/gemini-cli),
  [Claude Code](https://www.claude.com/product/claude-code), and
  [RTK](https://github.com/rtk-ai/rtk) out of the box
- **Automatic RTK Setup**: Configures RTK at container startup for the shipped
  home-scoped tools, and when launching Copilot also installs its project-scoped
  `.github` integration in the current project
- **User Permission Mapping**: Maintains your host UID/GID for seamless file
  access and ownership
- **Persistent Home Directory**: Stores configuration and data in
  `~/.local/share/contai/home` across container sessions
- **Current Directory Mounting**: Automatically mounts and uses your current
  working directory
- **Development Tools Included**: Comes with ripgrep, bat, git, Python,
  Node.js, and other essential tools
- **On-demand Tool Installation**: Includes [pkgx](https://pkgx.dev/) for
  installing additional tools without root access
- **Sidecars**: Starts your own containers next to the AI one, for example to
  give it access to a service without giving it the credentials (see
  [Sidecars](#sidecars))
- **Symlink-friendly**: Can be symlinked as different tool names (e.g.,
  `opencode` symlink runs OpenCode directly)

## Requirements

On the host you need [Docker](https://docs.docker.com/engine/install/), usable
by your own user, and `bash` for the `contai` script itself. Any version of
bash will do, including the 3.2 that macOS still ships as `/bin/bash`. The
other scripts are POSIX `sh`. Everything else lives inside the container.

If you use [sidecars](#sidecars), you also need the [Docker Compose
plugin](https://docs.docker.com/compose/install/) (`docker compose`, v2 or
later).

## Build

To build the container image:

```sh
./build.sh
```

This will create a Docker image tagged as `contai:latest` with your host user's
UID/GID for proper file permissions.

To override the account created in the image, set `CONTAI_UID`, `CONTAI_USER`,
`CONTAI_GID`, `CONTAI_GROUP`, and/or `CONTAI_HOME` when building:

```sh
CONTAI_UID=1000 CONTAI_USER=developer CONTAI_GID=1000 CONTAI_GROUP=developers \
	./build.sh
```

`CONTAI_HOME` is the home directory of that account, and defaults to your own
`$HOME`. `contai` mounts the persistent home at whatever `$HOME` is when it
runs, so overriding this at build time and not matching it at run time leaves
the container with a `$HOME` that nothing is mounted at, and anything written
there is lost when the container exits.

## Installation

After building, you can install `contai` to your PATH:

```sh
# Create a bin directory in your home (if it doesn't exist)
mkdir -p ~/bin

# Copy the contai script
cp contai ~/bin/

# Copy the script that manages sidecars, if you use them, next to contai
cp contai-sidecar ~/bin/

# Make sure ~/bin is in your PATH (add to ~/.bashrc or ~/.zshrc if needed)
export PATH="$HOME/bin:$PATH"
```

These scripts run on the host, outside the sandbox, so the AI container must not
be able to change them. Don't start `contai` in the directory where they are
installed, or in one that contains it, because the current directory is mounted
writable. For the same reason, copy the scripts instead of linking to a clone of
this repository where you also use AI tools.

### Optional: Create Symlinks for Direct Tool Access

You can create symlinks to run specific AI tools directly:

```sh
cd ~/bin
ln -s contai opencode
ln -s contai copilot
ln -s contai codex
ln -s contai gemini
ln -s contai claude
ln -s contai rtk
```

Now you can run tools directly (e.g., `opencode` instead of `contai opencode`,
or `rtk` instead of `contai rtk`).

### Install AI Agent Instructions

To enable AI agents to work best inside the container (e.g., using `pkgx` for
missing tools instead of `apt-get`), install the provided `agent-instructions.md`
file to the appropriate location for your AI tool:

```sh
# Create the container's home config directories
home=~/.local/share/contai/home
mkdir -p "$home"
```

#### OpenCode

```sh
# OpenCode
mkdir -p "$home/.config/opencode"
cp agent-instructions.md "$home/.config/opencode/AGENTS.md"
```

#### Claude Code

```sh
mkdir -p "$home/.claude"
cp agent-instructions.md "$home/.claude/CLAUDE.md"
```

#### Google Gemini CLI

```sh
mkdir -p "$home/.gemini"
cp agent-instructions.md "$home/.gemini/GEMINI.md"
```

#### OpenAI Codex CLI

```sh
mkdir -p "$home/.codex"
cp agent-instructions.md "$home/.codex/AGENTS.md"
```

#### GitHub Copilot CLI

GitHub Copilot CLI only supports project-level instructions (not global), so
you would need to copy the file to each project's
`.github/copilot-instructions.md`.

## Usage

Run AI tools in the sandboxed environment:

```sh
# Run a specific tool
contai opencode

# Or use symlinks for direct access
opencode

# The container automatically mounts your current directory
cd /path/to/your/project
contai opencode
```

Your configuration and data will be persisted in `~/.local/share/contai/home`
across container sessions. The directory is mounted at your host home
directory's own path, so `$HOME` and everything below it is spelled the same
way inside and outside the container, and configuration that records absolute
paths stays valid. The contents are still the container's own: `~` inside the
container is the persistent directory above, not your host home directory.

[AgentRinse](https://github.com/vincentkoc/agentrinse) can inventory OpenCode logs
and snapshots in the persistent home. Run its stateless audit from a project directory.

```sh
contai agentrinse audit --providers opencode --no-state --redact --json
```

The report goes to standard output. Run host worktree maintenance on the host,
where processes using the checkout are visible.

## RTK Setup

`contai` initializes RTK at container startup, not at image build time. This is
necessary because the generated RTK config lives in the mounted container home
directory (`~/.local/share/contai/home`) and, for Copilot, in the current
project.

On startup, `contai` automatically configures RTK for:

- Claude Code
- Google Gemini CLI
- OpenAI Codex CLI
- OpenCode

This only runs on the first start and whenever the image's RTK version changes,
recorded in `~/.local/state/contai/rtk-init-version` inside the container. A
setup that fails is retried on the next start. Delete that file to run it again
anyway, for example after removing a configuration file RTK wrote.

When you launch `copilot`, `contai` also installs RTK's project-scoped Copilot
integration in the current project root by creating:

- `.github/copilot-instructions.md`
- `.github/hooks/rtk-rewrite.json`

To check how many tokens RTK has saved across your sessions:

```sh
contai rtk gain
```

Automatic RTK setup never waits for input, so no RTK prompt can block container
startup: it disables telemetry during initialization and takes RTK's default
answer to any other question, for example declining to route Claude Code
through RTK's proxy. To answer those questions yourself, run the same `rtk init`
command from the container, for example `contai rtk init -g --opencode`. To
enable telemetry, configure RTK explicitly from the container:

```sh
contai rtk telemetry enable
```

This prompts for consent and stores the choice in the persistent container
home. The automatic startup initialization remains non-interactive.

## Logging In With a Browser

Some tools log in through your browser (OAuth) and wait for it to come back to
a port on the local machine. That fails with `contai`, because the browser runs
on the host and the port is inside the container.

Run the login command through `contai-oauth` to complete it. For example, for an
MCP server called `my-server` in the OpenCode configuration:

```sh
contai contai-oauth opencode mcp auth my-server
```

It shows the login link and asks for an address. Open the link and approve the
access. When the browser fails to load the next page, copy the full address of
that page and paste it in the terminal. Then check the output of the command to
see if the login worked, as some tools don't report a failure in any other way.
The credentials are stored in the persistent home, so restart any tool that was
already running to use them.

If you are already logged in, log out first, for example with
`contai opencode mcp logout my-server`. Otherwise the tool may ask whether to
log in again, and `contai-oauth` can't answer questions.

This works for commands that print the full login link, with a `redirect_uri`
that returns to `localhost`, and that don't ask anything before that. Run it
from the project directory if the server is configured there. If the command
keeps running after the login is complete, for example because it is a server,
stop it with `Ctrl-C`.

## Environment Variables

You can define environment variables in the container by writing to a
`~/.local/share/contai/env.list` file. The file is expected to have the
standard [docker `--env-file`
format](https://docs.docker.com/reference/cli/docker/container/run/#env).

To set variables with shell code instead, for example to add a directory to
`PATH`, write a `.profile` file in the container home
(`~/.local/share/contai/home/.profile`). `contai` loads it with `sh` at every
start, before running the tool.

## Extra Docker Run Options

Arbitrary `docker run` options can be added in
`~/.local/share/contai/docker-run-opts.list`. Each line is **one argument**,
taken verbatim, so nothing needs quoting or escaping and paths may contain
spaces. Blank lines and lines starting with `#` are ignored.

Use the `--option=value` form so an option and its value fit on one line:

```
--volume=/data/models:/data/models:ro
--network=host
--gpus=all
```

An option that exists only in the two-word form takes two lines:

```
--add-host
myhost:10.0.0.1
```

These are passed after contai's own options, so they win where docker lets a
later option override an earlier one. That includes the options that make
this a sandbox at all: `--cap-drop=ALL`, `--security-opt=no-new-privileges`,
`--user`, and which directories are mounted. Putting `--privileged` or
`--user=root` in here gives away most of the point of contai, and so does
mounting this file, or any directory holding it, into the container: whatever
runs there could then choose the options of every later run.

Short of mounting it yourself, nothing running in the container can reach this
file, as only the current directory and the container home are mounted. The
remaining way to expose it is starting contai from a directory that contains
it, `~/.local` for instance, since the current directory is mounted writable:
whatever runs in the container could then pick the options of the next run,
and escape. contai refuses to start from such a directory rather than allowing
it.

That check exists to catch the easy mistake, not to be a boundary. It follows
symbolic links to find where the file really lives, but it cannot account for
every way of making it writable from the container, and does not try to.

### Mounting Directories

Two things are worth keeping in mind when adding `--volume`.

Create the host directory first. Docker creates a missing bind mount source
itself, but owned by `root`, which the container user then cannot write to.

Mounting a directory at the same path on both sides keeps absolute paths
recorded inside it valid on both sides. Python virtualenvs are a good
example: they name their interpreter by absolute path in `pyvenv.cfg` and
`bin/python`, so a virtualenv is only usable from both the host and the
container when its interpreter is reachable at a single path that exists in
both.

Prefer `:ro` for anything the host executes. A writable mount lets whatever
runs in the container replace a binary, a cached package or a sourced shell
snippet that the host later runs, which defeats the point of the sandbox.

## Sidecars

A sidecar is a container that runs next to the AI container and offers it a
service. It can hold something the AI container shouldn't have, such as a
credential, and only expose what can be done with it.

You define each sidecar with a directory,
`~/.local/share/contai/sidecars/<name>/`, and it's enabled as long as the
directory exists. `contai` starts the enabled sidecars before the AI container,
and leaves them running for the next launch. If a sidecar fails, `contai` prints
a warning and starts without it.

This needs `contai-sidecar` installed in the same directory as the real `contai`
script, and the Docker Compose plugin. If you are upgrading `contai`, run
`./build.sh` again too, as older images ignore the `bootstrap` file of the
sidecars.

### Example

This sidecar is a small HTTP service. Create it on the host:

```sh
sidecar=~/.local/share/contai/sidecars/hello
mkdir -p "$sidecar"

cat > "$sidecar/compose.yaml" << 'EOF'
services:
  hello:
    container_name: contai-hello
    image: busybox:1.37
    command:
      - sh
      - -c
      - echo "Hello from the sidecar" > /www/index.html &&
        exec httpd -f -p 8080 -h /www
    healthcheck:
      test: [CMD, wget, -q, -O, /dev/null, "http://127.0.0.1:8080/"]
      interval: 5s
      timeout: 2s
      retries: 3
    init: true
    user: "65534:65534"
    read_only: true
    tmpfs:
      - /www:size=1m,mode=1777,noexec,nosuid,nodev
    cap_drop: [ALL]
    security_opt: ["no-new-privileges:true"]
    pids_limit: 32
    mem_limit: 32m
EOF

cat > "$sidecar/contai-opts.list" << 'EOF'
# The network that Compose creates for this sidecar
--network=contai-hello_default
EOF
```

Then use it from the AI container, by the name of the service:

```sh
contai curl http://hello:8080/
```

### Writing a Sidecar

The name of the directory can only have lowercase letters, digits, `_` and `-`,
and must start with a letter or a digit. These are the files `contai` uses:

| File               | Purpose                                                |
| ------------------ | ------------------------------------------------------ |
| `compose.yaml`     | The containers, for Docker Compose                     |
| `contai-opts.list` | Optional. Options the AI container needs to reach them |
| `env.sh`           | Optional. Sets variables for Compose, on the host      |
| `post-up`          | Optional. Runs on the host at every launch             |
| `bootstrap`        | Optional. Runs in the AI container at every start      |

- `compose.yaml` must give the main container the name `contai-<name>`, with
  `container_name`. If it has a health check, `contai` waits up to 30 seconds
  for the container to be healthy. The Compose project is also called
  `contai-<name>`, so its default network is `contai-<name>_default`. To build
  an image with your own user, use the variables `CONTAI_UID`, `CONTAI_USER`,
  `CONTAI_GID` and `CONTAI_GROUP` as build arguments. They have the same
  defaults as in [Build](#build).
- `contai-opts.list` has the same format as
  [`docker-run-opts.list`](#extra-docker-run-options). Its options come before
  the ones in that file.
- `env.sh` is loaded with `sh` and `set -e` before Compose starts the
  containers. It's skipped when the main container is already working, but not
  while it's still starting. Export the variables that `compose.yaml` uses, for
  example a secret from your keyring. If a command fails, the sidecar doesn't
  start.
- `post-up` must be executable. It runs once the sidecar works, even if it was
  already running, and gets the ID of the main container as its first argument.
  If it fails, the AI container starts without the options of the sidecar. The
  variables from `env.sh` aren't available.
- `bootstrap` must be executable. It runs before the tool, can't ask questions,
  and is stopped after 60 seconds. If it fails, the tool starts anyway.

For example, this `env.sh` gets a token from the keyring:

```sh
API_TOKEN=$(secret-tool lookup service my-api)
export API_TOKEN
```

Set the variable before exporting it, as `export API_TOKEN=$(...)` hides a
failing command. Then list only the variable name in the service:

```yaml
environment:
  - API_TOKEN
```

Avoid `${API_TOKEN:?}`. It makes Compose fail when the variable isn't set, and
`contai-sidecar down` doesn't load `env.sh`.

### Managing Sidecars

`contai-sidecar` acts on the sidecars you list, or on all of them:

```sh
contai-sidecar status        # Show the state of the main containers
contai-sidecar up hello      # Start it without starting contai
contai-sidecar down hello    # Stop and remove its containers
contai-sidecar build hello   # Build its images
contai-sidecar opts hello    # Show the options it adds to the AI container
```

`down` affects every open `contai` session. Changes to `contai-opts.list`,
`post-up` and `bootstrap` apply at the next launch, but the containers don't
change until you remove them. To update a whole sidecar:

1. Close the sessions that use it.
2. Run `contai-sidecar down <name>`.
3. Replace its directory.
4. Run `contai-sidecar build <name>`. The next launch starts it.

To remove one, do the first two steps and delete its directory. Its images and
volumes stay in Docker until you remove them.

### Security and Limits

- The files of a sidecar are code that you trust: they run on the host, with
  your user. Never mount them, or the secrets they use, into the AI container.
  The exception is `bootstrap`, which `contai` mounts read-only: the AI
  container can read it, so don't put secrets in it.
  Two checks catch the easy mistakes. `contai-sidecar` rejects a sidecar with
  symbolic links, and when there is a `sidecars` directory, `contai` refuses to
  start inside `~/.local/share/contai`, except in `home`.
- `contai` doesn't check the directory where `contai` and `contai-sidecar` are
  installed, so [don't start it there](#installation).
- An image tag, such as `busybox:1.37` in the example, can point to a different
  image later. To always use the same one, pin its digest with
  `image: busybox:1.37@sha256:...`.
- `contai` doesn't harden the sidecars. Each `compose.yaml` has to set its own
  options, as the example does.
- A secret passed through `env.sh` is stored in the configuration of the
  container. Anyone who can use Docker on the host can see it with
  `docker inspect`.
- Anything on the network of a sidecar can use its service, if the service
  doesn't ask for authentication. The network works in both directions, so the
  sidecar can also reach the ports open in the AI container.
- `contai` doesn't detect conflicts between sidecars, or between a sidecar and
  your own options. For example, Docker refuses to start the AI container with
  both `--network=host` and the network of a sidecar.
- There is no locking, so starting `contai` twice at the same time may fail when
  the sidecars aren't running yet.

## Known Issues

* Tested almost exclusively with OpenCode for now.

## Roadmap

- [ ] Add installer script and/or Debian package for easier installation
  (including symlinks to the shipped tools)
- [ ] Add pre-built images (needs some thought about how to deal with user IDs)
- [ ] Add auto-image build when invoking `contai` if image is not found
- [x] Integrate with Docker Compose for easier multi-container setups, for
  cases where other services are needed, like MCP servers (see
  [Sidecars](#sidecars))
- [ ] Support forwarding environment variables from the current environment.
- [ ] Add configuration file to be able to customize, for example:

  * Mapping of directories to mount into the container
  * Extra packages to install to the image
