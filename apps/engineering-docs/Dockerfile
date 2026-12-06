FROM python:3.11-slim-bookworm

WORKDIR /opt/engineering-docs
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
    && mkdir source

COPY mkdocs.yml repository_docs.py ./
EXPOSE 8001
CMD ["mkdocs", "serve", "--dev-addr", "0.0.0.0:8001"]
