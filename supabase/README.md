# PawsSOS — Supabase PostgreSQL 17 + PostGIS Schema & Migrations (Zero-PII)

Thư mục này chứa toàn bộ mã nguồn định nghĩa cơ sở dữ liệu (DDL, Functions/RPCs `SECURITY DEFINER`, Triggers, RLS Policies, GiST Index) và kịch bản kiểm chứng bảo mật/hiệu năng của hệ thống **PawsSOS**.

> **Chính sách Bảo vệ Dữ liệu (Zero-PII Policy):**
> Toàn bộ dữ liệu phát sinh thực tế (`TABLE DATA`: thông tin tài khoản, số điện thoại, tọa độ GPS gốc, nội dung chat, hồ sơ eKYC, token/secrets) đã được **loại bỏ hoàn toàn** khỏi kho mã nguồn công khai GitHub. Các tệp SQL tại đây chỉ chứa cấu trúc Schema (DDL) và tham số cấu hình mặc định an toàn (`system_settings`).

## Danh mục tệp SQL

| STT | Tên tệp | Vai trò |
|---|---|---|
| 01 | `01_schema_full_ddl.sql` | Khởi tạo đầy đủ Schema-Only của 13 bảng chuẩn (`public.*`), 1 View (`radar_reports`), 5 ENUMs, chỉ mục không gian PostGIS GiST (`idx_animal_reports_noise_geog`), 25+ hàm RPC `SECURITY DEFINER`, 8 Triggers nghiệp vụ/bảo mật và 30 RLS Policies (từ production dump đã cắt bỏ hoàn toàn `TABLE DATA`). |
| 02 | `paws_sos_complete_update.sql` | Script Migration Idempotent v4 (hợp nhất schema, chuẩn hóa `report_locations_secure`, RBAC `is_admin()`, Triggers chống gian lận điểm/tọa độ, Admin Audit Logs bất biến). |
| 03 | `delta_obs_hardening.sql` | Bản vá gia cố bảo mật (OBS-01..OBS-04): lọc chống leak `exact_location`, bổ sung cờ cấu hình động `system_settings.demo_mode_enabled` cho Server & Admin App, ràng buộc 12 chữ số CCCD và hàm `sync_adoption_overdue_penalties`. |
| 04 | `verify_all_security_and_perf.sql` | Kịch bản kiểm chứng trực tiếp trên Supabase SQL Editor: `EXPLAIN (ANALYZE, BUFFERS)` cho GiST Index (`ST_DWithin < 100 ms`), xác minh 13 bảng chuẩn, kiểm chứng sai lệch Location Cloaking 200–450 m, kiểm tra RLS & Triggers và test bất biến `admin_audit_logs` (`TC-20`). |

## Quy trình áp dụng sạch trên Supabase Project mới

1. Tạo project mới trên Supabase Cloud (PostgreSQL 17 + bật extension `postgis`).
2. Chạy `01_schema_full_ddl.sql` trong Supabase SQL Editor (hoặc áp dụng lần lượt `paws_sos_complete_update.sql` → `delta_obs_hardening.sql` khi nâng cấp trên schema cũ).
3. Chạy `verify_all_security_and_perf.sql` để xác nhận đầy đủ 13 bảng, RLS, Triggers, GiST Index và tính bất biến của Nhật ký Kiểm toán (`TC-20`).
4. Tạo mã mời quản trị một lần trong bảng `admin_invite_codes` trực tiếp trên SQL Editor (không lưu mã mời thật trong GitHub) để kích hoạt tài khoản Admin đầu tiên trên **PawsSOS Admin Portal** (Windows Desktop / Android Admin).
