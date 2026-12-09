"""Uploading a document into an AI chat.

The user uploads a PDF, Word (.docx) or text file. We pull the TEXT out of it,
save that text with the chat (table chat_documents), and from then on the AI
can answer questions about it in that conversation.

Only the text is kept, never the original file.
"""

import io
import re
import zipfile
from xml.etree import ElementTree

from pypdf import PdfReader

from . import config
from .database import ApiError, Caller
from .helpers import is_uuid

MAX_FILE_BYTES = 5 * 1024 * 1024        # 5 MB
MAX_TEXT_CHARS = 200_000                # text kept per document
ALLOWED = {".pdf", ".docx", ".txt", ".md", ".csv"}


def _pdf_text(data: bytes) -> tuple[str, int]:
    reader = PdfReader(io.BytesIO(data))
    if reader.is_encrypted:
        try:
            reader.decrypt("")          # many "protected" PDFs open with an empty password
        except Exception as e:  # noqa: BLE001
            raise ApiError(422, "This PDF is password-protected, so I can't read it.") from e
    pages = []
    for number, page in enumerate(reader.pages, start=1):
        text = (page.extract_text() or "").strip()
        if text:
            pages.append(f"[Page {number}]\n{text}")
    return "\n\n".join(pages), len(reader.pages)


def _docx_text(data: bytes) -> str:
    """A .docx is a zip file; the text lives in word/document.xml inside <w:t> tags."""
    ns = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            xml = z.read("word/document.xml")
    except (zipfile.BadZipFile, KeyError) as e:
        raise ApiError(422, "That doesn't look like a valid Word (.docx) file.") from e
    root = ElementTree.fromstring(xml)
    paragraphs = []
    for p in root.iter(f"{ns}p"):
        text = "".join(t.text or "" for t in p.iter(f"{ns}t"))
        if text.strip():
            paragraphs.append(text)
    return "\n".join(paragraphs)


def _plain_text(data: bytes) -> str:
    for encoding in ("utf-8", "utf-16", "latin-1"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    return ""


def extract_text(filename: str, data: bytes) -> tuple[str, int | None]:
    """Returns (text, page count or None)."""
    ext = ("." + filename.rsplit(".", 1)[-1].lower()) if "." in filename else ""
    if ext not in ALLOWED:
        raise ApiError(415, "I can read PDF, Word (.docx), .txt, .md and .csv files. "
                            "Old .doc files: please save as .docx first.")
    if ext == ".pdf":
        try:
            text, pages = _pdf_text(data)
        except ApiError:
            raise
        except Exception as e:  # noqa: BLE001
            raise ApiError(422, "I couldn't open that PDF. It may be damaged.") from e
    elif ext == ".docx":
        text, pages = _docx_text(data), None
    else:
        text, pages = _plain_text(data), None

    text = re.sub(r"[ \t]+\n", "\n", text).strip()
    if not text:
        raise ApiError(422, "I couldn't find any text in that file. If it's a scanned document "
                            "(a photo of pages), I can't read it yet.")
    return text[:MAX_TEXT_CHARS], pages


def upload(caller: Caller, filename: str, content_type: str | None, data: bytes, conversation_id) -> dict:
    """Entry point for POST /documents."""
    filename = (filename or "document").replace("\\", "/").split("/")[-1].strip()[:255] or "document"
    if not data:
        raise ApiError(400, "The file is empty.")
    if len(data) > MAX_FILE_BYTES:
        raise ApiError(413, "That file is too big. The limit is 5 MB.")

    text, pages = extract_text(filename, data)

    # Attach to an existing chat, or start a new one.
    if conversation_id:
        if not is_uuid(conversation_id):
            raise ApiError(400, "Invalid conversation_id")
        found = caller.db.table("chat_conversations").select("id").eq("id", conversation_id).execute().data
        if not found:
            raise ApiError(404, "Conversation not found")
    else:
        conversation_id = caller.db.table("chat_conversations").insert(
            {"title": f"📄 {filename}"[:60]}).execute().data[0]["id"]

    doc = caller.db.table("chat_documents").insert({
        "conversation_id": conversation_id, "filename": filename, "content_type": content_type,
        "page_count": pages, "char_count": len(text), "text_content": text,
    }).execute().data[0]

    size = f"{pages} page{'s' if pages != 1 else ''}" if pages else f"{len(text):,} characters"
    reply = (f"📄 I've read **{filename}** ({size}). Ask me anything about it, for example "
             "\"Summarise this\" or \"What are the key points?\"")
    caller.db.table("chat_messages").insert([
        {"conversation_id": conversation_id, "role": "user", "content": f"📎 Uploaded {filename}",
         "metadata": {"document_id": doc["id"]}},
        {"conversation_id": conversation_id, "role": "assistant", "content": reply,
         "metadata": {"document_id": doc["id"]}},
    ]).execute()
    return {"conversation_id": conversation_id, "document": {
        "id": doc["id"], "filename": filename, "pages": pages, "characters": len(text)}, "reply": reply}


def documents_for_prompt(caller: Caller, conversation_id: str) -> str:
    """The text of this chat's uploaded documents, ready to put in the AI's instructions."""
    rows = (
        caller.db.table("chat_documents").select("filename, text_content")
        .eq("conversation_id", conversation_id).order("created_at").execute().data
    )
    if not rows:
        return ""
    budget = config.DOCUMENT_CONTEXT_CHARS
    parts = []
    for r in rows:
        if budget <= 0:
            break
        body = r["text_content"][:budget]
        budget -= len(body)
        cut = " (cut off: document is longer)" if len(body) < len(r["text_content"]) else ""
        parts.append(f'<document name="{r["filename"]}">{cut}\n{body}\n</document>')
    return "\n\n".join(parts)
