FROM python:3.11-slim-bookworm
ENV PYTHONUNBUFFERED=1
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg libgomp1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY common/ common/
COPY gateway/ gateway/
COPY ingestion/ ingestion/
COPY transcription/ transcription/
COPY text-processing/text_processing/ text_processing/
COPY model_runner.py .
RUN useradd --uid 10001 translator && mkdir /audio && chown translator /audio
USER translator
