# moconnor/qwen4-35b-a3b-qb2-regen (Qwen4-35B-A3B, bare-metal tt-lab engine, 4 Blackhole chips) as a server image
# for clusters/wrtk8s/vllm-system/qwen4-35b-a3b-qb2.yaml. Built and pushed by .github/workflows/qwen4-qb2-image.yml
# as ghcr.io/rothgar/qwen4-35b-a3b-qb2:<REV>.
#
# The bundle is a tt-model v6 bare-metal bundle: one C++ binary (bin/tt-lab) with embedded Blackhole firmware and its
# own glibc/libstdc++ loader; no Python, TT-Metal, SFPI or vLLM. install.sh checks SHA256SUMS and sets exec bits;
# run.sh finds the weights and execs tt-lab. Weights (~43 GB, the revision run.sh pins) are not baked in:
# fetch-weights.sh puts them on qb2's model disk (the Deployment's initContainer), where run.sh finds them.
#
# Renovate bumps REV when the Hugging Face repo's main moves (renovate.json, "qb2 model bundles"); the same PR bumps
# the Deployment's image tag. A new REV can pin new weights, which the initContainer then downloads on first start.
FROM ubuntu:26.04
ARG REPO=moconnor/qwen4-35b-a3b-qb2-regen
# renovate: datasource=git-refs depName=https://huggingface.co/moconnor/qwen4-35b-a3b-qb2-regen currentValue=main
ARG REV=21338969525438e6ca71851e8e94eab7f4ab6688
ARG UV=0.12.11
# curl: fetch-weights.sh and run.sh's download fallback.
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN curl -LsSf "https://astral.sh/uv/${UV}/install.sh" | env UV_INSTALL_DIR=/usr/local/bin INSTALLER_NO_MODIFY_PATH=1 sh
# The bundle at a pinned revision (public repo, no token). The engine source tree (extra_code/) and the README
# charts are not needed to serve.
RUN uvx --from 'huggingface_hub[cli]' hf download "$REPO" --revision "$REV" --local-dir /opt/bundle \
      --exclude 'extra_code/*' --exclude 'assets/*' \
 && rm -rf /opt/bundle/.cache /root/.cache \
 && rm -f /usr/local/bin/uv /usr/local/bin/uvx
WORKDIR /opt/bundle
# Verifies bin/tt-lab and runtime/* against SHA256SUMS (set -e: a mismatch fails the build), then checks the
# binary loads through its bundled runtime.
RUN bash install.sh /opt/bundle/venv \
 && ./runtime/ld-linux-x86-64.so.2 --library-path ./runtime ./bin/tt-lab --help >/dev/null 2>&1
COPY fetch-weights.sh /opt/bundle/fetch-weights.sh
RUN useradd -m -u 1000 -o tt 2>/dev/null || true; mkdir -p /home/tt && chmod 1777 /home/tt && chmod -R a+rX /opt/bundle
ENV HOME=/home/tt
WORKDIR /home/tt
LABEL org.opencontainers.image.source="https://github.com/rothgar/homelab-flux" \
      org.opencontainers.image.description="moconnor/qwen4-35b-a3b-qb2-regen tt-lab server for Tenstorrent QuietBox 2" \
      org.tenstorrent.tt-model=qwen4-35b-a3b-qb2-regen org.tenstorrent.tt-model.revision=${REV}
USER 1000
ENTRYPOINT ["bash", "/opt/bundle/run.sh"]
CMD ["--host", "0.0.0.0", "--port", "8000"]
