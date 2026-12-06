"""Assemble the preview from existing repository documentation."""

import re
from pathlib import Path
from urllib.parse import unquote, urlsplit

from mkdocs.exceptions import PluginError
from mkdocs.structure.files import File, InclusionLevel

REPOSITORY = Path("/repo")
DOCS_PATTERNS = (
    "docs/**/*",
    "apps/*/README.md",
    "apps/*/docs/**/*",
    "infra/*/README.md",
    "infra/*/docs/**/*",
    "libs/*/README.md",
    "services/*/README.md",
    "services/*/docs/**/*",
    "tests/docs/**/*",
)
DOCS_EXTENSIONS = {".md", ".mmd", ".html", ".png", ".svg", ".jpg", ".jpeg", ".webp"}
REFERENCE_EXTENSIONS = {".dart", ".gbnf", ".ps1", ".py", ".sh", ".sql", ".yaml", ".yml"}
MARKDOWN_LINK = re.compile(r"\]\(([^\s)]+)\)")
MERMAID_INCLUDE = re.compile(r"^<!-- mermaid: ([\w./-]+\.mmd) -->$", re.MULTILINE)


def on_files(files, config):
    paths = {REPOSITORY / name for name in ("README.md", "AGENTS.md", "tests/README.md")}
    for pattern in DOCS_PATTERNS:
        paths.update(
            path for path in REPOSITORY.glob(pattern)
            if path.suffix in DOCS_EXTENSIONS and path.is_file()
            and path.resolve().is_relative_to(REPOSITORY)
        )

    # Include the source files explicitly referenced by these documentation pages.
    references = set()
    for page in sorted(paths):
        if page.suffix != ".md":
            continue
        for target in MARKDOWN_LINK.findall(page.read_text(encoding="utf-8")):
            link = urlsplit(target)
            if link.scheme or link.netloc or not link.path or link.path.startswith("/"):
                continue
            path = (page.parent / unquote(link.path)).resolve()
            if path.is_relative_to(REPOSITORY) and path.is_file() and (
                path.suffix in REFERENCE_EXTENSIONS or path.name == "Dockerfile"
            ):
                if not any(part.startswith(".") for part in path.relative_to(REPOSITORY).parts):
                    references.add(path)

    for path in sorted(paths | references):
        files.append(File.generated(
            config, path.relative_to(REPOSITORY).as_posix(), abs_src_path=str(path)
        ))
    example = REPOSITORY / ".env.example"
    if example.is_file() and not example.is_symlink():
        files.append(File.generated(
            config, example.name, abs_src_path=str(example), inclusion=InclusionLevel.INCLUDED
        ))
    return files


def on_page_markdown(markdown, page, files, **kwargs):
    def include_diagram(match):
        source = match[1]
        diagram = files.get_file_from_path(source)
        if diagram is None:
            raise PluginError(f"{page.file.src_uri}: Mermaid source not found at {source}")
        return f'```mermaid\n{diagram.content_string.rstrip()}\n```'

    return MERMAID_INCLUDE.sub(include_diagram, markdown)
