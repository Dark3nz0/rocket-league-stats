FROM python:3.11-slim
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 libglib2.0-0 libgl1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
# onnxruntime only: the Paddle models are exported to ONNX (tools/export_paddle_onnx.py), Paddle itself segfaults on Linux arm64
RUN pip install --no-cache-dir onnxruntime opencv-python-headless rapidocr_onnxruntime
ENV PYTHONUNBUFFERED=1 OCR_ENGINE=paddle_onnx
COPY ocr_engine ./ocr_engine
COPY data ./data
COPY models ./models
COPY server.py .
RUN python -c "from ocr_engine.engines.registry import get_engine; get_engine()"
EXPOSE 8000
CMD ["python", "server.py"]
