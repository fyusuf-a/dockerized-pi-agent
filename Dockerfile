# pi:base — everything pi and the global ~/.pi/agent packages need in every project.
# Project-specific tools live in plugins/*.Dockerfile and are layered on top:
#
#   docker build -t pi:base .
#   docker build -f plugins/gh.Dockerfile -t pi:gh plugins
#   docker build -f plugins/opentofu.Dockerfile --build-arg BASE=pi:gh -t pi:gh-tofu plugins

FROM node:26-bookworm

# procps needed by agent-browser
RUN apt-get update \
  && apt-get install -y --no-install-recommends bash ca-certificates git ripgrep curl procps tmux \
  && rm -rf /var/lib/apt/lists/*
#RUN npm install -g --ignore-scripts @earendil-works/pi-coding-agent@1.5.2
RUN npm install -g --ignore-scripts @earendil-works/pi-coding-agent@1.10.0
RUN npm install -g agent-browser

# Node 25+ no longer bundles corepack, so install it explicitly and register the
# yarn/pnpm shims. The download prompt is disabled so package-manager fetches
# never block on stdin in non-interactive use.
RUN npm install -g corepack \
  && corepack enable \
  && corepack --version
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0

# --system, not --global: --global writes /root/.gitconfig, which the node user never reads.
RUN git config --system --add safe.directory /work

# RTK_INSTALL_DIR is required: the installer defaults to $HOME/.local/bin, which is
# /root/.local/bin here — unreadable by the node user and not on its PATH.
RUN curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh \
  | RTK_INSTALL_DIR=/usr/local/bin sh \
  && rtk --version


# Chrome runtime deps for agent-browser.
# Mirrors `agent-browser install --with-deps` (cli/src/install.rs), which can't be
# used here because it shells out to sudo and this image runs as non-root `node`.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
    libxcb-shm0 libx11-xcb1 libx11-6 libxcb1 libxext6 libxrandr2 \
    libxcomposite1 libxcursor1 libxdamage1 libxfixes3 libxi6 libxrender1 \
    libxshmfence1 libxkbcommon0 \
    libgtk-3-0 libpangocairo-1.0-0 libpango-1.0-0 libatk1.0-0 \
    libcairo-gobject2 libcairo2 libgdk-pixbuf-2.0-0 libatk-bridge2.0-0 \
    libatspi2.0-0 libgbm1 libdrm2 libasound2 libcups2 libdbus-1-3 \
    libfreetype6 libfontconfig1 \
    libnss3 libnss3-tools libnspr4 \
    fonts-noto-color-emoji fonts-noto-cjk fonts-freefont-ttf \
 && rm -rf /var/lib/apt/lists/*

# Let the agent install Debian packages: node may run exactly one command as root,
# agent-apt-install, which only accepts repo package names (see scripts/agent-apt-install).
# Needs sudo's setuid bit, so it doesn't work under --security-opt no-new-privileges.
RUN apt-get update \
 && apt-get install -y --no-install-recommends sudo \
 && rm -rf /var/lib/apt/lists/* \
 && echo 'node ALL=(root) NOPASSWD: /usr/local/sbin/agent-apt-install' > /etc/sudoers.d/agent-apt-install \
 && chmod 0440 /etc/sudoers.d/agent-apt-install \
 && visudo -cf /etc/sudoers.d/agent-apt-install
COPY --chmod=0755 scripts/agent-apt-install /usr/local/sbin/agent-apt-install

USER node

RUN agent-browser install
#&& "$(find /home/node/.agent-browser/browsers -maxdepth 2 -name chrome -type f | head -1)" --version

ENV PI_CLAUDE_CODE_PROVIDER_PATH=/home/node/.local/bin/claude

WORKDIR /work
ENTRYPOINT ["pi"]
