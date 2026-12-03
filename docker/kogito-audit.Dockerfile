FROM python:3.12-slim-bookworm
RUN pip install --no-cache-dir kafka-python==2.3.0
COPY benchmarks/portable/kogito/audit_history.py /app/
ENTRYPOINT ["python", "/app/audit_history.py"]
