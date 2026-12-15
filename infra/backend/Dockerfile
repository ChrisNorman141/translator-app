FROM python:3.11-slim-bookworm
ENV PYTHONUNBUFFERED=1
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg libgomp1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY infra/backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
ARG INSTALL_DEBUGPY=0
RUN if [ "$INSTALL_DEBUGPY" = 1 ]; then pip install --no-cache-dir debugpy==1.8.16; fi
COPY libs/backend-common/common/ common/
ARG SERVICE
COPY services/${SERVICE}/src/ ./src/
RUN if [ -f src/entrypoints/model_runner.py ]; then cp src/entrypoints/model_runner.py .; fi
RUN useradd --uid 10001 translator && mkdir /audio && chown translator /audio
USER translator
