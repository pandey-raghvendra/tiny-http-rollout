FROM python:3.12-slim

ARG SERVICE_VERSION=1.0
ENV SERVICE_VERSION=${SERVICE_VERSION}

WORKDIR /app
COPY service/__main__.py /app/service/__main__.py
USER 10001:10001
EXPOSE 8000
CMD ["python", "/app/service/__main__.py", "--host", "0.0.0.0"]
