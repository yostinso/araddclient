# The .deb is architecture-independent, so build it on the native build platform
# (avoids running the toolchain under QEMU for multi-arch images).
FROM --platform=$BUILDPLATFORM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391 AS build
# ronn comes from the Ubuntu archive (signed) instead of unpinned rubygems
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      git build-essential dh-make devscripts debhelper fakeroot ronn lintian \
 && rm -rf /var/lib/apt/lists/*

FROM build AS build_result
WORKDIR /src
COPY README.md .gitignore VERSION build.sh Makefile araddclient* ./
COPY .git .git/
COPY pkg pkg/
COPY docs docs/
RUN ./build.sh -us

# Only the built .deb, for release assets: docker build --target deb --output type=local,dest=out .
FROM scratch AS deb
COPY --from=build_result /src/debbuild/*.deb /

FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391 AS base
COPY --from=build_result /src/debbuild/araddclient*.deb /tmp/araddclient.deb
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates jq curl dnsutils iproute2 /tmp/araddclient.deb \
 && rm -rf /var/lib/apt/lists/* /tmp/araddclient.deb \
 && useradd --system --no-create-home --shell /usr/sbin/nologin araddclient \
 && chown araddclient:araddclient /var/lib/araddclient
COPY container_files/entry.sh /
USER araddclient
# default sleep period 300 seconds
CMD [ "300" ]
ENTRYPOINT [ "/entry.sh" ]

# Unit tests, run against the runtime image's dependencies: docker build --target test .
FROM base AS test
USER root
WORKDIR /test
COPY araddclient araddclient.test ./
RUN ./araddclient.test

# Default target: the runtime image (the test stage above is only built when requested)
FROM base AS runtime
