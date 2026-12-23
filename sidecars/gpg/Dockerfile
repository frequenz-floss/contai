# The same Ubuntu release as contai's image, so that the client and the agent
# are the same version of GnuPG.
FROM ubuntu:26.04

ARG UID
ARG USERNAME
ARG GID
ARG GROUPNAME

RUN userdel --force --remove ubuntu && \
	groupadd --gid ${GID} ${GROUPNAME} && \
	useradd --create-home --shell /bin/sh --gid ${GID} --uid ${UID} ${USERNAME}

RUN apt-get update && apt-get install -y --no-install-recommends \
	gnupg \
	&& rm -rf /var/lib/apt/lists/*

# Docker copies the owner and the mode of this directory to the socket volume
# when the volume is empty. Nothing runs as root later, so set them here.
RUN mkdir -p /run/contai-gpg && \
	chown ${UID}:${GID} /run/contai-gpg && \
	chmod 700 /run/contai-gpg

COPY --chmod=755 contai-gpg-agent contai-gpg-preset /usr/local/bin/

# The key store, mounted from the host. The unrestricted socket of the agent is
# also here, where the AI container can't see it.
ENV GNUPGHOME=/gnupg

USER ${UID}:${GID}

ENTRYPOINT ["/usr/local/bin/contai-gpg-agent"]
