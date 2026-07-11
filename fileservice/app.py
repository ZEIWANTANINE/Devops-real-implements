"""Mini fileservice — mô phỏng dfm-fileservice (upload → MinIO)."""
import os
from io import BytesIO

from fastapi import FastAPI, File, Header, HTTPException, UploadFile
from fastapi.responses import StreamingResponse
from minio import Minio
from minio.error import S3Error

APP_NAME = "fileservice"
API_KEY = os.getenv("INTERNAL_API_KEY", "lab-internal-key")
BUCKET = os.getenv("MINIO_BUCKET", "lab-files")
MINIO_ENDPOINT = os.getenv("MINIO_ENDPOINT", "minio:9000")
MINIO_ACCESS = os.getenv("MINIO_ACCESS_KEY", "minioadmin")
MINIO_SECRET = os.getenv("MINIO_SECRET_KEY", "minioadmin")

app = FastAPI(title=APP_NAME)
client = Minio(
    MINIO_ENDPOINT,
    access_key=MINIO_ACCESS,
    secret_key=MINIO_SECRET,
    secure=False,
)


def require_api_key(x_api_key: str | None):
    if x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="Invalid X-API-Key")


@app.on_event("startup")
def ensure_bucket():
    if not client.bucket_exists(BUCKET):
        client.make_bucket(BUCKET)


@app.get("/health")
def health():
    return {"status": "UP", "service": APP_NAME}


@app.get("/api/files/info")
def info(x_api_key: str | None = Header(default=None), x_username: str | None = Header(default=None)):
    require_api_key(x_api_key)
    return {
        "service": APP_NAME,
        "bucket": BUCKET,
        "user": x_username or "anonymous",
        "storage": "minio",
    }


@app.post("/api/files/upload")
async def upload(
    file: UploadFile = File(...),
    x_api_key: str | None = Header(default=None),
    x_username: str | None = Header(default=None),
):
    require_api_key(x_api_key)
    data = await file.read()
    object_name = file.filename or "upload.bin"
    client.put_object(
        BUCKET,
        object_name,
        BytesIO(data),
        length=len(data),
        content_type=file.content_type or "application/octet-stream",
    )
    return {
        "ok": True,
        "object": object_name,
        "size": len(data),
        "uploadedBy": x_username or "anonymous",
    }


@app.get("/api/files/download/{object_name}")
def download(
    object_name: str,
    x_api_key: str | None = Header(default=None),
):
    require_api_key(x_api_key)
    try:
        obj = client.get_object(BUCKET, object_name)
    except S3Error as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    return StreamingResponse(obj, media_type="application/octet-stream")
