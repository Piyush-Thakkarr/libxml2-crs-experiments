ARG base_runner_image=gcr.io/oss-fuzz-base/base-runner:latest
FROM ${base_runner_image}
RUN apt-get update && apt-get install -y --no-install-recommends inotify-tools curl xz-utils ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Node and the Claude Code CLI, used once at the start of a run to write seeds
ARG NODE_VERSION=20.18.1
RUN curl -fsSL https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz \
      | tar -xJ -C /usr/local --strip-components=1 \
    && npm install -g @anthropic-ai/claude-code@2.1.348 \
    && claude --version

# Slow network in some build hosts: give uv and pip more time
ENV UV_HTTP_TIMEOUT=300 UV_HTTP_RETRIES=8 PIP_DEFAULT_TIMEOUT=120 PIP_RETRIES=8

# Install libCRS
COPY --from=libcrs . /libCRS
RUN /libCRS/install.sh

COPY ./llm_seed_prompt.txt /usr/local/share/llm_seed_prompt.txt
COPY ./run_fuzzer_wrapper.sh /usr/local/bin/run_fuzzer_wrapper.sh
ENTRYPOINT ["/usr/local/bin/run_fuzzer_wrapper.sh"]
