# Security

`contai` runs AI tools in a Docker container, so a tool that misbehaves can't
reach the rest of your system. This document explains how to report a
vulnerability, what `contai` protects, and what it doesn't. It's a short guide
for users, not a formal or complete threat model.

## Reporting a Vulnerability

Report vulnerabilities in private with [GitHub's
form](https://github.com/frequenz-floss/contai/security/advisories/new), not in
a public issue. There are no releases, so fixes only go to the `main` branch.

A vulnerability is a way to break one of the [guarantees](#guarantees). The
[limits](#limits) are already known, so use a normal issue or pull request if
you have an idea to improve one of them.

## Threat Model

`contai` assumes that anything running in the AI container can be hostile. An
AI tool can make a mistake, follow instructions hidden in a web page or in a
source file, or run a malicious dependency.

The goal is to protect the host: the files that aren't mounted in the
container, the credentials stored in them, and the other programs you run.

`contai` trusts:

- Your user on the host, and everything that runs as that user.
- Docker and the kernel.
- `contai`, `contai-sidecar` and `build.sh`, which run on the host.
- Your configuration: everything in `~/.local/share/contai` except `home`,
  which the AI container can write to.

### Guarantees

These apply as long as your own `docker run` options and sidecars don't change
them. A process in the AI container:

- Can only access two directories of the host, the one where you start `contai`
  and the container home (`~/.local/share/contai/home`). Both are writable.
- Runs as your user instead of `root`, without any Linux capabilities, and
  can't gain new privileges.
- Can't control Docker, because the Docker socket isn't mounted.
- Doesn't get the environment variables of your shell, except `TERM` and
  `COLORTERM`. You choose the others in `env.list`.

### Limits

- The host can run files that the AI container changed. This is the easiest way
  out of the sandbox. A hostile process can change any file in the project,
  including Git hooks and configuration, build scripts, editor settings and
  virtualenvs. It can also leave symbolic links to other files of the host.
- The network isn't restricted. The AI container can send anything it can read
  to the internet. It can also connect to your local network, to other
  containers on Docker's default network, and to services on the host. With
  Docker Desktop, this can include services that only listen on the loopback
  interface.
- The AI container can read the credentials you give it. This includes the ones
  in `env.list`, in the container home and in the project.
- All sessions share the container home. A hostile process can change the
  configuration of the tools there, and affect later sessions in other
  projects.
- It's a container, not a virtual machine. It shares the kernel of the system
  where Docker runs, so a vulnerability in the kernel or in Docker can let a
  process escape.
- The image isn't reproducible. The build downloads the latest version of most
  tools, without pinning them. A malicious version would have the same access
  as the AI tool.
- Resources aren't limited. A process can use all the CPU, memory or disk space
  that Docker has available.

### Using `contai` Safely

`contai` refuses to start in a directory where the AI container could change
your configuration. This only catches the easy mistakes, so you also need to
follow these rules:

- Build, test and run the project in `contai` too. If you need to do it on the
  host, review the changes first. `git diff` doesn't show ignored files or
  anything inside `.git`, so check those too.
- Never run programs from the container home on the host, or use its
  configuration there, for example by setting `HOME` or `GNUPGHOME`. The
  configuration of `git` and `gpg` can also run commands.
- Use credentials with few permissions that are easy to revoke, or keep them in
  a [sidecar](#sidecars).
- Don't start `contai` in the directory where `contai` and `contai-sidecar` are
  installed, or in one that contains it. `contai` doesn't check this. For the
  same reason, copy the scripts instead of linking to a clone of this
  repository where you also use AI tools.
- Don't start it in a directory with private files, such as `~/.ssh` or
  `~/.config`. The AI container can read and change everything there.
- Don't mount the Docker socket, `~/.local/share/contai`, or files that the
  configuration there links to. If the AI container can use the socket or
  change the configuration, it can get full access to the host.
- Don't use options that remove the protection, such as `--privileged` or
  `--user=root`. The options in `docker-run-opts.list` come last, so they
  replace the ones that `contai` sets.
- Mount extra directories with `:ro` if the host runs anything from them, such
  as programs, cached packages or shell scripts.

## Sidecars

A [sidecar](README.md#sidecars) can keep a credential out of the AI container,
but it doesn't stop the AI container from using it. For example, a process
can't copy a signing key that is in a sidecar, but it can ask the sidecar to
sign anything. What the credential allows is still what a hostile process can
do.

The files of a sidecar are code that runs on the host with your user, so only
install the ones you trust. `contai` doesn't check what they do, and doesn't
restrict their containers.

When you write or install a sidecar:

- Give the credential as few permissions as possible, and only offer the
  operations that the AI tool needs.
- Remember that every session can use every sidecar, no matter the project.
- Never mount the files of the sidecar, or the secrets it uses, into the AI
  container. The exception is `bootstrap`, which `contai` mounts read-only, so
  don't put secrets in it.
- Don't mount the Docker socket in the sidecar, or any directory of the host
  that it doesn't need. A hostile process can attack the service to get to
  them.
- Restrict the container in `compose.yaml`, as the [example](README.md#example)
  does.
- If the sidecar doesn't need the internet, use a network with `internal: true`,
  or no network at all.
- Assume that anything on the network of the sidecar can use the service, if it
  doesn't ask for authentication. The sidecar can also reach the ports open in
  the AI container.
- Pin the image with its digest, as in `image: busybox:1.37@sha256:...`. A tag
  can point to a different image later.
- Remember that a secret passed through `env.sh` is stored in the configuration
  of the container. Anyone who can use Docker on the host can see it with
  `docker inspect`.

### Signing With GPG

The [GPG sidecar](README.md#signing-commits-with-gpg) keeps the secret key and
its passphrase out of the AI container. The key store is only mounted in the
sidecar, which has no network. The passphrase goes to the sidecar through
standard input, never through a file, an argument or an environment variable. A
way to get the key or the passphrase from the AI container is a vulnerability.

These are its limits:

- Anything in the AI container can sign anything while the passphrase is cached,
  not only commits. Use a subkey that you can revoke alone, and a shorter
  [`CONTAI_GPG_CACHE_TTL`](README.md#configuring-it) if a week is too long.
- The AI container can use any secret key in the store that has no passphrase,
  or the same one as the signing key. For example, it could decrypt with an
  encryption subkey. Only keep the signing subkey there.
- All the sessions share one `gpg-agent`. A hostile process can open many
  connections to block signing for the others, or to make the sidecar restart
  and lose the passphrase.
- The passphrase is only as safe as your keyring. If the keyring unlocks when
  you log in, as GNOME Keyring does by default, anything that runs with your
  user on the host can read the passphrase. KeePassXC can lock by itself or ask
  before giving it.
