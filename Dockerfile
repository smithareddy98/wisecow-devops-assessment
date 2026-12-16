FROM debian:bookworm-slim

# fortune-mod + cowsay are the app's runtime dependencies,
# netcat-openbsd provides `nc -N` which wisecow.sh relies on.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        fortune-mod fortunes-min cowsay netcat-openbsd \
    && rm -rf /var/lib/apt/lists/*

# Debian installs fortune and cowsay under /usr/games
ENV PATH="/usr/games:${PATH}"

# Run as a non-root user; the script creates a FIFO in its working dir.
RUN useradd --uid 10001 --create-home --shell /usr/sbin/nologin wisecow
WORKDIR /app
COPY --chown=wisecow:wisecow wisecow.sh /app/wisecow.sh
RUN chmod +x /app/wisecow.sh && chown wisecow:wisecow /app
USER 10001

EXPOSE 4499

CMD ["/app/wisecow.sh"]
