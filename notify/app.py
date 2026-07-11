"""Mini notify — mô phỏng dfm-notify (in-app notify + internal mail stub)."""
import os
import time
from collections import deque
from typing import Deque, Dict, List

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel

APP_NAME = "notify"
API_KEY = os.getenv("INTERNAL_API_KEY", "lab-internal-key")

app = FastAPI(title=APP_NAME)
_store: Deque[Dict] = deque(maxlen=200)


def require_api_key(x_api_key: str | None):
    if x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="Invalid X-API-Key")


class NotifyIn(BaseModel):
    title: str
    message: str
    username: str = "lab-user"


class MailIn(BaseModel):
    to: str
    subject: str
    body: str


@app.get("/health")
def health():
    return {"status": "UP", "service": APP_NAME}


@app.get("/api/v1/notifications")
def list_notifications(
    x_api_key: str | None = Header(default=None),
    x_username: str | None = Header(default=None),
):
    require_api_key(x_api_key)
    user = x_username or "lab-user"
    items = [n for n in list(_store) if n.get("username") == user]
    return {"user": user, "items": list(reversed(items))}


@app.post("/internal/api/v1/notify/changelog")
def append_notify(
    payload: NotifyIn,
    x_api_key: str | None = Header(default=None),
):
    """Internal API — giống BE → notify qua gateway/internal."""
    require_api_key(x_api_key)
    item = {
        "id": int(time.time() * 1000),
        "title": payload.title,
        "message": payload.message,
        "username": payload.username,
        "ts": time.time(),
    }
    _store.append(item)
    return {"ok": True, "item": item}


@app.post("/internal/api/v1/notify/mail/send")
def send_mail(
    payload: MailIn,
    x_api_key: str | None = Header(default=None),
):
    require_api_key(x_api_key)
    # Lab: không gửi SMTP thật — chỉ ghi nhận (DFM dùng Mailpit / email gateway)
    return {
        "ok": True,
        "queued": True,
        "to": payload.to,
        "subject": payload.subject,
        "provider": "lab-stub",
    }
