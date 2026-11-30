# Custom deployer that processes Replicated license file
#
# IMPORTANT: Version updates (Chart.yaml, values.yaml, schema.yaml) are done in CI
# BEFORE this build, not here. This is because the base image's ONBUILD triggers
# copy and package the chart BEFORE any of our Dockerfile commands run.
# See .github/workflows/build-images.yml for the version update step.
#
# Build yq from source with a patched Go toolchain: the prebuilt release binaries
# embed the Go stdlib they were compiled with, which scanners flag (GO_STDLIB CVEs).
# Keep GO_VERSION on a patched release (>= 1.27.4 / 1.26.11).
ARG GO_VERSION=1.27.4
ARG YQ_VERSION=v4.54.3
FROM golang:${GO_VERSION} AS yq-build
ARG YQ_VERSION
RUN CGO_ENABLED=0 GOBIN=/out go install -trimpath -ldflags="-s -w" github.com/mikefarah/yq/v4@${YQ_VERSION}

FROM gcr.io/cloud-marketplace-tools/k8s/deployer_helm/onbuild

# yq for YAML parsing (used at runtime by prepare-gg-deployment.sh)
COPY --from=yq-build /out/yq /usr/bin/yq

# Copy chart, schema, and other files
COPY chart/gim /data/chart
COPY schema.yaml /data/
COPY builder/test/schema.yaml /data-test/
COPY builder/prepare-gg-deployment.sh /bin/prepare-gg-deployment.sh
COPY builder/gcp-values.yaml /data/gcp-values.yaml

RUN chmod +x /bin/prepare-gg-deployment.sh

# IMPORTANT: Replace deploy.sh AFTER any ONBUILD triggers have completed
# Backup original deployer
RUN if [ -f /bin/deploy.sh ]; then \
        mv /bin/deploy.sh /bin/deploy_original.sh; \
    fi

# Copy wrapper as the new deploy.sh (not a symlink!)
COPY builder/deployer-wrapper.sh /bin/deploy.sh
RUN chmod +x /bin/deploy.sh

ENV WAIT_FOR_READY_TIMEOUT=1800
