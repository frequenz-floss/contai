# shellcheck shell=sh

# Don't look up the passphrase here: Docker would store it in the configuration
# of the container. post-up does it.

store=~/.local/share/contai/gpg

set -- "$store"/private-keys-v1.d/*.key

if ! test -e "$1"; then
	echo "gpg: there is no secret key in $store, see $PWD/README.md" >&2
	exit 1
fi

# gpg-agent accepts any value here, but keeps the passphrase for much longer
# than expected with 0 or with something that isn't a number. The default is 7
# days.
case ${CONTAI_GPG_CACHE_TTL:-604800} in
0* | *[!0123456789]*)
	echo "gpg: CONTAI_GPG_CACHE_TTL must be a number of seconds, at least 1" >&2
	exit 1
	;;
esac
