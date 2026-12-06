"""Assemble the preview from existing repository documentation."""

import re
from pathlib import Path
from urllib.parse import unquote, urlsplit

from mkdocs.exceptions import PluginError
from mkdocs.structure.files import File, InclusionLevel

REPOSITORY = Path("/repo")
# Discover docs in their owning components. Registering them under their original
# paths lets MkDocs resolve existing relative links across component boundaries.
COMPONENT_GROUPS = ("apps", "infra", "libs", "services")
DOCS_PATTERNS = (
    "docs", *(f"{group}/*/docs" for group in COMPONENT_GROUPS), "tests/docs"
)
README_PATTERNS = (
    "README.md",
    "AGENTS.md",
    "apps/*/README.md",
    "infra/*/README.md",
    "libs/*/README.md",
    "services/*/README.md",
    "tests/README.md",
)
DOCS_EXTENSIONS = {".md", ".mmd", ".html", ".png", ".svg", ".jpg", ".jpeg", ".webp"}
REFERENCE_EXTENSIONS = {".dart", ".gbnf", ".ps1", ".py", ".sh", ".sql", ".yaml", ".yml"}
MARKDOWN_LINK = re.compile(r"\]\(([^\s)]+)\)")
# The HTML comment stays invisible in ordinary Markdown views. MkDocs expands it
# before SuperFences runs, so both views can use the same editable .mmd file.
MERMAID_INCLUDE = re.compile(r"^<!-- mermaid: ([\w./-]+\.mmd) -->$", re.MULTILINE)


def repository_paths(patterns):
    return (path for pattern in patterns for path in REPOSITORY.glob(pattern))


def on_files(files, config):
    paths = set(repository_paths(README_PATTERNS))
    for directory in repository_paths(DOCS_PATTERNS):
        paths.update(
            path for path in directory.rglob("*")
            if path.suffix in DOCS_EXTENSIONS and path.is_file()
            and path.resolve().is_relative_to(REPOSITORY)
        )

    # The checkout mount also contains local runtime files. Publish only supported
    # source files named by the docs, and resolve paths before checking the repo
    # boundary so a symlink cannot bring in a file from outside the checkout.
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

    # Virtual inputs keep the preview tree out of the checkout. MkDocs reads
    # from the mounted files again on every build, including live reloads.
    for path in sorted(paths | references):
        files.append(File.generated(
            config, path.relative_to(REPOSITORY).as_posix(), abs_src_path=str(path)
        ))
    # The root guide links to this public template. Make the exception explicit
    # so the hidden-file filter continues to exclude local environment files.
    example = REPOSITORY / ".env.example"
    if example.is_file() and not example.is_symlink():
        files.append(File.generated(
            config, example.name, abs_src_path=str(example), inclusion=InclusionLevel.INCLUDED
        ))
    return files


def on_nav(nav, config, files):
    def promote_docs(section):
        for child in section.children[:]:
            if child.is_section and child.title.casefold() == "docs":
                index = section.children.index(child)
                section.children[index : index + 1] = child.children
                for page_or_section in child.children:
                    page_or_section.parent = section

    for group in nav.items:
        if not group.is_section:
            continue
        if group.title.casefold() in COMPONENT_GROUPS:
            for component in group.children:
                if component.is_section:
                    promote_docs(component)
        elif group.title.casefold() == "tests":
            promote_docs(group)
    return nav


def on_serve(server, **kwargs):
    # MkDocs polls watched paths, which works across the Windows bind mount.
    # Limit the scan to docs and READMEs so build output and model files do not
    # delay startup or trigger preview rebuilds.
    for path in repository_paths(DOCS_PATTERNS + README_PATTERNS):
        server.watch(str(path))


def on_page_markdown(markdown, page, files, **kwargs):
    def include_diagram(match):
        source = match[1]
        # Use the same file registry as the preview site. A broken include fails
        # the build with its page and source path instead of leaving a blank spot.
        diagram = files.get_file_from_path(source)
        if diagram is None:
            raise PluginError(f"{page.file.src_uri}: Mermaid source not found at {source}")
        return f'```mermaid\n{diagram.content_string.rstrip()}\n```'

    return MERMAID_INCLUDE.sub(include_diagram, markdown)
