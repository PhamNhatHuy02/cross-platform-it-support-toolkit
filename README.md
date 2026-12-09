# Cross-Platform IT Support & Diagnostic Toolkit

Bộ công cụ chẩn đoán máy trạm chạy trực tiếp trên Windows PowerShell và Ubuntu trong WSL 2.

## Bản đầu tiên

- `windows/IT-Helpdesk-Toolkit.ps1`: kiểm tra thông tin hệ thống, chẩn đoán mạng ở chế độ chỉ đọc và xuất báo cáo CSV.
- `linux/linux_health_audit.sh`: kiểm tra filesystem, dịch vụ và dấu hiệu đăng nhập thất bại.

Bản đầu tiên chỉ đọc thông tin. Các thao tác như reset mạng, xóa file tạm, restart Print Spooler hoặc dọn log sẽ được thêm sau khi có cơ chế xác nhận và kiểm tra quyền.

## Chạy trên Windows

Từ thư mục gốc của repository:

```powershell
Set-Location .\windows
.\IT-Helpdesk-Toolkit.ps1
```

CSV được ghi vào `docs/sample-reports`.

Trong menu Windows, chọn `3` để kiểm tra adapter đang hoạt động, IPv4, gateway, DNS, ping gateway, ping `1.1.1.1`/`8.8.8.8` và phân giải DNS. Kết quả được ghi thêm vào `windows-network-*.csv`.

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

Script chỉ nhắm tới journal maintenance và các file log đã xoay vòng có đuôi `.gz`, `.old`, `.1`, `.2` hoặc `.3` dưới `/var/log`. Nó không xóa các log đang được ghi. Lệnh cleanup yêu cầu gõ chính xác `YES`; nếu cần quyền cao hơn, script dùng `sudo`.

## Lưu ý dữ liệu

Không commit serial number, địa chỉ IP, username hoặc log thật lên GitHub. Hãy làm sạch dữ liệu trước khi đưa báo cáo và ảnh chụp vào `docs/`.
