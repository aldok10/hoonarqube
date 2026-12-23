SHELL := /usr/bin/env bash
VERSION := $(shell tr -d '[:space:]' < VERSION)
TARGET ?= $(shell rustc -vV | sed -n 's/^host: //p')
DIST := dist
BINARIES := hoonarqube hoonarqube-service

# Multi-arch targets supported by release workflow.
RELEASE_TARGETS := \
	x86_64-unknown-linux-gnu \
	aarch64-unknown-linux-gnu \
	x86_64-unknown-linux-musl \
	aarch64-unknown-linux-musl \
	x86_64-apple-darwin \
	aarch64-apple-darwin \
	x86_64-pc-windows-msvc \
	aarch64-pc-windows-msvc

.PHONY: help version build test check release-build package package-all docker-image clean

help:
	@echo "hoonarqube $(VERSION)"
	@echo "Targets:"
	@echo "  make build                       Build CLI+service for host ($(TARGET))"
	@echo "  make test                        Run CLI+service tests for host"
	@echo "  make check                       Version sync check + fmt check + clippy (host)"
	@echo "  make release-build TARGET=<triple>  Build release binaries for target"
	@echo "  make package TARGET=<triple>     Build+package tar.gz (+zip for windows)"
	@echo "  make package-all                 Package all RELEASE_TARGETS (installed targets only)"
	@echo "  make docker-image                Build distroless/static image (linux, local arch)"
	@echo "  make clean                       Remove dist/"

version:
	@echo $(VERSION)

build:
	cargo build --locked -p hoonarqube-cli -p hoonarqube-service

test:
	cargo test --locked -p hoonarqube-cli -p hoonarqube-service

check:
	python3 scripts/sync_release_version.py --check
	cargo fmt --all -- --check
	cargo clippy --workspace --all-targets -- -D warnings

release-build:
	@test -n "$(TARGET)" || (echo "TARGET is required" >&2; exit 2)
	rustup target add $(TARGET)
	cargo build --locked --release --target $(TARGET) -p hoonarqube-cli -p hoonarqube-service

package: release-build
	@set -euo pipefail; \
	exe=""; \
	case "$(TARGET)" in *windows*) exe=".exe" ;; esac; \
	pkg="hoonarqube-$(VERSION)-$(TARGET)"; \
	rm -rf "$(DIST)/$$pkg"; \
	mkdir -p "$(DIST)/$$pkg"; \
	for bin in $(BINARIES); do install -m 0755 "target/$(TARGET)/release/$$bin$$exe" "$(DIST)/$$pkg/$$bin$$exe"; done; \
	install -m 0644 LICENSE README.md "$(DIST)/$$pkg/"; \
	tar -C "$(DIST)" -czf "$(DIST)/$$pkg.tar.gz" "$$pkg"; \
	if [[ "$(TARGET)" == *windows* ]]; then (cd "$(DIST)" && 7z a -tzip "$$pkg.zip" "$$pkg"); fi; \
	echo "packaged $(DIST)/$$pkg.tar.gz"

package-all:
	@set -euo pipefail; \
	for t in $(RELEASE_TARGETS); do \
	  if rustup target list --installed | grep -Fxq "$$t"; then \
	    echo "==> $$t"; \
	    $(MAKE) package TARGET=$$t; \
	  else \
	    echo "skip $$t (target not installed; run: rustup target add $$t)"; \
	  fi; \
	done

docker-image:
	docker build -t hoonarqube:$(VERSION) -t hoonarqube:latest .

clean:
	rm -rf $(DIST)
