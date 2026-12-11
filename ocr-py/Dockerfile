FROM python:3.11-slim
RUN apt-get update && apt-get install -y --no-install-recommends libgomp1 libglib2.0-0 libgl1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
RUN pip install --no-cache-dir paddlepaddle paddleocr onnxruntime opencv-python-headless
RUN pip install --no-cache-dir rapidocr_onnxruntime
ENV PADDLE_PDX_DISABLE_MODEL_SOURCE_CHECK=True PYTHONUNBUFFERED=1
COPY ocr_engine ./ocr_engine
COPY data ./data
COPY models ./models
COPY server.py .
# download the OCR models into the image so the first photo does not wait for them
RUN python -c "from ocr_engine.engines.registry import get_engine; get_engine()"
EXPOSE 8000
CMD ["python", "server.py"]
