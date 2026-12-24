# Signing Commits With GPG

This [sidecar](../../README.md#sidecars) signs commits for the AI container, so
the secret key and its passphrase stay out of it. It runs a `gpg-agent` with the
key, and the AI container only gets the *extra socket* of that agent.
`gpg-agent` signs and decrypts through that socket, but refuses to export or
change the key.

## Security

Read this before you set it up, together with the [security of
sidecars](../../SECURITY.md#sidecars) in general.

The AI container can't get the secret key or its passphrase. The key store is
only mounted in the sidecar, which has no network. The passphrase goes to the
sidecar through standard input, never through a file, an argument or an
environment variable.

These are the limits:

- Anything in the AI container can sign anything while the passphrase is cached,
  not only commits. Use a subkey that you can revoke alone, and a shorter
  [`CONTAI_GPG_CACHE_TTL`](#configuring-it) if 7 days is too long.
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

## Setting It Up

You need this on the host:

- `gpg`.
- `contai-sidecar`, installed next to `contai`.
- Docker Engine 25 or later, and Docker Compose 2.24 or later.
- `secret-tool`, unless you get the passphrase in
  [another way](#configuring-it).

Build contai's image again with `./build.sh` if it's older than this feature, as
it needs `gpg` too.

Run these steps on the host, all in the same terminal.

1. Find the signing subkey, the `ssb` line marked with `[S]`. If you don't have
   one, add it with `gpg --quick-add-key KEY_FINGERPRINT ed25519 sign`.

   ```sh
   gpg --list-secret-keys --with-subkey-fingerprint
   ```

   If the secret key is only in a backup, import the backup first into a
   temporary directory that the AI container can't see, and add
   `--homedir DIRECTORY` to the `gpg` commands that list or export the key.

2. Install the sidecar, from the main directory of this repository. Do this
   before the next step, because `contai` only refuses to start inside the key
   store when there are sidecars.

   ```sh
   mkdir -p ~/.local/share/contai/sidecars
   cp -r sidecars/gpg ~/.local/share/contai/sidecars/
   contai-sidecar build gpg
   ```

3. Copy only that subkey to the key store of the sidecar. Keep the quotes and
   the `!`, which selects a single subkey.

   ```sh
   key=KEY_FINGERPRINT
   subkey=SUBKEY_FINGERPRINT
   store=~/.local/share/contai/gpg

   mkdir -p "$store"
   chmod 700 "$store"
   gpg --export "$key" | gpg --homedir "$store" --batch --import
   gpg --export-secret-subkeys "$subkey"'!' |
   	gpg --homedir "$store" --batch --import
   gpg --homedir "$store" --list-secret-keys
   gpgconf --homedir "$store" --kill all
   ```

   Check the list. The primary key must be `sec#`, the signing subkey `ssb`,
   and any other subkey `ssb#`. The `#` means that the secret part isn't there.

   The last command stops the `gpg-agent` of the host that uses the store, as
   the sidecar can't start with it. Run it again after any other `gpg` command
   that uses the store.

4. Save the passphrase of the key in your keyring. This command asks for it:

   ```sh
   secret-tool store --label='contai GPG signing key' cli-id contai-gpg-secret
   ```

   With KeePassXC, you can instead add an attribute `cli-id` with the value
   `contai-gpg-secret` to an entry, and enable the Secret Service integration.

5. Import the public key inside contai, and configure `git` there:

   ```sh
   cd "$(mktemp -d)"
   gpg --export "$key" > signing-key.gpg
   contai gpg --import signing-key.gpg
   contai git config --global user.signingkey "$subkey"'!'
   contai git config --global commit.gpgsign true
   ```

   Use a new directory, because the AI container can write to the directory
   where you start `contai`, and this repository has scripts that you run on the
   host.

If the container home already had secret keys, the AI container can still read
them. Make sure you have a backup, and delete them. Do it inside contai, from
the same directory, because on the host you could follow a link that the AI
container left there and delete your own keys:

```sh
contai sh -c 'rm -f ~/.gnupg/private-keys-v1.d/*.key'
```

## Checking It

Run these commands in the same terminal and directory as the last step:

```sh
contai-sidecar status gpg              # gpg: running, healthy
contai sh -c 'echo test | gpg --clearsign --local-user "$1"' sh "$subkey"'!'
contai gpg --export-secret-keys        # Must fail with "Forbidden"
```

When listing keys, `gpg` may also show a `Forbidden` message about the "fast
path key listing". It's harmless.

## Configuring It

Set these variables in the environment where you run `contai`:

| Variable                | Default                                       |
| ----------------------- | --------------------------------------------- |
| `CONTAI_GPG_SECRET_CMD` | `secret-tool lookup cli-id contai-gpg-secret` |
| `CONTAI_GPG_CACHE_TTL`  | `604800` (7 days)                             |

- `CONTAI_GPG_SECRET_CMD` is the shell command that prints the passphrase.
- `CONTAI_GPG_CACHE_TTL` is how many seconds `gpg-agent` keeps the passphrase,
  at least 1. To change it, run `contai-sidecar down gpg` first.

`contai` only runs the command when `gpg-agent` doesn't have the passphrase, so
the keyring doesn't ask at every launch. If the passphrase expires during a
session, signing fails. Start `contai` again, or run `contai-sidecar up gpg` on
the host.

## Turning It Off

1. Close the `contai` sessions, and remove the sidecar:

   ```sh
   contai-sidecar down gpg
   rm -r ~/.local/share/contai/sidecars/gpg
   docker volume rm contai-gpg-sock
   docker image rm contai-gpg-gpg
   ```

2. Undo the changes in the container home. The sidecar left a file there that
   points to its socket, and an option that stops `gpg` from starting its own
   agent. Use a new directory here too:

   ```sh
   cd "$(mktemp -d)"
   contai sh -c 'rm -f ~/.gnupg/S.gpg-agent
   	sed -i "/^no-autostart$/d" ~/.gnupg/gpg.conf'
   contai git config --global --unset commit.gpgsign
   contai git config --global --unset user.signingkey
   ```

   If you had other values before setting up the sidecar, set them again.

3. Delete the key store, `~/.local/share/contai/gpg`, and the passphrase in your
   keyring, if you don't need them.

The `no-autostart` option also stops `gpg` from starting its other daemons in
the AI container while the sidecar is installed. If you need them, start them in
each session:

- `gpgconf --launch dirmngr`, to download keys from a server.
- `gpgconf --launch keyboxd`, to use any key, only if `~/.gnupg/common.conf` has
  the `use-keyboxd` option.
