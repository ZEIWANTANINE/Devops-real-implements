# DevOps Lab — Triển khai chuẩn doanh nghiệp (mô phỏng DFM)

Lab học full vòng **Docker → Nginx reverse proxy → đa microservice → MinIO → Observability → K8s → CI/CD → JMeter**, đối chiếu với hệ DFM thật (`dfm-gateway`, `dfm-backend`, `dfm-fileservice`, `dfm-notify`).

- Giải thích từng thành phần + cách nối nhau: [`docs/THANH-PHAN-VA-KET-NOI.md`](docs/THANH-PHAN-VA-KET-NOI.md)
- Gap analysis so với DFM: [`docs/ENTERPRISE-FROM-DFM.md`](docs/ENTERPRISE-FROM-DFM.md)

```text
Client / JMeter
      │
      ▼
 Nginx / Ingress  (path routing kiểu dfm-gateway)
  ├─ /services/dfm/**     → backend ×3 + Postgres
  ├─ /services/files/**   → fileservice → MinIO
  └─ /services/notify/**  → notify
      │
 Prometheus / Grafana / Zipkin
      │
 CI: GitHub Actions + GitLab CI (Harbor pattern như DFM)
```

| Thành phần | Vai trò | Tương đương DFM |
|------------|---------|-----------------|
| Nginx / Ingress | Reverse proxy, rate limit, path route | Edge + path của gateway |
| `X-API-Key` relay | Trust hop gateway → service | `InternalAuthRelay` |
| backend | API chính | `dfm-backend` |
| fileservice + MinIO | Upload/download object | `dfm-fileservice` + MinIO |
| notify | Notify + mail stub | `dfm-notify` |
| Prometheus/Grafana/Zipkin | Metrics + tracing | monitoring.yml / Zipkin |
| GitLab CI | quality → build → deploy | `.gitlab-ci.yml` DFM |

---

## Lộ trình học

### 1 — Docker Compose (đa service)

```powershell
cd d:\network
docker compose up --build -d
```

```powershell
curl http://localhost/health
curl http://localhost/services/dfm/api/info
curl http://localhost/services/files/api/files/info
curl -X POST http://localhost/services/notify/internal/api/v1/notify/changelog `
  -H "Content-Type: application/json" `
  -d "{\"title\":\"hello\",\"message\":\"from lab\"}"
curl http://localhost/services/notify/api/v1/notifications
```

MinIO console: http://localhost:9001 (`minioadmin` / `minioadmin`)

### 2 — Observability

```powershell
docker compose --profile monitoring up -d
```

| URL | Tool |
|-----|------|
| http://localhost:9090 | Prometheus |
| http://localhost:3000 | Grafana `admin`/`admin` |
| http://localhost:9411 | Zipkin |
| http://localhost:8088 | cAdvisor |

### 3 — JMeter

```powershell
.\scripts\run-jmeter.ps1
```

### 4 — Kubernetes

```powershell
.\scripts\k8s-up.ps1 -WithMonitoring
```

```powershell
curl -H "Host: api.devops.local" http://localhost:8080/services/dfm/api/info
curl -H "Host: api.devops.local" http://localhost:8080/services/files/api/files/info
```

### 5 — CI/CD

- GitHub: `.github/workflows/ci-cd.yml`
- GitLab (giống DFM → Harbor): `.gitlab-ci.yml`

---

## Cấu trúc

```text
network/
├── backend/              # Spring Boot + Actuator
├── fileservice/          # Mini DFM files → MinIO
├── notify/               # Mini DFM notify
├── nginx/                # Reverse proxy /services/*
├── monitoring/           # Prometheus + Grafana
├── jmeter/
├── k8s/                  # Secret/ConfigMap + multi-service
├── docs/ENTERPRISE-FROM-DFM.md
├── .github/workflows/    # GitHub Actions
├── .gitlab-ci.yml        # Pipeline kiểu DFM
└── docker-compose.yml
```

---

## Còn thiếu so với doanh nghiệp “đủ bài” (học tiếp)

Xem checklist trong `docs/ENTERPRISE-FROM-DFM.md`:

- TLS + cert-manager  
- GitOps (Argo CD)  
- Vault / External Secrets  
- Loki/ELK logs  
- Sonar bắt buộc + image scan (Trivy)  
- Canary / blue-green  
- Backup (Velero)  

**Gợi ý cải DFM thật** (từ audit lab): thêm probes/HPA/Secret vào K8s, bỏ IP LAN cứng trong gateway routes, bật Prometheus trên sit/uat/prod, sửa `Dockerfile.prod` thiếu, PVC thay hostPath fileservice.

---

## Lệnh tắt

```powershell
docker compose up --build -d
docker compose --profile monitoring up -d
docker compose --profile monitoring down
.\scripts\k8s-up.ps1 -WithMonitoring
kind delete cluster --name devops-lab
```
