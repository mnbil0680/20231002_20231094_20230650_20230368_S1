FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       python3 python3-pip python3-tk swi-prolog xvfb \
    && rm -rf /var/lib/apt/lists/*

# Create app user
RUN useradd -m -s /bin/bash app
WORKDIR /app

# Copy project files
COPY . /app

RUN chown -R app:app /app && chmod +x /app/entrypoint.sh

USER app
ENV PATH="/home/app/.local/bin:${PATH}"

ENTRYPOINT ["/app/entrypoint.sh"]
