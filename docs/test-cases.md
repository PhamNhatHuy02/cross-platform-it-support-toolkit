# Test cases

Bảng này ghi lại cách kiểm tra và bằng chứng cần lưu. Không đưa serial number, IP, hostname hoặc log thật vào ảnh public.

| ID | Chức năng | Kịch bản | Kết quả mong đợi | Trạng thái |
|---|---|---|---|---|
| WIN-01 | System health | Chọn `1` trong PowerShell menu | Hiển thị OS, CPU, RAM, uptime, dung lượng ổ, battery/temperature hoặc `N/A` | Cần chạy lại |
| WIN-02 | Inventory CSV | Chọn `2` | Tạo `windows-inventory-*.csv` | Đã chạy |
| WIN-03 | Network diagnostics | Chọn `3` | Hiển thị adapter, gateway, ping và DNS; tạo CSV | Đã chạy |
| WIN-04 | Inventory HTML | Chọn `6` | Tạo `windows-inventory-*.html` mở được trong trình duyệt | Cần chạy |
| WIN-09 | Network repair cancellation | Chọn `7`, nhập `NO` | Không chạy flush DNS hoặc Winsock reset | Cần chạy |
| WIN-10 | Network repair | Chọn `7` trong PowerShell elevated, nhập `YES` | Chạy hai lệnh; hiển thị exit code và cảnh báo restart | Cần chạy |
| WIN-05 | TEMP cancellation | Chọn `4`, nhập `NO` | Không xóa file nào | Cần chạy |
| WIN-06 | TEMP cleanup | Chọn `4`, nhập `YES` | Xóa mục trong TEMP; bỏ qua file đang khóa | Cần chạy |
| WIN-07 | Print Spooler permission | Chọn `5` trong PowerShell không elevated | Cảnh báo yêu cầu Administrator; không đổi service | Cần chạy |
| WIN-08 | Print Spooler confirmation | Chọn `5`, nhập `NO` | Không restart service | Cần chạy |
| LNX-01 | Linux audit | Chạy `linux_health_audit.sh` | Hiển thị filesystem, service và failed-login indicators | Đã chạy |
| LNX-02 | Log dry-run | Chạy không có `--cleanup-logs` | Chỉ liệt kê log; không thay đổi dữ liệu | Cần chạy |
| LNX-03 | Log cleanup confirmation | Chạy `--cleanup-logs`, nhập `NO` | Không xóa journal hoặc rotated logs | Cần chạy |
| LNX-04 | Logrotate policy | Chạy `--cleanup-logs`, nhập `YES` trên máy có logrotate | Áp dụng `/etc/logrotate.conf` trước khi vacuum/delete | Cần chạy |
| SEC-01 | Report privacy | Chạy `git status` và kiểm tra ảnh/report | Dữ liệu thật không được staged hoặc public | Cần kiểm tra |
