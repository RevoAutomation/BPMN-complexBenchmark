FROM python:3.12-slim-bookworm
WORKDIR /app
COPY requirements.txt requirements-kogito.txt ./
RUN pip install --no-cache-dir -r requirements.txt -r requirements-kogito.txt 'psycopg[binary]==3.3.3'
