# Cross-Platform IT Support & Diagnostic Toolkit

Bộ công cụ chẩn đoán máy trạm chạy trực tiếp trên Windows PowerShell và Ubuntu trong WSL 2.

## Bản đầu tiên

- `windows/IT-Helpdesk-Toolkit.ps1`: kiểm tra CPU, RAM, disk, uptime, battery/temperature khi phần cứng cung cấp, chẩn đoán mạng và xuất báo cáo CSV/HTML.
- `linux/linux_health_audit.sh`: kiểm tra filesystem, dịch vụ và dấu hiệu đăng nhập thất bại.

Bản hiện tại giữ các thao tác có ảnh hưởng trong chế độ xác nhận: dọn TEMP yêu cầu `YES`, restart Print Spooler yêu cầu quyền Administrator và `YES`, còn Linux log cleanup mặc định là audit-only và chỉ dọn khi có `--cleanup-logs` cùng xác nhận.

## Chạy trên Windows

Từ thư mục gốc của repository:

```powershell
Set-Location .\windows
.\IT-Helpdesk-Toolkit.ps1
```

CSV được ghi vào `docs/sample-reports`.

Chọn `6` trong menu Windows để xuất inventory HTML có định dạng bảng. Báo cáo này phù hợp để xem cục bộ hoặc làm sạch dữ liệu trước khi dùng làm ảnh minh chứng.

Trong menu Windows, chọn `3` để kiểm tra adapter đang hoạt động, IPv4, gateway, DNS, ping gateway, ping `1.1.1.1`/`8.8.8.8` và phân giải DNS. Kết quả được ghi thêm vào `windows-network-*.csv`.

Chọn `7` để chạy `ipconfig /flushdns` và `netsh winsock reset`. Tác vụ yêu cầu PowerShell Administrator và xác nhận `YES`; Winsock reset có thể cần khởi động lại Windows.

Chọn `4` để dọn các mục bên trong thư mục `%TEMP%` của người dùng hiện tại. Script chỉ xóa các mục con sau khi hiển thị số lượng và yêu cầu gõ `YES`.

Chọn `5` để restart Print Spooler. Tác vụ này yêu cầu PowerShell chạy bằng quyền Administrator và cũng yêu cầu xác nhận `YES`.

## Chạy trên Ubuntu/WSL 2

```bash
cd /mnt/c/Users/HP/Documents/Codex/2026-12-05/d-n-1-cross-platform-it
bash ./linux/linux_health_audit.sh
```

Mặc định, phần log maintenance chỉ xem journal usage và liệt kê các log đã xoay vòng quá 30 ngày; không thay đổi dữ liệu. Để xem trước và dọn sau khi xác nhận:

```bash
bash ./linux/linux_health_audit.sh --cleanup-logs --retention-days 30
```

Nếu có `/etc/logrotate.conf`, script sẽ áp dụng policy `logrotate` sau khi xác nhận để hỗ trợ xoay/nén log theo cấu hình hệ thống. Nó cũng nhắm tới journal maintenance và các file log đã xoay vòng có đuôi `.gz`, `.old`, `.1`, `.2` hoặc `.3` dưới `/var/log`; không xóa các log đang được ghi. Lệnh cleanup yêu cầu gõ chính xác `YES`; nếu cần quyền cao hơn, script dùng `sudo`.

## Lưu ý dữ liệu

Không commit serial number, địa chỉ IP, username hoặc log thật lên GitHub. Hãy làm sạch dữ liệu trước khi đưa báo cáo và ảnh chụp vào `docs/`.

## Test cases

Xem [docs/test-cases.md](docs/test-cases.md) để theo dõi các kịch bản đã chạy và các kịch bản bảo trì cần kiểm tra thêm.
