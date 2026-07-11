# Project 5 — DNS nội bộ (Pi-hole) & VPN cá nhân (WireGuard)

Thư mục này **tách biệt** với dự án Docker Compose microservices ở thư mục cha (`/network`).

## Bạn sẽ học / áp dụng được gì

- Giao thức **DNS** chặn domain quảng cáo (**DNS sinkhole**, tích hợp sẵn trong Pi-hole).
- **VPN WireGuard**: tunnel về nhà, **split tunneling** qua biến `ALLOWEDIPS` (chỉ traffic về LAN đi qua VPN).
- **Port forwarding** trên router: UDP **51820** → máy chạy Docker.
- **DHCP** (tùy chọn): trên router có thể đặt DNS server = IP máy Pi-hole để cả nhà dùng chung (không bắt buộc cho bài lab).

## Chuẩn bị

1. Máy chủ nên dùng **IP LAN cố định** (DHCP reservation trên router).
2. Copy cấu hình mẫu:

   ```bash
   cp .env.example .env
   ```

3. Sửa `.env`:

   - `PIHOLE_WEBPASSWORD` — mật khẩu admin Pi-hole.
   - `SERVERURL` — **IP public** nhà bạn hoặc **DDNS** (domain trỏ về IP WAN).
   - `PEERDNS` — **IP LAN** của chính máy đang chạy Pi-hole (client VPN dùng DNS này để hỏi Pi-hole khi đã route vào LAN).
   - `ALLOWEDIPS` — dải LAN nhà (split tunnel), ví dụ `192.168.1.0/24`.

4. Sửa `pihole/dnsmasq.d/99-custom-local.conf`: thay `192.168.1.50` bằng IP máy chạy `autodoc`, `tts`, v.v.

## Chạy

```bash
cd project5-dns-vpn
docker compose up -d
```

- Pi-hole admin: `http://<IP-LAN-máy-chủ>:8055` (hoặc cổng trong `.env`).
- Lần đầu WireGuard sẽ tạo cấu hình trong `wireguard/config/peer_phone/`, `peer_laptop/`, … Lấy file `.png` QR hoặc `peer_phone.conf` đưa vào app WireGuard trên điện thoại.

## Router (Port forwarding)

Thêm rule: **WAN → UDP 51820** tới **IP LAN** máy chạy container WireGuard.

## Trỏ DNS máy Windows / điện thoại (khi ở nhà, không cần VPN)

- DNS server = **IP LAN máy Pi-hole**.
- Trên **Windows**, nếu cổng 53 bị chiếm hoặc Docker Desktop lỗi bind `53`, thử lab trên **Linux / Raspberry Pi** hoặc xử lý xung đột dịch vụ DNS của Windows (nâng cao).

## Split tunneling

- `ALLOWEDIPS=192.168.1.0/24` nghĩa là chỉ traffic tới LAN nhà đi qua VPN; **Internet thường vẫn ra 4G** (trừ khi bạn mở rộng CIDR hoặc dùng `0.0.0.0/0` cho full tunnel).
- Sau khi sửa `.env`, cần tái tạo peer hoặc sửa file client theo tài liệu LinuxServer WireGuard (tránh chỉ restart nếu config cũ đã generate).

## Ghi chú `tts.dev`

`.dev` là TLD công khai; một số trình duyệt ép HTTPS. Với lab nội bộ, **ưu tiên** tên kiểu `something.local` / `something.lan` hoặc [`.home.arpa`](https://www.rfc-editor.org/rfc/rfc8375.html).

## Tắt dịch vụ

```bash
docker compose down
```

Volume `pihole_etc` giữ dữ liệu Pi-hole; xóa volume chỉ khi bạn muốn reset hoàn toàn.
