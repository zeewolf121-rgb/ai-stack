# ai-stack in one container: OmniRoute, Claude Code, Codex CLI, Gemini CLI and the kit.
# Sign-ins, keys and OmniRoute's data live in the "home" volume; projects are shared at /work.
FROM node:24-bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 git curl ca-certificates tini \
 && rm -rf /var/lib/apt/lists/*

RUN npm install -g omniroute @openai/codex @google/gemini-cli \
 && npm cache clean --force

# Claude Code, official installer, kept outside the home volume so a new image brings a new version.
RUN mkdir -p /opt/claude && chown node:node /opt/claude
USER node
RUN HOME=/opt/claude bash -c "curl -fsSL https://claude.ai/install.sh | bash"
USER root
RUN ln -s /opt/claude/.local/bin/claude /usr/local/bin/claude

COPY ai-stack /opt/ai-stack/ai-stack
COPY defaults /opt/ai-stack/defaults
COPY templates /opt/ai-stack/templates
RUN chmod +x /opt/ai-stack/ai-stack && ln -s /opt/ai-stack/ai-stack /usr/local/bin/ai-stack \
 && mkdir -p /work && chown node:node /work

USER node
ENV AI_STACK_IN_CONTAINER=1 \
    NO_BROWSER=true \
    DISABLE_AUTOUPDATER=1 \
    HOME=/home/node
WORKDIR /home/node
EXPOSE 20128
HEALTHCHECK --interval=30s --timeout=5s --start-period=90s \
  CMD curl -fs -o /dev/null http://127.0.0.1:20128/ || exit 1
ENTRYPOINT ["/usr/bin/tini", "--", "python3", "/opt/ai-stack/ai-stack"]
CMD ["serve"]
