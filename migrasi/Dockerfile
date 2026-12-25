# Mesin olah data LGIP untuk server kantor. Dibangun dari folder utama repositori:
#   docker build -t lgip-worker -f migrasi/Dockerfile .
FROM python:3.12-slim
WORKDIR /lgip
RUN apt-get update && apt-get install -y --no-install-recommends libexpat1 && rm -rf /var/lib/apt/lists/*
COPY worker/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY worker/lgip_worker ./lgip_worker
RUN useradd -r lgip
USER lgip
ENV MPLCONFIGDIR=/tmp/mpl
CMD ["python", "-m", "lgip_worker", "--loop"]
