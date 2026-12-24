ARG PYTHON_IMAGE=python:3.12-slim
FROM ${PYTHON_IMAGE}

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app

RUN useradd --create-home brain && mkdir -p /data && chown -R brain:brain /data /app
USER brain

ENV PYTHONUNBUFFERED=1 \
    LLM_PROVIDER=mock \
    RAG_BACKEND=memory \
    CHROMA_PERSIST_DIR=/data/chroma
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=4)"

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
