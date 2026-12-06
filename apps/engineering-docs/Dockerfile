FROM python:3.11-slim-bookworm

WORKDIR /opt/engineering-docs
# Cache the dependency layer so launch settings can rebuild quickly after app edits.
COPY requirements.txt .
# MkDocs requires a physical docs_dir. The hook adds the mounted sources at build time.
RUN pip install --no-cache-dir -r requirements.txt \
    && mkdir source

COPY mkdocs.yml repository_docs.py ./
EXPOSE 8001
CMD ["mkdocs", "serve", "--dev-addr", "0.0.0.0:8001"]
