# Custom deployer that processes Replicated license file
#
# IMPORTANT: Version updates (Chart.yaml, values.yaml, schema.yaml) are done in CI
# BEFORE this build, not here. This is because the base image's ONBUILD triggers
# copy and package the chart BEFORE any of our Dockerfile commands run.
# See .github/workflows/build-images.yml for the version update step.
#
# yq from Wolfi (rebuilt on patched Go) rather than the upstream binary (go1.27.3,
# flagged as CVE-2026-97040). To bump: new yq-<ver>-r<N>.apk from
# https://packages.wolfi.dev/os/x86_64/ and its sha256.
FROM curlimages/curl:8.23.0 AS yq-wolfi
ARG YQ_APK_VERSION=4.54.3-r1
ARG YQ_APK_SHA256=4ac441218623e861d8508ce145cdb5d8d6f7d4723ed37d92811b8cade0658cd5
RUN curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors \
        -o /tmp/yq.apk "https://packages.wolfi.dev/os/x86_64/yq-${YQ_APK_VERSION}.apk" \
    && echo "${YQ_APK_SHA256}  /tmp/yq.apk" | sha256sum -c - \
    && mkdir /tmp/yq && tar -xzf /tmp/yq.apk -C /tmp/yq usr/bin/yq \
    && test -x /tmp/yq/usr/bin/yq

FROM gcr.io/cloud-marketplace-tools/k8s/deployer_helm/onbuild

# yq for YAML parsing (used at runtime by prepare-gg-deployment.sh)
COPY --from=yq-wolfi --chown=root:root /tmp/yq/usr/bin/yq /usr/bin/yq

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
