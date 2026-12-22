# syntax=docker/dockerfile:1

# Builds static Linux musl binaries and packages them into a distroless image.
# Build (native arch): docker build -t hoonarqube:local .
# Multi-arch: docker buildx build --platform linux/amd64,linux/arm64 -t hoonarqube:local .

FROM rust:1.96.0-bookworm AS builder
RUN apt-get update \
    && apt-get install -y --no-install-recommends musl-tools \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .

ARG TARGETARCH
ARG CARGO_BUILD_JOBS=2
# Produce fully static musl binaries (no glibc dependency) for distroless/static.
RUN case "${TARGETARCH:-$(uname -m)}" in \
      amd64|x86_64)  target=x86_64-unknown-linux-musl ;; \
      arm64|aarch64) target=aarch64-unknown-linux-musl ;; \
      *) echo "unsupported TARGETARCH=${TARGETARCH}" >&2; exit 1 ;; \
    esac \
    && rustup target add "$target" \
    && cargo build --locked --release --target "$target" -j "${CARGO_BUILD_JOBS}" -p hoonarqube-cli -p hoonarqube-service \
    && mkdir -p /out \
    && cp "target/$target/release/hoonarqube" /out/hoonarqube \
    && cp "target/$target/release/hoonarqube-service" /out/hoonarqube-service \
    && chmod 0755 /out/hoonarqube /out/hoonarqube-service

FROM gcr.io/distroless/static-debian12:nonroot AS runtime
COPY --from=builder /out/hoonarqube /usr/local/bin/hoonarqube
COPY --from=builder /out/hoonarqube-service /usr/local/bin/hoonarqube-service
USER nonroot:nonroot
ENTRYPOINT ["/usr/local/bin/hoonarqube"]
CMD ["--help"]
