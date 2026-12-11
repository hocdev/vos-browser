# VOS Browser

Cây nguồn, patch Chromium 159 và script đóng gói trình duyệt VOS.
Xem [hướng dẫn build](recovery/README.md).

Workflow **Build VOS Browser** có thể chạy thủ công để lấy gói thử. Khi
đẩy tag khớp phiên bản trong `DEBIAN/control`, workflow tạo GitHub Release
chứa gói `.deb` và checksum. Repository VOS dùng release đã ghim để build ISO.
