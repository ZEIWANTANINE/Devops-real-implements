# DFM thực tế vs Lab `network` — Còn thiếu gì?

Đối chiếu stack lab với hệ DFM (`dfm-gateway`, `dfm-backend`, `dfm-fileservice`, `dfm-notify`).

## Kiến trúc DFM (rút gọn)

```text
Client / Angular
      │
      ▼
┌─────────────────────────────────────────────────────────┐
│  Edge (LB / Ingress / domain)  ← thường ngoài repo      │
└─────────────────────────────────────────────────────────┘
      │
      ▼
dfm-gateway (Spring Cloud Gateway BFF)
  ├─ JWT login/refresh (BFF)
  ├─ InternalAuthRelay → X-API-Key + X-USERNAME
  ├─ /services/dfm/**    → dfm-backend
  ├─ /services/files/**  → dfm-fileservice → MinIO/S3
  └─ /services/notify/** → dfm-notify (SSE + mail)
      │
GitLab CI → Harbor → kubectl (ns: dfm)
SonarQube quality gate
Postgres + Liquibase (profiles: dev/sit/uat/prod)
```

## Bảng đối chiếu

| Hạng mục doanh nghiệp | DFM thực tế | Lab trước | Lab sau (bổ sung) |
|----------------------|-------------|-----------|-------------------|
| Reverse proxy / edge | Gateway Java + (Ingress ngoài) | Nginx | Nginx route kiểu `/services/*` |
| API Gateway / BFF | Spring Cloud Gateway + JWT relay | Chưa | Mô phỏng bằng Nginx + `X-API-Key` |
| Đa microservice | backend + files + notify | 1 backend | + fileservice + notify |
| Object storage | MinIO/S3 | Chưa | MinIO |
| DB migration | Liquibase | ddl-auto | Ghi chú + checklist (Liquibase bước sau) |
| Multi-env profile | dev/sit/uat/prod | 1 env | ConfigMap/Secret theo env |
| Private registry | Harbor | GHCR (GitHub) | + GitLab CI → Harbor pattern |
| CI quality | SonarQube | Chưa | Job Sonar (optional) trong GitLab CI |
| Secrets K8s | Yếu (env cứng) | Một phần | Secret/ConfigMap chuẩn lab |
| Distributed tracing | Zipkin scaffold | Chưa | Zipkin |
| Log aggregation | Logstash off | Chưa | Checklist (Loki/ELK) |
| TLS / cert-manager | Profile tls | Chưa | Checklist |
| HPA / NetworkPolicy | Gần như không | Có trong lab | Giữ + áp dụng đa service |
| Circuit breaker | Resilience4j deps, ít dùng | Chưa | Checklist |
| GitOps (Argo CD) | Không | Chưa | Checklist giai tiếp |
| Backup / DR | Không trong repo | Chưa | Checklist |
| Message broker | Không (HTTP + SSE) | Không | Giống DFM (HTTP) |

## Những thứ doanh nghiệp thường có thêm (DFM cũng chưa đủ)

1. **GitOps** — Argo CD / Flux (manifest trong Git, sync tự động)
2. **TLS end-to-end** — cert-manager + Ingress HTTPS
3. **Secret Manager** — Vault / External Secrets / Sealed Secrets (không để key trong YAML)
4. **Centralized logging** — Loki + Grafana hoặc ELK
5. **APM / Tracing chuẩn** — OpenTelemetry → Tempo/Jaeger/Zipkin
6. **Policy & scan** — Trivy/Grype image scan, OPA/Kyverno, SBOM
7. **Staging pipeline** — dev → sit → uat → prod (DFM mới có profile, CI chưa đủ stage)
8. **Canary / blue-green** — Flagger / Argo Rollouts
9. **Backup** — Velero (K8s), pg_dump schedule
10. **Service mesh** (tuỳ chọn) — Istio/Linkerd khi traffic phức tạp
11. **On-call alerting** — Alertmanager → Slack/PagerDuty + SLO
12. **IaC** — Terraform/Ansible cho cluster & cloud

## Mapping path giống DFM (lab)

| Path | Service |
|------|---------|
| `/services/dfm/**` | backend (API chính) |
| `/services/files/**` | fileservice → MinIO |
| `/services/notify/**` | notify |
| `/health` | Nginx gateway |

Header nội bộ (giống DFM relay):

- `X-API-Key` — shared secret giữa gateway và service
- `X-USERNAME` — user đã xác thực (lab: mặc định `lab-user`)

## Ưu tiên học tiếp (sau lab này)

1. Bật TLS + cert-manager trên Kind  
2. Đưa Sonar vào pipeline bắt buộc  
3. Thêm Argo CD GitOps  
4. Loki cho log  
5. Sửa DFM thật: probes, Secret, HPA, bỏ IP cứng, bật metrics prod  
