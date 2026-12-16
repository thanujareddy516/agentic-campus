"""Univerze backend: the web server the Flutter app talks to.

Run it locally (from the backend folder):
    .venv\\Scripts\\activate          (Windows)   or   source .venv/bin/activate
    uvicorn main:app --reload --port 8000

Then open http://localhost:8000/docs to see and try every endpoint.

Endpoints:
    GET  /health        -> {"status": "ok"}   (is the server up?)
    POST /agent         -> chat with the AI, or Confirm / Cancel an action
    POST /documents     -> upload a PDF / Word / text file into a chat (multipart form)
    POST /admin/users   -> Dean only: create accounts, reset passwords, deactivate

Every POST except /password-reset needs the header:  Authorization: Bearer <user's Supabase access token>
"""

import logging

from fastapi import Body, FastAPI, File, Form, Header, Request, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app import admin_users, agent, config, documents, recovery
from app.database import ApiError, get_caller
from app.model import ModelServiceError

logging.basicConfig(level=logging.INFO)
log = logging.getLogger("univerze")

app = FastAPI(title="Univerze backend", version="1.0")

# Lets the Flutter web app (running on another address) call this server.
app.add_middleware(
    CORSMiddleware,
    allow_origins=config.ALLOWED_ORIGINS,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "apikey", "x-client-info"],
)


# Every error is sent to the app as {"error": "..."} with the right HTTP status.
@app.exception_handler(ApiError)
async def api_error(_request: Request, exc: ApiError):
    return JSONResponse({"error": exc.message, **exc.extra}, status_code=exc.status)


# Problems talking to NVIDIA (busy, down, too slow) come with a friendly message
# from app/model.py; send that message instead of the generic one below.
@app.exception_handler(ModelServiceError)
async def model_error(_request: Request, exc: ModelServiceError):
    log.warning("AI service problem: %s", exc.message)
    return JSONResponse({"error": exc.message}, status_code=exc.status)


@app.exception_handler(RequestValidationError)
async def bad_request(_request: Request, _exc: RequestValidationError):
    return JSONResponse({"error": "Send a JSON object as the request body"}, status_code=400)


@app.exception_handler(Exception)
async def unexpected_error(_request: Request, exc: Exception):
    log.exception("Unexpected error", exc_info=exc)
    return JSONResponse({"error": "Something went wrong. Please try again."}, status_code=500)


@app.get("/health")
def health():
    return {"status": "ok"}


# "def" (not "async def") on purpose: the database and AI calls wait on the
# network, and FastAPI runs plain functions in a thread so other users aren't blocked.
@app.post("/agent")
def agent_endpoint(body: dict = Body(default=None), authorization: str | None = Header(default=None)):
    caller = get_caller(authorization)
    if not isinstance(body, dict):
        raise ApiError(400, "Send a JSON body")
    return agent.handle(caller, body)


@app.post("/documents")
def documents_endpoint(
    file: UploadFile = File(...),
    conversation_id: str | None = Form(default=None),
    authorization: str | None = Header(default=None),
):
    """Upload a PDF / Word / text file into a chat; the AI can then answer questions about it."""
    caller = get_caller(authorization)
    data = file.file.read(documents.MAX_FILE_BYTES + 1)  # read one byte more to detect "too big"
    return documents.upload(caller, file.filename, file.content_type, data, conversation_id)


@app.post("/admin/users")
def admin_users_endpoint(body: dict = Body(default=None), authorization: str | None = Header(default=None)):
    caller = get_caller(authorization)
    if not isinstance(body, dict):
        raise ApiError(400, "Send a JSON body")
    return admin_users.handle(caller, body)


if config.ENABLE_RECOVERY_LOOKUP:
    @app.post("/password-reset")
    def password_reset(request: Request, email: str = Body(embed=True, max_length=254)):
        return recovery.request_reset(request.client.host if request.client else "unknown", email)
