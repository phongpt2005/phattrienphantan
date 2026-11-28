# MinIO cho cụm 3 máy. MinIO không còn phát hành image công khai (Docker Hub, quay.io),
# nên dùng bản đóng gói của Chainguard (cùng mã nguồn MinIO, cùng giao thức S3).
# Gộp cả mc (công cụ quản trị) vào một image để 31-deploy-department.sh tạo bucket và tài khoản phòng.
# Image được build một lần và đẩy lên kho nội bộ của cụm: mọi máy chạy đúng cùng một bản.
FROM cgr.dev/chainguard/minio-client:latest AS mc
FROM cgr.dev/chainguard/minio:latest
COPY --from=mc /usr/bin/mc /usr/bin/mc
# Volume có tên của Docker thuộc root: chạy root như image MinIO gốc để ghi được /data1, /data2.
USER root
ENTRYPOINT ["/usr/bin/minio"]
