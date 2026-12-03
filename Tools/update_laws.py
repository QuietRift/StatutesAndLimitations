#!/usr/bin/env python3
"""Rebuilds SAL/LawLibrary.json from official government sources.

SAL answers questions with Apple's on-device model, which can misremember statutes.
To keep answers grounded, the app ships a curated library of official law text and
hands the most relevant passages to the model with each question.

Sources (the list lives in Tools/law_sources.json):
  * Michigan Compiled Laws and the Michigan Constitution, from the Michigan
    Legislature's official XML files at https://legislature.mi.gov/documents/mcl/
    (published for automated use: https://legislature.mi.gov/Home/AutomatedDataCollectionPolicy)
  * U.S. Constitution amendments, from the National Archives transcriptions.
  * Michigan State Police traffic stop guidance and Traffic Laws FAQ.

Usage (Python 3.9+, no extra packages):
    python3 Tools/update_laws.py              # download everything and rebuild
    python3 Tools/update_laws.py --offline DIR  # use saved copies in DIR/mcl and DIR/pages

Run it every few months, or when the Legislature's MCL update feed shows changes to a
listed section, then rebuild the app. Review the diff of SAL/LawLibrary.json before
shipping: it shows exactly which statute text changed.
"""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import re
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "Tools" / "law_sources.json"
OUTPUT = ROOT / "SAL" / "LawLibrary.json"

MCL_BASE = "https://legislature.mi.gov/documents/mcl/"
MCL_SECTION_URL = "https://legislature.mi.gov/Laws/MCL?objectName={}"
USER_AGENT = "SAL-law-library-updater/1.0"

# Keep passages short: the on-device model has a small context window, and SAL
# sends only a few passages per question.
MAX_PASSAGE_CHARS = 900


# MARK: - Downloading

_last_request = 0.0


def fetch(url: str) -> bytes:
    """Downloads a URL, waiting at least a second between requests as the Legislature asks."""
    global _last_request
    wait = 1.1 - (time.monotonic() - _last_request)
    if wait > 0:
        time.sleep(wait)
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    _last_request = time.monotonic()
    return data


def read_source(kind: str, name: str, url: str, offline: Path | None) -> bytes:
    if offline:
        return (offline / kind / name).read_bytes()
    print(f"  downloading {url}", file=sys.stderr)
    return fetch(url)


def page_file_name(url: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", url.split("//", 1)[1].lower()).strip("_") + ".html"


# MARK: - Michigan Compiled Laws (XML)

def parse_chapter(data: bytes) -> dict[str, ET.Element]:
    """Returns the chapter's sections keyed by MCL number, e.g. "257.602a"."""
    root = ET.fromstring(data)  # The files are UTF-16 with a BOM; ElementTree handles that.
    sections = {}
    for element in root.iter("MCLSectionInfo"):
        number = element.findtext("MCLNumber")
        if number:
            sections[number.strip()] = element
    return sections


def collapse(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def markup_blocks(markup: str) -> list[str]:
    """Turns the Legislature's escaped body markup into a list of paragraph strings."""
    if not markup.strip():
        return []
    # The markup is XML, but may use HTML entities such as &nbsp;.
    markup = re.sub(r"&(?!(?:amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)(\w+);",
                    lambda m: html.unescape(m.group(0)), markup)
    root = ET.fromstring(f"<root>{markup}</root>")
    blocks: list[str] = []

    def text_of(element: ET.Element) -> str:
        return collapse("".join(element.itertext()))

    def walk(element: ET.Element, number: str = "") -> None:
        tag = element.tag.lower()
        if tag == "section-number":
            return
        if tag == "table":
            for row in element.iter():
                if row.tag.lower() == "tr":
                    cells = [text_of(cell) for cell in row if cell.tag.lower() in ("td", "th")]
                    line = " | ".join(cell for cell in cells if cell)
                    if line:
                        blocks.append(line)
            return
        if tag == "paragraph":
            label = element.find("Paragraph-Number")
            prefix = text_of(label) if label is not None else ""
            first = True
            for child in element:
                if child.tag == "Paragraph-Number":
                    continue
                if child.tag == "P":
                    text = text_of(child)
                    if prefix and first:
                        text = f"{prefix} {text}"
                        first = False
                    if text:
                        blocks.append(text)
                else:
                    walk(child)
            if prefix and first:
                blocks.append(prefix)
            return
        if tag == "p":
            text = text_of(element)
            if text:
                blocks.append(text)
            return
        for child in element:
            walk(child)

    walk(root)
    return blocks


SUBSECTION = re.compile(r"^\((\d+[a-z]?)\)")


def split_long(text: str, limit: int) -> list[str]:
    """Splits text at sentence boundaries into pieces no longer than `limit` where possible."""
    sentences = []
    for sentence in re.split(r"(?<=[.;:])\s+(?=[A-Z(])", text):
        if len(sentence) <= limit:
            sentences.append(sentence)
            continue
        # Tables and long lists: break before list markers like "(b)", then between words.
        for part in re.split(r"\s(?=\([a-z0-9]{1,4}\)\s)", sentence):
            while len(part) > limit:
                cut = part.rfind(" ", 0, limit)
                cut = cut if cut > 0 else limit
                sentences.append(part[:cut])
                part = part[cut:].strip()
            sentences.append(part)
    pieces, current = [], ""
    for sentence in sentences:
        if current and len(current) + 1 + len(sentence) > limit:
            pieces.append(current)
            current = sentence
        else:
            current = f"{current} {sentence}".strip()
    if current:
        pieces.append(current)
    return pieces


def chunk_blocks(blocks: list[str], citation: str) -> list[dict]:
    """Groups paragraphs into passages, starting a new one at each numbered subsection."""
    passages: list[dict] = []
    buffer: list[str] = []
    subsection = None

    def label() -> str:
        return f"{citation}({subsection})" if subsection else citation

    def flush() -> None:
        if buffer:
            passages.append({"label": label(), "text": " ".join(buffer)})
            buffer.clear()

    for block in blocks:
        match = SUBSECTION.match(block)
        if match:
            flush()
            subsection = match.group(1)
        pieces = split_long(block, MAX_PASSAGE_CHARS) if len(block) > MAX_PASSAGE_CHARS else [block]
        for piece in pieces:
            if buffer and sum(len(b) + 1 for b in buffer) + len(piece) > MAX_PASSAGE_CHARS:
                flush()
            buffer.append(piece)
    flush()
    return passages


def mcl_object_name(number: str) -> str:
    """"257.602a" -> "mcl-257-602a"; "Article I § 11" -> "mcl-Article-I-11"."""
    if number.startswith("Article"):
        return "mcl-" + re.sub(r"\s*§\s*|\s+", "-", number)
    return "mcl-" + number.replace(".", "-")


def mcl_document(entry: dict, element: ET.Element) -> dict:
    number = entry["section"]
    if element.findtext("Repealed", "false").strip().lower() == "true":
        raise SystemExit(f"MCL {number} has been repealed. Remove it from law_sources.json.")
    is_constitution = number.startswith("Article")
    citation = f"Mich. Const. art. {number.split(' ', 1)[1].replace(' § ', ', § ')}" if is_constitution else f"MCL {number}"
    catchline = collapse(element.findtext("CatchLine", ""))

    passages = chunk_blocks(markup_blocks(element.findtext("BodyText", "")), citation)
    if not passages:
        raise SystemExit(f"MCL {number} has no text in the XML.")

    # Constitutionality notes say when a court has struck part of the text. Keep them,
    # so SAL never presents an invalid provision as good law.
    for note in element.iter("EditorsNoteInfo"):
        if (note.findtext("Type") or "").strip() == "Constitutionality":
            text = collapse(" ".join(markup_blocks(note.findtext("Text", ""))))
            if text:
                passages.append({"label": f"{citation}, constitutionality note", "text": text})

    history = re.findall(r"<HistoryData>(.*?)</HistoryData>", element.findtext("HistoryText", "") or "", re.S)
    document = {
        "id": mcl_object_name(number),
        "jurisdiction": "MI",
        "kind": "constitution" if is_constitution else "statute",
        "citation": citation,
        "title": catchline,
        "act": entry.get("act", ""),
        "source": "Michigan Legislature",
        "url": MCL_SECTION_URL.format(urllib.parse.quote(mcl_object_name(number))),
        "keywords": entry.get("keywords", []),
        "passages": passages,
    }
    if history:
        document["lastAmended"] = collapse(html.unescape(history[-1]))
    return document


# MARK: - Web pages

class TextExtractor(HTMLParser):
    """Collects page text, plus h2/h3 headings for FAQ pages."""

    BLOCK = {"p", "div", "li", "br", "h1", "h2", "h3", "h4", "h5", "h6", "tr", "section", "article", "table"}
    SKIP = {"script", "style", "nav", "noscript", "svg", "header", "footer"}

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.parts: list[str] = []
        self.events: list[tuple[str, str]] = []  # ("h2" | "h3" | "text", text)
        self._skip = 0
        self._heading: str | None = None
        self._heading_text: list[str] = []
        self._in_main = 0

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self._skip += 1
        if tag == "main":
            self._in_main += 1
        if tag in ("h2", "h3") and not self._skip:
            self._heading, self._heading_text = tag, []
        if tag in self.BLOCK:
            self.parts.append("\n")

    def handle_endtag(self, tag):
        if tag in self.SKIP and self._skip:
            self._skip -= 1
        if tag == "main" and self._in_main:
            self._in_main -= 1
        if tag == self._heading:
            self.events.append((tag, collapse("".join(self._heading_text))))
            self._heading = None
        if tag in self.BLOCK:
            self.parts.append("\n")

    def handle_data(self, data):
        if self._skip:
            return
        self.parts.append(data)
        if self._heading:
            self._heading_text.append(data)
        else:
            self.events.append(("text", data))

    @property
    def text(self) -> str:
        return collapse("".join(self.parts))


def main_content(page: str) -> str:
    """Keeps only the page's <main> element, when it has one, to skip menus and footers."""
    start, end = page.find("<main"), page.rfind("</main>")
    return page[start:end + len("</main>")] if 0 <= start < end else page


def page_document(entry: dict, page: str) -> dict:
    page = main_content(page)
    extractor = TextExtractor()
    extractor.feed(page)
    text = extractor.text
    start = text.find(entry["start"])
    if start < 0:
        raise SystemExit(f"{entry['id']}: couldn't find \"{entry['start']}\" on {entry['url']}. The page changed; update law_sources.json.")
    end = text.find(entry["end"], start + len(entry["start"]))
    if end < 0:
        raise SystemExit(f"{entry['id']}: couldn't find \"{entry['end']}\" on {entry['url']}. The page changed; update law_sources.json.")
    body = text[start:end].strip()
    passages = [{"label": entry["citation"], "text": piece} for piece in split_long(body, MAX_PASSAGE_CHARS)]
    return {key: entry[key] for key in ("id", "jurisdiction", "kind", "citation", "title", "source", "url", "keywords")} | {
        "act": "", "passages": passages,
    }


def faq_documents(entry: dict, page: str) -> list[dict]:
    """One document per question, so SAL can cite the exact FAQ answer."""
    page = main_content(page)
    extractor = TextExtractor()
    extractor.feed(page)
    documents, topic, question, answer = [], "", None, []

    def flush() -> None:
        body = collapse(" ".join(answer))
        if question and body:
            slug = re.sub(r"[^a-z0-9]+", "-", question.lower()).strip("-")[:60]
            documents.append({
                "id": f"{entry['id']}-{slug}",
                "jurisdiction": entry["jurisdiction"],
                "kind": entry["kind"],
                "citation": entry["citation"],
                "title": question,
                "act": topic,
                "source": entry["source"],
                "url": entry["url"],
                "keywords": entry.get("keywords", []) + ([topic.lower()] if topic else []),
                "passages": [{"label": f"{entry['citation']}: {question}", "text": piece}
                             for piece in split_long(body, MAX_PASSAGE_CHARS)],
            })

    for kind, text in extractor.events:
        if kind == "h2":
            flush()
            question, answer, topic = None, [], text
        elif kind == "h3":
            flush()
            question, answer = text, []
        elif question:
            if re.match(r"\s*Follow us", text):
                break
            answer.append(text)
    flush()
    if len(documents) < 10:
        raise SystemExit(f"{entry['id']}: found only {len(documents)} questions on {entry['url']}. The page layout changed.")
    return documents


# MARK: - Main

def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--offline", type=Path, help="Folder with saved copies in mcl/ and pages/ instead of downloading.")
    args = parser.parse_args()

    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    documents: list[dict] = []

    chapters: dict[str, dict[str, ET.Element]] = {}
    for entry in config["mcl"]:
        file = entry["file"]
        if file not in chapters:
            chapters[file] = parse_chapter(read_source("mcl", file, MCL_BASE + urllib.parse.quote(file), args.offline))
        element = chapters[file].get(entry["section"])
        if element is None:
            raise SystemExit(f"MCL {entry['section']} isn't in {file}. Check the section number.")
        documents.append(mcl_document(entry, element))

    pages: dict[str, str] = {}
    for entry in config["pages"]:
        url = entry["url"]
        if url not in pages:
            pages[url] = read_source("pages", page_file_name(url), url, args.offline).decode("utf-8", errors="replace")
        if entry.get("type") == "faq":
            documents.extend(faq_documents(entry, pages[url]))
        else:
            documents.append(page_document(entry, pages[url]))

    library = {
        "generatedAt": dt.date.today().isoformat(),
        "note": "Generated by Tools/update_laws.py from official government sources. Don't edit by hand.",
        "documents": documents,
    }
    OUTPUT.write_text(json.dumps(library, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    passages = sum(len(d["passages"]) for d in documents)
    print(f"Wrote {len(documents)} documents ({passages} passages) to {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
