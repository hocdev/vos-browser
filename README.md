# VOS Browser

Cây nguồn, patch Chromium 159 và script đóng gói trình duyệt VOS.
Xem [hướng dẫn build](recovery/README.md).

Trong **Actions → Build VOS Browser → Run workflow**, chọn `check` để
kiểm tra patch WebCrypto và chạy test SM3/SM2, hoặc `package` để build
trình duyệt. Build `package` tạo prerelease theo commit với liên kết tải
trực tiếp `.deb` và checksum trong phần tóm tắt workflow. Nên chạy lại trên cùng nhánh
để GitHub Actions có thể khôi phục cache C/C++ của lần trước. Xem số
lượt dùng lại kết quả tại bước **Show compiler cache statistics**.

Khi đẩy tag khớp phiên bản trong `DEBIAN/control`, workflow tạo GitHub
Release chứa gói `.deb` và checksum. Repository VOS dùng release đã
ghim để build ISO.
