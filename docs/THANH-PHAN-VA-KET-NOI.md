# Giải thích từng thành phần Lab DevOps

> Đọc file này để hiểu: **cái gì dùng để làm gì**, **triển khai thế nào**, và **các thành phần nối với nhau ra sao**.

---

## 1. Nhìn toàn cảnh (1 phút)

Hệ thống lab mô phỏng cách doanh nghiệp chạy API:

```text
Người dùng / JMeter / trình duyệt
              │
              ▼
     ┌────────────────┐
     │  Nginx Gateway │  ← cổng vào duy nhất (reverse proxy)
     └────────┬───────┘
              │ chia path
    ┌─────────┼──────────┐
    ▼         ▼          ▼
 backend   fileservice  notify
 (API)     (file)       (thông báo)
    │         │
    ▼         ▼
 Postgres   MinIO
 (database) (lưu file)

Song song (không nằm trên đường request chính):
  Prometheus → thu số liệu
  Grafana    → vẽ biểu đồ
  Zipkin     → theo dõi request đi qua đâu
  CI/CD      → build image + deploy tự động
```

**Ý tưởng cốt lõi:** Client **không** gọi thẳng từng service. Mọi thứ đi qua **Nginx** (hoặc Ingress trên K8s). Giống DFM: client → gateway → backend / files / notify.

---

## 2. Luồng request thực tế

### Ví dụ 1 — Xem thông tin API

```text
curl http://localhost/services/dfm/api/info
        │
        ▼
Nginx nhận path /services/dfm/...
  → bỏ prefix /services/dfm
  → gắn header X-API-Key, X-USERNAME
  → chuyển tới 1 trong 3 container backend
        │
        ▼
backend trả JSON { instance, via }
```

### Ví dụ 2 — Upload file

```text
POST /services/files/api/files/upload
        │
        ▼
Nginx → fileservice
        │
        ▼
fileservice kiểm tra X-API-Key
        │
        ▼
ghi object vào MinIO (ổ lưu file kiểu S3)
```

### Ví dụ 3 — Tạo thông báo

```text
POST /services/notify/internal/api/v1/notify/changelog
        │
        ▼
Nginx → notify → lưu trong bộ nhớ (lab)
GET  /services/notify/api/v1/notifications → đọc lại
```

---

## 3. Từng thành phần — dùng để làm gì?

### 3.1. Docker & Docker Compose

| | |
|--|--|
| **Là gì?** | Công cụ đóng gói app thành **image/container** và chạy nhiều container cùng lúc |
| **Dùng để làm gì?** | Chạy cả hệ thống trên máy bạn bằng 1 lệnh, môi trường giống nhau mọi máy |
| **File chính** | `docker-compose.yml`, mỗi service có `Dockerfile` |
| **Triển khai** | `docker compose up --build -d` |
| **Nối với ai?** | Tạo mạng `frontend-net` / `backend-net`, gắn tên DNS nội bộ (`backend-1`, `minio`, …) để Nginx và service gọi nhau |

**Hiểu nhanh:** Docker = hộp chứa app. Compose = bản vẽ xếp nhiều hộp cạnh nhau.

---

### 3.2. Nginx (Gateway / Reverse Proxy)

| | |
|--|--|
| **Là gì?** | Cổng vào duy nhất phía trước các service |
| **Dùng để làm gì?** | (1) Nhận traffic từ ngoài, (2) **chia đường** theo URL, (3) cân bằng tải 3 backend, (4) giới hạn tốc độ (rate limit), (5) gắn header nội bộ giống gateway DFM |
| **File chính** | `nginx/nginx.conf` |
| **Triển khai** | Service `gateway` trong Compose; trên K8s thay bằng **Ingress NGINX** |
| **Port** | `http://localhost:80` |

**Các path quan trọng:**

| Path client gọi | Đi tới service | Ý nghĩa |
|-----------------|----------------|----------|
| `/services/dfm/...` | backend | API nghiệp vụ (như DFM backend) |
| `/services/files/...` | fileservice | Upload/download file |
| `/services/notify/...` | notify | Thông báo / mail stub |
| `/api/...` | backend | Path cũ, vẫn dùng được |
| `/health` | Nginx tự trả | Kiểm tra gateway còn sống |

**Header nội bộ (giống DFM `InternalAuthRelay`):**

- `X-API-Key` — chìa khóa để service tin request đến từ gateway  
- `X-USERNAME` — user đã “xác thực” (lab mặc định `lab-user`)

**Hiểu nhanh:** Nginx = lễ tân tòa nhà. Bạn không vào thẳng từng phòng; lễ tân chỉ đường đúng phòng.

---

### 3.3. Backend (Spring Boot)

| | |
|--|--|
| **Là gì?** | API chính của hệ thống |
| **Dùng để làm gì?** | Xử lý nghiệp vụ (`/api/info`, `/api/health`), kết nối Postgres, xuất metrics cho Prometheus |
| **Thư mục** | `backend/` |
| **Triển khai Compose** | 3 bản sao: `backend-1`, `backend-2`, `backend-3` (học load balancing) |
| **Triển khai K8s** | `k8s/backend.yaml` — Deployment 3 replica + **HPA** (tự scale theo CPU) |
| **Nối với ai?** | ← Nginx; → Postgres; → Prometheus scrape `/actuator/prometheus` |

**Hiểu nhanh:** Đây là “não” xử lý API. Nhiều bản sao để chịu tải và không chết hết khi 1 máy lỗi.

---

### 3.4. PostgreSQL (`db-server` / `postgres`)

| | |
|--|--|
| **Là gì?** | Cơ sở dữ liệu quan hệ |
| **Dùng để làm gì?** | Lưu dữ liệu bền vững của backend |
| **Triển khai** | Compose: service `db-server` (chỉ trong `backend-net`, **không** mở port ra ngoài). K8s: `k8s/postgres.yaml` + PVC |
| **Nối với ai?** | Chỉ backend được nói chuyện với DB (mạng / NetworkPolicy) |

**Hiểu nhanh:** Kho dữ liệu. Cố tình không public port = bảo mật kiểu doanh nghiệp (DB không lộ ra Internet).

---

### 3.5. Fileservice

| | |
|--|--|
| **Là gì?** | Microservice quản lý file (bản lab rút gọn của `dfm-fileservice`) |
| **Dùng để làm gì?** | Upload / download / info file; bắt buộc có `X-API-Key` |
| **Thư mục** | `fileservice/` |
| **Port trong container** | `8082` |
| **API chính** | `GET /api/files/info`, `POST /api/files/upload`, `GET /api/files/download/{name}` |
| **Nối với ai?** | ← Nginx `/services/files/`; → **MinIO** để lưu object |

**Hiểu nhanh:** Không lưu file trong ổ app. App chỉ “điều phối”; file thật nằm ở MinIO.

---

### 3.6. MinIO

| | |
|--|--|
| **Là gì?** | Object storage tương thích S3 (giống AWS S3 nhưng chạy local) |
| **Dùng để làm gì?** | Lưu file upload (ảnh, PDF, …) độc lập với database |
| **Triển khai** | Compose: service `minio`. K8s: `k8s/minio.yaml` + PVC |
| **Console** | http://localhost:9001 — user/pass `minioadmin` / `minioadmin` |
| **Nối với ai?** | Chỉ fileservice ghi/đọc bucket `lab-files` |

**Hiểu nhanh:** “Ổ cứng đám mây” trong lab. Doanh nghiệp hay dùng S3/MinIO thay vì lưu file trên disk pod (pod chết là mất file nếu không có volume đúng cách).

---

### 3.7. Notify

| | |
|--|--|
| **Là gì?** | Microservice thông báo (bản lab của `dfm-notify`) |
| **Dùng để làm gì?** | Nhận thông báo nội bộ, liệt kê theo user; stub gửi mail (không SMTP thật) |
| **Thư mục** | `notify/` |
| **Port** | `8083` |
| **API chính** | `POST /internal/api/v1/notify/changelog`, `GET /api/v1/notifications`, `POST /internal/api/v1/notify/mail/send` |
| **Nối với ai?** | ← Nginx `/services/notify/`; lab lưu trong RAM (DFM thật dùng DB + SSE) |

**Hiểu nhanh:** Kênh thông báo tách khỏi backend chính — đúng kiểu tách service theo trách nhiệm.

---

### 3.8. Prometheus

| | |
|--|--|
| **Là gì?** | Hệ thống **thu thập & lưu metrics** (số liệu theo thời gian) |
| **Dùng để làm gì?** | Hỏi định kỳ các service: RPS, latency, CPU, Nginx connections, health… |
| **File chính** | `monitoring/prometheus/prometheus.yml` |
| **Triển khai** | `docker compose --profile monitoring up -d` → http://localhost:9090 |
| **Nối với ai?** | Scrapes: backend `/actuator/prometheus`, nginx-exporter, cAdvisor, … |

**Hiểu nhanh:** Prometheus = máy đo liên tục. Nó **không** vẽ đẹp; nó chỉ thu số.

---

### 3.9. Grafana

| | |
|--|--|
| **Là gì?** | Dashboard trực quan |
| **Dùng để làm gì?** | Đọc dữ liệu từ Prometheus, vẽ biểu đồ để người vận hành nhìn sức khỏe hệ thống |
| **Triển khai** | Cùng profile `monitoring` → http://localhost:3000 (`admin`/`admin`) |
| **Nối với ai?** | Datasource trỏ `http://prometheus:9090` |

**Hiểu nhanh:** Grafana = màn hình phòng điều khiển. Prometheus thu số → Grafana vẽ.

---

### 3.10. nginx-exporter & cAdvisor

| Thành phần | Dùng để làm gì? |
|------------|-----------------|
| **nginx-exporter** | Đọc `/stub_status` của Nginx, đổi thành metrics Prometheus |
| **cAdvisor** | Đo CPU/RAM/network từng container |

Không nằm trên đường API của user; chỉ phục vụ giám sát.

---

### 3.11. Zipkin

| | |
|--|--|
| **Là gì?** | Distributed tracing |
| **Dùng để làm gì?** | Khi 1 request đi qua nhiều service, xem nó chậm ở đoạn nào |
| **Triển khai** | Profile `monitoring` → http://localhost:9411 |
| **Trong lab** | Đã dựng sẵn service; gắn SDK vào app là bước học tiếp |

**Hiểu nhanh:** Metrics nói “chậm bao nhiêu”; Tracing nói “chậm **chỗ nào**”.

---

### 3.12. Kubernetes (Kind + manifests trong `k8s/`)

| | |
|--|--|
| **Là gì?** | Nền tảng điều phối container trên cluster (nhiều máy / nhiều pod) |
| **Dùng để làm gì?** | Deploy, tự restart khi chết, scale (HPA), tách Secret/Config, kiểm soát mạng (NetworkPolicy) |
| **Lab local** | **Kind** = Kubernetes chạy bằng Docker trên máy bạn |
| **Triển khai** | `.\scripts\k8s-up.ps1` hoặc `kubectl apply -k k8s/` |

**Từng file K8s:**

| File | Tác dụng |
|------|----------|
| `namespace.yaml` | Tạo “phòng” `devops-lab` tách biệt |
| `secrets-config.yaml` | **Secret** (mật khẩu, API key) + **ConfigMap** (URL, bucket…) |
| `postgres.yaml` | DB + ổ đĩa PVC |
| `minio.yaml` | Object storage trên K8s |
| `backend.yaml` | API + HPA tự scale |
| `fileservice.yaml` / `notify.yaml` | 2 microservice |
| `ingress.yaml` | Reverse proxy path `/services/*` (thay Nginx Compose) |
| `networkpolicy.yaml` | Chỉ cho phép traffic hợp lệ (DB chỉ nhận từ backend, MinIO chỉ từ fileservice…) |
| `servicemonitor.yaml` | Bảo Prometheus Operator scrape backend |
| `monitoring-values.yaml` | Cấu hình Helm cài Prometheus/Grafana trên K8s |
| `kind-config.yaml` | Tạo cluster Kind + map port 8080→80 |

**Hiểu nhanh:** Compose = chạy trên 1 máy cho dễ học. K8s = cách doanh nghiệp chạy production (tự phục hồi, scale, bảo mật mạng).

---

### 3.13. Ingress NGINX (trên Kubernetes)

| | |
|--|--|
| **Là gì?** | Reverse proxy chuẩn của K8s (thay service `gateway` Nginx trong Compose) |
| **Dùng để làm gì?** | Nhận host `api.devops.local`, chia path giống bảng `/services/...` |
| **File** | `k8s/ingress.yaml` |

**Công thức nhớ:**

```text
Docker Compose  →  container nginx-gateway
Kubernetes      →  Ingress NGINX Controller
```

Cùng một vai trò: **cổng vào + định tuyến**.

---

### 3.14. CI/CD (GitHub Actions + GitLab CI)

| | |
|--|--|
| **Là gì?** | Pipeline tự động khi bạn `git push` |
| **Dùng để làm gì?** | Build → test → đóng image → đẩy registry → deploy K8s |
| **File** | `.github/workflows/ci-cd.yml` (GitHub), `.gitlab-ci.yml` (giống DFM → Harbor) |

**Luồng chuẩn doanh nghiệp:**

```text
Dev commit code
    → CI chạy test
    → Build Docker image, gắn tag (dev/prod hoặc git SHA)
    → Push vào registry (GHCR / Harbor)
    → CD: kubectl set image / apply manifest
    → Rollout pod mới
```

**Hiểu nhanh:** Không SSH lên server copy file tay. Mọi thay đổi đi qua pipeline có kiểm soát.

---

### 3.15. JMeter

| | |
|--|--|
| **Là gì?** | Công cụ **đo tải API** |
| **Dùng để làm gì?** | Giả lập nhiều user gọi API cùng lúc; xem hệ thống chịu được bao nhiêu, latency bao nhiêu |
| **File** | `jmeter/api-load.jmx`, chạy bằng `scripts/run-jmeter.ps1` |
| **Nối với ai?** | Đánh vào Nginx (`localhost:80`); bạn xem kết quả song song trên Grafana |

**Hiểu nhanh:** JMeter = “đám đông giả”. Prometheus/Grafana = “camera quan sát đám đông đó làm hệ thống phản ứng thế nào”.

---

### 3.16. Secret & ConfigMap

| | Dùng để làm gì? |
|--|-----------------|
| **Secret** | Giữ mật khẩu DB, `INTERNAL_API_KEY`, key MinIO — không hardcode trong image |
| **ConfigMap** | Giữ cấu hình không mật (URL DB, tên bucket, profile…) |

File: `k8s/secrets-config.yaml`.

**Hiểu nhanh:** Đổi mật khẩu / URL môi trường **không** cần build lại code — chỉ đổi Secret/ConfigMap rồi rollout.

---

### 3.17. NetworkPolicy

| | |
|--|--|
| **Dùng để làm gì?** | Tường lửa trong cluster: pod nào được nói chuyện với pod nào |
| **Ví dụ lab** | Postgres chỉ nhận từ backend; MinIO chỉ nhận từ fileservice |

**Hiểu nhanh:** Dù ai đó xâm nhập 1 pod, không tự do quét toàn bộ hệ thống.

---

### 3.18. HPA (Horizontal Pod Autoscaler)

| | |
|--|--|
| **Dùng để làm gì?** | Tự tăng/giảm số pod backend khi CPU cao/thấp |
| **File** | Trong `k8s/backend.yaml` |

Khi JMeter đập mạnh → CPU tăng → HPA thêm pod → Ingress chia tải sang pod mới.

---

## 4. Sơ đồ kết nối đầy đủ

```text
                         ┌─────────────┐
                         │   Client    │
                         │  / JMeter   │
                         └──────┬──────┘
                                │ HTTP :80
                                ▼
                     ┌─────────────────────┐
                     │ Nginx / Ingress     │
                     │ reverse proxy       │
                     │ + rate limit        │
                     │ + X-API-Key relay   │
                     └──────────┬──────────┘
           ┌────────────────────┼────────────────────┐
           │                    │                    │
           ▼                    ▼                    ▼
    ┌────────────┐       ┌────────────┐       ┌────────────┐
    │  backend   │       │fileservice │       │   notify   │
    │  × 3 / HPA │       │            │       │            │
    └──────┬─────┘       └──────┬─────┘       └────────────┘
           │                    │
           ▼                    ▼
    ┌────────────┐       ┌────────────┐
    │ PostgreSQL │       │   MinIO    │
    └────────────┘       └────────────┘

        ▲ scrape                ▲ scrape
        │                       │
   ┌────┴────┐            ┌─────┴─────┐
   │Prometheus│──────────▶│  Grafana  │
   └────┬────┘            └───────────┘
        │
   nginx-exporter / cAdvisor / Zipkin

   CI/CD (GitHub/GitLab) ──build──▶ Registry ──deploy──▶ K8s Pods
```

---

## 5. Hai cách triển khai (cùng một kiến trúc)

### Cách A — Docker Compose (học local, nhanh)

```powershell
cd d:\network
docker compose up --build -d
docker compose --profile monitoring up -d
```

| Thành phần | Chạy như |
|------------|----------|
| Gateway | Container `nginx-gateway` |
| App | Container backend / fileservice / notify |
| DB / MinIO | Container |
| Monitor | Profile `monitoring` |

Phù hợp: học từng service, debug nhanh trên Windows.

### Cách B — Kubernetes (gần production)

```powershell
.\scripts\k8s-up.ps1 -WithMonitoring
```

| Thành phần Compose | Thành phần K8s |
|--------------------|----------------|
| `gateway` Nginx | Ingress NGINX |
| `backend-*` | Deployment + Service + HPA |
| `db-server` | Deployment + PVC + Secret |
| `minio` | Deployment + PVC |
| env trong compose | Secret + ConfigMap |
| mạng bridge | NetworkPolicy |
| `docker compose up` | `kubectl apply` / CI deploy |

Phù hợp: học scale, self-heal, secret, ingress — đúng việc DevOps DN.

---

## 6. Checklist “đọc xong nhớ gì?”

1. **Nginx/Ingress** = cổng vào + chia path + (lab) gắn API key.  
2. **Backend / fileservice / notify** = 3 service tách việc, không gọi chéo lung tung từ client.  
3. **Postgres** = dữ liệu nghiệp vụ; **MinIO** = file.  
4. **Prometheus + Grafana** = đo và nhìn; **JMeter** = tạo tải để có gì mà đo.  
5. **CI/CD** = tự build & deploy, không deploy tay.  
6. **K8s** = bản “doanh nghiệp” của Compose: Secret, HPA, NetworkPolicy, Ingress.  
7. **Zipkin** = lần theo request đa service khi cần debug chậm.

---

## 7. Lệnh thử nhanh sau khi đọc

```powershell
# 1) Bật stack
docker compose up --build -d

# 2) Gateway sống?
curl http://localhost/health

# 3) Backend qua path kiểu DFM
curl http://localhost/services/dfm/api/info

# 4) Fileservice
curl http://localhost/services/files/api/files/info

# 5) Notify
curl -X POST http://localhost/services/notify/internal/api/v1/notify/changelog `
  -H "Content-Type: application/json" `
  -d "{\"title\":\"lab\",\"message\":\"ok\"}"
curl http://localhost/services/notify/api/v1/notifications

# 6) Monitoring
docker compose --profile monitoring up -d
# Mở http://localhost:3000 (Grafana) và http://localhost:9090 (Prometheus)
```

---

## 8. Tài liệu liên quan trong repo

| File | Nội dung |
|------|----------|
| `README.md` | Lộ trình chạy nhanh |
| `docs/ENTERPRISE-FROM-DFM.md` | So với DFM thật còn thiếu gì |
| `docs/THANH-PHAN-VA-KET-NOI.md` | **File này** — giải thích từng thành phần |

Nếu chỉ nhớ một câu: **Client → Nginx/Ingress → (backend | fileservice | notify) → (Postgres | MinIO), còn Prometheus/Grafana/CI/CD/JMeter đứng ngoài để vận hành và kiểm chứng.**
